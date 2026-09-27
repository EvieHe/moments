import SwiftUI

enum MomentsDesign {
    static let page = Color(red: 0.965, green: 0.945, blue: 0.905)
    static let paper = Color(red: 0.992, green: 0.984, blue: 0.965)
    static let ink = Color(red: 0.15, green: 0.14, blue: 0.13)
    static let secondaryInk = Color(red: 0.42, green: 0.39, blue: 0.35)
    static let line = Color.black.opacity(0.09)

    static func editorialTitle(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

struct PaperCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(18)
            .background(MomentsDesign.paper)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(MomentsDesign.line, lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.035), radius: 14, y: 8)
    }
}
