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

    // V1.2 typography: readable humanist sans for utility and private prose,
    // Songti for headings, Baskerville for the journal's Latin dates and numerals.
    // Use iOS-installed faces, with a system fallback rather than shipping fonts.
    static func display(_ size: CGFloat) -> Font {
        size >= 20 ? heading(size) : body(size)
    }

    static func heading(_ size: CGFloat) -> Font {
        font("SongtiSC-Regular", size: size,
             relativeTo: size >= 30 ? .largeTitle : .title3,
             fallback: .system(size: size, weight: .regular, design: .serif))
    }

    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name = weight == .medium ? "PingFangSC-Medium" : "PingFangSC-Regular"
        return font(name, size: size, relativeTo: size <= 12 ? .caption : .body,
                    fallback: .system(size: size, weight: weight))
    }

    static func latin(_ size: CGFloat) -> Font {
        font("Baskerville", size: size, relativeTo: size >= 30 ? .largeTitle : .body,
             fallback: .system(size: size, weight: .regular, design: .serif))
    }

    private static func font(_ name: String, size: CGFloat, relativeTo style: Font.TextStyle,
                             fallback: Font) -> Font {
        guard UIFont(name: name, size: size) != nil else { return fallback }
        return .custom(name, size: size, relativeTo: style)
    }
}

struct EditorialHeader: View {
    @Binding var showingNearby: Bool
    @Binding var showingSettings: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 7) {
            Image("memo-mark")
                .resizable()
                .scaledToFit()
                .frame(width: 47, height: 40)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            Text("memo")
                .font(Paper.latin(34))
                .italic()
                .tracking(-0.9)
                .foregroundStyle(Paper.ink)
                .accessibilityLabel("memo")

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
