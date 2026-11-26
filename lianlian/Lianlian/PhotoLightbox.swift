import SwiftUI
import UIKit

struct PhotoSelection: Identifiable {
    let id = UUID()
    let filename: String
}

struct PhotoLightbox: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let filename: String
    @State private var zoom: CGFloat = 1
    @State private var heldZoom: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image = UIImage(contentsOfFile: store.photoURL(filename).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(zoom)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                zoom = min(max(heldZoom * value, 1), 4)
                            }
                            .onEnded { _ in
                                heldZoom = zoom
                                if zoom <= 1.05 {
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.84)) {
                                        zoom = 1
                                        heldZoom = 1
                                    }
                                }
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                            zoom = zoom > 1 ? 1 : 2
                            heldZoom = zoom
                        }
                        NotebookFeedback.selection()
                    }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel("关闭照片")
            .padding(.top, 16)
            .padding(.trailing, 18)
        }
        .statusBarHidden()
        .accessibilityAddTraits(.isImage)
    }
}
