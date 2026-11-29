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
    @State private var showingPairing = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 31) {
                Text("留存")
                    .font(Paper.display(38))
                    .foregroundStyle(Paper.ink)
                    .padding(.top, 18)

                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text("\(store.checkedDays.count)")
                        .font(Paper.display(42))
                    Text("天")
                        .font(Paper.display(16))
                        .foregroundStyle(Paper.quiet)
                    Spacer()
                    if store.currentStreak() > 0 {
                        Text("连续 \(store.currentStreak()) 天")
                            .font(.system(size: 13))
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

                Button {
                    do {
                        exportURL = try store.makeBackup()
                        showShare = true
                    } catch {
                        store.message = error.localizedDescription
                    }
                } label: {
                    settingsRow("导出笔记本", symbol: "square.and.arrow.up")
                }
                Button { showImporter = true } label: {
                    settingsRow("恢复笔记本", symbol: "arrow.down.doc")
                }

                Spacer()
                Text("本机存储 · 旧版整本自动共享已停用")
                    .font(.system(size: 12, weight: .light))
                    .foregroundStyle(Paper.quiet)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 32)
            .background(Paper.background)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.ink)
                }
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
            .confirmationDialog("导入旧备份不会删除现有回忆；不会补发历史积分", isPresented: $confirmRestore) {
                Button("恢复", role: .destructive) {
                    guard let url = restoreURL else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        try store.restoreBackup(from: url)
                        store.message = "旧备份已导入，原有回忆和积分已保留。"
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
        .padding(.vertical, 6)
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
        .background(Paper.background)
        .navigationTitle("积分明细")
        .navigationBarTitleDisplayMode(.inline)
    }
}
