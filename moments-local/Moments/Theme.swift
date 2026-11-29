import SwiftUI
import UIKit

// Editorial palette: warm paper, graphite ink, and one restrained terracotta accent.
enum Paper {
    static let background = Color(red: 250/255, green: 245/255, blue: 238/255)
    static let canvas = Color(red: 1, green: 252/255, blue: 247/255)
    static let ink = Color(red: 73/255, green: 58/255, blue: 52/255)
    static let quiet = Color(red: 121/255, green: 103/255, blue: 94/255)
    static let line = Color(red: 229/255, green: 214/255, blue: 203/255)
    static let accent = Color(red: 142/255, green: 81/255, blue: 74/255)
    static let paintInk = Color(red: 101/255, green: 59/255, blue: 54/255)
    static let paintBorder = Color(red: 195/255, green: 156/255, blue: 142/255)

    static func display(_ size: CGFloat) -> Font {
        .custom("Songti SC", size: size, relativeTo: .largeTitle)
    }

    static func latin(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }
}

struct EditorialHeader: View {
    @Binding var showingNearby: Bool
    @Binding var showingSettings: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            WatercolorArt(name: MomentsArt.ribbon)
                .frame(width: 43, height: 40)
                .rotationEffect(.degrees(-5))
            Text("moments")
                .font(Paper.latin(34))
                .italic()
                .tracking(-2.2)
                .foregroundStyle(Paper.ink)
                .accessibilityLabel("Moments")

            Spacer()

            // V7: do not expose the legacy "connect => share whole notebook" action.
            // Explicit per-item sharing will be wired in M5-3 after signed pairing.
            Button { showingSettings = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 44, height: 44)
                    .watercolorSurface(radius: 21)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel("设置与备份")
        }
        .padding(.top, 10)
    }
}

struct LocalPhoto: View {
    @EnvironmentObject private var store: NotebookStore
    let filename: String
    var corner: CGFloat = 2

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
            .frame(height: 0.7)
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
