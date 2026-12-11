import Foundation
import ImageIO
import SwiftUI
import PhotosUI
import Photos
import UIKit

/// Unknown EXIF time zones remain unknown. Local wall time is retained as
/// authored, rather than guessing an absolute instant from the import device.
struct DailyPhotoMetadata: Codable, Equatable, Sendable {
    var capturedAt: Date? = nil
    var localTime: String? = nil
    var offset: String? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var place: String? = nil

    private static func wallClockFormatter(_ zone:TimeZone)->DateFormatter {
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.calendar=Calendar(identifier:.gregorian)
        formatter.timeZone=zone
        formatter.isLenient=false
        formatter.dateFormat="yyyy:MM:dd HH:mm:ss"
        return formatter
    }
    static func validLocalTime(_ raw:String)->Bool {
        guard raw.count==19,raw.range(of:#"^\d{4}:\d{2}:\d{2} \d{2}:\d{2}:\d{2}$"#,options:.regularExpression) != nil else {return false}
        let formatter=wallClockFormatter(TimeZone(secondsFromGMT:0)!)
        return formatter.date(from:raw).map{formatter.string(from:$0)==raw} ?? false
    }
    static func validOffset(_ value:String)->Bool {
        guard value.range(of:#"^[+-]\d{2}:\d{2}$"#,options:.regularExpression) != nil,
              let hours=Int(value.dropFirst().prefix(2)),let minutes=Int(value.suffix(2)) else {return false}
        return hours<=14 && minutes<60 && (hours<14 || minutes==0)
    }
    static func camera(at date:Date,zone:TimeZone)->Self {
        let formatter=wallClockFormatter(zone)
        let minutes=zone.secondsFromGMT(for:date)/60
        let offset=String(format:"%@%02d:%02d",minutes<0 ? "-":"+",abs(minutes)/60,abs(minutes)%60)
        return Self(capturedAt:date,localTime:formatter.string(from:date),offset:offset)
    }
    var valid: Bool {
        (capturedAt?.timeIntervalSinceReferenceDate.isFinite ?? true) &&
        (localTime.map(Self.validLocalTime) ?? true) &&
        (offset.map(Self.validOffset) ?? true) &&
        ((latitude == nil) == (longitude == nil)) &&
        (latitude.map { $0.isFinite && (-90...90).contains($0) } ?? true) &&
        (longitude.map { $0.isFinite && (-180...180).contains($0) } ?? true) &&
        (place.map { $0.count <= 150 } ?? true)
    }

    static func read(_ bytes: Data, override: Self? = nil) -> Self {
        var value = Self()
        if let source = CGImageSourceCreateWithData(bytes as CFData, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] {
            let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
            let raw = exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String
            let zone = exif?["OffsetTimeOriginal"] as? String
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
            if let raw, formatter.date(from: raw).map({ formatter.string(from: $0) == raw }) == true {
                value.localTime = raw
                if let zone, Self.validOffset(zone) {
                    formatter.dateFormat = "yyyy:MM:dd HH:mm:ssXXXXX"
                    if let instant = formatter.date(from: raw + zone) {
                        value.offset = zone; value.capturedAt = instant
                    }
                }
            }
            let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any]
            if let lat = (gps?[kCGImagePropertyGPSLatitude as String] as? NSNumber)?.doubleValue,
               let lon = (gps?[kCGImagePropertyGPSLongitude as String] as? NSNumber)?.doubleValue,
               let latRef = gps?[kCGImagePropertyGPSLatitudeRef as String] as? String,
               let lonRef = gps?[kCGImagePropertyGPSLongitudeRef as String] as? String,
               ["N","S"].contains(latRef), ["E","W"].contains(lonRef), (0...90).contains(lat), (0...180).contains(lon) {
                value.latitude = latRef == "S" ? -lat : lat
                value.longitude = lonRef == "W" ? -lon : lon
            }
        }
        if let override, override.valid {
            value.capturedAt = override.capturedAt ?? value.capturedAt
            if let localTime=override.localTime {
                value.localTime=localTime;value.offset=override.offset
            }
            if let lat = override.latitude, let lon = override.longitude { value.latitude = lat; value.longitude = lon }
            value.place = override.place
        }
        return value.valid ? value : Self()
    }

    func label(recorded: Date, day: String, time: Bool, location: Bool) -> String {
        var parts: [String] = []
        if time {
            if let localTime {
                let datePart = localTime.prefix(10).replacingOccurrences(of: ":", with: "-")
                let clock = String(localTime.dropFirst(11).prefix(5))
                parts.append(datePart == day ? clock : datePart + " " + clock)
            } else {
                let date = capturedAt ?? recorded
                let clock = date.formatted(.dateTime.hour().minute().locale(MomentL10n.locale))
                let stamp = PersonalDay.key(date) == day ? clock : PersonalDay.label(PersonalDay.key(date)) + " " + clock
                parts.append(capturedAt == nil ? MomentL10n.text("Recorded") + " " + stamp : stamp)
            }
        }
        if location, let place, !place.isEmpty { parts.append(place) }
        return parts.joined(separator: " · ")
    }
}

/// Track source indices, not rendered sticker counts: one source can yield
/// multiple stickers or no separate foreground. Retry only unfinished sources.
struct DailyBatchRecovery {
    private(set) var failed=Set<Int>()
    private(set) var empty=Set<Int>()
    mutating func didFail(_ index:Int) {failed.insert(index);empty.remove(index)}
    mutating func foundNoSubject(_ index:Int) {if !failed.contains(index) {empty.insert(index)}}
    var retryIndices:[Int] {failed.union(empty).sorted()}
}

@MainActor
struct DailyCaptureDraft: Identifiable {
    let id = UUID()
    let day: String
    var items: [PhotosPickerItem] = []
    var cameraData: Data? = nil
    var capturedAt: Date? = nil
    var cameraMetadata:DailyPhotoMetadata?=nil
    var count: Int { cameraData == nil ? items.count : 1 }
    func retryDraft(indices:[Int])->DailyCaptureDraft? {
        let requested=Array(Set(indices)).sorted().filter{(0..<count).contains($0)}
        guard !requested.isEmpty else {return nil}
        if let cameraData {
            return DailyCaptureDraft(day:day,cameraData:cameraData,capturedAt:capturedAt,cameraMetadata:cameraMetadata)
        }
        return DailyCaptureDraft(day:day,items:requested.map{items[$0]})
    }
    func data(at index: Int) async throws -> Data {
        if let cameraData, index == 0 { return cameraData }
        guard items.indices.contains(index), let data = try await items[index].loadTransferable(type: Data.self) else {
            throw PersonalStorageError.invalid
        }
        return data
    }
    func metadata(at index: Int) -> DailyPhotoMetadata? {
        if let cameraMetadata {return cameraMetadata}
        if let capturedAt { return DailyPhotoMetadata(capturedAt: capturedAt) }
        guard items.indices.contains(index), let identifier = items[index].itemIdentifier,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        return DailyPhotoMetadata(capturedAt: asset.creationDate,
            latitude: asset.location?.coordinate.latitude, longitude: asset.location?.coordinate.longitude)
    }
}

// Pure ordering also lets the native test suite cover first/last and empty
// batches without requiring Photos authorization.
enum DailyPreviewWindow {
    static func indices(count:Int,selected:Int)->[Int] {
        guard count>0,selected>=0,selected<count else {return []}
        var indices=[selected]
        if selected>0 {indices.append(selected-1)}
        if selected<count-1 {indices.append(selected+1)}
        return indices
    }
}

/// The preview owns a disk-backed, immutable Vision result. The import task
/// retains it until its transaction completes, even after the preview closes.
final class DailyPreparedPhoto {
    let directory:URL
    let source:JournalBatchSource
    private init(directory:URL,source:JournalBatchSource) {
        self.directory=directory;self.source=source
    }
    deinit {try? FileManager.default.removeItem(at:directory)}
    static func prepareManual(_ data:Data,points:[CGPoint]) async throws -> DailyPreparedPhoto {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("MomentsDailyPreview-"+UUID().uuidString,isDirectory:true)
        do {
            let source=try await JournalSubjectLiftService.extractManual(data,points:points,into:directory)
            try Task.checkCancellation()
            return DailyPreparedPhoto(directory:directory,source:source)
        } catch {
            try? FileManager.default.removeItem(at:directory);throw error
        }
    }
    static func prepare(_ data:Data) async throws -> DailyPreparedPhoto? {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("MomentsDailyPreview-"+UUID().uuidString,isDirectory:true)
        do {
            guard let source=try await JournalSubjectLiftService.extractAll(data,into:directory,filterFragments:true) else {
                try? FileManager.default.removeItem(at:directory);return nil
            }
            try Task.checkCancellation()
            return DailyPreparedPhoto(directory:directory,source:source)
        } catch {
            try? FileManager.default.removeItem(at:directory)
            throw error
        }
    }
}

@MainActor
struct DailyCapturePreview: View {
    let draft: DailyCaptureDraft
    let ink: Color
    let paper: Color
    let message: String?
    @Binding var selectedIndex:Int
    let busy:Bool
    let progress:String
    let cancel: () -> Void
    let add: (DailyPreparedPhoto?) -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var prepared:DailyPreparedPhoto?
    @State private var recognitionFinished=false
    @State private var recognitionEmpty=false
    @State private var manual=false
    @State private var contour:[CGPoint]=[]
    @State private var tracing=false
    @State private var contourSession=UUID()
    @State private var manualPreparing=false
    @State private var manualError=false
    @State private var manualTask:Task<Void,Never>?
    @State private var previews: [Int: UIImage] = [:]
    @State private var attempted = Set<Int>()
    @State private var previewDraftID:UUID?
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(MomentL10n.text("Cancel")) {
                    if manual {
                        interruptManual();manual=false;contour=[];manualError=false
                    } else {cancel()}
                }.frame(minHeight:44).accessibilityIdentifier("daily-capture-cancel")
                Spacer()
                Text("\(draft.count)").font(.caption.monospacedDigit())
            }
            TabView(selection:$selectedIndex) {
                ForEach(0..<draft.count, id: \.self) { i in
                    GeometryReader { g in
                        if previewDraftID == draft.id,let image = previews[i] {
                            let rect=DailyFlightGeometry.fit(image.size,in:g.frame(in:.global))
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(width:g.size.width,height:g.size.height)
                                .preference(key:DailyPhotoFrames.self,value:[i:rect])
                                .overlay {
                                    if manual && i==0 {
                                        let local=DailyFlightGeometry.fit(image.size,in:CGRect(origin:.zero,size:g.size))
                                        ZStack {
                                            Path {path in
                                                for (index,p) in contour.enumerated() {
                                                    let pt=CGPoint(x:local.minX+p.x*local.width,y:local.minY+p.y*local.height)
                                                    if index==0 {path.move(to:pt)} else {path.addLine(to:pt)}
                                                }
                                                if contour.count>2 {path.closeSubpath()}
                                            }.stroke(.white,lineWidth:3).shadow(color:.black.opacity(0.8),radius:1)
                                            Color.clear.contentShape(Rectangle())
                                                .gesture(DragGesture(minimumDistance:0).onChanged {value in
                                                    guard !manualPreparing,local.width>0,local.height>0 else {return}
                                                    if !tracing {contour=[];tracing=true}
                                                    let p=CGPoint(x:min(1,max(0,(value.location.x-local.minX)/local.width)),
                                                                  y:min(1,max(0,(value.location.y-local.minY)/local.height)))
                                                    if contour.count<1024,contour.last.map({hypot($0.x-p.x,$0.y-p.y)>0.002}) ?? true {
                                                        contour.append(p);manualError=false
                                                    }
                                                }.onEnded {_ in tracing=false})
                                        }.accessibilityLabel(MomentL10n.text("Trace around the subject."))
                                    }
                                }
                        } else if previewDraftID == draft.id && attempted.contains(i) {
                            VStack(spacing:10) {
                                Image(systemName:"photo").font(.system(size:24,weight:.light))
                                Text(MomentL10n.text("Could not open photo.")).font(.caption)
                            }.foregroundStyle(ink.opacity(0.6))
                                .frame(maxWidth:.infinity,maxHeight:.infinity)
                        } else {
                            ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
                        }
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: draft.count > 1 ? .automatic : .never))
            .allowsHitTesting(!busy)
            HStack {
                if busy {ProgressView().tint(ink);Text(progress).font(.caption)}
                else if manualPreparing {ProgressView().tint(ink);Text(MomentL10n.text("Adding stickers…")).font(.caption)}
                else if manual {Text(MomentL10n.text(manualError ? "Trace a smaller closed contour and try again.":"Trace around the subject.")).font(.caption).multilineTextAlignment(.center)}
                else if let message {Text(message).font(.caption).multilineTextAlignment(.center)}
                else if draft.count==1 && !recognitionFinished && previews[0] != nil {
                    ProgressView().tint(ink);Text(MomentL10n.text("Finding subjects…")).font(.caption)
                } else if draft.count==1 && recognitionEmpty {
                    Text(MomentL10n.text("No separate subjects found.")).font(.caption)
                }
            }.frame(height:36)
            if manual {
                Button(MomentL10n.text("Redraw")) {contour=[];manualError=false}
                    .font(.caption).frame(minHeight:44).disabled(manualPreparing)
            } else if draft.count==1 && recognitionFinished && prepared==nil && previews[0] != nil {
                Button(MomentL10n.text("Manual cutout")) {manual=true;contour=[];manualError=false}
                    .font(.caption).frame(minHeight:44).disabled(busy)
                    .accessibilityIdentifier("daily-capture-manual")
            }
            Button {
                if manual {commitContour()} else {add(prepared)}
            } label:{
                Text(MomentL10n.text(manual ? "Add selected sticker":"Add all stickers"))
                    .font(.callout.weight(.medium)).frame(maxWidth:.infinity,minHeight:48)
                    .foregroundStyle(paper).background(ink,in:RoundedRectangle(cornerRadius:16))
            }.buttonStyle(.plain).disabled(scenePhase != .active || busy || previewDraftID != draft.id || !attempted.contains(selectedIndex) || (draft.count==1 && !recognitionFinished) || manualPreparing || (manual && JournalManualContour.bounds(contour)==nil))
                .accessibilityIdentifier("daily-capture-add")
        }.padding(20).background(paper).foregroundStyle(ink)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .task(id:draft.id.uuidString+":"+String(selectedIndex)+":"+String(scenePhase == .active)) {
                guard !Task.isCancelled,scenePhase == .active else {return}
                let index=selectedIndex
                let session=draft.id
                let window=DailyPreviewWindow.indices(count:draft.count,selected:index)
                if previewDraftID != session {
                    interruptManual();manual=false;contour=[];manualError=false
                    previews=[:];attempted=[];prepared=nil;recognitionFinished=false;recognitionEmpty=false;previewDraftID=session
                }
                let retained=Set(window)
                previews=previews.filter{retained.contains($0.key)}
                attempted.formIntersection(retained)
                // Load the current photo first and retain at most its two
                // neighbours. The actual import reads original bytes separately.
                for i in window where !attempted.contains(i) || (draft.count==1 && !recognitionFinished) {
                    guard !Task.isCancelled,previewDraftID==session,selectedIndex==index else {return}
                    let data=try? await draft.data(at:i)
                    guard !Task.isCancelled,previewDraftID==session,selectedIndex==index else {return}
                    if let data,let image=PersonalStore.previewImage(data) {previews[i]=image}
                    attempted.insert(i)
                    if draft.count==1 {
                        if let data,previews[i] != nil {
                            do {
                                let result=try await DailyPreparedPhoto.prepare(data)
                                guard !Task.isCancelled,previewDraftID==session else {return}
                                prepared=result;recognitionEmpty=result==nil
                            } catch {
                                guard !Task.isCancelled,previewDraftID==session else {return}
                                prepared=nil
                            }
                        }
                        recognitionFinished=true
                    }
                }
            }
            .onChange(of:scenePhase) {_,phase in
                if phase != .active {interruptManual()}
            }
            .onDisappear {interruptManual()}
    }

    private func interruptManual() {
        manualTask?.cancel();manualTask=nil;contourSession=UUID()
        manualPreparing=false;tracing=false
    }

    private func commitContour() {
        guard scenePhase == .active,manual,!manualPreparing,JournalManualContour.bounds(contour) != nil else {return}
        let points=contour,session=UUID()
        contourSession=session;manualPreparing=true;manualError=false
        manualTask=Task { @MainActor in
            defer {if contourSession==session {manualPreparing=false;manualTask=nil}}
            do {
                let data=try await draft.data(at:0)
                let result=try await DailyPreparedPhoto.prepareManual(data,points:points)
                guard !Task.isCancelled,contourSession==session,scenePhase == .active else {return}
                prepared=result;manual=false;recognitionEmpty=false;contour=[]
                add(result)
            } catch {
                guard !Task.isCancelled,contourSession==session else {return}
                manualError=true
            }
        }
    }
}

// Serialize exact full-resolution scans so adjacent lazy boards cannot
// concurrently allocate several full-size RGBA buffers.
actor DailyAlphaWorker {
    static let shared=DailyAlphaWorker()
    func scan(_ url:URL) throws -> KitStickerVisibleGeometry {
        try Task.checkCancellation()
        return try autoreleasepool {try JournalStickerAlpha.analyze(url)}
    }
}

@MainActor
struct DailyStickerImage: View {
    let store: PersonalStore
    let record: DailyStickerRecord
    var tier:JournalPreviewTier = .small
    var trim:TemplateStickerTrim?=nil
    var body: some View {
        CollectionStickerArtwork(store:store,id:record.asset,tier:tier,trim:trim)
    }
}

@MainActor
struct DailyStickerTile: View {
    let store: PersonalStore
    let record: DailyStickerRecord
    let showTime: Bool
    let showPlace: Bool
    let height: CGFloat
    var smartAspect:CGFloat?=nil
    var trim:TemplateStickerTrim?=nil
    var selected=false
    var body: some View {
        let caption=record.metadata.label(recorded:record.recorded,day:record.day,time:showTime,location:showPlace)
        VStack(spacing:5) {
            StickerGridArtwork(store:store,asset:record.asset,tier:height>=115 ? .medium:.small,trim:trim,selected:selected,aspect:smartAspect ?? 1)
                .background {GeometryReader {g in Color.clear.preference(key:DailyTargetFrames.self,value:[record.id:g.frame(in:.global)])}}
            if !caption.isEmpty {
                Text(caption).font(.custom("AvenirNext-Regular",size:10,relativeTo:.caption2))
                    .monospacedDigit().foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    .accessibilityLabel(caption)
            }
        }
    }
}

/// Disable only the horizontal pager's native pan. SwiftUI scrollDisabled
/// propagates down to the vertical collection and blocks sweep auto-scroll.
private struct DailyPagingLock:UIViewRepresentable {
    let locked:Bool
    let back:()->Void
    final class Probe:UIView {
        weak var coordinator:Coordinator?
        override func didMoveToWindow() {super.didMoveToWindow();coordinator?.update(self)}
        override func layoutSubviews() {super.layoutSubviews();coordinator?.update(self)}
    }
    @MainActor final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        var locked=false
        var back:()->Void={}
        weak var pager:UIScrollView?
        private var original=true
        private var edge:UIScreenEdgePanGestureRecognizer?
        func restore() {
            if let pager {
                pager.panGestureRecognizer.isEnabled=original
                if let edge {pager.removeGestureRecognizer(edge)}
            }
            edge=nil;pager=nil
        }
        func update(_ view:UIView) {
            guard view.window != nil else {restore();return}
            var ancestor=view.superview
            while let current=ancestor,!(current is UIScrollView) {ancestor=current.superview}
            guard let target=ancestor as? UIScrollView else {restore();return}
            if pager !== target {
                restore();pager=target;original=target.panGestureRecognizer.isEnabled
                let gesture=UIScreenEdgePanGestureRecognizer(target:self,action:#selector(edgeChanged(_:)))
                gesture.edges = .left
                gesture.delegate=self
                target.addGestureRecognizer(gesture)
                // Edge return wins over the day pager, without disabling
                // vertical content scrolling or ordinary native paging.
                target.panGestureRecognizer.require(toFail:gesture)
                edge=gesture
            }
            let enabled=original && !locked
            if target.panGestureRecognizer.isEnabled != enabled {target.panGestureRecognizer.isEnabled=enabled}
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
            guard let edge=gestureRecognizer as? UIScreenEdgePanGestureRecognizer,let pager else {return false}
            let velocity=edge.velocity(in:pager)
            return velocity.x>0 && velocity.x>abs(velocity.y)*1.35
        }
        @objc private func edgeChanged(_ gesture:UIScreenEdgePanGestureRecognizer) {
            guard gesture.state == .ended,let pager else {return}
            let translation=gesture.translation(in:pager),velocity=gesture.velocity(in:pager)
            let width=pager.bounds.width
            let progress=JournalMotion.edgeProgress(startX:0,translation:CGSize(width:translation.x,height:translation.y),width:width)
            if JournalMotion.shouldCompleteBack(progress:progress,projected:translation.x+velocity.x*0.14,width:width) {back()}
        }
    }
    func makeCoordinator()->Coordinator {Coordinator()}
    func makeUIView(context:Context)->Probe {
        let probe=Probe();probe.isUserInteractionEnabled=false;probe.coordinator=context.coordinator
        return probe
    }
    func updateUIView(_ view:Probe,context:Context) {
        context.coordinator.locked=locked;context.coordinator.back=back;context.coordinator.update(view)
    }
    static func dismantleUIView(_ view:Probe,coordinator:Coordinator) {coordinator.restore()}
}

/// Keep a bounded native paging window around the selected date. Refresh
/// both ends so historical visits can page toward today as well as the past.
enum DailyPageWindow {
    static func keys(around day:String,today:String)->[String] {
        guard day<=today,let date=PersonalDay.date(day) else {return []}
        return (-180...180).compactMap {
            PersonalDay.calendar.date(byAdding:.day,value:$0,to:date).map(PersonalDay.key)
        }.filter{$0<=today}
    }
    static func needsRefresh(_ keys:[String],day:String,today:String)->Bool {
        guard let index=keys.firstIndex(of:day),let last=keys.last else {return true}
        return index<7 || (last<today && keys.count-index<=7)
    }
}

/// Keep the visible sticker closest to the pinch midpoint when reflowing columns.
enum DailyGridFocus {
    static func target(point:CGPoint, frames:[UUID:CGRect], viewport:CGRect) -> (id:UUID, fraction:CGFloat)? {
        guard viewport.width>0,viewport.height>0,viewport.contains(point) else {return nil}
        let candidates=frames.filter { _,frame in
            !frame.isEmpty && !frame.isInfinite && !frame.isNull &&
            frame.intersects(viewport)
        }
        func distance(_ frame:CGRect)->CGFloat {
            let dx=frame.midX-point.x,dy=frame.midY-point.y
            return dx*dx+dy*dy
        }
        let nearest=candidates.min { lhs,rhs in
            let l=distance(lhs.value),r=distance(rhs.value)
            return l==r ? lhs.key.uuidString<rhs.key.uuidString : l<r
        }
        guard let nearest else {return nil}
        return (nearest.key,min(1,max(0,(point.y-viewport.minY)/viewport.height)))
    }
}

private struct DailyGridBounds:PreferenceKey {
    static let defaultValue:[String:CGRect]=[:]
    static func reduce(value:inout [String:CGRect],nextValue:()->[String:CGRect]) {
        value.merge(nextValue(),uniquingKeysWith:{_,new in new})
    }
}

@MainActor
struct DailyCollectionBrowser: View {
    @ObservedObject var store: PersonalStore
    @Binding var day: String
    @Binding var selected: Set<UUID>
    @Binding var showTime: Bool
    @Binding var showPlace: Bool
    @Binding var smart: Bool
    let landingIDs:Set<UUID>
    let ink: Color
    let paper: Color
    let close: () -> Void
    let add: () -> Void
    let generate: () -> Void
    let generateInBook: () -> Void
    let remove: () -> Void
    let representative:(UUID)->Void
    let share:([String])->Void
    let outline:([String],Set<UUID>)->Void
    let open: (DailyStickerRecord) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var days: [String] = []
    @State private var position: String?
    @State private var selecting = false
    @AppStorage("momentsStickerColumns") private var gridColumns = 4
    @GestureState private var gridMagnification:CGFloat = 1
    @GestureState private var gridAnchor:UnitPoint = .center
    @State private var gridBounds:[String:CGRect]=[:]
    @State private var densityFrames:[UUID:CGRect]=[:]
    @State private var densityViewport:CGRect = .zero
    @State private var placeEditingID:UUID?
    @State private var placeName=""
    @State private var placeError:String?
    @State private var sweep=StickerSweepController()
    @State private var dailyTouches=InteractionTouchGate()
    @State private var densitySettling=false
    @State private var densityToken=UUID()
    @Environment(\.scenePhase) private var scenePhase
    private var sweepSelection:Binding<Set<String>> {
        Binding(get:{Set(selected.map(\.uuidString))},set:{values in
            let valid=Set(store.dailyRecords(day).map(\.id))
            selected=Set(values.compactMap{UUID(uuidString:$0)}).intersection(valid)
        })
    }

    private var selectedAssets:[String] {
        Set(store.dailyRecords(day).filter{selected.contains($0.id)}.map(\.asset)).sorted()
    }
    private var selectedLibraryAssets:Set<String> {
        Set(selectedAssets.filter{store.notebook.stickers[$0] != nil})
    }

    private var week: [String] {
        let date = PersonalDay.date(day) ?? .now
        var calendar = PersonalDay.calendar
        calendar.firstWeekday = 1
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start).map(PersonalDay.key) }
    }
    private func updateRange() {
        let today=PersonalDay.today
        guard DailyPageWindow.needsRefresh(days,day:day,today:today) else {return}
        days=DailyPageWindow.keys(around:day,today:today)
    }
    private func change(_ next: String) {
        guard !selecting,!dailyTouches.blocked,!densitySettling,next <= PersonalDay.today, next != day else { return }
        selected.removeAll()
        if !days.contains(next) {
            // A distant jump must establish the target before asking the
            // native pager to scroll. Adjacent/weekly moves stay in-place.
            var tx=Transaction(animation:nil);tx.disablesAnimations=true
            withTransaction(tx) {days=DailyPageWindow.keys(around:next,today:PersonalDay.today);day=next;position=next}
        } else {
            withAnimation(reduced ? nil : .easeOut(duration:0.26)) {position=next;day=next}
        }
    }
    private func recordButton(_ record:DailyStickerRecord,height:CGFloat,smartAspect:CGFloat?=nil,trim:TemplateStickerTrim?=nil)->some View {
        Button {
            guard record.day==day,!dailyTouches.blocked,!densitySettling else {return}
            if selecting {
                guard !sweep.suppressTap else {return}
                if selected.contains(record.id) {selected.remove(record.id)} else {selected.insert(record.id)}
            } else {open(record)}
        } label:{
            DailyStickerTile(store:store,record:record,showTime:showTime,showPlace:showPlace,height:height,smartAspect:smartAspect,trim:trim,selected:selecting && selected.contains(record.id))
                .frame(maxWidth:.infinity)
                .opacity(landingIDs.contains(record.id) ? 0:1)
        }.buttonStyle(.plain).id(record.id)
            .background {if selecting && record.day==day {StickerSweepFrame(id:record.id.uuidString)}}
            .accessibilityIdentifier("daily-record-"+record.id.uuidString)
            .accessibilityAddTraits(selected.contains(record.id) ? .isSelected : [])
            .onLongPressGesture {guard record.day==day else {return};selecting=true;selected.insert(record.id)}
    }
    private func finishGridPinch(_ value:MagnifyGesture.Value,columns:Int,records:[DailyStickerRecord],key:String,proxy:ScrollViewProxy) {
        guard !selecting,key==day else {return}
        let next=min(6,max(2,Int((CGFloat(columns)/max(0.5,value.magnification)).rounded())))
        guard next != columns else {return}
        let focus=gridBounds[key].flatMap { bounds in
            let point=CGPoint(x:bounds.minX+bounds.width*value.startAnchor.x,
                y:bounds.minY+bounds.height*value.startAnchor.y)
            let ids=Set(records.map(\.id))
            return DailyGridFocus.target(point:point,frames:densityFrames.filter{ids.contains($0.key)},viewport:densityViewport)
        }
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction) {gridColumns=next}
        if let focus {
            Task { @MainActor in
                await Task.yield()
                guard key==day,gridColumns==next,!selecting else {return}
                withTransaction(transaction) {
                    proxy.scrollTo(focus.id,anchor:UnitPoint(x:0.5,y:focus.fraction))
                }
            }
        }
    }

    private func densityGrid(records:[DailyStickerRecord],key:String,proxy:ScrollViewProxy)->some View {
        let columns=StickerCollectionDensity.clamp(gridColumns)
        return LazyVGrid(columns:StickerGridMetrics.columns(columns),spacing:StickerGridMetrics.rowGap) {
            ForEach(records){record in
                recordButton(record,height:CGFloat(320 / columns))
                    .journalScrollReveal(enabled:!reduced && !selecting && key==day && gridMagnification==1)
            }
        }.padding(.horizontal,StickerGridMetrics.inset).padding(.vertical,13)
            .background {
                GeometryReader {geometry in
                    Color.clear.preference(key:DailyGridBounds.self,value:[key:geometry.frame(in:.global)])
                }.allowsHitTesting(false)
            }
            .scaleEffect(key==day ? gridMagnification:1,anchor:gridAnchor)
            .simultaneousGesture(MagnifyGesture()
                .updating($gridAnchor) { value,state,_ in
                    if !selecting && key==day {state=value.startAnchor}
                }
                .updating($gridMagnification) { value,state,_ in
                    if !selecting && key==day {state=min(1.15,max(0.85,value.magnification))}
                }
                .onEnded {value in
                    finishGridPinch(value,columns:columns,records:records,key:key,proxy:proxy)
                })
            .background {
                if selecting && key==day {
                    StickerSweepProbe(controller:sweep,selection:sweepSelection,enabled:!densitySettling,reservedLeadingEdge:24)
                }
            }
    }

    private func shift(_ delta: Int) {
        guard let date = PersonalDay.date(day),
              let next = PersonalDay.calendar.date(byAdding: .day, value: delta, to: date) else { return }
        change(min(PersonalDay.key(next),PersonalDay.today))
    }
    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Button(action:close) { Image(systemName:"chevron.left").frame(width:44,height:44) }
                    .accessibilityLabel("Back").accessibilityIdentifier("daily-back")
                Spacer()
                Text((PersonalDay.date(day) ?? .now).formatted(.dateTime.month(.abbreviated).year().locale(MomentL10n.locale)))
                    .font(.caption)
                Spacer()
                Menu {
                    Toggle(MomentL10n.text("Time stamp"),isOn:$showTime)
                    Toggle(MomentL10n.text("Place stamp"),isOn:$showPlace)
                    if !store.books.isEmpty {
                        Button(MomentL10n.text("New page in a notebook"),action:generateInBook)
                            .disabled(store.dailyRecords(day).isEmpty || (selecting && selected.isEmpty))
                    }
                    Button(MomentL10n.text(selecting ? "Cancel" : "Select")) {sweep.abandon();selecting.toggle();selected.removeAll()}
                    if selecting {
                        Button(MomentL10n.text("Select all")) { selected = Set(store.dailyRecords(day).map(\.id)) }
                        if selected.count==1,let id=selected.first {
                            Button(MomentL10n.text("Use in calendar")) {representative(id)}
                            Button(MomentL10n.text("Edit place")) {
                                placeName=store.dailyRecords(day).first{$0.id==id}?.metadata.place ?? ""
                                placeEditingID=id
                            }
                        }
                        Button(MomentL10n.text("Outline")) {outline(selectedAssets,selected)}.disabled(selectedAssets.isEmpty)
                            .accessibilityIdentifier("daily-outline-selected")
                        Button(MomentL10n.text("Share images")) {share(selectedAssets)}.disabled(selectedAssets.isEmpty)
                        Menu(MomentL10n.text("Move to collection")) {
                            Button(MomentL10n.text("Default")) {
                                do {try store.assignCollection(selectedLibraryAssets,to:nil)}
                                catch {placeError=error.localizedDescription}
                            }
                            ForEach(store.collections) { group in
                                Button(group.name) {
                                    do {try store.assignCollection(selectedLibraryAssets,to:group.id)}
                                    catch {placeError=error.localizedDescription}
                                }
                            }
                        }.disabled(selectedLibraryAssets.isEmpty || selectedLibraryAssets.count != selectedAssets.count)
                        Button(MomentL10n.text("Remove"),role:.destructive,action:remove).disabled(selected.isEmpty)
                    }
                } label: { Image(systemName:"ellipsis").frame(width:44,height:44) }
            }.buttonStyle(.plain).padding(.horizontal,8)
            HStack(spacing:0) {
                Button { shift(-7) } label: { Image(systemName:"chevron.left").font(.caption).frame(width:44,height:44) }
                    .accessibilityLabel(MomentL10n.text("Previous week"))
                ForEach(week,id:\.self) { key in
                    Button { change(key) } label: {
                        VStack(spacing:3) {
                            Text((PersonalDay.date(key) ?? .now).formatted(.dateTime.weekday(.narrow).locale(MomentL10n.locale)))
                                .font(.caption2).foregroundStyle(.secondary)
                            Text(String(Int(key.suffix(2)) ?? 0)).font(.caption)
                                .frame(minWidth:26,minHeight:26)
                                .background(key == day ? ink.opacity(0.12) : .clear,in:Circle())
                        }.frame(maxWidth:.infinity,minHeight:44)
                    }.disabled(key > PersonalDay.today)
                        .accessibilityAddTraits(key == day ? .isSelected : [])
                        .accessibilityIdentifier("daily-date-"+key)
                }
                Button { shift(7) } label: { Image(systemName:"chevron.right").font(.caption).frame(width:44,height:44) }
                    .accessibilityLabel(MomentL10n.text("Next week")).disabled(day == PersonalDay.today)
            }.buttonStyle(.plain).padding(.horizontal,8).disabled(selecting)
            .simultaneousGesture(DragGesture(minimumDistance:28).onEnded {v in
                guard !selecting,abs(v.translation.width)>abs(v.translation.height)*1.5 else {return}
                shift(v.translation.width<0 ? 7:-7)
            })
            ScrollView(.horizontal) {
                LazyHStack(spacing:0) {
                    ForEach(days,id:\.self) { key in
                        ScrollViewReader {proxy in
                        ScrollView {
                            let records = store.dailyRecords(key)
                            if records.isEmpty {
                                Button(action:add) {
                                    Image(systemName:"plus").font(.system(size:24,weight:.light))
                                        .foregroundStyle(ink.opacity(0.45)).frame(maxWidth:.infinity,minHeight:220)
                                }.buttonStyle(.plain).accessibilityIdentifier("daily-collection-empty")
                            } else {
                                densityGrid(records:records,key:key,proxy:proxy)
                            }
                        }.coordinateSpace(name:StickerSweepFrame.space)
                        .background {
                            if key==day {
                                InteractionTouchProbe(gate:dailyTouches,enabled:true,begin:{ _ in
                                    if let restored=sweep.cancel() {sweepSelection.wrappedValue=restored}
                                    densityToken=UUID();densitySettling=true
                                },changed:{ _,_ in },ended:{ _,_,_ in
                                    let token=UUID();densityToken=token
                                    Task { @MainActor in
                                        try? await Task.sleep(for:.milliseconds(reduced ? 0:280))
                                        guard densityToken==token else{return}
                                        densitySettling=false
                                    }
                                })
                            }
                        }
                        .onPreferenceChange(StickerSweepFrames.self) {frames in
                            if key==day,selecting,let changed=sweep.updateFrames(frames) {sweepSelection.wrappedValue=changed}
                        }
                        .onAppear {
                            if key==day,let first=store.dailyRecords(key).first(where:{landingIDs.contains($0.id)}) {
                                proxy.scrollTo(first.id,anchor:.top)
                            }
                        }.onChange(of:landingIDs) {_,ids in
                            if key==day,let first=store.dailyRecords(key).first(where:{ids.contains($0.id)}) {
                                proxy.scrollTo(first.id,anchor:.top)
                            }
                        }
                        }.containerRelativeFrame(.horizontal)
                            .journalPageScrollMotion(enabled:!reduced && !selecting)
                            .id(key)
                    }
                }.scrollTargetLayout().background {DailyPagingLock(locked:selecting || densitySettling,back:close)}
            }.scrollIndicators(.hidden).scrollTargetBehavior(.paging).scrollPosition(id:$position)
            .background {
                GeometryReader {g in
                    Color.clear.preference(key:DailyCollectionViewport.self,value:g.frame(in:.global))
                }.allowsHitTesting(false)
            }
            .onPreferenceChange(DailyGridBounds.self) {gridBounds=$0}
            .onPreferenceChange(DailyTargetFrames.self) {densityFrames=$0}
            .onPreferenceChange(DailyCollectionViewport.self) {densityViewport=$0}
            // Preserve vertical access to long collections during selection.
            // Swiping days commits a new scope; it cannot silently retain
            // IDs selected on the previous day.
            .onAppear {updateRange();position=day}
            .onChange(of:scenePhase) {_,phase in
                if phase != .active,let baseline=sweep.cancel() {sweepSelection.wrappedValue=baseline}
                if phase == .active {updateRange()}
            }
            .onDisappear {sweep.abandon();densityToken=UUID();densitySettling=false}
            .onChange(of:position) { _, value in
                if let value,value != day {
                    if selecting || densitySettling {position=day;return}
                    day=value;selected.removeAll()
                }
            }
            .onChange(of:day) { _, value in
                sweep.abandon();selected.removeAll();selecting=false
                if position != value {
                    if !days.contains(value) {updateRange()}
                    position=value
                }
            }
            .task(id:day) {
                // Do not rebuild a LazyHStack while its native pager is
                // settling. Recenter the bounded date window after arrival.
                let arrived=day
                if !reduced {try? await Task.sleep(for:.milliseconds(360))}
                guard !Task.isCancelled,day==arrived,position==arrived,
                      DailyPageWindow.needsRefresh(days,day:arrived,today:PersonalDay.today) else {return}
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                withTransaction(tx) {updateRange();position=arrived}
            }
            HStack {
                Button(action:add) { Image(systemName:"plus").frame(width:44,height:44) }
                    .accessibilityLabel(MomentL10n.text("Add stickers"))
                Spacer()
                if !store.dailyRecords(day).isEmpty {
                    Button(action:generate) {
                        Text(MomentL10n.text("Generate journal"))
                            .font(.caption).padding(.horizontal,10).padding(.vertical,6)
                            .overlay {Capsule().strokeBorder(ink.opacity(0.20),lineWidth:1)}
                            .frame(minHeight:44)
                    }.disabled(selecting && selected.isEmpty)
                        .accessibilityIdentifier("daily-generate")
                }
                Spacer()
                Text("\(day.suffix(5).replacingOccurrences(of:"-",with:".")) · \(store.dailyRecords(day).count)")
                    .font(.custom("AvenirNext-Regular",size:11)).monospacedDigit()
                    .accessibilityIdentifier("daily-record-count")
            }.buttonStyle(.plain).padding(.horizontal,12)
        }.foregroundStyle(ink).background(paper)
        .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { value in
            guard value.startLocation.x<=22,value.translation.width>0,
                  value.translation.width>abs(value.translation.height)*1.5 else {return}
            let width=max(densityViewport.width,1)
            let progress=JournalMotion.edgeProgress(startX:0,translation:value.translation,width:width)
            if JournalMotion.shouldCompleteBack(progress:progress,projected:value.predictedEndTranslation.width,width:width) {close()}
        })
        .alert(MomentL10n.text("Edit place"),isPresented:Binding(get:{placeEditingID != nil},set:{if !$0 {placeEditingID=nil}})) {
            TextField(MomentL10n.text("Place stamp"),text:$placeName)
            Button(MomentL10n.text("Save")) {
                if let id=placeEditingID {
                    do {try store.setDailyPlace(id,name:placeName)}
                    catch {placeError=error.localizedDescription}
                }
                placeEditingID=nil
            }
            Button(MomentL10n.text("Remove location"),role:.destructive) {
                if let id=placeEditingID {
                    do {try store.setDailyPlace(id,name:"",removeLocation:true)}
                    catch {placeError=error.localizedDescription}
                }
                placeEditingID=nil
            }
            Button(MomentL10n.text("Cancel"),role:.cancel){placeEditingID=nil}
        }
        .alert(MomentL10n.text("Error"),isPresented:Binding(get:{placeError != nil},set:{if !$0 {placeError=nil}})) {
            Button("OK",role:.cancel){placeError=nil}
        } message:{Text(placeError ?? "")}
    }
}

// SwiftUI measures each real caption/artwork stack at its candidate width.
// Geometry is a pure, bounded calculation, never persisted or allowed to
// rewrite the user's daily records.
struct DailyBoardPlan {
    let frames:[CGRect]
    let height:CGFloat
    let fixed:Bool
}
enum DailyBoardPlanner {
    static func safeAspect(_ aspect:Double)->CGFloat {
        CGFloat(aspect.isFinite ? min(1.65,max(0.68,aspect)):1)
    }
    static func boards<T>(_ items:[T])->[[T]] {
        guard !items.isEmpty else {return []}
        let count=(items.count+5)/6
        let size=items.count/count,extra=items.count%count
        var cursor=0
        return (0..<count).map {i in
            let end=cursor+size+(i<extra ? 1:0)
            defer {cursor=end}
            return Array(items[cursor..<end])
        }
    }
    private static func partitions(_ count:Int)->[[Int]] {
        if count==0 {return [[]]}
        return (1...min(3,count)).flatMap {n in partitions(count-n).map{[n]+$0}}
    }
    static func plan(aspects:[CGFloat],width:CGFloat,
                     measure:(Int,CGFloat)->CGSize)->DailyBoardPlan {
        let width=width.isFinite ? max(1,min(1600,width)):320
        let target=width*1.5,gap:CGFloat=14
        guard !aspects.isEmpty else {return DailyBoardPlan(frames:[],height:0,fixed:true)}
        var best:(plan:DailyBoardPlan,score:CGFloat)?
        // Memoize measured sizes for repeated candidate widths within a pass.
        var measurements:[Int:[Int:CGSize]]=[:]
        func size(_ index:Int,_ w:CGFloat)->CGSize {
            let bucket=max(1,Int(w.rounded(.down)))
            if let cached=measurements[index]?[bucket] {return cached}
            let measured=measure(index,CGFloat(bucket))
            measurements[index,default:[:]][bucket]=measured
            return measured
        }
        func candidate(_ rows:[Int],fraction:CGFloat,fixed:Bool)->DailyBoardPlan? {
            var frames:[CGRect]=[],top:CGFloat=8,index=0
            for count in rows {
                let weights=aspects[index..<index+count].map{sqrt(max(0.1,$0))}
                let total=weights.reduce(0,+)
                let available=width*fraction-gap*CGFloat(count-1)
                guard available>0 else {return nil}
                let widths=weights.map{floor(available*$0/total)}
                let rowWidth=widths.reduce(0,+)+CGFloat(count-1)*gap
                let heights=widths.enumerated().map{size(index+$0.offset,$0.element).height}
                guard widths.allSatisfy({$0>=min(70,width*0.55)}),
                      heights.allSatisfy({$0.isFinite && $0>0}),
                      let rowHeight=heights.max() else {return nil}
                var left=(width-rowWidth)/2
                for j in 0..<count {
                    frames.append(CGRect(x:left,y:top+(rowHeight-heights[j])/2,width:widths[j],height:heights[j]))
                    left+=widths[j]+gap
                }
                top+=rowHeight+gap;index+=count
            }
            let height=top-gap+8
            guard !fixed || height<=target else {return nil}
            let offset=fixed ? (target-height)/2:0
            return DailyBoardPlan(frames:frames.map{$0.offsetBy(dx:0,dy:offset)},height:fixed ? target:height,fixed:fixed)
        }
        if aspects.count<=6 {
            for rows in partitions(aspects.count) {
                for fraction in [CGFloat(1),0.88,0.76] {
                    guard let value=candidate(rows,fraction:fraction,fixed:true) else {continue}
                    let occupied=value.frames.reduce(CGRect.null){$0.union($1)}
                    let area=value.frames.reduce(CGFloat(0)){$0+$1.width*$1.height}/max(1,width*target)
                    let height=occupied.height/target
                    let variety=Set(rows).count>1 ? CGFloat(0.04):0
                    let balance=abs(occupied.midX-width/2)/width
                    let score=area+height*0.15+variety-balance
                    if best==nil || score>best!.score {best=(value,score)}
                }
            }
        }
        if let best {return best.plan}
        // A caption or an extreme aspect may make 2:3 inappropriate.
        // Return measured, unconstrained one-item rows rather than crop.
        if let safe=candidate(Array(repeating:1,count:aspects.count),fraction:0.88,fixed:false) {return safe}
        var y:CGFloat=0
        let frames=aspects.indices.map {index in
            let measured=measure(index,width)
            let height=measured.height.isFinite ? max(1,measured.height):width
            defer {y+=height+gap}
            return CGRect(x:0,y:y,width:width,height:height)
        }
        return DailyBoardPlan(frames:frames,height:max(0,y-gap),fixed:false)
    }
}
@MainActor
private struct DailySmartBoard<Content:View>:View {
    @ObservedObject var store:PersonalStore
    let records:[DailyStickerRecord]
    @ViewBuilder let content:(DailyStickerRecord,KitStickerVisibleGeometry?)->Content
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var resolvedKeys:[String]=[]
    @State private var geometry:[String:KitStickerVisibleGeometry]=[:]

    var body:some View {
        let keys=records.map{store.dailySticker($0.asset)?.displayAsset ?? $0.asset}
        let ready=resolvedKeys==keys && keys.allSatisfy{geometry[$0] != nil}
        let aspects=keys.map{DailyBoardPlanner.safeAspect(geometry[$0]?.aspect ?? 1)}
        DailyBoardLayout(aspects:aspects,enabled:ready) {
            ForEach(Array(records.enumerated()),id:\.element.id) {index,record in
                content(record,ready ? geometry[keys[index]]:nil)
            }
        }
        .task(id:keys) {
            let scanned=await store.dailyVisibleGeometry(keys)
            guard !Task.isCancelled else {return}
            withAnimation(reduced ? nil:.easeInOut(duration:0.24)) {
                geometry=scanned;resolvedKeys=keys
            }
        }
    }
}

struct DailyBoardLayout:Layout {
    let aspects:[CGFloat]
    var enabled=true
    private func plan(width:CGFloat,subviews:Subviews)->DailyBoardPlan {
        func measure(_ index:Int,_ proposedWidth:CGFloat)->CGSize {
            guard index<subviews.count else {return .zero}
            return subviews[index].sizeThatFits(ProposedViewSize(width:proposedWidth,height:nil))
        }
        if !enabled {
            var y:CGFloat=0
            let frames=aspects.indices.map {i in
                let height=max(1,measure(i,width).height)
                defer {y+=height+18}
                return CGRect(x:0,y:y,width:width,height:height)
            }
            return DailyBoardPlan(frames:frames,height:max(0,y-18),fixed:false)
        }
        return DailyBoardPlanner.plan(aspects:aspects,width:width,measure:measure)
    }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize {
        let proposed=proposal.width ?? 320
        let width=proposed.isFinite ? max(1,min(1600,proposed)):320
        return CGSize(width:width,height:plan(width:width,subviews:subviews).height)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        let value=plan(width:bounds.width,subviews:subviews)
        for (i,frame) in value.frames.enumerated() where i<subviews.count {
            subviews[i].place(at:CGPoint(x:bounds.minX+frame.minX,y:bounds.minY+frame.minY),
                anchor:.topLeading,proposal:ProposedViewSize(width:frame.width,height:frame.height))
        }
    }
}

// Preference values are presentation-only; no screen coordinate is saved.
struct DailyPhotoFrames:PreferenceKey {
    static var defaultValue:[Int:CGRect] {[:]}
    static func reduce(value:inout [Int:CGRect],nextValue:()->[Int:CGRect]) {value.merge(nextValue(),uniquingKeysWith:{_,new in new})}
}
struct DailyTargetFrames:PreferenceKey {
    static var defaultValue:[UUID:CGRect] {[:]}
    static func reduce(value:inout [UUID:CGRect],nextValue:()->[UUID:CGRect]) {value.merge(nextValue(),uniquingKeysWith:{_,new in new})}
}
struct DailyCollectionViewport:PreferenceKey {
    static var defaultValue:CGRect { .zero }
    static func reduce(value:inout CGRect,nextValue:()->CGRect) {
        let next=nextValue()
        if !next.isEmpty {value=next}
    }
}
struct DailySubjectFlight:Identifiable {
    let id:UUID
    let image:UIImage
    let source:CGRect
}
enum DailyFlightGeometry {
    /// Snapshot only real, sufficiently visible destination art. Offscreen
    /// or invalid geometry must not hide records or produce a fake flight.
    static func visibleTargets(ids:[UUID],frames:[UUID:CGRect],viewport:CGRect)->[UUID:CGRect] {
        guard usable(viewport) else {return [:]}
        var result:[UUID:CGRect]=[:]
        for id in ids {
            guard let frame=frames[id],usable(frame) else {continue}
            let overlap=frame.intersection(viewport)
            guard !overlap.isNull,!overlap.isEmpty,
                  overlap.width*overlap.height >= frame.width*frame.height*0.75 else {continue}
            result[id]=frame
        }
        return result
    }
    private static func usable(_ frame:CGRect)->Bool {
        [frame.minX,frame.minY,frame.width,frame.height].allSatisfy(\.isFinite) && frame.width>0 && frame.height>0
    }
    static func fit(_ size:CGSize,in rect:CGRect)->CGRect {
        guard size.width>0,size.height>0,rect.width>0,rect.height>0 else {return .zero}
        let scale=min(rect.width/size.width,rect.height/size.height)
        let w=size.width*scale,h=size.height*scale
        return CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
    }
}
