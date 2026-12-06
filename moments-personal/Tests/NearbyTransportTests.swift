import XCTest
import Network
@testable import MomentsPersonal

@MainActor
final class NearbyTransportTests:XCTestCase {
    func testApproachRequiresStableSamplesAndNeverInventsDistance() {
        var filter=NearbyApproachFilter()
        XCTAssertFalse(filter.observe(0.29));XCTAssertFalse(filter.observe(0.29))
        XCTAssertFalse(filter.observe(nil))
        XCTAssertFalse(filter.observe(0.2));XCTAssertFalse(filter.observe(0.25))
        XCTAssertTrue(filter.observe(0.30))
        XCTAssertTrue(filter.observe(0.42))
        XCTAssertFalse(filter.observe(0.46))
        XCTAssertFalse(filter.observe(.nan))
        XCTAssertFalse(filter.observe(-1))
    }

    func testOfferBoundsAndExactManifestIdentity() {
        let manifest=WorkPackageManifest(stickers:[WorkStickerRecord(asset:String(repeating:"a",count:64))])
        let offer=NearbyOffer(id:manifest.id,bytes:1024,stickers:1,pages:0)
        XCTAssertTrue(offer.valid);XCTAssertTrue(offer.matches(manifest))
        XCTAssertFalse(NearbyOffer(id:manifest.id,bytes:WorkPackageCodec.maxPackage+1,stickers:1,pages:0).valid)
        XCTAssertFalse(NearbyOffer(id:manifest.id,bytes:1,stickers:101,pages:0).valid)
        XCTAssertFalse(NearbyOffer(id:UUID(),bytes:1,stickers:1,pages:0).matches(manifest))
    }

    func testTLSRejectsUnrelatedPairingKey() async throws {
        func key() throws -> NearbyPairing.VerifiedKey {
            let id=UUID()
            var a=NearbyPairing(role:.sender,sessionID:id),b=NearbyPairing(role:.receiver,sessionID:id)
            let ac=a.commitment,bc=b.commitment
            try a.acceptCommitment(bc);try b.acceptCommitment(ac)
            let ar=try a.reveal(),br=try b.reveal()
            try a.acceptReveal(br);try b.acceptReveal(ar)
            return try a.confirmMatchingCode()
        }
        let listenerKey=try key(),unrelated=try key()
        XCTAssertNotEqual(listenerKey.identity,unrelated.identity)
        let parameters=NearbyWorkNetwork.encryptedParameters(listenerKey)
        parameters.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:.any)
        let gate=NearbyListenerGate(try NWListener(using:parameters))
        let gateDeadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(10))
            if !Task.isCancelled { gate.cancel() }
        }
        defer { gateDeadline.cancel();gate.cancel() }
        try await gate.start()
        let port=try XCTUnwrap(gate.port)
        let client=NearbyPipe(NWConnection(host:"127.0.0.1",port:port,using:NearbyWorkNetwork.encryptedParameters(unrelated)))
        let clientDeadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(10))
            if !Task.isCancelled { client.cancel() }
        }
        defer { clientDeadline.cancel();client.cancel() }
        let attempted=Task { @MainActor in
            do { try await client.start();return true } catch { return false }
        }
        let server=NearbyPipe(try await gate.take())
        let serverDeadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(10))
            if !Task.isCancelled { server.cancel() }
        }
        defer { serverDeadline.cancel();server.cancel() }
        var serverReady=false
        do { try await server.start();serverReady=true } catch {}
        let clientReady=await attempted.value
        XCTAssertFalse(clientReady,"Unrelated key must not reach authenticated ready")
        XCTAssertFalse(serverReady,"Listener must not authenticate an unrelated key")
    }

    func testEncryptedLoopbackConfirmationAndBoundedFraming() async throws {
        let id=UUID()
        var a=NearbyPairing(role:.sender,sessionID:id),b=NearbyPairing(role:.receiver,sessionID:id)
        let ac=a.commitment,bc=b.commitment
        try a.acceptCommitment(bc);try b.acceptCommitment(ac)
        let ar=try a.reveal(),br=try b.reveal()
        try a.acceptReveal(br);try b.acceptReveal(ar)
        let ak=try a.confirmMatchingCode(),bk=try b.confirmMatchingCode()
        let parameters=NearbyWorkNetwork.encryptedParameters(bk)
        parameters.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:.any)
        let gate=NearbyListenerGate(try NWListener(using:parameters))
        let deadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(12))
            if !Task.isCancelled { gate.cancel() }
        }
        defer { deadline.cancel();gate.cancel() }
        try await gate.start()
        let port=try XCTUnwrap(gate.port)
        let client=NearbyPipe(NWConnection(host:"127.0.0.1",port:port,using:NearbyWorkNetwork.encryptedParameters(ak)))
        defer { client.cancel() }
        let clientDeadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(12))
            if !Task.isCancelled { client.cancel() }
        }
        defer { clientDeadline.cancel() }
        async let started:Void=client.start()
        let server=NearbyPipe(try await gate.take())
        defer { server.cancel() }
        let serverDeadline=Task { @MainActor in
            try? await Task.sleep(for:.seconds(12))
            if !Task.isCancelled { server.cancel() }
        }
        defer { serverDeadline.cancel() }
        try await server.start();try await started
        try await client.sendControl(.confirmed)
        let first=try await server.receiveControl()
        XCTAssertEqual(first,.confirmed)
        // Unsupported/disabled ranging is a normal bilateral capability exchange.
        try await client.sendControl(.rangingToken(nil))
        let noRanging=try await server.receiveControl()
        XCTAssertEqual(noRanging,.rangingToken(nil))
        try await server.sendControl(.rangingToken(nil))
        let remote=try await client.receiveControl()
        XCTAssertEqual(remote,.rangingToken(nil))
        let offer=NearbyOffer(id:id,bytes:3,stickers:1,pages:0)
        try await client.sendControl(.offer(offer))
        let proposed=try await server.receiveControl()
        XCTAssertEqual(proposed,.offer(offer))
        try await server.sendControl(.accept)
        let accepted=try await client.receiveControl()
        XCTAssertEqual(accepted,.accept)
        try await client.send(Data([1,2,3]))
        let body=try await server.exact(3)
        XCTAssertEqual(body,Data([1,2,3]))
        try await server.sendControl(.receipt(id))
        let second=try await client.receiveControl()
        XCTAssertEqual(second,.receipt(id))
        try await client.sendControl(.receiptAcknowledged(id))
        let acknowledged=try await server.receiveControl()
        XCTAssertEqual(acknowledged,.receiptAcknowledged(id))
    }
}
