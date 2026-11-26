import SwiftUI
import UIKit

enum Paper {
    static let background = Color(red: 0.974, green: 0.962, blue: 0.939)
    static let canvas = Color(red: 0.996, green: 0.989, blue: 0.977)
    static let ink = Color(red: 0.17, green: 0.19, blue: 0.19)
    static let quiet = Color(red: 0.52, green: 0.51, blue: 0.49)
    static let line = Color(red: 0.88, green: 0.86, blue: 0.82)
    static let accent = Color(red: 0.49, green: 0.34, blue: 0.31)

    static func display(_ size: CGFloat) -> Font {
        .custom("Songti SC", size: size, relativeTo: .largeTitle)
    }
}

struct LocalPhoto: View {
    @EnvironmentObject private var store: NotebookStore
    let filename: String
    var corner: CGFloat = 4

    var body: some View {
        Group {
            if let image = UIImage(contentsOfFile: store.photoURL(filename).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(Paper.line.opacity(0.6))
                    .overlay { Image(systemName: "photo").foregroundStyle(Paper.quiet) }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityLabel("回忆照片")
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Paper.line)
            .frame(height: 0.6)
    }
}

struct PlainIcon: View {
    let name: String
    var size: CGFloat = 19
    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .light))
            .foregroundStyle(Paper.ink)
            .frame(width: 42, height: 42)
            .contentShape(Rectangle())
    }
}
