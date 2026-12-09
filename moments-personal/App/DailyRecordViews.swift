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

    var valid: Bool {
        (capturedAt?.timeIntervalSinceReferenceDate.isFinite ?? true) &&
        (localTime.map { $0.count == 19 && $0.range(of: #"^\d{4}:\d{2}:\d{2} \d{2}:\d{2}:\d{2}$"#, options: .regularExpression) != nil } ?? true) &&
        (offset.map { $0.range(of: #"^[+-]\d{2}:\d{2}$"#, options: .regularExpression) != nil } ?? true) &&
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
                if let zone, zone.range(of: #"^[+-]\d{2}:\d{2}$"#, options: .regularExpression) != nil {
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

@MainActor
struct DailyCaptureDraft: Identifiable {
    let id = UUID()
    let day: String
    var items: [PhotosPickerItem] = []
    var cameraData: Data? = nil
    var capturedAt: Date? = nil
    var count: Int { cameraData == nil ? items.count : 1 }
    func data(at index: Int) async throws -> Data {
        if let cameraData, index == 0 { return cameraData }
        guard items.indices.contains(index), let data = try await items[index].loadTransferable(type: Data.self) else {
            throw PersonalStorageError.invalid
        }
        return data
    }
    func metadata(at index: Int) -> DailyPhotoMetadata? {
        if let capturedAt { return DailyPhotoMetadata(capturedAt: capturedAt) }
        guard items.indices.contains(index), let identifier = items[index].itemIdentifier,
              let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        return DailyPhotoMetadata(capturedAt: asset.creationDate,
            latitude: asset.location?.coordinate.latitude, longitude: asset.location?.coordinate.longitude)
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
    let add: () -> Void
    @State private var previews: [Int: UIImage] = [:]
    @State private var attempted = false
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button(MomentL10n.text("Cancel"), action: cancel)
                    .frame(minHeight:44).accessibilityIdentifier("daily-capture-cancel")
                Spacer()
                Text("\(draft.count)").font(.caption.monospacedDigit())
            }
            TabView(selection:$selectedIndex) {
                ForEach(0..<draft.count, id: \.self) { i in
                    GeometryReader { g in
                        if let image = previews[i] {
                            let rect=DailyFlightGeometry.fit(image.size,in:g.frame(in:.global))
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(width:g.size.width,height:g.size.height)
                                .preference(key:DailyPhotoFrames.self,value:[i:rect])
                        } else {
                            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode: draft.count > 1 ? .automatic : .never))
            .allowsHitTesting(!busy)
            HStack {
                if busy {ProgressView().tint(ink);Text(progress).font(.caption)}
                else if let message {Text(message).font(.caption).multilineTextAlignment(.center)}
            }.frame(height:36)
            Button(action: add) {
                Text(MomentL10n.text("Add all stickers"))
                    .font(.callout.weight(.medium)).frame(maxWidth:.infinity,minHeight:48)
                    .foregroundStyle(paper).background(ink,in:RoundedRectangle(cornerRadius:16))
            }.buttonStyle(.plain).disabled(busy || !attempted || previews.isEmpty)
                .accessibilityIdentifier("daily-capture-add")
        }.padding(20).background(paper).foregroundStyle(ink)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .task(id:draft.id) {
                for i in 0..<draft.count {
                    guard !Task.isCancelled else { return }
                    if let data = try? await draft.data(at:i), let image = PersonalStore.previewImage(data) {
                        previews[i] = image
                    }
                }
                attempted = true
            }
    }
}

@MainActor
struct DailyStickerImage: View {
    let store: PersonalStore
    let record: DailyStickerRecord
    var body: some View {
        CollectionStickerArtwork(store:store,id:record.asset,tier:.small)
    }
}

@MainActor
struct DailyStickerTile: View {
    let store: PersonalStore
    let record: DailyStickerRecord
    let showTime: Bool
    let showPlace: Bool
    let height: CGFloat
    var body: some View {
        let caption = record.metadata.label(recorded: record.recorded, day: record.day, time: showTime, location: showPlace)
        VStack(spacing: 3) {
            DailyStickerImage(store: store, record: record).frame(height: height)
                .background { GeometryReader {g in Color.clear.preference(key:DailyTargetFrames.self,value:[record.id:g.frame(in:.global)])} }
            if !caption.isEmpty {
                Text(caption).font(.custom("AvenirNext-Regular", size: 10, relativeTo: .caption2))
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
            }
        }.padding(.horizontal, 6)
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
    let remove: () -> Void
    let representative:(UUID)->Void
    let share:([String])->Void
    let open: (DailyStickerRecord) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var days: [String] = []
    @State private var position: String?
    @State private var selecting = false
    @State private var placeEditingID:UUID?
    @State private var placeName=""
    @State private var placeError:String?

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
        guard !days.contains(day) else { return }
        let date = PersonalDay.date(day) ?? .now
        let newDays = (-180...180).compactMap { PersonalDay.calendar.date(byAdding: .day, value: $0, to: date).map(PersonalDay.key) }
            .filter { $0 <= PersonalDay.today }
        days = Array(Set(days + newDays)).sorted()
    }
    private func change(_ next: String) {
        guard next <= PersonalDay.today, next != day else { return }
        day = next; selected.removeAll(); updateRange()
        withAnimation(reduced ? nil : .easeOut(duration:0.26)) { position = next }
    }
    private func recordButton(_ record:DailyStickerRecord,height:CGFloat)->some View {
        Button {
            if selecting {
                if selected.contains(record.id) {selected.remove(record.id)} else {selected.insert(record.id)}
            } else {open(record)}
        } label:{
            DailyStickerTile(store:store,record:record,showTime:showTime,showPlace:showPlace,height:height)
                .frame(maxWidth:.infinity)
                .opacity(landingIDs.contains(record.id) ? 0:1)
                .overlay(alignment:.topTrailing) {
                    if selecting {
                        Image(systemName:selected.contains(record.id) ? "checkmark.circle.fill":"circle").padding(8)
                    }
                }
        }.buttonStyle(.plain).id(record.id)
            .accessibilityIdentifier("daily-record-"+record.id.uuidString)
            .accessibilityAddTraits(selected.contains(record.id) ? .isSelected : [])
            .onLongPressGesture {selecting=true;selected.insert(record.id)}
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
                    Toggle(MomentL10n.text("Smart layout"),isOn:$smart)
                    Button(MomentL10n.text(selecting ? "Cancel" : "Select")) { selecting.toggle(); selected.removeAll() }
                    if selecting {
                        Button(MomentL10n.text("Select all")) { selected = Set(store.dailyRecords(day).map(\.id)) }
                        if selected.count==1,let id=selected.first {
                            Button(MomentL10n.text("Use in calendar")) {representative(id)}
                            Button(MomentL10n.text("Edit place")) {
                                placeName=store.dailyRecords(day).first{$0.id==id}?.metadata.place ?? ""
                                placeEditingID=id
                            }
                        }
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
                Button { shift(-7) } label: { Image(systemName:"chevron.left").font(.caption).frame(width:30,height:44) }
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
                Button { shift(7) } label: { Image(systemName:"chevron.right").font(.caption).frame(width:30,height:44) }
                    .accessibilityLabel(MomentL10n.text("Next week")).disabled(day == PersonalDay.today)
            }.buttonStyle(.plain).padding(.horizontal,8)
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
                                let useSmart=smart && !dynamicType.isAccessibilitySize
                                LazyVStack(spacing:18) {
                                    if useSmart {
                                        ForEach(Array(DailySafeRows.groups(records).enumerated()),id:\.offset) {_,row in
                                            HStack(alignment:.top,spacing:12) {
                                                ForEach(row) {record in
                                                    recordButton(record,height:row.count==1 ? 176:132)
                                                        .frame(maxWidth:.infinity)
                                                }
                                            }
                                        }
                                    } else {
                                        ForEach(records){record in recordButton(record,height:190)}
                                    }
                                }.padding(16).animation(reduced ? nil:.easeInOut(duration:0.24),value:useSmart)
                            }
                        }.onAppear {
                            if key==day,let first=store.dailyRecords(key).first(where:{landingIDs.contains($0.id)}) {
                                proxy.scrollTo(first.id,anchor:.top)
                            }
                        }.onChange(of:landingIDs) {_,ids in
                            if key==day,let first=store.dailyRecords(key).first(where:{ids.contains($0.id)}) {
                                proxy.scrollTo(first.id,anchor:.top)
                            }
                        }
                        }.containerRelativeFrame(.horizontal).id(key)
                    }
                }.scrollTargetLayout()
            }.scrollIndicators(.hidden).scrollTargetBehavior(.paging).scrollPosition(id:$position)
            // Preserve vertical access to long collections during selection.
            // Swiping days commits a new scope; it cannot silently retain
            // IDs selected on the previous day.
            .onAppear { updateRange();position=day }
            .onChange(of:position) { _, value in
                if let value, value != day { day=value; selected.removeAll(); selecting=false }
            }
            .onChange(of:day) { _, value in
                updateRange()
                if position != value { position=value }
            }
            HStack {
                Button(action:add) { Image(systemName:"plus").frame(width:44,height:44) }
                    .accessibilityLabel(MomentL10n.text("Add stickers"))
                Spacer()
                Text("\(day.suffix(5).replacingOccurrences(of:"-",with:".")) · \(store.dailyRecords(day).count)")
                    .font(.custom("AvenirNext-Regular",size:11)).monospacedDigit()
                Spacer()
                Button(MomentL10n.text("Generate journal"),action:generate)
                    .font(.caption).padding(.horizontal,6).frame(minHeight:44)
                    .disabled(store.dailyRecords(day).isEmpty || (selecting && selected.isEmpty))
                    .accessibilityIdentifier("daily-generate")
            }.buttonStyle(.plain).padding(.horizontal,12)
        }.foregroundStyle(ink).background(paper)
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

// Conservative optional composition. SwiftUI measures the caption in the
// same vertical stack as its cutout; rows are laid out from their measured
// max height, so no text or neighboring sticker can overlap. A11y uses list.
enum DailySafeRows {
    static func groups<T>(_ items:[T])->[[T]] {
        var output:[[T]]=[],index=0
        while index<items.count {
            let remaining=items.count-index
            let count=(remaining==1 || (index==0 && remaining>=3)) ? 1:2
            output.append(Array(items[index..<index+count]))
            index+=count
        }
        return output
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
struct DailySubjectFlight:Identifiable {
    let id:UUID
    let image:UIImage
    let source:CGRect
}
enum DailyFlightGeometry {
    static func fit(_ size:CGSize,in rect:CGRect)->CGRect {
        guard size.width>0,size.height>0,rect.width>0,rect.height>0 else {return .zero}
        let scale=min(rect.width/size.width,rect.height/size.height)
        let w=size.width*scale,h=size.height*scale
        return CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
    }
}
