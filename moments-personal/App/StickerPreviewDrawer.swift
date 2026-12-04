import SwiftUI
import UIKit
import Photos

/// The original sticker and source photo are read-only; the share artwork is
/// a separate export, never a mutation of a journal or a library record.
@MainActor
struct StickerPreviewDrawer<Options: View>: View {
    let image: UIImage?
    let original: UIImage?
    let name: String?
    let created: Date
    let close: () -> Void
    @ViewBuilder let options: () -> Options

    @State private var shared: JournalSharedFile?
    @State private var originalOpen = false
    @State private var saving = false
    @State private var feedback: String?
    private let ink = Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255)
    private let ivory = Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255)
    private var caption: String {
        let time = created.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(Locale(identifier: "en_US")))
        let title = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? time : title + " · " + time
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close sticker")
                .accessibilityIdentifier("sticker-close")
                Spacer()
                options()
            }
            .padding(.horizontal, 16)
            ScrollView {
                if let image {
                    StickerShareArtwork(image: image, original: original, caption: caption,
                                        viewOriginal: { originalOpen = true })
                        .aspectRatio(0.8, contentMode: .fit)
                        .frame(maxWidth: 320)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity)
                } else {
                    ContentUnavailableView("Sticker unavailable", systemImage: "photo")
                }
            }
            .scrollIndicators(.hidden)
            if let feedback {
                Text(feedback).font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("sticker-export-feedback")
            }
            HStack(spacing: 12) {
                Button(saving ? "Saving…" : "Save") { save() }
                    .buttonStyle(StickerDrawerAction(fill: Color(red: 0.94, green: 0.93, blue: 0.91), ink: ink))
                    .disabled(image == nil || saving)
                    .accessibilityIdentifier("sticker-save")
                Button("Share") { share() }
                    .buttonStyle(StickerDrawerAction(fill: ink, ink: .white))
                    .disabled(image == nil || saving)
                    .accessibilityIdentifier("sticker-share")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .padding(.top, 14)
        .foregroundStyle(ink)
        .background(ivory.ignoresSafeArea())
        .sheet(item: $shared) { JournalShareSheet(url: $0.url) }
        .sheet(isPresented: $originalOpen) {
            if let original {
                JournalReadingPhotoView(photo: JournalReadingPhoto(id: "sticker-original", image: original))
            }
        }
    }

    private func renderedPNG() throws -> Data {
        guard let image else { throw PersonalStorageError.invalid }
        let renderer = ImageRenderer(content:
            StickerShareArtwork(image: image, original: original, caption: caption)
                .frame(width: 320, height: 400)
        )
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { throw PersonalStorageError.invalid }
        return data
    }

    private func share() {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
        do {
            let data = try renderedPNG()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("Moment.png")
            try data.write(to: url, options: .atomic)
            shared = JournalSharedFile(url: url)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            feedback = "Could not prepare the image."
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        feedback = nil
        Task { @MainActor in
            defer { saving = false }
            do {
                let data = try renderedPNG()
                let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard authorization == .authorized || authorization == .limited else {
                    feedback = "Allow photo access in Settings to save."
                    return
                }
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                }
                feedback = "Saved to Photos."
            } catch {
                feedback = "Could not save the image."
            }
        }
    }
}

@MainActor
private struct StickerShareArtwork: View {
    let image: UIImage
    let original: UIImage?
    let caption: String
    var viewOriginal: (() -> Void)? = nil

    var body: some View {
        GeometryReader { geometry in
            let topHeight = geometry.size.height * (original == nil ? 1 : 0.56)
            let aspect = image.size.width / max(1, image.size.height)
            let subjectWidth = geometry.size.width * (aspect > 1.4 ? 0.64 : 0.52)
            let subjectHeight = min(200, topHeight * (aspect < 0.75 ? 0.64 : 0.55))
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    PersonalCutout(image: image, edge: .white, width: 2, hasShadow: false)
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.10), radius: 1.5, x: 0, y: 1)
                        .frame(width: subjectWidth, height: subjectHeight)
                    Text(caption)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .frame(maxWidth: .infinity)
                .frame(height: topHeight)
                .background(Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255))
                if let original {
                    let photo = Image(uiImage: original).resizable().scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height - topHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    if let viewOriginal {
                        Button(action: viewOriginal) { photo.contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("View original photo")
                            .accessibilityIdentifier("sticker-view-original")
                    } else {
                        photo
                    }
                }
            }
        }
        .background(Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255))
    }
}

private struct StickerDrawerAction: ButtonStyle {
    let fill: Color
    let ink: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(fill, in: RoundedRectangle(cornerRadius: 17))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
