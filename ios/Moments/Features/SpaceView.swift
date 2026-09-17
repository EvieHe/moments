import SwiftUI

struct SpaceView: View {
    @EnvironmentObject private var store: MomentsStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spaces")
                        .font(MomentsDesign.editorialTitle(34))
                    Text("Private by default. Shared only with people you invite.")
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(MomentsDesign.secondaryInk)
                }

                ForEach(store.spaces) { space in
                    Button {
                        Task { await store.select(space: space) }
                    } label: {
                        PaperCard {
                            HStack(spacing: 14) {
                                ZStack {
                                    Circle()
                                        .fill(Color.black.opacity(0.07))
                                        .frame(width: 48, height: 48)
                                    Image(systemName: space.kind == .shared ? "person.2.fill" : "person.fill")
                                        .foregroundStyle(MomentsDesign.ink)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(space.name)
                                        .font(MomentsDesign.editorialTitle(20))
                                        .foregroundStyle(MomentsDesign.ink)
                                    Text(space.kind == .shared ? "\(space.memberCount) people" : "Only you")
                                        .font(.caption)
                                        .foregroundStyle(MomentsDesign.secondaryInk)
                                }

                                Spacer()

                                if store.selectedSpaceId == space.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(MomentsDesign.ink)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(MomentsDesign.page)
        .navigationBarHidden(true)
    }
}
