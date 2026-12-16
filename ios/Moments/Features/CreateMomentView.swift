import PhotosUI
import SwiftUI
import UIKit

struct CreateMomentView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: MomentsStore

    @State private var text = ""
    @State private var mood: Mood? = .calm
    @State private var occurredAt = Date.now
    @State private var pickerItem: PhotosPickerItem?
    @State private var preparedPhoto: MomentPhotoDraft?
    @State private var previewImage: UIImage?
    @State private var isPreparingPhoto = false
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
                    .disabled(
                        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        isSaving ||
                        isPreparingPhoto
                    )
                    .accessibilityIdentifier("moment.save")
                }
            }
        }
        .onChange(of: pickerItem) { _, _ in
            Task { await loadSelectedPhoto() }
        }
        .task {
            await loadInjectedTestPhotoIfPresent()
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keep one thing from today.")
                .font(MomentsDesign.editorialTitle(30))
                .foregroundStyle(MomentsDesign.ink)
            Text("A sentence, a feeling, a photograph.")
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(MomentsDesign.secondaryInk)
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionLabel("PHOTO")

            if let previewImage {
                ZStack(alignment: .topTrailing) {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 240)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityIdentifier("moment.photo.preview")

                    Button {
                        pickerItem = nil
                        preparedPhoto = nil
                        self.previewImage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MomentsDesign.paper)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.58))
                            .clipShape(Circle())
                    }
                    .padding(12)
                    .accessibilityIdentifier("moment.photo.remove")
                }
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                HStack(spacing: 10) {
                    if isPreparingPhoto {
                        ProgressView()
                    } else {
                        Image(systemName: previewImage == nil ? "photo" : "photo.badge.arrow.down")
                    }
                    Text(previewImage == nil ? "Choose a photograph" : "Choose another")
                    Spacer()
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(MomentsDesign.ink)
                .padding(16)
                .background(MomentsDesign.paper)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(MomentsDesign.line)
                }
            }
            .disabled(isSaving || isPreparingPhoto)
            .accessibilityIdentifier("moment.photo.pick")

            Text("Photos are resized for upload and kept private to members of this space.")
                .font(.system(size: 12, design: .serif))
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
    private func loadInjectedTestPhotoIfPresent() async {
        guard preparedPhoto == nil,
              previewImage == nil,
              let raw = ProcessInfo.processInfo.environment["MOMENTS_UI_TEST_PHOTO_BASE64"],
              !raw.isEmpty,
              let data = Data(base64Encoded: raw),
              let image = UIImage(data: data) else {
            return
        }

        do {
            let prepared = try prepareJPEG(image)
            previewImage = prepared.preview
            preparedPhoto = prepared.draft
        } catch {
            store.errorMessage = "Couldn’t prepare the UI test photo."
        }
    }

    @MainActor
    private func loadSelectedPhoto() async {
        guard let pickerItem else { return }
        isPreparingPhoto = true
        defer { isPreparingPhoto = false }

        do {
            guard let data = try await pickerItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                throw RepositoryError.invalidResponse
            }
            let prepared = try prepareJPEG(image)
            previewImage = prepared.preview
            preparedPhoto = prepared.draft
        } catch {
            preparedPhoto = nil
            previewImage = nil
            store.errorMessage = "Couldn’t prepare that photo. Please choose another image."
        }
    }

    private func prepareJPEG(_ image: UIImage) throws -> (draft: MomentPhotoDraft, preview: UIImage) {
        let maxDimension: CGFloat = 2400
        let sourceSize = image.size
        let longest = max(sourceSize.width, sourceSize.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let targetSize = CGSize(
            width: max(1, floor(sourceSize.width * scale)),
            height: max(1, floor(sourceSize.height * scale))
        )

        let rendered: UIImage
        if scale < 1 {
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            rendered = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
        } else {
            rendered = image
        }

        guard let data = rendered.jpegData(compressionQuality: 0.82) else {
            throw RepositoryError.invalidResponse
        }

        return (
            MomentPhotoDraft(
                data: data,
                mimeType: "image/jpeg",
                width: Int(targetSize.width),
                height: Int(targetSize.height)
            ),
            rendered
        )
    }

    @MainActor
    private func save() async {
        isSaving = true
        defer { isSaving = false }
        if await store.createMoment(
            text: text,
            mood: mood,
            occurredAt: occurredAt,
            photo: preparedPhoto
        ) {
            dismiss()
        }
    }
}
