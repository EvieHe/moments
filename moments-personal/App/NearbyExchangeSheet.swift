import SwiftUI
import UIKit

/// Explicit opt-in device-to-device transfer. Both phones verify a pairing code,
/// the receiver chooses the destination, and a durable receipt is acknowledged.
@MainActor
struct NearbyExchangeSheet:View {
    @ObservedObject var store:PersonalStore
    var outgoing:NearbyOutgoing?
    @StateObject private var exchange=NearbyExchange()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var collectionID:UUID?
    @State private var bookID:UUID?
    @State private var bookName="Received moments"
    @State private var previewTask:Task<Void,Never>?
    @State private var previews:[UUID:Data]=[:]
    private let ink=Color(red:0.22,green:0.23,blue:0.20)
    private let tint=Color(red:0.63,green:0.68,blue:0.58)

    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:18) {
                    Text("PRIVATE DEVICE-TO-DEVICE").font(.caption2.weight(.medium)).tracking(2).foregroundStyle(.secondary)
                    ZStack {
                        ForEach(0..<3) { index in
                            Circle().stroke(tint.opacity(0.24+Double(index)*0.12),lineWidth:1)
                                .frame(width:CGFloat(100+index*44),height:CGFloat(100+index*44))
                                .scaleEffect(exchange.phonesClose ? 0.78 : 1)
                                .animation(reduceMotion ? nil : .easeInOut(duration:0.35),value:exchange.phonesClose)
                        }
                        if exchange.stage == .done {
                            Image(systemName:"checkmark").font(.system(size:36,weight:.light)).foregroundStyle(ink)
                        } else {
                            MomentIcon("brand",size:52).foregroundStyle(ink)
                        }
                    }.frame(height:200).accessibilityHidden(true)
                    if exchange.phonesClose {
                        Label("Phones are close",systemImage:"checkmark.circle").font(.caption.weight(.medium))
                            .foregroundStyle(ink).accessibilityIdentifier("nearby-phones-close")
                    }
                    content
                    if NearbyProximity.supported && (exchange.stage == .browsing || exchange.stage == .listening || exchange.stage == .compare) {
                        Toggle("Enable proximity feedback",isOn:$exchange.proximityOptIn).font(.footnote)
                        Text("Optional. Bring the phones close after pairing. You still confirm every transfer.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    if let error=exchange.error {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(24).frame(maxWidth:.infinity)
            }
            .background(Color(red:0.98,green:0.97,blue:0.95))
            .foregroundStyle(ink)
            .navigationTitle(outgoing == nil ? "Receive nearby" : "Send nearby")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) {
                Button("Close") { exchange.cancel();dismiss() }
            }}
        }
        .interactiveDismissDisabled(exchange.stage == .transferring || exchange.stage == .review)
        .onAppear { restart() }
        .onDisappear {previewTask?.cancel();exchange.cancel()}
        .onChange(of:scenePhase) { _,phase in
            if phase == .background && exchange.stage != .done {previewTask?.cancel();exchange.cancel();dismiss()}
        }
        .onChange(of:exchange.stage) { _,stage in
            if stage == .compare || stage == .done {UIImpactFeedbackGenerator(style:.soft).impactOccurred()}
            if stage == .review {loadPreviews()}
            else {previewTask?.cancel();previewTask=nil;previews=[:]}
        }
        .onChange(of:exchange.phonesClose) { _,close in
            if close { UIImpactFeedbackGenerator(style:.soft).impactOccurred() }
        }
    }
    private func restart() {
        if outgoing == nil { exchange.startReceiver() } else { exchange.startSender() }
    }
    @ViewBuilder private var content:some View {
        switch exchange.stage {
        case .idle,.connecting:
            ProgressView("Connecting…")
        case .browsing:
            Text("Choose a nearby device").font(.title3.weight(.medium))
            if exchange.peers.isEmpty { Text("Ask your friend to open Receive nearby.").font(.subheadline).foregroundStyle(.secondary) }
            if let outgoing {
                ForEach(exchange.peers) { peer in
                    Button { exchange.select(peer,outgoing:outgoing) } label: {
                        Label(peer.label,systemImage:"iphone").frame(maxWidth:.infinity,minHeight:48)
                    }.buttonStyle(.bordered).tint(ink)
                }
            }
        case .listening:
            Text("Ready to receive").font(.title2.weight(.medium))
            Text("Keep Moments open on both phones.").font(.subheadline).foregroundStyle(.secondary)
        case .compare:
            Text("Compare this code on both phones").font(.headline)
            Text("Only continue when both phones show the same code. The transfer is encrypted.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(exchange.code ?? "").font(.system(size:42,weight:.medium,design:.monospaced))
                .accessibilityIdentifier("nearby-comparison-code")
            Button("Codes match") { exchange.decide(true) }.buttonStyle(.borderedProminent).tint(ink)
            Button("Codes do not match",role:.destructive) { exchange.decide(false) }
        case .waiting:
            Text("Waiting for your friend").font(.headline)
            ProgressView()
        case .offer:
            if let offer=exchange.offer {
                Text("\(offer.stickers) stickers · \(offer.pages) pages").font(.title3.weight(.medium))
                Text(ByteCountFormatter.string(fromByteCount:Int64(offer.bytes),countStyle:.file)).font(.caption)
                Button("Accept transfer") { exchange.decide(true) }.buttonStyle(.borderedProminent).tint(ink)
                Button("Decline",role:.destructive) { exchange.decide(false) }
            }
        case .transferring:
            Text("Transferring…").font(.headline)
            ProgressView(value:exchange.progress).tint(tint)
            Text("\(Int(exchange.progress*100))%").font(.caption.monospacedDigit())
        case .review:
            if let staged=exchange.staged {
                Text("Choose where to keep this work").font(.headline)
                let work=staged.manifest
                HStack(spacing:8) {
                    ForEach(Array(work.stickers.prefix(4))) {item in
                        if let data=previews[item.id],let image=UIImage(data:data) {
                            PersonalCutout(image:image,edge:.original,hasShadow:false).frame(width:56,height:56)
                        } else {
                            RoundedRectangle(cornerRadius:12).fill(.secondary.opacity(0.08)).frame(width:56,height:56)
                        }
                    }
                }
                ForEach(Array(work.pages.prefix(5))) { page in
                    Label(page.title ?? "Page",systemImage:"book.closed").font(.subheadline)
                }
                if !work.stickers.isEmpty {
                    Picker("Collection",selection:$collectionID) {
                        Text("Unfiled").tag(UUID?.none)
                        ForEach(store.collections) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                if !work.pages.isEmpty {
                    Picker("Notebook",selection:$bookID) {
                        Text("New notebook").tag(UUID?.none)
                        ForEach(store.books) { Text($0.name).tag(Optional($0.id)) }
                    }
                    if bookID==nil { TextField("Notebook name",text:$bookName).textFieldStyle(.roundedBorder) }
                }
                if exchange.importing {ProgressView("Saving work…").frame(maxWidth:.infinity)}
                Button(exchange.importing ? "Saving…" : "Receive work") {
                    exchange.importWork(store:store,destination:WorkDestination(collectionID:collectionID,bookID:bookID,newBookName:bookName))
                }.buttonStyle(.borderedProminent).tint(ink)
                    .disabled(exchange.importing || (!work.pages.isEmpty && bookID==nil && bookName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
                Button("Decline",role:.destructive) {exchange.decide(false)}.disabled(exchange.importing)
            }
        case .done:
            Text(outgoing == nil ? "Received" : "Your friend received it").font(.title2.weight(.medium))
            Button("Done") { dismiss() }.buttonStyle(.borderedProminent).tint(ink)
        case .failed:
            Text(exchange.receiverSaved ? "Saved here; confirmation interrupted" : "Connection interrupted").font(.headline)
            Button("Retry") { restart() }.buttonStyle(.borderedProminent).tint(ink)
            Button("Close") { dismiss() }
        }
    }

    private func loadPreviews() {
        previewTask?.cancel();previews=[:]
        guard let staged=exchange.staged else{return}
        let manifestID=staged.manifest.id
        let entries=Array(staged.manifest.stickers.prefix(4)).map{($0.id,$0.asset)}
        let directory=staged.directory
        previewTask=Task { @MainActor in
            let worker=Task.detached(priority:.userInitiated) {
                var result:[UUID:Data]=[:]
                for (id,asset) in entries {
                    try Task.checkCancellation()
                    result[id]=try WorkPackageCodec.previewPNG(at:directory.appendingPathComponent(asset))
                }
                return result
            }
            do {
                let result=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                guard !Task.isCancelled,exchange.staged?.manifest.id==manifestID else{return}
                previews=result
            } catch {}
        }
    }
}
