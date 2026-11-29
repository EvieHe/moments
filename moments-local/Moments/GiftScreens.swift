import SwiftUI

private enum GiftTab: String, CaseIterable {
    case received = "我收到的", prepared = "我准备的"
}

struct GiftHomeView: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Binding var showingSettings: Bool
    @Binding var showingNearby: Bool

    @State private var tab: GiftTab = .received
    @State private var creatingVoucher = false
    @State private var sendingChances = false
    @State private var pairing = false
    @State private var showingInbox = false
    @State private var selectedVoucher: MomentVoucher?
    @State private var newlySavedVoucherID: UUID?
    @State private var revealVoucher: MomentVoucher?

    private var incoming: [MomentVoucher] {
        store.vouchers.filter { $0.receiverID == store.deviceID && $0.issuerID != store.deviceID }
    }
    private var pool: [MomentVoucher] { incoming.filter { $0.state == .pool } }
    private var usable: [MomentVoucher] {
        incoming.filter { $0.state == .usable || $0.state == .pendingRedemption }
    }
    private var redeemed: [MomentVoucher] { incoming.filter { $0.state == .redeemed } }
    private var prepared: [MomentVoucher] {
        store.vouchers.filter { $0.issuerID == store.deviceID }
    }
    private var chanceCount: Int {
        guard let peerID = exchange.verifiedPeerDeviceID else { return 0 }
        return store.availableDrawChances(from: peerID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("礼物")
                            .font(Paper.display(31))
                            .foregroundStyle(Paper.ink)
                    }
                    Spacer()
                    Button { showingInbox = true } label: {
                        Image(systemName: "tray")
                            .font(.system(size: 19, weight: .light))
                            .frame(width: 44, height: 44)
                            .overlay(alignment: .topTrailing) {
                                if !exchange.pendingIncoming.isEmpty {
                                    Circle().fill(Paper.accent)
                                        .frame(width: 7, height: 7)
                                        .offset(x: -8, y: 5)
                                }
                            }
                    }
                    .accessibilityLabel("待我确认的交换")
                    Button { showingSettings = true } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 19, weight: .light))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("设置")
                }
                .foregroundStyle(Paper.ink)

                HStack(spacing: 4) {
                    ForEach(GiftTab.allCases, id: \.self) { item in
                        Button { tab = item } label: {
                            Text(item.rawValue)
                                .font(Paper.display(16))
                                .foregroundStyle(tab == item ? Paper.accent : Paper.quiet)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .watercolorSelection(tab == item)
                        }
                        .accessibilityAddTraits(tab == item ? .isSelected : [])
                    }
                }
                .padding(3)
                .watercolorSurface(radius: 18)
                Hairline()

                if tab == .received { receivedSection }
                else { preparedSection }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 35)
        }
        .scrollIndicators(.hidden)
        .watercolorPage()
        .sheet(isPresented: $creatingVoucher, onDismiss: {
            // Complete the creation task in the newly saved voucher's own detail.
            // Only navigate after the editor sheet is fully dismissed.
            guard let id = newlySavedVoucherID else { return }
            newlySavedVoucherID = nil
            selectedVoucher = store.vouchers.first { $0.id == id }
        }) {
            VoucherEditorSheet(voucher: nil, onSaved: { savedID in
                newlySavedVoucherID = savedID
            })
        }
        .sheet(isPresented: $sendingChances) {
            ChanceGiftSheet(onNeedPair: { pairing = true })
        }
        .sheet(isPresented: $pairing) { NearbyPairingView() }
        .sheet(isPresented: $showingInbox) { GiftInboxSheet() }
        .sheet(item: $selectedVoucher) { voucher in
            VoucherDetailSheet(voucherID: voucher.id,
                               onNeedPair: { pairing = true })
        }
        .sheet(item: $revealVoucher) { voucher in
            VoucherRevealSheet(voucher: voucher)
        }
    }

    @ViewBuilder
    private var receivedSection: some View {
        if exchange.verifiedPeerDeviceID == nil {
            Button { pairing = true } label: {
                HStack(spacing: 12) {
                    WatercolorArt(name: MomentsArt.hands)
                        .frame(width: 54, height: 50)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("与 TA 确认身份")
                            .font(Paper.display(18))
                        Text("完成附近配对后，才能收到真正送来的礼物。")
                            .font(Paper.display(12))
                            .foregroundStyle(Paper.quiet)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .padding(17)
                .watercolorSurface(radius: 12)
            }
            .buttonStyle(PaperPressStyle())
            .foregroundStyle(Paper.ink)
        }

        VStack(spacing: 12) {
            WatercolorArt(name: MomentsArt.envelope)
                .frame(width: pool.isEmpty ? 120 : 147, height: pool.isEmpty ? 86 : 103)
            Text("惊喜奖池")
                .font(Paper.display(22))
                .foregroundStyle(Paper.ink)
            HStack(spacing: 13) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(pool.count)").font(Paper.latin(24)).foregroundStyle(Paper.paintInk)
                    Text("张封套").font(Paper.display(13)).foregroundStyle(Paper.quiet)
                }
                Text("·").foregroundStyle(Paper.quiet)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(chanceCount)").font(Paper.latin(24)).foregroundStyle(Paper.paintInk)
                    Text("次机会").font(Paper.display(13)).foregroundStyle(Paper.quiet)
                }
            }
            .accessibilityElement(children: .combine)
            if !pool.isEmpty && chanceCount > 0 {
                Button { draw() } label: {
                    Text("抽一张礼物券")
                        .font(Paper.display(17))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .watercolorPrimary()
                        .contentShape(Rectangle())
                }
                .buttonStyle(PaperPressStyle())
                .accessibilityIdentifier("gift.draw")
            } else {
                Text(pool.isEmpty ? "奖池暂时是空的" : "暂无抽奖机会")
                    .font(Paper.display(14))
                    .foregroundStyle(Paper.quiet)
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity)
        .watercolorSurface(radius: 20, tone: .rose)

        sectionTitle("可使用")
        if usable.isEmpty {
            VStack(spacing: 8) {
                if incoming.isEmpty {
                    WatercolorArt(name: MomentsArt.gift)
                        .frame(width: 126, height: 94)
                }
                Text("暂无可使用的券")
                    .font(Paper.display(15))
                    .foregroundStyle(Paper.quiet)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        ForEach(usable) { voucher in voucherButton(voucher) }
        if !redeemed.isEmpty {
            sectionTitle("已经兑现")
            ForEach(redeemed) { voucher in voucherButton(voucher) }
        }
    }

    @ViewBuilder
    private var preparedSection: some View {
        HStack(spacing: 12) {
            Button { creatingVoucher = true } label: {
                Label("做一张券", systemImage: "plus.square")
                    .frame(maxWidth: .infinity, minHeight: 47)
                    .watercolorPrimary()
                    .contentShape(Rectangle())
            }
            Button { sendingChances = true } label: {
                Label("送抽奖机会", systemImage: "gift")
                    .frame(maxWidth: .infinity, minHeight: 47)
                    .watercolorSecondary()
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(PaperPressStyle())
        sectionTitle("未送出")
        let drafts = prepared.filter { $0.state == .draft }
        if drafts.isEmpty {
            VStack(spacing: 8) {
                WatercolorArt(name: MomentsArt.ribbon)
                    .frame(width: 105, height: 75)
                Text("还没有准备的礼物")
                    .font(Paper.display(15))
                    .foregroundStyle(Paper.quiet)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
        ForEach(drafts) { voucher in voucherButton(voucher) }
        let sent = prepared.filter { $0.state != .draft }
        if !sent.isEmpty {
            sectionTitle("已经安排")
            ForEach(sent) { voucher in voucherButton(voucher) }
        }
        if !exchange.pendingOutgoing.isEmpty {
            sectionTitle("等待交付")
            ForEach(exchange.pendingOutgoing) { operation in
                Button { pairing = true } label: {
                    HStack {
                        Text(operation.label)
                        Spacer()
                        Text("连接 TA 继续交付")
                            .foregroundStyle(Paper.accent)
                    }
                    .font(Paper.display(14))
                    .padding(13)
                    .watercolorSurface(radius: 12)
                }
                .foregroundStyle(Paper.ink)
            }
        }
    }

    private func voucherButton(_ voucher: MomentVoucher) -> some View {
        Button { selectedVoucher = voucher } label: { PaperVoucherCard(voucher: voucher) }
            .buttonStyle(PaperPressStyle(scale: 0.98))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(Paper.display(23))
            .foregroundStyle(Paper.ink)
            .padding(.top, 7)
    }

    private func draw() {
        guard let peer = exchange.verifiedPeerDeviceID else { pairing = true; return }
        do {
            let outcome = try store.drawVoucher(drawID: UUID(), from: peer)
            exchange.scheduleDrawReceipt(outcome: outcome)
            if let voucher = store.vouchers.first(where: { $0.id == outcome.voucherID }) {
                revealVoucher = voucher
                NotebookFeedback.success()
            }
        } catch {
            store.message = error.localizedDescription
        }
    }
}

struct PaperVoucherCard: View {
    let voucher: MomentVoucher

    private var stateLabel: String {
        switch voucher.state {
        case .draft: return "未送出"
        case .sending: return "等待 TA 收到"
        case .pool: return voucher.issuerID == voucher.receiverID ? "奖池封套" : "奖池 / 已准备"
        case .usable: return "可使用"
        case .pendingRedemption: return "等待兑现确认"
        case .awaitingReceipt: return "已批准 · 等待回执"
        case .redeemed: return "已兑现"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(stateLabel)
                        .font(Paper.display(12))
                        .foregroundStyle(Paper.accent)
                    Text(voucher.title)
                        .font(Paper.display(23))
                        .foregroundStyle(Paper.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if !voucher.note.isEmpty {
                        Text(voucher.note)
                            .font(Paper.display(14))
                            .foregroundStyle(Paper.quiet)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                WatercolorArt(name: MomentsArt.voucher(voucher.title))
                    .frame(width: 76, height: 76)
            }
            Rectangle()
                .fill(Paper.line)
                .frame(height: 1)
                .padding(.top, 12)
            Text("MOMENTS · \(voucher.createdAt.formatted(date: .abbreviated, time: .omitted))")
                .font(Paper.latin(10))
                .foregroundStyle(Paper.quiet)
        }
        .padding(21)
        .frame(maxWidth: .infinity, alignment: .leading)
        .watercolorSurface(radius: 16, tone: voucher.state == .redeemed ? .sage : (voucher.state == .draft ? .cream : .rose))
        .overlay(alignment: .bottomTrailing) {
            if voucher.state == .redeemed {
                Text("已兑现")
                    .font(Paper.display(13))
                    .foregroundStyle(Paper.paintInk)
                    .padding(5)
                    .overlay(WatercolorEdge(radius: 4).stroke(Paper.accent.opacity(0.75), lineWidth: 0.9))
                    .rotationEffect(.degrees(-8))
                    .padding(9)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct VoucherEditorSheet: View {
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss
    let voucher: MomentVoucher?
    var onSaved: ((UUID) -> Void)? = nil
    @State private var title: String
    @State private var note: String

    init(voucher: MomentVoucher?, onSaved: ((UUID) -> Void)? = nil) {
        self.voucher = voucher
        self.onSaved = onSaved
        _title = State(initialValue: voucher?.title ?? "")
        _note = State(initialValue: voucher?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    Text(voucher == nil ? "准备一张礼物券" : "编辑未送出的券")
                        .font(Paper.display(31)).foregroundStyle(Paper.ink)
                    HStack(spacing: 10) {
                        templateButton("一顿早餐", note: "下次我为你准备早餐")
                        templateButton("一起看电影", note: "由我安排一个电影之夜")
                        templateButton("空白", note: "")
                    }
                    .font(Paper.display(13))
                    TextField("礼物券名称", text: $title)
                        .font(Paper.display(24))
                        .padding(12)
                        .watercolorSurface(radius: 14)
                        .accessibilityIdentifier("voucher.title")
                    Hairline()
                    Text("承诺内容")
                        .font(Paper.display(14)).foregroundStyle(Paper.quiet)
                    TextEditor(text: $note)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 130)
                        .font(Paper.display(17))
                        .padding(10)
                        .watercolorSurface(radius: 14)
                        .accessibilityIdentifier("voucher.note")
                    if let voucher {
                        Button("删除未送出的草稿", role: .destructive) {
                            do { try store.deleteVoucherDraft(voucher.id); dismiss() }
                            catch { store.message = error.localizedDescription }
                        }
                    }
                }
                .padding(25)
            }
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        var record = voucher ?? MomentVoucher(
                            issuerID: store.deviceID, title: title, note: note)
                        record.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        record.note = note
                        record.updatedAt = .now
                        do {
                            try store.saveVoucherDraft(record)
                            onSaved?(record.id)
                            dismiss()
                        } catch { store.message = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("voucher.save")
                }
            }
        }
    }

    private func templateButton(_ title: String, note: String) -> some View {
        Button(title) {
            self.title = title == "空白" ? "" : title
            self.note = note
        }
        .foregroundStyle(Paper.accent)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .watercolorSurface(radius: 15, tone: self.title == title ? .selected : .paper)
        .buttonStyle(PaperPressStyle())
    }
}

struct VoucherDetailSheet: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Environment(\.dismiss) private var dismiss
    let voucherID: UUID
    let onNeedPair: () -> Void
    @State private var editing = false
    @State private var bundledChance = false
    @State private var chanceCount = 1
    @State private var showDeliveryChoices = false
    @State private var showingPair = false
    @State private var route: VoucherRoute = .pool

    private var voucher: MomentVoucher? {
        store.vouchers.first(where: { $0.id == voucherID })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let voucher {
                    VStack(alignment: .leading, spacing: 22) {
                        PaperVoucherCard(voucher: voucher)
                        if voucher.issuerID == store.deviceID {
                            if voucher.state == .draft {
                                Button("送出这张券") { showDeliveryChoices = true }
                                    .font(Paper.display(17))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .watercolorPrimary()
                                    .buttonStyle(PaperPressStyle())
                                Button("编辑草稿") { editing = true }
                                    .foregroundStyle(Paper.quiet)
                            } else {
                                Text("这张券已经安排，不能更换赠送路线。")
                                    .font(Paper.display(14))
                                    .foregroundStyle(Paper.quiet)
                                Button("再做一张") {
                                    var copy = voucher
                                    copy.id = UUID()
                                    copy.state = .draft
                                    copy.route = nil
                                    copy.receiverID = nil
                                    copy.deliveryOperationID = nil
                                    copy.claimOperationID = nil
                                    copy.redemptionOperationID = nil
                                    copy.createdAt = .now
                                    copy.updatedAt = .now
                                    do {
                                        try store.saveVoucherDraft(copy)
                                        dismiss()
                                    } catch { store.message = error.localizedDescription }
                                }
                                .foregroundStyle(Paper.accent)
                            }
                        } else if voucher.state == .usable {
                            Button("申请兑现") {
                                do { try exchange.requestRedemption(voucherID: voucher.id); dismiss() }
                                catch { store.message = error.localizedDescription }
                            }
                            .font(Paper.display(17))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .watercolorPrimary()
                            .buttonStyle(PaperPressStyle())
                        } else if voucher.state == .pool {
                            Text("这是一张封套券，抽中后才可使用。")
                                .font(Paper.display(14)).foregroundStyle(Paper.quiet)
                        } else if voucher.state == .pendingRedemption {
                            Text("等待 TA 确认兑现。")
                                .font(Paper.display(14)).foregroundStyle(Paper.quiet)
                        }
                    }
                    .padding(24)
                }
            }
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $editing) {
            if let voucher { VoucherEditorSheet(voucher: voucher) }
        }
        .sheet(isPresented: $showDeliveryChoices) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 25) {
                    Text("怎么送出这张券？")
                        .font(Paper.display(32))
                        .foregroundStyle(Paper.ink)
                    HStack(spacing: 5) {
                        ForEach([VoucherRoute.direct, VoucherRoute.pool], id: \.self) { choice in
                            Button {
                                route = choice
                            } label: {
                                Text(choice == .direct ? "直接送出" : "放进奖池")
                                    .font(Paper.display(16))
                                    .foregroundStyle(route == choice ? Paper.paintInk : Paper.quiet)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .watercolorSelection(route == choice)
                            }
                            .buttonStyle(PaperPressStyle())
                            .accessibilityAddTraits(route == choice ? .isSelected : [])
                        }
                    }
                    .padding(3)
                    .watercolorSurface(radius: 18)
                    .accessibilityLabel("赠送方式")
                    Text(route == .pool
                         ? "投进奖池的券是封套，TA 有抽奖机会时可以随机抽出。"
                         : "直接赠送的券会进入 TA 的「可使用」。")
                        .font(Paper.display(14))
                        .foregroundStyle(Paper.quiet)
                    if route == .pool {
                        Toggle("同时送抽奖机会", isOn: $bundledChance)
                            .tint(Paper.accent)
                        if bundledChance {
                            Stepper("赠送 \(chanceCount) 次机会", value: $chanceCount, in: 1...99)
                        }
                    }
                    Text("不勾选也可以只投券。TA 何时得到抽奖机会由你决定。")
                        .font(Paper.display(13))
                        .foregroundStyle(Paper.quiet)
                    Button("确认送出") {
                        deliver(route)
                        showDeliveryChoices = false
                    }
                    .font(Paper.display(17))
                    
                    .frame(maxWidth: .infinity, minHeight: 50)
                         .watercolorPrimary()
                    Spacer()
                }
                .padding(25)
                .watercolorPage()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("取消") { showDeliveryChoices = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showingPair) { NearbyPairingView() }
    }

    private func deliver(_ route: VoucherRoute) {
        guard exchange.verifiedPeerDeviceID != nil else {
            showingPair = true
            return
        }
        do {
            try exchange.deliverVoucher(voucherID: voucherID, route: route,
                                        bundledChanceCount: route == .pool && bundledChance ? chanceCount : 0)
            dismiss()
        } catch { store.message = error.localizedDescription }
    }
}

struct ChanceGiftSheet: View {
    @EnvironmentObject private var store: NotebookStore
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @Environment(\.dismiss) private var dismiss
    let onNeedPair: () -> Void
    @State private var quantity = 1
    @State private var showingPair = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 25) {
                Spacer()
                WatercolorArt(name: MomentsArt.gift)
                    .frame(width: 145, height: 120)
                Text("送 TA 一次惊喜")
                    .font(Paper.display(31)).foregroundStyle(Paper.ink)
                Text("机会由你主动决定送多少次。只有 TA 的奖池里有券时才可以抽；机会不会过期。")
                    .font(Paper.display(15)).foregroundStyle(Paper.quiet)
                    .multilineTextAlignment(.center)
                Stepper("\(quantity) 次抽奖机会", value: $quantity, in: 1...99)
                    .font(Paper.display(18))
                    .padding(15)
                    .watercolorSurface(radius: 12)
                Button("确认赠送 \(quantity) 次") {
                    guard exchange.verifiedPeerDeviceID != nil else {
                        showingPair = true; return
                    }
                    do {
                        try exchange.grantChances(quantity: quantity)
                        dismiss()
                    } catch { store.message = error.localizedDescription }
                }
                
                .frame(maxWidth: .infinity, minHeight: 50)
                         .watercolorPrimary()
                Spacer()
            }
            .padding(25)
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingPair) { NearbyPairingView() }
    }
}

struct VoucherRevealSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    let voucher: MomentVoucher

    var body: some View {
        NavigationStack {
            VStack(spacing: 27) {
                Spacer(minLength: 25)
                Text(revealed ? "这一张，送给你。" : "一份小小的惊喜")
                    .font(Paper.display(30))
                    .foregroundStyle(Paper.ink)
                    .contentTransition(.opacity)

                ZStack {
                    if revealed {
                        PaperVoucherCard(voucher: voucher)
                            .transition(reduceMotion ? .opacity :
                                .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.92)),
                                            removal: .opacity))
                    } else {
                        VStack(spacing: 22) {
                            WatercolorArt(name: MomentsArt.envelope)
                                .frame(width: 154, height: 118)
                            Text("MOMENTS")
                                .font(Paper.latin(11))
                                .tracking(4)
                                .foregroundStyle(Paper.quiet)
                        }
                        .frame(maxWidth: .infinity, minHeight: 220)
                        .watercolorSurface(radius: 14)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(Paper.line, lineWidth: 0.8))
                        .transition(.opacity)
                        .accessibilityLabel("正在打开封套")
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 235)
                .accessibilityElement(children: .contain)

                if revealed {
                    Button("收下") { dismiss() }
                        .font(Paper.display(17))
                        
                        .frame(maxWidth: .infinity, minHeight: 50)
                         .watercolorPrimary()
                        .buttonStyle(PaperPressStyle())
                        .accessibilityIdentifier("gift.reveal.collect")
                        .transition(.opacity)
                }

                Spacer(minLength: 25)
            }
            .padding(25)
            .frame(maxWidth: .infinity)
            .watercolorPage()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Paper.quiet)
                }
            }
            .task {
                // The caller presents this only after the local draw transaction
                // has already committed. The envelope is never a speculative win.
                if reduceMotion {
                    revealed = true
                } else {
                    try? await Task.sleep(for: .milliseconds(280))
                    guard !Task.isCancelled else { return }
                    withAnimation(.spring(response: 0.72, dampingFraction: 0.87)) {
                        revealed = true
                    }
                }
            }
        }
    }
}

struct GiftInboxSheet: View {
    @EnvironmentObject private var exchange: SecureNearbyCoordinator
    @EnvironmentObject private var store: NotebookStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if exchange.pendingIncoming.isEmpty {
                        Text("目前没有待确认的礼物交换。")
                            .font(Paper.display(17))
                            .foregroundStyle(Paper.quiet)
                            .padding(.vertical, 24)
                    }
                    ForEach(exchange.pendingIncoming) { item in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(item.label)
                                .font(Paper.display(21))
                                .foregroundStyle(Paper.ink)
                            Text("来自已核验的 TA")
                                .font(Paper.display(12))
                                .foregroundStyle(Paper.quiet)
                            Button(item.isRedemption ? "确认兑现" : "确认接收") {
                                do { try exchange.acceptIncoming(item.id) }
                                catch { store.message = error.localizedDescription }
                            }
                            .font(Paper.display(16))
                            .foregroundStyle(Paper.accent)
                        }
                        .padding(19)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .watercolorSurface(radius: 12)
                    }
                }
                .padding(24)
            }
            .watercolorPage()
            .navigationTitle("待确认交换")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
