import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct NotebookSettings: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var showShare = false
    @State private var showImporter = false
    @State private var restoreURL: URL?
    @State private var confirmRestore = false
    @State private var confirmExport = false
    @State private var showingPairing = false
    @State private var showingJournalLab = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("留存")
                        .font(Paper.display(31))
                        .foregroundStyle(Paper.ink)
                        .padding(.top, 18)
    
                    Button { showingJournalLab = true } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            settingsRow("手帐体验（实验）", symbol: "scissors")
                            Text("照片抠图、拖拽与悬停展开；不写入正式记录")
                                .font(Paper.body(12))
                                .foregroundStyle(Paper.quiet)
                                .padding(.leading, 37)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.journalLab")
    
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        Text("\(store.checkedDays.count)")
                            .font(Paper.display(31))
                        Text("天")
                            .font(Paper.display(16))
                            .foregroundStyle(Paper.quiet)
                        Spacer()
                        if store.currentStreak() > 0 {
                            Text("连续 \(store.currentStreak()) 天")
                                .font(Paper.body(13))
                                .foregroundStyle(Paper.accent)
                        }
                    }
                    .foregroundStyle(Paper.ink)
                    Hairline()
    
                    Button { showingPairing = true } label: {
                        settingsRow(exchange.isPaired ? "与 TA 再次连接" : "附近配对 TA", symbol: "person.2")
                    }
    
                    NavigationLink {
                        PointHistoryScreen()
                    } label: {
                        HStack {
                            settingsRow("我的积分", symbol: "sparkle")
                            Text("\(store.pointBalance)")
                                .font(Paper.latin(16))
                                .foregroundStyle(Paper.accent)
                        }
                    }
    
                    Button { confirmExport = true } label: {
                        settingsRow("导出资料备份", symbol: "square.and.arrow.up")
                    }
                    Button { showImporter = true } label: {
                        settingsRow("导入资料备份", symbol: "arrow.down.doc")
                    }
    
                    if store.archivedEntitlementCount > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("待与 TA 核对的礼物资料：\(store.archivedEntitlementCount) 条")
                                .font(Paper.display(14))
                                .foregroundStyle(Paper.accent)
                            Text("备份中的已送券和抽奖机会已安全留档，不会自动恢复为可用或可抽取；需要双方重新核验。")
                                .font(Paper.display(13))
                                .foregroundStyle(Paper.quiet)
                        }
                    }
    
                    Text("本机存储 · 旧版整本自动共享已停用")
                        .font(Paper.body(12))
                        .foregroundStyle(Paper.quiet)
                        .frame(maxWidth: .infinity)
                    Text("版本 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"))")
                        .font(Paper.body(11))
                        .foregroundStyle(Paper.quiet)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 32)
            }
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
            }
            .confirmationDialog(
                "备份包含私人记录和照片",
                isPresented: $confirmExport
            ) {
                Button("确认导出") {
                    do {
                        exportURL = try store.makeBackup()
                        showShare = true
                    } catch {
                        store.message = error.localizedDescription
                    }
                }
            } message: {
                Text("此版本的资料备份文件尚未加密，请不要分享到公共聊天或不可信的存储位置。恢复旧礼物权益仍需与 TA 核对。")
            }
            .fullScreenCover(isPresented: $showingJournalLab) {
                JournalLiftLab { showingJournalLab = false }
            }
            .sheet(isPresented: $showingPairing) { NearbyPairingView() }
            .sheet(isPresented: $showShare) {
                if let exportURL { SystemShare(items: [exportURL]) }
            }
            .fileImporter(isPresented: $showImporter,
                          allowedContentTypes: [UTType(exportedAs: "com.eviehe.moments.backup", conformingTo: .data), .json, .data]) { result in
                switch result {
                case .success(let url):
                    restoreURL = url
                    confirmRestore = true
                case .failure(let error):
                    store.message = error.localizedDescription
                }
            }
            .confirmationDialog("增量导入备份，不覆盖原有回忆；旧礼物权益只保存为待核对资料", isPresented: $confirmRestore) {
                Button("恢复", role: .destructive) {
                    guard let url = restoreURL else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        try store.restoreBackup(from: url)
                        store.message = "资料已增量导入；可重新使用的礼物权益仍需与 TA 核验。"
                    } catch {
                        store.message = error.localizedDescription
                    }
                }
            }
        }
    }

    private func settingsRow(_ title: String, symbol: String) -> some View {
        HStack {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .ultraLight))
                .frame(width: 29)
            Text(title)
                .font(Paper.display(17))
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .light))
                .foregroundStyle(Paper.quiet)
        }
        .foregroundStyle(Paper.ink)
        .padding(.vertical, 9)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct SystemShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}


/// The point ledger is deliberately separate from the gift draw-chance ledger.
struct PointHistoryScreen: View {
    @EnvironmentObject private var store: NotebookStore

    private func label(for record: SQLiteNotebookDatabase.PointRecord) -> String {
        switch record.kind {
        case "checkin": return "今日打卡"
        case "first_memory": return "首次记录"
        case "checkin_undo": return "撤销打卡"
        default: return "积分记录"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("我的积分")
                    .font(Paper.display(35))
                Text("\(store.pointBalance)")
                    .font(Paper.latin(60))
                    .foregroundStyle(Paper.ink)
                Text("记录生活时获得的积分。与礼物抽奖机会互不兑换。")
                    .font(Paper.display(14))
                    .foregroundStyle(Paper.quiet)
                Hairline()
                if store.pointHistory.isEmpty {
                    Text("还没有积分记录。")
                        .font(Paper.display(17))
                        .foregroundStyle(Paper.quiet)
                        .padding(.top, 22)
                } else {
                    ForEach(store.pointHistory, id: \.eventKey) { record in
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(label(for: record))
                                    .font(Paper.display(17))
                                Text(record.day)
                                    .font(Paper.latin(12))
                                    .foregroundStyle(Paper.quiet)
                            }
                            Spacer()
                            Text(record.delta > 0 ? "+\(record.delta)" : "\(record.delta)")
                                .font(Paper.latin(19))
                                .foregroundStyle(record.delta > 0 ? Paper.accent : Paper.quiet)
                        }
                        Hairline()
                    }
                }
            }
            .padding(25)
        }
        .watercolorPage()
        .navigationTitle("积分明细")
        .navigationBarTitleDisplayMode(.inline)
    }
}
