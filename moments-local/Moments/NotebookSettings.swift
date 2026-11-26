import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct NotebookSettings: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var showShare = false
    @State private var showImporter = false
    @State private var restoreURL: URL?
    @State private var confirmRestore = false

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
                Text("本地保存 · 可近距离同步")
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
            .confirmationDialog("恢复备份将替换当前笔记本", isPresented: $confirmRestore) {
                Button("恢复", role: .destructive) {
                    guard let url = restoreURL else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        try store.restoreBackup(from: url)
                        store.message = "笔记本已恢复。"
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
