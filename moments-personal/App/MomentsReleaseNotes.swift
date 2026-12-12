import SwiftUI

/// Offline, read-only notes with no access to the notebook or user data.
/// The archive workflow supplies the current record from the exact release manifest.
struct MomentsReleaseNotes {
    struct Entry: Codable, Identifiable {
        struct Change: Codable {
            let name: String
            let change: String
            let check: String
        }
        var id: String { version + " (" + build + ")" }
        let version: String
        let build: String
        let changes: [Change]
    }

    let entries: [Entry]
    let installed: String?

    init(bundle: Bundle = .main) {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        installed = version.flatMap { v in build.map { v + " (" + $0 + ")" } }
        if let url=bundle.url(forResource:"ReleaseNotesHistory",withExtension:"json"),
           let data=try? Data(contentsOf:url),
           let records=try? JSONDecoder().decode([Entry].self,from:data) {
            entries=records
        } else {
            entries=[]
        }
    }
}

struct MomentsReleaseNotesView: View {
    private let notes = MomentsReleaseNotes()
    static var title: String { localized("Release notes", "更新记录") }

    private static func localized(_ english:String,_ chinese:String)->String {
        MomentL10n.locale.identifier.lowercased().hasPrefix("zh") ? chinese : english
    }

    var body: some View {
        List {
            if let installed=notes.installed {
                Section(Self.localized("Installed version","当前版本")) {
                    Text(installed).monospacedDigit().accessibilityIdentifier("installed-build")
                }
            }
            if notes.entries.isEmpty {
                Text(Self.localized("No release notes yet.","暂无更新记录")).foregroundStyle(.secondary)
            }
            ForEach(notes.entries) { entry in
                Section(entry.id) {
                    ForEach(entry.changes.indices,id:\.self) { i in
                        let item=entry.changes[i]
                        VStack(alignment:.leading,spacing:5) {
                            Text(item.name).font(.headline)
                            Text(item.change).font(.subheadline)
                            if !item.check.isEmpty {
                                Text(item.check).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical,4)
                    }
                }
            }
        }
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("release-notes-history")
    }
}
