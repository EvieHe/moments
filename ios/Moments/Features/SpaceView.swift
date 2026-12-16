import SwiftUI

struct SpaceView: View {
    @EnvironmentObject private var store: MomentsStore
    @State private var sheet: SpaceSheet?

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

                sharedSpaceActions

                VStack(spacing: 14) {
                    ForEach(store.spaces) { space in
                        spaceCard(space)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(MomentsDesign.page)
        .navigationBarHidden(true)
        .sheet(item: $sheet) { destination in
            switch destination {
            case .create:
                CreateSharedSpaceSheet { name in
                    guard let space = await store.createSharedSpace(name: name) else { return false }
                    guard let invitation = await store.createInvitation(spaceId: space.id) else {
                        sheet = nil
                        return true
                    }
                    sheet = .invite(space: space, invitation: invitation)
                    return true
                }
                .environmentObject(store)
            case .join:
                JoinSharedSpaceSheet { code in
                    guard await store.joinSharedSpace(code: code) != nil else { return false }
                    sheet = nil
                    return true
                }
                .environmentObject(store)
            case let .invite(space, invitation):
                InviteSpaceSheet(space: space, invitation: invitation) {
                    sheet = nil
                }
            }
        }
    }

    private var sharedSpaceActions: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Make a space together")
                        .font(MomentsDesign.editorialTitle(21))
                        .foregroundStyle(MomentsDesign.ink)
                    Text("Start a private space for someone important, or join theirs with an invite code.")
                        .font(.system(size: 14, design: .serif))
                        .foregroundStyle(MomentsDesign.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button {
                        sheet = .create
                    } label: {
                        Label("New shared space", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(MomentsDesign.ink)
                    .accessibilityIdentifier("space.create-shared")

                    Button {
                        sheet = .join
                    } label: {
                        Label("Join", systemImage: "link")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(MomentsDesign.ink)
                    .accessibilityIdentifier("space.join")
                }
            }
        }
    }

    @ViewBuilder
    private func spaceCard(_ space: Space) -> some View {
        PaperCard {
            VStack(spacing: 14) {
                Button {
                    Task { await store.select(space: space) }
                } label: {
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
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MomentsDesign.secondaryInk.opacity(0.7))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("space.select.\(space.id)")

                if space.kind == .shared {
                    Divider()
                        .overlay(MomentsDesign.ink.opacity(0.08))

                    Button {
                        Task {
                            if let invitation = await store.createInvitation(spaceId: space.id) {
                                sheet = .invite(space: space, invitation: invitation)
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: "paperplane")
                            Text(space.memberCount > 1 ? "Invite another person" : "Invite someone")
                            Spacer()
                            if store.isSpaceActionLoading {
                                ProgressView()
                                    .controlSize(.small)
                            }
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(MomentsDesign.ink)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isSpaceActionLoading)
                    .accessibilityIdentifier("space.invite.\(space.id)")
                }
            }
        }
    }
}

private enum SpaceSheet: Identifiable {
    case create
    case join
    case invite(space: Space, invitation: SpaceInvitation)

    var id: String {
        switch self {
        case .create: return "create"
        case .join: return "join"
        case let .invite(space, invitation): return "invite-\(space.id)-\(invitation.code)"
        }
    }
}

private struct CreateSharedSpaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: MomentsStore
    @State private var name = "Our Space"
    @State private var isSubmitting = false

    let create: (String) async -> Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("A place that belongs to both of you.")
                        .font(MomentsDesign.editorialTitle(30))
                    Text("Moments in this space will appear for everyone who joins it.")
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(MomentsDesign.secondaryInk)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("SPACE NAME")
                        .font(.caption2.weight(.semibold))
                        .tracking(1.2)
                        .foregroundStyle(MomentsDesign.secondaryInk)
                    TextField("Our Space", text: $name)
                        .textInputAutocapitalization(.words)
                        .font(MomentsDesign.editorialTitle(22))
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(MomentsDesign.ink.opacity(0.16))
                                .frame(height: 1)
                        }
                        .accessibilityIdentifier("space.shared-name")
                }

                Spacer()

                Button {
                    Task {
                        isSubmitting = true
                        let succeeded = await create(name)
                        if !succeeded { isSubmitting = false }
                    }
                } label: {
                    HStack {
                        if isSubmitting {
                            ProgressView()
                                .tint(MomentsDesign.paper)
                        }
                        Text("Create & invite")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(MomentsDesign.ink)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmitting || store.isSpaceActionLoading)
                .accessibilityIdentifier("space.shared-create")
            }
            .padding(24)
            .background(MomentsDesign.page.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSubmitting)
                }
            }
        }
    }
}

private struct JoinSharedSpaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: MomentsStore
    @State private var code = ""
    @State private var isSubmitting = false

    let join: (String) async -> Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Join their space")
                        .font(MomentsDesign.editorialTitle(30))
                    Text("Enter the six-character code they shared with you.")
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(MomentsDesign.secondaryInk)
                }

                TextField("ABC234", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 28, weight: .semibold, design: .monospaced))
                    .tracking(4)
                    .padding(.vertical, 14)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(MomentsDesign.ink.opacity(0.16))
                            .frame(height: 1)
                    }
                    .accessibilityIdentifier("space.join-code")
                    .onChange(of: code) { _, newValue in
                        let filtered = newValue.uppercased().filter { $0.isLetter || $0.isNumber }
                        if filtered != code || filtered.count > 6 {
                            code = String(filtered.prefix(6))
                        }
                    }

                Spacer()

                Button {
                    Task {
                        isSubmitting = true
                        let succeeded = await join(code)
                        if !succeeded { isSubmitting = false }
                    }
                } label: {
                    HStack {
                        if isSubmitting {
                            ProgressView()
                                .tint(MomentsDesign.paper)
                        }
                        Text("Join space")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(MomentsDesign.ink)
                .disabled(code.count != 6 || isSubmitting || store.isSpaceActionLoading)
                .accessibilityIdentifier("space.join-submit")
            }
            .padding(24)
            .background(MomentsDesign.page.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSubmitting)
                }
            }
        }
    }
}

private struct InviteSpaceSheet: View {
    let space: Space
    let invitation: SpaceInvitation
    let done: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                Spacer(minLength: 24)

                VStack(spacing: 10) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(MomentsDesign.ink)
                    Text("Invite to \(space.name)")
                        .font(MomentsDesign.editorialTitle(30))
                    Text("Send this private code to the person you want to remember things with.")
                        .multilineTextAlignment(.center)
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(MomentsDesign.secondaryInk)
                }

                Text(invitation.code)
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .tracking(6)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                    .background(MomentsDesign.ink.opacity(0.055))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityIdentifier("space.invite-code")

                Text("Expires \(invitation.expiresAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(MomentsDesign.secondaryInk)

                ShareLink(item: "Join my private Moments space \"\(space.name)\" with code \(invitation.code)") {
                    Label("Share invite", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(MomentsDesign.ink)
                .accessibilityIdentifier("space.invite-share")

                Spacer()
            }
            .padding(24)
            .background(MomentsDesign.page.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                }
            }
        }
    }
}
