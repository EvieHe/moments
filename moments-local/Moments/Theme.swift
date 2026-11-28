import SwiftUI
import UIKit

// Editorial palette: warm paper, graphite ink, and one restrained terracotta accent.
enum Paper {
    static let background = Color(red: 0.981, green: 0.973, blue: 0.954)
    static let canvas = Color(red: 0.997, green: 0.992, blue: 0.980)
    static let ink = Color(red: 0.20, green: 0.21, blue: 0.20)
    static let quiet = Color(red: 0.51, green: 0.49, blue: 0.46)
    static let line = Color(red: 0.85, green: 0.83, blue: 0.79)
    static let accent = Color(red: 0.57, green: 0.34, blue: 0.31)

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
            Text("moments")
                .font(Paper.latin(37))
                .italic()
                .tracking(-2.2)
                .foregroundStyle(Paper.ink)
                .accessibilityLabel("Moments")
            Circle()
                .fill(Paper.accent)
                .frame(width: 5, height: 5)
                .offset(x: -3, y: 10)

            Spacer()

            Button {
                NotebookFeedback.softImpact()
                showingNearby = true
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 18, weight: .ultraLight))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 42, height: 44)
            }
            .buttonStyle(PaperPressStyle())
            .accessibilityLabel("靠近同步")

            Button { showingSettings = true } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(Paper.ink)
                    .frame(width: 38, height: 44)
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
