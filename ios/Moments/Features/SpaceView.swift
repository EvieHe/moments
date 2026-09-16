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

                PaperCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Shared Space")
                            .font(MomentsDesign.editorialTitle(22))
                        Text("Invite codes are the next backend milestone. The UI and authorization boundary are already modeled around spaces.")
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(MomentsDesign.secondaryInk)
                        Button("Invite someone") { }
                            .buttonStyle(.borderedProminent)
                            .tint(MomentsDesign.ink)
                            .disabled(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
