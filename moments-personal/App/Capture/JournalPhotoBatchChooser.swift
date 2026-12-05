import PhotosUI
import SwiftUI
import ImageIO
import UIKit

struct JournalPhotoSelection: Identifiable {
    let id = UUID()
    let day: String
    let items: [PhotosPickerItem]
}

struct JournalPhotoBatchChooser: View {
    let selection: JournalPhotoSelection
    let ink: Color
    let paper: Color
    let message: String?
    let onCancel: () -> Void
    let onStickers: () -> Void
    let onPhotos: () -> Void
    @State private var previews: [Int: UIImage] = [:]

    var body: some View {
        ZStack {
            Color.black.opacity(0.12).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack {
                    Text("\(selection.items.count) photos selected").font(.callout.weight(.semibold))
                    Spacer()
                    Button(action: onCancel) {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .medium))
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("Cancel photo import")
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(selection.items.indices, id: \.self) { index in
                            ZStack {
                                RoundedRectangle(cornerRadius: 7).fill(ink.opacity(0.07))
                                if let image = previews[index] {
                                    Image(uiImage: image).resizable().scaledToFill()
                                } else { MomentIcon("photo", size: 20).opacity(0.45) }
                            }
                            .frame(width: 64, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .accessibilityLabel("Photo \(index + 1)")
                        }
                    }
                }.scrollIndicators(.hidden)
                action("Add stickers", icon: "square.stack", primary: true, id: "batch-add-stickers", onStickers)
                action("Keep photos", icon: "photo.on.rectangle", primary: false, id: "batch-keep-photos", onPhotos)
                if let message {
                    Text(message).font(.caption).multilineTextAlignment(.center)
                        .foregroundStyle(ink)
                        .accessibilityIdentifier("batch-import-message")
                }
                Text("Stickers are also saved to your collection.")
                    .font(.caption2).foregroundStyle(ink.opacity(0.65))
            }
            .padding(20).frame(maxWidth: 350)
            .background(paper, in: RoundedRectangle(cornerRadius: 23))
            .padding(18)
        }
        .foregroundStyle(ink)
        .task(id: selection.id) {
            // Only small thumbnails stay resident; decode sequentially.
            for index in selection.items.indices {
                if Task.isCancelled { break }
                guard let data = try? await selection.items[index].loadTransferable(type: Data.self) else { continue }
                let thumbnail = await Task.detached(priority: .utility) { () -> CGImage? in
                    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                    return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 160
                    ] as CFDictionary)
                }.value
                guard !Task.isCancelled else { break }
                if let thumbnail { previews[index] = UIImage(cgImage: thumbnail) }
            }
        }
    }

    private func action(_ title: String, icon: String, primary: Bool, id: String,
                        _ handler: @escaping () -> Void) -> some View {
        Button(action: handler) {
            HStack {
                MomentIcon(icon, size: 20)
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                MomentIcon("chevron.right", size: 15)
            }
            .padding(13).frame(minHeight: 48)
            .foregroundStyle(primary ? paper : ink)
            .background(primary ? ink : ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
