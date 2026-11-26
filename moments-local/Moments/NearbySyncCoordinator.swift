import Foundation
import MultipeerConnectivity
import SwiftUI

@MainActor
final class NearbySyncCoordinator: NSObject, ObservableObject {
    private static let serviceType = "moments-note"
    private static let resourceName = "moments-sync-v1"

    @Published private(set) var nearbyPeers: [MCPeerID] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var status = "正在寻找附近的 Moments"
    @Published private(set) var pendingInvitationName: String?
    @Published private(set) var isFinished = false

    private var store: NotebookStore?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var incomingHandler: ((Bool, MCSession?) -> Void)?
    private var remoteDeviceID: String?
    private var receivedPayload = false
    private var gotRemoteAcknowledgement = false

    func start(with store: NotebookStore) {
        guard session == nil else { return }
        self.store = store
        let suffix = String(store.deviceID.prefix(4))
        let myPeer = MCPeerID(displayName: "Moments " + suffix)
        let session = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let advertiser = MCNearbyServiceAdvertiser(peer: myPeer, discoveryInfo: nil,
                                                    serviceType: Self.serviceType)
        advertiser.delegate = self
        self.advertiser = advertiser
        advertiser.startAdvertisingPeer()

        let browser = MCNearbyServiceBrowser(peer: myPeer, serviceType: Self.serviceType)
        browser.delegate = self
        self.browser = browser
        browser.startBrowsingForPeers()
        status = "正在寻找附近的 Moments"
    }

    func stop() {
        incomingHandler?(false, nil)
        incomingHandler = nil
        pendingInvitationName = nil
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        session?.disconnect()
        browser?.delegate = nil
        advertiser?.delegate = nil
        session?.delegate = nil
        browser = nil
        advertiser = nil
        session = nil
        store = nil
        nearbyPeers = []
        connectedName = nil
        remoteDeviceID = nil
    }

    func invite(_ peer: MCPeerID) {
        guard let session, session.connectedPeers.isEmpty else { return }
        NotebookFeedback.softImpact()
        status = "等待对方确认"
        browser?.invitePeer(peer, to: session, withContext: nil, timeout: 30)
    }

    func answerInvitation(accept: Bool) {
        let handler = incomingHandler
        incomingHandler = nil
        pendingInvitationName = nil
        if accept { status = "正在连接" }
        handler?(accept, accept ? session : nil)
    }

    private func connected(to peer: MCPeerID) {
        connectedName = peer.displayName
        nearbyPeers = []
        remoteDeviceID = nil
        receivedPayload = false
        gotRemoteAcknowledgement = false
        isFinished = false
        status = "正在交换回忆"
        browser?.stopBrowsingForPeers()
        advertiser?.stopAdvertisingPeer()
        guard let store else { return }
        sendPacket(PeerPacket(type: "inventory", inventory: store.inventory()), to: peer)
    }

    private func sendPacket(_ packet: PeerPacket, to peer: MCPeerID) {
        guard let session else { return }
        do {
            let data = try JSONEncoder().encode(packet)
            try session.send(data, toPeers: [peer], with: .reliable)
        } catch {
            status = "传输中断 · " + error.localizedDescription
        }
    }

    private func handlePacket(_ data: Data, from peer: MCPeerID) {
        guard session?.connectedPeers.contains(peer) == true else { return }
        do {
            let packet = try JSONDecoder().decode(PeerPacket.self, from: data)
            switch packet.type {
            case "inventory":
                guard let remote = packet.inventory, let store else { return }
                remoteDeviceID = remote.deviceID
                let payload = try store.makeSyncPayload(for: remote)
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("moments-" + UUID().uuidString + ".sync")
                try payload.write(to: url, options: .atomic)
                guard let session else { return }
                let progress = session.sendResource(at: url, withName: Self.resourceName, toPeer: peer) { [weak self] error in
                    try? FileManager.default.removeItem(at: url)
                    Task { @MainActor in
                        if let error {
                            self?.status = "传输失败 · " + error.localizedDescription
                        }
                    }
                }
                if progress == nil {
                    try? FileManager.default.removeItem(at: url)
                    status = "无法开始发送"
                }
            case "ack":
                gotRemoteAcknowledgement = true
                finishIfPossible()
            default:
                break
            }
        } catch {
            status = error.localizedDescription
        }
    }

    private func handleResource(_ data: Data, from peer: MCPeerID) {
        guard session?.connectedPeers.contains(peer) == true,
              let store, let remoteDeviceID else { return }
        do {
            _ = try store.applySyncPayload(data, expectedDeviceID: remoteDeviceID)
            receivedPayload = true
            sendPacket(PeerPacket(type: "ack", inventory: nil), to: peer)
            finishIfPossible()
        } catch {
            status = error.localizedDescription
        }
    }

    private func finishIfPossible() {
        guard receivedPayload && gotRemoteAcknowledgement else { return }
        status = "回忆已交换"
        isFinished = true
        NotebookFeedback.success()
    }
}

extension NearbySyncCoordinator: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser,
                             foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            guard self.session?.connectedPeers.isEmpty == true,
                  !self.nearbyPeers.contains(peerID) else { return }
            self.nearbyPeers.append(peerID)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.nearbyPeers.removeAll { $0 == peerID } }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in self.status = "无法搜索附近设备 · " + error.localizedDescription }
    }
}

extension NearbySyncCoordinator: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                                didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?,
                                invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            guard self.session != nil,
                  self.session?.connectedPeers.isEmpty == true,
                  self.incomingHandler == nil else {
                invitationHandler(false, nil)
                return
            }
            self.incomingHandler = invitationHandler
            self.pendingInvitationName = peerID.displayName
            self.status = "收到连接请求"
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                                didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in self.status = "无法发现附近设备 · " + error.localizedDescription }
    }
}

extension NearbySyncCoordinator: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID,
                             didChange state: MCSessionState) {
        Task { @MainActor in
            switch state {
            case .connected:
                self.connected(to: peerID)
            case .connecting:
                self.status = "正在连接"
            case .notConnected:
                if !self.isFinished {
                    self.status = "连接已断开"
                }
                self.connectedName = nil
            @unknown default: break
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.handlePacket(data, from: peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream,
                             withName streamName: String, fromPeer peerID: MCPeerID) {
        stream.close()
    }

    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, with progress: Progress) {
        Task { @MainActor in
            if resourceName == Self.resourceName { self.status = "正在接收回忆" }
        }
    }

    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                             fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        guard resourceName == Self.resourceName else { return }
        if let error {
            Task { @MainActor in self.status = "接收失败 · " + error.localizedDescription }
            return
        }
        guard let url = localURL, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= 85_000_000, let data = try? Data(contentsOf: url) else {
            Task { @MainActor in self.status = "收到的文件无效" }
            return
        }
        Task { @MainActor in self.handleResource(data, from: peerID) }
    }
}
