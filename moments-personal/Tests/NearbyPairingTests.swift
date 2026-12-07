import XCTest
import Foundation
@testable import MomentsPersonal

final class NearbyPairingTests:XCTestCase {
    func testTLSIdentityPreservesAllBinaryDigestBytesInPrintableEncoding() {
        let bytes=Data([0,1,127,128,255]+Array(repeating:UInt8(0),count:27))
        let encoded=NearbyPairing.VerifiedKey.encodeIdentity(bytes)
        XCTAssertEqual(encoded.count,64)
        XCTAssertEqual(String(decoding:encoded.prefix(10),as:UTF8.self),"00017f80ff")
        XCTAssertTrue(encoded.allSatisfy { (48...57).contains($0) || (97...102).contains($0) })
        XCTAssertNotEqual(encoded,NearbyPairing.VerifiedKey.encodeIdentity(Data(repeating:0,count:32)))
    }

    func testBothCommittedRevealsDeriveSameCodeAndKey() throws {
        for _ in 0..<20 {
            let session=UUID()
            var a=NearbyPairing(role:.sender,sessionID:session)
            var b=NearbyPairing(role:.receiver,sessionID:session)
            XCTAssertThrowsError(try a.reveal())
            let ac=a.commitment,bc=b.commitment
            try a.acceptCommitment(bc); try b.acceptCommitment(ac)
            let ar=try a.reveal(),br=try b.reveal()
            try a.acceptReveal(br);try b.acceptReveal(ar)
            XCTAssertEqual(a.state,.compare);XCTAssertEqual(b.state,.compare)
            XCTAssertEqual(a.comparisonCode,b.comparisonCode)
            XCTAssertEqual(a.comparisonCode?.count,6)
            let ak=try a.confirmMatchingCode(),bk=try b.confirmMatchingCode()
            XCTAssertEqual(ak.identity,bk.identity)
            XCTAssertEqual(ak.withKey{$0},bk.withKey{$0})
            XCTAssertEqual(ak.withKey{$0.count},32)
            XCTAssertNil(a.comparisonCode)
            XCTAssertThrowsError(try a.confirmMatchingCode())
        }
    }

    func testRejectTamperedRevealWrongSessionAndEarlyConfirmation() throws {
        let session=UUID()
        var a=NearbyPairing(role:.sender,sessionID:session)
        var b=NearbyPairing(role:.receiver,sessionID:session)
        let ac=a.commitment,bc=b.commitment
        try a.acceptCommitment(bc); try b.acceptCommitment(ac)
        let br=try b.reveal()
        var nonce=br.nonce; nonce[0] ^= 1
        XCTAssertThrowsError(try a.acceptReveal(.init(publicKey:br.publicKey,nonce:nonce)))
        XCTAssertEqual(a.state,.failed)
        XCTAssertThrowsError(try a.confirmMatchingCode())
        var premature=NearbyPairing(role:.sender,sessionID:session)
        XCTAssertThrowsError(try premature.confirmMatchingCode())
        var wrong=NearbyPairing(role:.sender,sessionID:UUID())
        try wrong.acceptCommitment(bc)
        XCTAssertThrowsError(try wrong.acceptReveal(br))
        var reflected=NearbyPairing(role:.sender,sessionID:session)
        let own=reflected.commitment
        XCTAssertThrowsError(try reflected.acceptCommitment(own))
        b.reject()
        XCTAssertThrowsError(try b.confirmMatchingCode())
    }

    func testFrameBoundsAndHeader() throws {
        let payload=Data(repeating:7,count:NearbyWorkFrame.maxControl)
        let frame=try NearbyWorkFrame.encode(payload)
        XCTAssertEqual(try NearbyWorkFrame.length(Data(frame.prefix(4))),payload.count)
        XCTAssertEqual(Data(frame.dropFirst(4)),payload)
        XCTAssertThrowsError(try NearbyWorkFrame.encode(Data()))
        XCTAssertThrowsError(try NearbyWorkFrame.encode(Data(repeating:0,count:NearbyWorkFrame.maxControl+1)))
        XCTAssertThrowsError(try NearbyWorkFrame.length(Data([255,255,255,255])))
        XCTAssertThrowsError(try NearbyWorkFrame.length(Data([0,0,0,0])))
        XCTAssertThrowsError(try NearbyWorkFrame.length(Data([1,2,3])))
    }
}
