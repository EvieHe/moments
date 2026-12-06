import Foundation
import Network

/// Single-owner, sequential framed I/O. Cancellation closes the socket; no
/// continuation is intentionally left pending. All callbacks marshal to MainActor.
@MainActor
final class NearbyPipe {
    let connection:NWConnection
    private var started=false
    private var ready:CheckedContinuation<Void,Error>?
    private var stopped=false

    init(_ connection:NWConnection) { self.connection=connection }
    func start() async throws {
        guard !started,!stopped else { throw CancellationError() }
        started=true
        try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
                if stopped || Task.isCancelled { continuation.resume(throwing:CancellationError()); return }
                ready=continuation
                connection.stateUpdateHandler={ [weak self] state in
                    Task { @MainActor in
                        guard let self else { return }
                        switch state {
                        case .ready: self.finishReady(nil)
                        case .failed(let error): self.finishReady(error)
                        case .cancelled: self.finishReady(CancellationError())
                        default: break
                        }
                    }
                }
                connection.start(queue:.main)
            }
        },onCancel:{ Task { @MainActor in self.cancel() } })
    }
    private func finishReady(_ error:Error?) {
        guard let pending=ready else { return }
        ready=nil
        if let error { pending.resume(throwing:error) } else { pending.resume() }
    }
    func cancel() {
        guard !stopped else { return }
        stopped=true; finishReady(CancellationError()); connection.cancel()
    }
    func send(_ bytes:Data) async throws {
        guard !stopped,!Task.isCancelled else { throw CancellationError() }
        try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
                connection.send(content:bytes,completion:.contentProcessed { error in
                    if let error { continuation.resume(throwing:error) } else { continuation.resume() }
                })
            }
        },onCancel:{ Task { @MainActor in self.cancel() } })
    }
    func exact(_ length:Int) async throws -> Data {
        guard (1...NearbyWorkFrame.maxControl).contains(length),!stopped else { throw PersonalStorageError.invalid }
        var result=Data()
        while result.count<length {
            try Task.checkCancellation()
            let part:Data=try await withTaskCancellationHandler(operation:{
                try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Data,Error>) in
                    connection.receive(minimumIncompleteLength:1,maximumLength:length-result.count) { data,_,_,error in
                        if let error { continuation.resume(throwing:error) }
                        else if let data,!data.isEmpty { continuation.resume(returning:data) }
                        else { continuation.resume(throwing:PersonalStorageError.invalid) }
                    }
                }
            },onCancel:{ Task { @MainActor in self.cancel() } })
            result.append(part)
        }
        return result
    }
    func sendControl(_ value:NearbyControl) async throws {
        try await send(NearbyWorkFrame.encode(JSONEncoder().encode(value)))
    }
    func receiveControl() async throws -> NearbyControl {
        let length=try NearbyWorkFrame.length(await exact(4))
        return try JSONDecoder().decode(NearbyControl.self,from:await exact(length))
    }
}

@MainActor
final class NearbyListenerGate {
    private let listener:NWListener
    private var ready:CheckedContinuation<Void,Error>?
    private var accepted:CheckedContinuation<NWConnection,Error>?
    private var incoming:NWConnection?
    private var stopped=false
    private var started=false
    init(_ listener:NWListener) { self.listener=listener }

    var port:NWEndpoint.Port? { listener.port }
    func start() async throws {
        guard !started,!stopped else { throw CancellationError() }
        started=true
        try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
                if stopped || Task.isCancelled { continuation.resume(throwing:CancellationError()); return }
                ready=continuation
                listener.stateUpdateHandler={ [weak self] state in
                    Task { @MainActor in
                        guard let self else { return }
                        switch state {
                        case .ready: self.finishReady(nil)
                        case .failed(let e): self.finishReady(e); self.cancel()
                        case .cancelled: self.finishReady(CancellationError())
                        default: break
                        }
                    }
                }
                listener.newConnectionHandler={ [weak self] connection in
                    Task { @MainActor in
                        guard let self,!self.stopped,self.incoming==nil else { connection.cancel();return }
                        // One attempt only; a second peer cannot replace it.
                        if let waiting=self.accepted {
                            self.accepted=nil; self.stopped=true
                            self.listener.cancel(); waiting.resume(returning:connection)
                        } else { self.incoming=connection }
                    }
                }
                listener.start(queue:.main)
            }
        },onCancel:{ Task { @MainActor in self.cancel() } })
    }
    private func finishReady(_ error:Error?) {
        guard let pending=ready else { return };ready=nil
        if let error { pending.resume(throwing:error) } else { pending.resume() }
    }
    func take() async throws -> NWConnection {
        guard !stopped,!Task.isCancelled else { throw CancellationError() }
        if let incoming {
            self.incoming=nil; stopped=true; listener.cancel()
            return incoming
        }
        return try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<NWConnection,Error>) in
                if stopped || Task.isCancelled { continuation.resume(throwing:CancellationError()) }
                else { accepted=continuation }
            }
        },onCancel:{ Task { @MainActor in self.cancel() } })
    }
    func cancel() {
        if stopped { return }
        stopped=true; listener.cancel(); incoming?.cancel();incoming=nil
        finishReady(CancellationError())
        if let accepted { self.accepted=nil;accepted.resume(throwing:CancellationError()) }
    }
}

struct NearbyOffer:Codable,Equatable {
    let id:UUID
    let bytes:Int
    let stickers:Int
    let pages:Int
    var valid:Bool {
        (1...WorkPackageCodec.maxPackage).contains(bytes) &&
        (0...WorkPackageCodec.maxRecords).contains(stickers) &&
        (0...WorkPackageCodec.maxRecords).contains(pages) &&
        (1...WorkPackageCodec.maxRecords).contains(stickers+pages)
    }
    func matches(_ manifest:WorkPackageManifest)->Bool {
        id==manifest.id && stickers==manifest.stickers.count && pages==manifest.pages.count
    }
}

enum NearbyControl:Codable,Equatable {
    case commitment(Data)
    case reveal(NearbyPairing.Reveal)
    case secureReady
    case confirmed
    case rangingToken(Data?)
    case offer(NearbyOffer)
    case accept
    case decline
    case receipt(UUID)
    case receiptAcknowledged(UUID)
}
