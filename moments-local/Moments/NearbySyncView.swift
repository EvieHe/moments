import SwiftUI
import MultipeerConnectivity

struct NearbySyncView: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var coordinator = NearbySyncCoordinator()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer(minLength: 30)

                HStack(spacing: 18) {
                    deviceGlyph
                    Image(systemName: coordinator.isFinished ? "checkmark" : "arrow.left.arrow.right")
                        .font(.system(size: 18, weight: .ultraLight))
                        .foregroundStyle(Paper.accent)
                        .symbolEffect(.replace, value: coordinator.isFinished)
                    deviceGlyph
                }
                .padding(.bottom, 38)
                .accessibilityHidden(true)

                Text(coordinator.isFinished ? "已交换。" : "靠近一点。")
                    .font(Paper.display(37))
                    .foregroundStyle(Paper.ink)
                    .padding(.bottom, 13)

                Text(coordinator.status)
                    .font(Paper.display(15))
                    .foregroundStyle(Paper.quiet)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)

                if let name = coordinator.connectedName {
                    Text(name)
                        .font(.system(size: 12, weight: .regular, design: .serif))
                        .foregroundStyle(Paper.quiet)
                        .padding(.top, 16)
                } else {
                    nearbyList
                        .padding(.top, 38)
                }

                Spacer(minLength: 60)

                Text("两台设备打开此页")
                    .font(Paper.display(13))
                    .foregroundStyle(Paper.quiet)
                    .padding(.bottom, 38)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Paper.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
            .alert("连接 Moments", isPresented: Binding(
                get: { coordinator.pendingInvitationName != nil },
                set: { if !$0 { coordinator.answerInvitation(accept: false) } }
            )) {
                Button("连接") { coordinator.answerInvitation(accept: true) }
                Button("拒绝", role: .cancel) { coordinator.answerInvitation(accept: false) }
            } message: {
                Text(coordinator.pendingInvitationName ?? "附近设备")
            }
        }
        .onAppear { coordinator.start(with: store) }
        .onDisappear { coordinator.stop() }
    }

    private var nearbyList: some View {
        VStack(spacing: 8) {
            ForEach(Array(coordinator.nearbyPeers.enumerated()), id: \.offset) { _, peer in
                Button {
                    coordinator.invite(peer)
                } label: {
                    HStack {
                        Image(systemName: "iphone")
                            .font(.system(size: 16, weight: .ultraLight))
                        Text(peer.displayName)
                            .font(Paper.display(17))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .light))
                    }
                    .foregroundStyle(Paper.ink)
                    .padding(.vertical, 17)
                    .padding(.horizontal, 20)
                    .background(Paper.canvas, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(PaperPressStyle())
                .accessibilityLabel("连接" + peer.displayName)
            }
        }
        .padding(.horizontal, 26)
    }

    private var deviceGlyph: some View {
        Image(systemName: "iphone")
            .font(.system(size: 69, weight: .ultraLight))
            .foregroundStyle(Paper.ink.opacity(0.84))
    }
}
