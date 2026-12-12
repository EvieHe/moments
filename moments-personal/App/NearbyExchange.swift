import SwiftUI
import Network
import UIKit

struct NearbyOutgoing:Identifiable {
    let id:UUID
    let file:URL
    let stickers:Int
    let pages:Int
}

@MainActor
final class NearbyExchange:ObservableObject {
    enum Stage:Equatable {
        case idle, browsing, listening, connecting, compare, waiting, offer, transferring, review, done, failed
    }
    struct Peer:Identifiable,Equatable {
        let id:UUID
        let endpoint:NWEndpoint
        var label:String { "Moments " + id.uuidString.prefix(6).uppercased() }
    }
    @Published private(set) var stage:Stage = .idle
    @Published private(set) var peers:[Peer]=[]
    @Published private(set) var code:String?
    @Published private(set) var offer:NearbyOffer?
    @Published private(set) var progress:Double=0
    @Published private(set) var staged:WorkPackageCodec.Staged?
    @Published private(set) var error:String?
    @Published private(set) var receipt:WorkReceipt?
    @Published private(set) var receiverSaved=false
    @Published private(set) var importing=false
    @Published var proximityOptIn=false
    @Published private(set) var phonesClose=false
    private let proximity=NearbyProximity()
    private var browser:NWBrowser?
    private var listener:NearbyListenerGate?
    private var pipe:NearbyPipe?
    private var bootstrap:NearbyPipe?
    private var operation:Task<Void,Never>?
    private var importTask:Task<Void,Never>?
    private var deadline:Task<Void,Never>?
    private var choice:CheckedContinuation<Bool,Never>?
    private var generation=UUID()

    func startSender() {
        reset();stage = .browsing
        let token=generation
        let browser=NearbyWorkNetwork.makeBrowser();self.browser=browser
        browser.browseResultsChangedHandler={ [weak self] results,_ in
            Task { @MainActor in
                guard let self,self.generation==token,self.stage == .browsing else { return }
                let discovered:[Peer]=results.compactMap { result in
                    guard case .service(let name,_,_,_)=result.endpoint,let id=UUID(uuidString:name) else { return nil }
                    return Peer(id:id,endpoint:result.endpoint)
                }.sorted{$0.id.uuidString<$1.id.uuidString}
                var seen=Set<UUID>()
                self.peers=discovered.filter { seen.insert($0.id).inserted }
            }
        }
        browser.stateUpdateHandler={ [weak self] state in
            Task { @MainActor in
                guard let self,self.generation==token,self.stage == .browsing else { return }
                if case .failed = state { self.fail("Nearby discovery failed. Check Local Network access or send as a file.") }
            }
        }
        browser.start(queue:.main);arm(seconds:120,token:token)
    }

    func select(_ peer:Peer,outgoing:NearbyOutgoing) {
        guard stage == .browsing,peers.contains(peer) else { return }
        browser?.cancel();browser=nil;peers=[]
        launch { exchange in try await exchange.send(peer,outgoing:outgoing) }
    }

    func startReceiver() {
        reset()
        let session=UUID()
        launch { exchange in try await exchange.receive(session) }
    }

    private func launch(_ body:@escaping @MainActor (NearbyExchange) async throws -> Void) {
        stage = .connecting;error=nil
        let token=generation
        operation=Task { @MainActor in
            do { try await body(self) }
            catch { if self.generation==token { self.fail("Connection ended before confirmation. Retry or send as a file.") } }
            if self.generation==token { self.operation=nil }
        }
        arm(seconds:120,token:token)
    }

    private func arm(seconds:Int,token:UUID) {
        deadline?.cancel()
        deadline=Task { @MainActor [weak self] in
            do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
            guard let self,self.generation==token,self.stage != .done else { return }
            self.fail("Nearby sharing timed out. Try again.")
        }
    }

    private func decide(at stage:Stage) async throws {
        self.stage=stage
        arm(seconds:120,token:generation)
        let accepted=await withCheckedContinuation { continuation in
            if Task.isCancelled { continuation.resume(returning:false) }
            else { choice=continuation }
        }
        guard accepted,!Task.isCancelled else { throw CancellationError() }
        arm(seconds:120,token:generation)
    }

    func decide(_ yes:Bool) {
        guard let choice else { return }
        self.choice=nil;choice.resume(returning:yes)
    }

    private func pair(_ plain:NearbyPipe,role:NearbyPairing.Role,session:UUID) async throws -> NearbyPairing.VerifiedKey {
        var pairing=NearbyPairing(role:role,sessionID:session)
        try await plain.sendControl(.commitment(pairing.commitment))
        guard case .commitment(let peer)=try await plain.receiveControl() else { throw PersonalStorageError.invalid }
        try pairing.acceptCommitment(peer)
        try await plain.sendControl(.reveal(pairing.reveal()))
        guard case .reveal(let reveal)=try await plain.receiveControl() else { throw PersonalStorageError.invalid }
        try pairing.acceptReveal(reveal);code=pairing.comparisonCode
        try await decide(at:.compare)
        let key=try pairing.confirmMatchingCode()
        code=nil;stage = .waiting
        return key
    }

    private func secureName(_ key:NearbyPairing.VerifiedKey)->String {
        "secure-"+key.identity.prefix(16).map { String(format:"%02x",$0) }.joined()
    }
    private func mutualConfirm(_ channel:NearbyPipe) async throws {
        try await channel.start()
        try await channel.sendControl(.confirmed)
        guard try await channel.receiveControl() == .confirmed else { throw PersonalStorageError.invalid }
        let token=proximityOptIn ? proximity.prepare { [weak self] close in self?.phonesClose=close } : nil
        try await channel.sendControl(.rangingToken(token))
        guard case .rangingToken(let remote)=try await channel.receiveControl() else { throw PersonalStorageError.invalid }
        if token != nil,remote != nil { proximity.run(peer:remote) }
        else { proximity.stop() }
    }

    private func send(_ peer:Peer,outgoing:NearbyOutgoing) async throws {
        let size=try outgoing.file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        let offer=NearbyOffer(id:outgoing.id,bytes:size,stickers:outgoing.stickers,pages:outgoing.pages)
        guard offer.valid else { throw PersonalStorageError.invalid }
        let plain=NearbyPipe(NWConnection(to:peer.endpoint,using:NearbyWorkNetwork.discoveryParameters()))
        bootstrap=plain;try await plain.start()
        let key=try await pair(plain,role:.sender,session:peer.id)
        guard try await plain.receiveControl() == .secureReady,
              case .service(_,let type,let domain,let interface)=peer.endpoint else { throw PersonalStorageError.invalid }
        let secure=NWEndpoint.service(name:secureName(key),type:type,domain:domain,interface:interface)
        let channel=NearbyPipe(NWConnection(to:secure,using:NearbyWorkNetwork.encryptedParameters(key)))
        pipe=channel;try await mutualConfirm(channel)
        plain.cancel();bootstrap=nil
        try await channel.sendControl(.offer(offer))
        guard try await channel.receiveControl() == .accept else { throw PersonalStorageError.invalid }
        stage = .transferring;arm(seconds:300,token:generation)
        let file=try FileHandle(forReadingFrom:outgoing.file);defer { try? file.close() }
        var sent=0
        while sent<size {
            try Task.checkCancellation()
            guard let data=try file.read(upToCount:min(NearbyWorkFrame.maxControl,size-sent)),!data.isEmpty
            else { throw PersonalStorageError.invalid }
            try await channel.send(data)
            sent += data.count;progress=Double(sent)/Double(size)
        }
        guard (try file.read(upToCount:1) ?? Data()).isEmpty else { throw PersonalStorageError.invalid }
        stage = .waiting;arm(seconds:120,token:generation)
        guard try await channel.receiveControl() == .receipt(offer.id) else { throw PersonalStorageError.invalid }
        receiverSaved=true
        // The persisted remote receipt is authoritative even if the final acknowledgement is lost.
        try? await channel.sendControl(.receiptAcknowledged(offer.id))
        finish()
    }

    private func receive(_ session:UUID) async throws {
        let discovery=NearbyListenerGate(try NearbyWorkNetwork.makeBootstrapListener(sessionID:session))
        listener=discovery;try await discovery.start();stage = .listening
        let plain=NearbyPipe(try await discovery.take());listener=nil;bootstrap=plain
        stage = .connecting;try await plain.start()
        let key=try await pair(plain,role:.receiver,session:session)
        let rawListener=try NWListener(using:NearbyWorkNetwork.encryptedParameters(key))
        rawListener.service=NWListener.Service(name:secureName(key),type:NearbyWorkNetwork.serviceType)
        let encrypted=NearbyListenerGate(rawListener)
        listener=encrypted;try await encrypted.start()
        try await plain.sendControl(.secureReady)
        let channel=NearbyPipe(try await encrypted.take());listener=nil;pipe=channel
        try await mutualConfirm(channel);plain.cancel();bootstrap=nil
        guard case .offer(let incoming)=try await channel.receiveControl(),incoming.valid
        else { throw PersonalStorageError.invalid }
        offer=incoming
        do { try await decide(at:.offer) } catch {
            try? await channel.sendControl(.decline);throw error
        }
        // The incoming file and staged assets coexist until commit.
        let temporary=FileManager.default.temporaryDirectory
        if let available=try? temporary.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           available < Int64(incoming.bytes)*2+32*1024*1024 {
            try? await channel.sendControl(.decline)
            throw PersonalStorageError.unavailable
        }
        try await channel.sendControl(.accept)
        stage = .transferring;arm(seconds:300,token:generation)
        let url=FileManager.default.temporaryDirectory.appendingPathComponent("MomentsIncoming-"+UUID().uuidString)
        guard FileManager.default.createFile(atPath:url.path,contents:nil) else { throw PersonalStorageError.unavailable }
        defer { try? FileManager.default.removeItem(at:url) }
        let file=try FileHandle(forWritingTo:url);defer { try? file.close() }
        var received=0
        while received<incoming.bytes {
            let bytes=try await channel.exact(min(NearbyWorkFrame.maxControl,incoming.bytes-received))
            try file.write(contentsOf:bytes);received += bytes.count;progress=Double(received)/Double(incoming.bytes)
        }
        try file.synchronize();try file.close()
        let worker=Task.detached(priority:.userInitiated) {
            try WorkPackageCodec.read(url,stagingRoot:FileManager.default.temporaryDirectory)
        }
        let value=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        guard !Task.isCancelled,incoming.matches(value.manifest) else { value.discard();throw PersonalStorageError.invalid }
        staged=value;stage = .review
        arm(seconds:120,token:generation)
        // The UI's explicit final import is the only path to a durable receipt.
        try await decide(at:.review)
        guard receiverSaved else { throw PersonalStorageError.invalid }
        try await channel.sendControl(.receipt(incoming.id))
        guard try await channel.receiveControl() == .receiptAcknowledged(incoming.id) else { throw PersonalStorageError.invalid }
        finish()
    }

    func importWork(store:PersonalStore,destination:WorkDestination) {
        guard stage == .review,let staged,choice != nil,importTask==nil else{return}
        importing=true
        importTask=Task { @MainActor in
            defer {importTask=nil;importing=false}
            do {
                let value=try await store.receiveWorkAsync(staged,destination:destination)
                guard !Task.isCancelled else{return}
                receipt=value;receiverSaved=true
                staged.discard();self.staged=nil
                decide(true)
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }

    private func finish() {
        deadline?.cancel();deadline=nil
        proximity.stop();phonesClose=false
        stage = .done;code=nil
        pipe?.cancel();pipe=nil;bootstrap?.cancel();bootstrap=nil
    }
    private func fail(_ message:String) {
        // If local storage committed but receipt was lost, show that state honestly.
        let saved=receiverSaved
        stop()
        receiverSaved=saved;stage = .failed;error=message
    }
    private func stop() {
        generation=UUID()
        proximity.stop();phonesClose=false
        deadline?.cancel();deadline=nil
        operation?.cancel();operation=nil
        importTask?.cancel();importTask=nil;importing=false
        browser?.cancel();browser=nil
        listener?.cancel();listener=nil
        pipe?.cancel();pipe=nil;bootstrap?.cancel();bootstrap=nil
        if let choice { self.choice=nil;choice.resume(returning:false) }
        staged?.discard();staged=nil;peers=[];code=nil
    }
    func reset() {
        stop();stage = .idle;error=nil;offer=nil;receipt=nil;receiverSaved=false;progress=0
    }
    func cancel() { reset() }
}
