import SwiftUI

/// M5-0 privacy guard. Legacy connectivity transmitted the entire notebook
/// immediately after pairing, which violates the approved V7 per-item sharing rule.
/// This temporary honest state is replaced by explicit, signed exchange in M5-3.
struct NearbySyncView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer()
                Image(systemName: "lock.shield")
                    .font(.system(size: 54, weight: .ultraLight))
                    .foregroundStyle(Paper.accent)
                    .accessibilityHidden(true)
                Text("仅分享你选中的这一刻")
                    .font(Paper.display(28))
                    .foregroundStyle(Paper.ink)
                    .multilineTextAlignment(.center)
                Text("为了保护私人回忆，旧版整本同步已经停用。附近设备确认与逐条分享功能正在升级中；你仍可以正常记录、查看和备份自己的资料。")
                    .font(Paper.display(15))
                    .foregroundStyle(Paper.quiet)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .padding(.horizontal, 18)
                Spacer()
            }
            .padding(28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Paper.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
        }
    }
}
