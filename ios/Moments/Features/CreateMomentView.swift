import SwiftUI

struct CreateMomentView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: MomentsStore

    @State private var text = ""
    @State private var mood: Mood? = .calm
    @State private var occurredAt = Date.now
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    intro
                    textSection
                    moodSection
                    dateSection
                }
                .padding(20)
                .padding(.bottom, 40)
            }
            .background(MomentsDesign.page)
            .navigationTitle("New Moment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                    .accessibilityIdentifier("moment.save")
                }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep one thing from today.")
                .font(MomentsDesign.editorialTitle(30))
                .foregroundStyle(MomentsDesign.ink)
            Text("A sentence and a feeling are enough.")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(MomentsDesign.secondaryInk)
        }
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("TODAY")
            TextEditor(text: $text)
                .font(.system(size: 18, design: .serif))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 160)
                .padding(14)
                .background(MomentsDesign.paper)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(MomentsDesign.line)
                }
                .accessibilityIdentifier("moment.text")
        }
    }

    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("MOOD")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Mood.allCases) { item in
                        Button {
                            mood = mood == item ? nil : item
                        } label: {
                            HStack(spacing: 6) {
                                Text(item.emoji)
                                Text(item.title)
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(MomentsDesign.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(mood == item ? Color.black.opacity(0.09) : MomentsDesign.paper)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var dateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("WHEN")
            DatePicker("Time", selection: $occurredAt)
                .datePickerStyle(.compact)
                .tint(MomentsDesign.ink)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(1.4)
            .foregroundStyle(MomentsDesign.secondaryInk)
    }

    @MainActor
    private func save() async {
        isSaving = true
        defer { isSaving = false }
        if await store.createMoment(text: text, mood: mood, occurredAt: occurredAt) {
            dismiss()
        }
    }
}
