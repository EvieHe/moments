import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: MomentsStore

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            TabView {
                NavigationStack {
                    TimelineView()
                }
                .tabItem {
                    Label("Timeline", systemImage: "rectangle.stack")
                }

                NavigationStack {
                    CalendarView()
                }
                .tabItem {
                    Label("Calendar", systemImage: "calendar")
                }

                NavigationStack {
                    SpaceView()
                }
                .tabItem {
                    Label("Space", systemImage: "person.2")
                }
            }
            .tint(MomentsDesign.ink)

            Button {
                store.isCreatePresented = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(MomentsDesign.paper)
                    .frame(width: 58, height: 58)
                    .background(MomentsDesign.ink)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
            }
            .padding(.trailing, 20)
            .padding(.bottom, 76)
            .disabled(store.isLoading || store.selectedSpaceId == nil)
            .opacity(store.selectedSpaceId == nil ? 0.45 : 1)
            .accessibilityLabel("Create moment")
            .accessibilityIdentifier("create.moment.button")

            if store.isLoading && store.spaces.isEmpty {
                ZStack {
                    MomentsDesign.page.opacity(0.92)
                        .ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(MomentsDesign.ink)
                        Text("Opening your space…")
                            .font(.system(size: 15, design: .serif))
                            .foregroundStyle(MomentsDesign.secondaryInk)
                    }
                }
                .transition(.opacity)
            }
        }
        .background(MomentsDesign.page.ignoresSafeArea())
        .task {
            await store.start()
        }
        .sheet(isPresented: $store.isCreatePresented) {
            CreateMomentView()
                .environmentObject(store)
                .presentationDetents([.large])
        }
        .alert("Couldn’t load Moments", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("Retry") {
                store.errorMessage = nil
                Task { await store.reloadSpaces() }
            }
            Button("Dismiss", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "Unknown error")
        }
    }
}
