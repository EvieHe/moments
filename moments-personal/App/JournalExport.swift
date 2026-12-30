import SwiftUI
import UIKit
import Photos

struct JournalSharedFile: Identifiable {
    let url: URL
    var additionalURLs: [URL] = []
    var id: URL { url }
}

struct JournalShareSheet: UIViewControllerRepresentable {
    let url: URL
    var additionalURLs: [URL] = []
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url] + additionalURLs, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            let folder = url.deletingLastPathComponent()
            if folder.lastPathComponent.hasPrefix("MomentsExport-") {
                try? FileManager.default.removeItem(at: folder)
            }
        }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct JournalMonthPicker: View {
    @Binding var date: Date
    private var calendar: Calendar { PersonalDay.calendar }
    private var year: Int { calendar.component(.year, from: date) }
    private var month: Int { calendar.component(.month, from: date) }
    private var thisYear: Int { calendar.component(.year, from: .now) }

    var body: some View {
        HStack {
            Picker("Month", selection: Binding(get: { month }, set: { set(year: year, month: $0) })) {
                ForEach(1...12, id: \.self) { value in
                    Text(calendar.monthSymbols[value-1]).tag(value)
                }
            }.pickerStyle(.wheel)
            Picker("Year", selection: Binding(get: { year }, set: { set(year: $0, month: month) })) {
                ForEach(min(1900, year)...thisYear, id: \.self) { Text(String($0)).tag($0) }
            }.pickerStyle(.wheel)
        }
    }
    private func set(year: Int, month: Int) {
        if let value = calendar.date(from: DateComponents(year: year, month: month, day: 1)) {
            date = min(value, .now)
        }
    }
}

private struct JournalExportPaper: View {
    let day: String
    let page: PersonalPage
    let theme: PaperTheme
    let images: [String: UIImage]
    var trimmedImages: [UUID: UIImage] = [:]
    var pageTitle: String? = nil
    var sampleTime:Double?=nil
    var body: some View {
        let extent = page.boardExtent()
        let full=page.paperRatio != nil || page.compositionPaper != nil
        let board = PaperBoardGeometry(extent: extent, unit: (full ? 390:340) / max(1, extent.width))
        if page.compositionPaper != nil {
            JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,images:images,trimmedImages:trimmedImages,rasterGrade:true,sampleTime:sampleTime).frame(width:390,alignment:.leading)
        } else if page.paperRatio != nil {
            JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,images:images,trimmedImages:trimmedImages,rasterGrade:true,sampleTime:sampleTime)
                .background {Group {if let color=page.paperColor {color.color} else {PersonalPaper(theme:theme,finish:page.finish)}}.journalMaterial(page.basePaperMaterial,unit:board.unit)}
        } else {
        VStack(alignment: .leading, spacing: 12) {
            JournalPaperHeader(day: day, theme: theme, finish: page.finish, pageTitle: pageTitle)
            JournalStaticCanvas(page: page, board: board, visibleHeight: board.size.height, images: images,trimmedImages:trimmedImages,rasterGrade:true,sampleTime:sampleTime)
        }
        .padding(.horizontal, 25).padding(.top, 16).padding(.bottom, 40)
        .frame(width: 390, alignment: .leading)
        .background {Group {if let color=page.paperColor {color.color} else {PersonalPaper(theme:theme,finish:page.finish)}}.journalMaterial(page.basePaperMaterial,unit:board.unit)}
        }
    }
}

@MainActor
enum JournalExport {
    /// Bounds the total raster allocation; long pages use their actual
    /// available resolution rather than crop. Preview reports actual pixels.
    static func renderScale(logicalHeight:CGFloat,targetWidth:CGFloat=2160)->CGFloat {
        let height=max(1,logicalHeight)
        return min(targetWidth/390,12000/height,sqrt(24_000_000/(390*height)))
    }

    static func rasterInputs(page: PersonalPage, images: [String: UIImage]) throws -> (PersonalPage, [String: UIImage]) {
        // Resolve graded photos before creating ImageRenderer. Any failed
        // color conversion aborts the export rather than sharing wrong colors.
        var exportPage=page
        var exportImages=images
        if let subject=page.studioDepthSource,let source=images[subject.sticker],
           let mask=StudioDepth.mask(source,key:subject.sticker) {
            exportImages[StudioDepth.exportKey(subject)]=mask
        }
        for index in exportPage.items.indices {
            let item=exportPage.items[index]
            guard item.isPhoto,!item.isEmptyPhotoFrame,
                  item.photoGrade?.nonNeutral != nil || item.photoFilter?.grade.nonNeutral != nil else{continue}
            guard let source=images[item.sticker] else{throw PersonalStorageError.invalid}
            let filtered=try JournalGradeRaster.apply(source,grade:item.photoFilter?.grade)
            let graded=try JournalGradeRaster.apply(filtered,grade:item.photoGrade)
            // This key is ephemeral, only for this export render, never stored.
            let key="export-grade-"+item.id.uuidString
            exportImages[key]=graded;exportPage.items[index].sticker=key
            exportPage.items[index].photoGrade=nil;exportPage.items[index].photoFilter=nil
        }
        return (exportPage, exportImages)
    }

    static func render(day: String, page: PersonalPage, theme: PaperTheme, images: [String: UIImage], pageTitle: String? = nil,trimmedImages:[UUID:UIImage]=[:],sampleTime:Double?=nil) throws -> UIImage {
        let (exportPage, exportImages) = try rasterInputs(page: page, images: images)
        let renderer = ImageRenderer(content: JournalExportPaper(day: day, page: exportPage, theme: theme, images: exportImages, trimmedImages:trimmedImages,pageTitle: pageTitle,sampleTime:sampleTime))
        let extent = page.boardExtent()
        let full=page.paperRatio != nil || page.compositionPaper != nil
        let height = extent.height * (full ? 390:340) / max(1,extent.width)
        renderer.scale=renderScale(logicalHeight:height+(full ? 0:150),targetWidth:sampleTime == nil ? 2160:900)
        guard let image = renderer.uiImage else { throw PersonalStorageError.invalid }
        return try JournalGradeRaster.apply(image,grade:page.pageGrade)
    }

    static func make(day: String, page: PersonalPage, theme: PaperTheme, images: [String: UIImage], pdf: Bool) throws -> URL {
        try make(day: day, image: render(day: day, page: page, theme: theme, images: images), pdf: pdf)
    }

    static func sectionRects(page:PersonalPage,image:UIImage)->[CGRect] {
        guard page.paperRatio == nil,let style=page.compositionPaper,style.ratio != .long,let raster=image.cgImage else{return []}
        return CompositionSectionExport.pixelRects(sections:style.rects(),extent:page.compositionExtent(),
            artwork:page.items.map { PaperBoardGeometry.occupied([$0]).insetBy(dx:-4,dy:-4) },
            pixelWidth:raster.width,pixelHeight:raster.height) ?? []
    }

    static func sectionImages(_ image:UIImage,rects:[CGRect]) throws -> [UIImage] {
        guard let raster=image.cgImage,!rects.isEmpty else{throw PersonalStorageError.invalid}
        return try rects.map { rect in
            guard CGRect(x:0,y:0,width:raster.width,height:raster.height).contains(rect),
                  let cropped=raster.cropping(to:rect) else{throw PersonalStorageError.invalid}
            return UIImage(cgImage:cropped,scale:image.scale,orientation:.up)
        }
    }

    static func split(_ image: UIImage) throws -> [UIImage] {
        guard let raster = image.cgImage, raster.width > 0, raster.height > 0 else { throw PersonalStorageError.invalid }
        let limit = max(1, Int(Double(raster.width) * 2.2))
        guard raster.height > limit else { return [image] }
        var result: [UIImage] = []
        var y = 0
        while y < raster.height {
            let height = min(limit, raster.height - y)
            guard let part = raster.cropping(to: CGRect(x: 0, y: y, width: raster.width, height: height)) else {
                throw PersonalStorageError.invalid
            }
            result.append(UIImage(cgImage: part, scale: image.scale, orientation: .up))
            y += height
        }
        return result
    }

    static func makeSplit(day: String, image: UIImage) throws -> JournalSharedFile {
        try makeImages(try split(image))
    }

    static func makeImages(_ parts:[UIImage]) throws ->JournalSharedFile {
        guard !parts.isEmpty,parts.count<=100 else { throw PersonalStorageError.invalid }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            let urls = try parts.enumerated().map { index, part -> URL in
                let url = dir.appendingPathComponent(String(format: "Moment-%03d.png", index + 1))
                guard let data = part.pngData() else { throw PersonalStorageError.invalid }
                try data.write(to: url, options: .atomic)
                return url
            }
            guard let first = urls.first else { throw PersonalStorageError.invalid }
            return JournalSharedFile(url: first, additionalURLs: Array(urls.dropFirst()))
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }

    static func make(day: String, image: UIImage, pdf: Bool, sections:[UIImage]=[]) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MomentsExport-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safeName = String(day.map { $0 == "/" || $0 == ":" || $0 == "\\" ? "_" : $0 }.prefix(100))
        let url = dir.appendingPathComponent((safeName.isEmpty ? "Moment" : safeName) + (pdf ? ".pdf" : ".png"))
        do {
        if pdf && !sections.isEmpty {
            let width:CGFloat=390
            let document=UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:width,height:520))
            try document.writePDF(to:url) { context in
                for section in sections {
                    let bounds=CGRect(x:0,y:0,width:width,height:width*section.size.height/max(1,section.size.width))
                    context.beginPage(withBounds:bounds,pageInfo:[:])
                    section.draw(in:bounds)
                }
            }
        } else if pdf {
            let width: CGFloat = 390
            let total = image.size.height * width / max(1, image.size.width)
            let height: CGFloat = min(842, max(1, total))
            let document = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: width, height: height))
            try document.writePDF(to: url) { context in
                var y: CGFloat = 0
                while y < total {
                    context.beginPage()
                    image.draw(in: CGRect(x: 0, y: -y, width: width, height: total))
                    y += height
                }
            }
        } else {
            guard let data = image.pngData() else { throw PersonalStorageError.invalid }
            try data.write(to: url, options: .atomic)
        }
        return url
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw error
        }
    }
}


/// Frozen export pixels are used for both the preview and the shared file.
/// Previewing does not create a temporary file or change the notebook.
struct JournalExportPreview: Identifiable {
    let id = UUID()
    let day: String
    let image: UIImage
    let pdf: Bool
    var workPageKey: String? = nil
    var sectionRects:[CGRect]=[]
    var movie:(@MainActor () async throws -> URL)?=nil
    var pendingMotionCount=0
}

@MainActor
struct JournalExportPreviewSheet: View {
    let preview: JournalExportPreview
    var workStore: PersonalStore? = nil
    @State private var sendWorkOpen = false
    @Environment(\.dismiss) private var dismiss
    @State private var formatPDF = false
    @State private var didInitializePreview=false
    @State private var splitImages = false
    @State private var sectionImages:[UIImage]=[]
    @State private var template:JournalShareTemplate = .original
    @State private var includeBrand=false
    @State private var socialImages:[UIImage]=[]
    @State private var socialError=false
    @State private var saving = false
    @State private var movieTask:Task<Void,Never>?
    @State private var savedMessage: String?
    @State private var shared: JournalSharedFile?
    @State private var error: String?
    private let ivory = Color(red: 254.0/255, green: 253.0/255, blue: 250.0/255)
    private let ink = Color(red: 55.0/255, green: 53.0/255, blue: 49.0/255)

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Close preview")
                Spacer()
                Text("Share journal").font(.system(size: 16, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }.padding(.horizontal, 16)
            ScrollView {
                if !formatPDF && template != .original {
                    LazyVStack(spacing:10) {
                        ForEach(Array(socialImages.enumerated()),id:\.offset) { index,image in
                            Image(uiImage:image).resizable().scaledToFit()
                                .accessibilityLabel("Share card \(index+1)")
                        }
                    }.frame(maxWidth:360).padding(12).frame(maxWidth:.infinity)
                        .accessibilityIdentifier("journal-social-preview")
                } else if !sectionImages.isEmpty && (formatPDF || splitImages) {
                    LazyVStack(spacing:10) {
                        ForEach(Array(sectionImages.enumerated()),id:\.offset) { index,image in
                            Image(uiImage:image).resizable().scaledToFit()
                                .accessibilityLabel("Journal section \(index+1)")
                        }
                    }.frame(maxWidth:360).padding(12).frame(maxWidth:.infinity)
                        .accessibilityIdentifier("journal-section-preview")
                } else {
                // Use the same raster, with PDF page boundaries where applicable.
                // No full-page shrink: long journals remain vertically scrollable.
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let total = preview.image.size.height * width / max(1, preview.image.size.width)
                    Image(uiImage: preview.image).resizable().scaledToFit()
                        .frame(width: width, height: total)
                        .overlay(alignment: .topLeading) {
                            if formatPDF || splitImages {
                                let pageHeight = formatPDF ? width * 842 / 390 : width * 2.2
                                let count = Int(ceil(total / max(1, pageHeight)))
                                if count > 1 {
                                    ForEach(1..<count, id: \.self) { index in
                                        Path { path in
                                            let y = CGFloat(index) * pageHeight
                                            path.move(to: CGPoint(x: 0, y: y))
                                            path.addLine(to: CGPoint(x: width, y: y))
                                        }.stroke(ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    }
                                }
                            }
                        }
                }
                .aspectRatio(preview.image.size.width / max(1, preview.image.size.height), contentMode: .fit)
                .frame(maxWidth: 360)
                .padding(12)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Journal export preview")
                }
            }.scrollIndicators(.hidden)
            if preview.pendingMotionCount>0 {
                Text(studioText("有 \(preview.pendingMotionCount) 张动态贴纸尚未完成，可先导出静态。","\(preview.pendingMotionCount) dynamic stickers are unfinished. Still export is available."))
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal,16)
            }
            if let raster=(formatPDF || template == .original ? preview.image : socialImages.first)?.cgImage {
                Text("\(raster.width) × \(raster.height) px")
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    .accessibilityIdentifier("journal-export-pixel-dimensions")
            }
            Picker("Format", selection: $formatPDF) {
                Text("Image").tag(false)
                Text("PDF").tag(true)
            }.pickerStyle(.segmented).padding(.horizontal, 24)
                .accessibilityIdentifier("journal-export-format")
            if !formatPDF {
                Picker("Layout",selection:$template) {
                    ForEach(JournalShareTemplate.allCases) { Text(MomentL10n.text($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented).padding(.horizontal,24)
                    .accessibilityIdentifier("journal-share-template").disabled(saving)
                if template != .original {
                    HStack {
                        Button {
                            includeBrand.toggle()
                        } label: {
                            Text("Include Moments mark").font(.caption)
                                .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHidden(true)
                        Toggle("Include Moments mark",isOn:$includeBrand)
                            .labelsHidden().fixedSize()
                            .accessibilityLabel("Include Moments mark")
                            .accessibilityIdentifier("journal-share-brand")
                    }.padding(.horizontal,24).disabled(saving)
                    if socialImages.count>1 {
                        Text("\(socialImages.count) cards · full journal included").font(.caption2).foregroundStyle(.secondary)
                    }
                } else if !sectionImages.isEmpty || preview.image.size.height > preview.image.size.width * 2.2 {
                    Toggle(sectionImages.isEmpty ? "Split long image" : "Export template sections", isOn: $splitImages)
                        .font(.caption).padding(.horizontal,24).accessibilityIdentifier("journal-export-split")
                }
            }
            if let movie=preview.movie,!formatPDF,template == .original {
                Button(movieTask == nil ? studioText("导出动态视频","Export video"):studioText("取消导出","Cancel export")) {
                    if let task=movieTask {task.cancel();return}
                    error=nil
                    movieTask=Task { @MainActor in
                        defer {movieTask=nil}
                        do {
                            let url=try await movie()
                            if Task.isCancelled {try? FileManager.default.removeItem(at:url);return}
                            shared=JournalSharedFile(url:url)
                        } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
                    }
                }.frame(minHeight:44).accessibilityIdentifier("studio-video-export")
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.secondary).padding(.horizontal) }
            if let savedMessage { Text(savedMessage).font(.footnote).foregroundStyle(.secondary) }
            if workStore != nil && preview.workPageKey != nil {
                Button { sendWorkOpen=true } label: {
                    Label("Send work",systemImage:"gift").font(.subheadline.weight(.medium))
                        .frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("journal-preview-send-work")
            }
            HStack(spacing: 10) {
                if !formatPDF {
                    Button(saving ? MomentL10n.text("Saving…") : MomentL10n.text("Save image")) {
                        saveImages()
                    }.font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(ink.opacity(0.08), in: RoundedRectangle(cornerRadius: 17))
                        .disabled(saving || (template != .original && socialError))
                        .accessibilityIdentifier("journal-save-image")
                }
            Button {
                do {
                    if !formatPDF && template != .original {
                        shared=try JournalExport.makeImages(socialImages)
                    } else if !formatPDF && splitImages {
                        shared = try JournalExport.makeImages(sectionImages.isEmpty ? JournalExport.split(preview.image) : sectionImages)
                    } else {
                        let url = try JournalExport.make(day: preview.day, image: preview.image, pdf: formatPDF,sections:formatPDF ? sectionImages:[])
                        shared = JournalSharedFile(url: url)
                    }
                } catch { self.error = error.localizedDescription }
            } label: {
                Text("Share").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(ink, in: RoundedRectangle(cornerRadius: 17))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("journal-export-share")
            .disabled(saving || (!formatPDF && template != .original && socialError))
            }.padding(.horizontal, 24).padding(.bottom, 12)
        }
        .padding(.top, 14)
        .foregroundStyle(ink)
        .background(ivory.ignoresSafeArea())
        .onAppear {
            // Conditional preview content can rebuild when the segment changes.
            // Initialize once for this immutable preview, never reset a user's choice.
            guard !didInitializePreview else{return}
            didInitializePreview=true
            formatPDF=preview.pdf
            if !preview.sectionRects.isEmpty {
                do {sectionImages=try JournalExport.sectionImages(preview.image,rects:preview.sectionRects)}
                catch {self.error=error.localizedDescription}
            }
        }
        .onChange(of:template) { _,_ in refreshSocial() }
        .onChange(of:includeBrand) { _,_ in refreshSocial() }
        .onDisappear {movieTask?.cancel()}
        .sheet(item: $shared) { JournalShareSheet(url: $0.url, additionalURLs: $0.additionalURLs) }
        .sheet(isPresented:$sendWorkOpen) {
            if let store=workStore,let key=preview.workPageKey {
                WorkSendSheet(store:store,request:WorkSendRequest(pageKeys:[key]))
            }
        }
    }

    private func refreshSocial() {
        socialImages=[];socialError=false;error=nil;savedMessage=nil
        guard template != .original else { return }
        do { socialImages=try JournalSocialCards.render(preview.image,template:template,brand:includeBrand) }
        catch { socialError=true;self.error=error.localizedDescription }
    }

    private func saveImages() {
        guard !saving,template == .original || !socialError else { return }
        saving = true; error = nil; savedMessage = nil
        Task { @MainActor in
            defer { saving = false }
            do {
                let images = template != .original ? socialImages : (splitImages ? (sectionImages.isEmpty ? try JournalExport.split(preview.image):sectionImages) : [preview.image])
                guard !images.isEmpty else { throw PersonalStorageError.invalid }
                let data = try images.map { image -> Data in
                    guard let bytes = image.pngData() else { throw PersonalStorageError.invalid }
                    return bytes
                }
                let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
                guard access == .authorized || access == .limited else {
                    error = MomentL10n.text("Allow photo access in Settings to save.")
                    return
                }
                try await PHPhotoLibrary.shared().performChanges {
                    for bytes in data {
                        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: bytes, options: nil)
                    }
                }
                savedMessage = MomentL10n.text("Saved to Photos.")
            } catch { self.error = error.localizedDescription }
        }
    }
}
