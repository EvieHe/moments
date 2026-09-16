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
            .accessibilityLabel("Create moment")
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
        .alert("Something went wrong", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "Unknown error")
        }
    }
}
