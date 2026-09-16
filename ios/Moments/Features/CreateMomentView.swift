import PhotosUI
import SwiftUI
import UIKit

struct CreateMomentView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: MomentsStore

    @State private var text = ""
    @State private var mood: Mood? = .calm
    @State private var occurredAt = Date.now
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var previews: [UIImage] = []
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    intro
                    photoSection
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
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
        .onChange(of: selectedItems) { _, newItems in
            Task { await loadPreviews(from: newItems) }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep one thing from today.")
                .font(MomentsDesign.editorialTitle(30))
                .foregroundStyle(MomentsDesign.ink)
            Text("A photo, a sentence, a feeling — it does not need to become an essay.")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(MomentsDesign.secondaryInk)
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("PHOTOS")

            if previews.isEmpty {
                PhotosPicker(selection: $selectedItems, maxSelectionCount: 6, matching: .images) {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(MomentsDesign.paper)
                        .frame(height: 150)
                        .overlay {
                            VStack(spacing: 8) {
                                Image(systemName: "photo.badge.plus")
                                    .font(.system(size: 26, weight: .light))
                                Text("Choose photos")
                                    .font(.system(size: 14, weight: .medium))
                            }
                            .foregroundStyle(MomentsDesign.secondaryInk)
                        }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(previews.enumerated()), id: \.offset) { _, image in
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 138, height: 170)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }

                        PhotosPicker(selection: $selectedItems, maxSelectionCount: 6, matching: .images) {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(MomentsDesign.line)
                                .frame(width: 88, height: 170)
                                .overlay {
                                    Image(systemName: "plus")
                                        .foregroundStyle(MomentsDesign.secondaryInk)
                                }
                        }
                    }
                }
                Text("Photo upload will sync when CloudBase Storage is connected; text, mood and time already persist locally.")
                    .font(.caption)
                    .foregroundStyle(MomentsDesign.secondaryInk)
            }
        }
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("TODAY")
            TextEditor(text: $text)
                .font(.system(size: 18, design: .serif))
                .scrollContentBackground(.hidden)
                .frame(minHeight: 130)
                .padding(14)
                .background(MomentsDesign.paper)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(MomentsDesign.line)
                }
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

    private func loadPreviews(from items: [PhotosPickerItem]) async {
        var images: [UIImage] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { continue }
            images.append(image)
        }
        await MainActor.run {
            previews = images
        }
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
