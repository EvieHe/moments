import SwiftUI

struct NotebookPinchFeedback {
    var scale: CGFloat = 1
    var anchor: UnitPoint = .center
}

struct NotebookFocusRequest: Equatable {
    let id = UUID()
    let key: String
    let density: Int
    var focalY:CGFloat? = nil
    var focalFraction:CGFloat? = nil
}

struct NotebookThumbnailFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue(), uniquingKeysWith: { _, latest in latest }) }
}

@MainActor
struct NotebookJumpView: View {
    @ObservedObject var store: PersonalStore
    let keys: [String]
    let current: String?
    let select: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let labels = store.browserLabels(keys)
        NavigationStack {
            List {
                ForEach(Array(keys.enumerated()).filter { pair in
                    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                    return q.isEmpty || String(pair.offset + 1) == q || (labels[pair.element] ?? "").localizedCaseInsensitiveContains(q)
                }, id: \.element) { index, key in
                    Button { select(key) } label: {
                        HStack(spacing: 12) {
                            Text(String(format: "%02d", index + 1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text(labels[key] ?? "Page").lineLimit(2)
                            Spacer()
                            if key == current { MomentIcon("checkmark", size: 15) }
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("notebook-jump-" + key)
                }
            }.searchable(text: $query, prompt: "Page name or number")
                .navigationTitle("Pages").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}
