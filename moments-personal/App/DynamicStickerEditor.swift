import SwiftUI
import AVFoundation
import ImageIO
import UIKit

struct JournalDynamicSticker:Codable,Equatable {
    let frames:[String]
    let fps:Int
    let sourceMovie:String
    var valid:Bool {
        (2...36).contains(frames.count) && (1...12).contains(fps) && Double(frames.count)/Double(fps)<=3.01 &&
        frames.allSatisfy(WorkPackageCodec.validDigest) && WorkPackageCodec.validDigest(sourceMovie) && !frames.contains(sourceMovie)
    }
    var keys:Set<String>{Set(frames+[sourceMovie])}
}
/// Durable recipe for the exact confirmed subject. The base poster stays
/// content-addressed and is also the first output frame (no identity swap).
struct JournalDeferredStickerMotion:Codable,Equatable {
    let poster:String
    let original:String
    let sourceMovie:String
    let time:Double
    let subject:CGRect
    let canvas:CGRect
    let size:CGSize
    let baseEdge:Double
    var failed:Bool = false
    var valid:Bool {
        let unit=CGRect(x:0,y:0,width:1,height:1)
        return [poster,original,sourceMovie].allSatisfy(WorkPackageCodec.validDigest) &&
            sourceMovie != poster && sourceMovie != original &&
            time.isFinite && time>=0 && time<=86_400 &&
            [subject,canvas].allSatisfy { r in
                !r.isEmpty && !r.isNull && !r.isInfinite && unit.contains(r)
            } && canvas.contains(subject) &&
            size.width.isFinite && size.height.isFinite &&
            (1...640).contains(size.width) && (1...640).contains(size.height) &&
            baseEdge.isFinite && baseEdge>0
    }
    var keys:Set<String>{[poster,original,sourceMovie]}
    func matches(poster:String,original:String?) -> Bool {
        self.poster==poster && self.original==original
    }
}
struct JournalDeferredMotionCheckpoint:Codable,Equatable {
    let job:JournalDeferredStickerMotion
    // nil records a failed track, not a successfully generated animation.
    let sequence:JournalDynamicSticker?
    var valid:Bool {
        job.valid && (sequence.map{$0.valid && $0.frames.first==job.poster && $0.sourceMovie==job.sourceMovie} ?? true)
    }
}
struct DynamicStickerResult {
    let frames:[Data]
    let still:Data
    let movie:Data
    let fps:Int
    // Non-nil means a validated static poster plus a recoverable job, not a ready sequence.
    var deferred:JournalDeferredStickerMotion? = nil
}
@MainActor final class DynamicStickerSession:ObservableObject {
    struct Candidate:Identifiable {
        let id:Int
        let bounds:CGRect
        let url:URL
        let preview:UIImage
    }
    struct Sample {
        let bounds:CGRect
        let cutout:UIImage
    }
    @Published var candidates:[Candidate]=[]
    @Published var source:UIImage?
    @Published var duration:Double=0
    @Published var selected:Int?
    @Published var progress:Double=0
    @Published var working=false
    @Published var error:String?
    @Published var result:DynamicStickerResult?
    // Layout import accepts bounded ordinary video files as well as Live Photos.
    // The generated sticker is still capped to three seconds and 36 frames.
    var acceptsLongVideo=false
    private var picked:PickedPaperBackground?
    private var directory:URL?
    private var candidateDirectory:URL?
    private var task:Task<Void,Never>?
    private var selectionSampleTime:Double=0
    // Reuse the exact PNG already encoded for Vision. Static confirmation
    // does not need a second decode/encode for every subject of the same frame.
    private var selectionSourceData:Data?
    private var generationEpoch=UUID()
    private func discardDirectory() {
        if let directory {try? FileManager.default.removeItem(at:directory)}
        directory=nil;candidateDirectory=nil;picked=nil
    }
    func cancel() {
        generationEpoch=UUID();task?.cancel();task=nil;working=false
        discardDirectory()
        source=nil;candidates=[];selected=nil;result=nil
        duration=0;progress=0;selectionSampleTime=0;selectionSourceData=nil
    }
    /// Interrupt generation without discarding the confirmed source-frame candidates.
    func stopTracking() {
        generationEpoch=UUID();task?.cancel();task=nil;working=false;result=nil;progress=0
    }

    static func reviewSource(_ picked:PickedPaperBackground,acceptsLongVideo:Bool=true) async throws -> DynamicStickerSession {
        let session=DynamicStickerSession()
        session.acceptsLongVideo=acceptsLongVideo
        var retained=false
        defer {if !retained {session.cancel()}}
        session.load(picked)
        try await session.waitForReview()
        if session.candidates.isEmpty && session.duration>0.4 {
            session.seek(session.duration*0.25)
            try await session.waitForReview()
        }
        guard !session.candidates.isEmpty else{throw JournalLiftError.noSubjects}
        retained=true
        return session
    }

    var reviewCandidates:[Candidate] {candidates.sorted{$0.id<$1.id}}
    func reviewThumbnails() async throws -> [CGImage?] {
        let urls=reviewCandidates.map(\.url)
        let worker=Task.detached(priority:.userInitiated) {
            try urls.map {url -> CGImage? in
                try Task.checkCancellation()
                let bytes=try Data(contentsOf:url,options:.mappedIfSafe)
                return JournalImportPreview.thumbnail(bytes,maxPixel:256)
            }
        }
        let images=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return images
    }
    /// Explicit fallback uses the exact sampled frame and its separated mask,
    /// not the original full photograph or an arbitrary dominant subject.
    func staticReviewCandidate(_ ordinal:Int)throws->JournalLayoutPreparedSticker {
        let choices=reviewCandidates
        guard !working,choices.indices.contains(ordinal),let cg=source?.cgImage else{throw JournalLiftError.noSubjects}
        let original=try selectionSourceData ?? JournalSubjectLiftService.encodePNG(cg)
        let cutout=try Data(contentsOf:choices[ordinal].url,options:.mappedIfSafe)
        return .still(original:original,cutout:cutout)
    }

    /// The same sampled cutout as explicit still fallback, with encoding and
    /// disk reads outside the UI actor. No tracking or movie rendering.
    func prepareStaticReviewCandidate(_ ordinal:Int) async throws -> JournalLayoutPreparedSticker {
        let choices=reviewCandidates
        guard !working,choices.indices.contains(ordinal),let cg=source?.cgImage else{throw JournalLiftError.noSubjects}
        let cached=selectionSourceData,url=choices[ordinal].url
        let worker=Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            let original=try cached ?? JournalSubjectLiftService.encodePNG(cg)
            let cutout=try Data(contentsOf:url,options:.mappedIfSafe)
            return JournalLayoutPreparedSticker.still(original:original,cutout:cutout)
        }
        let result=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return result
    }

    /// Freeze a padded, real subject poster and its motion recipe before leaving review.
    /// Use one fixed canvas for every frame; a track exceeding the canvas fails
    /// safely instead of clipping, rescaling or moving the committed sticker.
    func prepareDeferredReviewCandidate(_ ordinal:Int) async throws -> DynamicStickerResult {
        let choices=reviewCandidates
        guard !working,choices.indices.contains(ordinal),let picked,let movie=picked.movie,
              let cg=source?.cgImage,let count=Self.frameCount(length:3,remaining:duration-selectionSampleTime),count>=2 else {
            throw JournalLiftError.invalidPhoto
        }
        let first=choices[ordinal],sample=selectionSampleTime,cached=selectionSourceData
        let subject=first.bounds
        let canvas=subject.insetBy(dx:-max(0.025,subject.width*0.35),dy:-max(0.025,subject.height*0.35))
            .intersection(CGRect(x:0,y:0,width:1,height:1))
        let scale=min(1,640/max(canvas.width*CGFloat(cg.width),canvas.height*CGFloat(cg.height)))
        let size=CGSize(width:max(1,ceil(canvas.width*CGFloat(cg.width)*scale)),height:max(1,ceil(canvas.height*CGFloat(cg.height)*scale)))
        guard let edge=JournalFreeStickerImport.baseEdge(subjectPixels:Double(max(canvas.width*CGFloat(cg.width),canvas.height*CGFloat(cg.height))),sourcePixels:Double(max(cg.width,cg.height))) else {throw JournalLiftError.invalidPhoto}
        let url=first.url
        let worker=Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            let original=try cached ?? JournalSubjectLiftService.encodePNG(cg)
            let cutout=try Data(contentsOf:url,options:.mappedIfSafe)
            let poster=try Self.deferredFrame(cutout,bounds:subject,canvas:canvas,size:size,baseEdge:edge)
            let job=JournalDeferredStickerMotion(poster:PersonalStore.digest(poster),original:PersonalStore.digest(original),
                sourceMovie:PersonalStore.digest(movie),time:sample,subject:subject,canvas:canvas,size:size,baseEdge:edge)
            guard job.valid else{throw JournalLiftError.invalidMask}
            return DynamicStickerResult(frames:[poster],still:original,movie:movie,fps:12,deferred:job)
        }
        let value=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return value
    }

    // The same deterministic renderer is used for poster and later frames.
    nonisolated private static func deferredFrame(_ cutout:Data,bounds:CGRect,canvas:CGRect,size:CGSize,baseEdge:Double) throws -> Data {
        // Two samples also satisfy the animated renderer's minimum frame count.
        let sample=(bounds:bounds,cutout:cutout)
        let frames=try JournalSubjectLiftService.renderAnimationFrames([sample,sample],union:canvas,size:size,sourceBaseEdge:baseEdge)
        guard let frame=frames.first else{throw JournalLiftError.invalidMask}
        return frame
    }

    /// Resume from immutable on-disk sources. No provider, review view or
    /// repeated subject detection of the first frame is required after restart.
    static func generateDeferred(_ job:JournalDeferredStickerMotion,poster:Data,original:Data,movie:Data) async throws -> DynamicStickerResult {
        // Canonical store verifies digests on its detached read worker before calling.
        guard job.valid else{throw JournalLiftError.invalidPhoto}
        let session=DynamicStickerSession()
        session.acceptsLongVideo=true
        defer {session.cancel()}
        let picked=PickedPaperBackground(still:original,movie:movie)
        try await session.prepare(picked,review:false)
        guard let count=Self.frameCount(length:3,remaining:session.duration-job.time),let dir=session.directory else{throw JournalLiftError.invalidPhoto}
        let generator=try session.generator()
        defer {generator.cancelAllCGImageGeneration()}
        var frames=[poster],previous=job.subject,total=poster.count
        for i in 1..<count {
            try Task.checkCancellation()
            let image=try await session.frame(generator,time:job.time+Double(i)/12)
            guard let cg=image.cgImage else{throw JournalLiftError.invalidPhoto}
            let png=try await Task.detached(priority:.utility){try JournalSubjectLiftService.encodePNG(cg)}.value
            try Task.checkCancellation()
            let output=dir.appendingPathComponent(UUID().uuidString,isDirectory:true)
            defer {try? FileManager.default.removeItem(at:output)}
            guard let batch=try await JournalSubjectLiftService.extractAll(png,into:output,filterFragments:true),
                  batch.sourceBounds.count==batch.cutouts.count else{throw JournalLiftError.noSubjects}
            try Task.checkCancellation()
            let ranked=batch.sourceBounds.indices.map {index -> (Int,CGFloat) in
                let box=batch.sourceBounds[index]
                let iou=DynamicStickerFeasibility.overlap(box,previous)
                let distance=hypot(box.midX-previous.midX,box.midY-previous.midY)
                let ratio=box.width*box.height/max(0.00001,previous.width*previous.height)
                return (index,iou-distance*0.6-abs(log(max(0.00001,ratio)))*0.12)
            }.sorted{$0.1>$1.1}
            guard let best=ranked.first,best.1>=0.16,ranked.count==1 || best.1-ranked[1].1>=0.08 else{throw JournalLiftError.noSubjects}
            let bounds=batch.sourceBounds[best.0],url=batch.cutouts[best.0]
            guard job.canvas.contains(bounds) else{throw JournalLiftError.invalidMask}
            let worker=Task.detached(priority:.utility){
                let cutout=try Data(contentsOf:url,options:.mappedIfSafe)
                return try Self.deferredFrame(cutout,bounds:bounds,canvas:job.canvas,size:job.size,baseEdge:job.baseEdge)
            }
            let frame=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
            try Task.checkCancellation()
            guard frame.count<=24_000_000-total else{throw PersonalStorageError.invalid}
            total+=frame.count;frames.append(frame);previous=bounds
        }
        return DynamicStickerResult(frames:frames,still:original,movie:movie,fps:12)
    }

    func trackReviewCandidate(_ ordinal:Int) async throws -> DynamicStickerResult {
        try Task.checkCancellation()
        let choices=reviewCandidates
        guard !working,choices.indices.contains(ordinal) else{throw JournalLiftError.noSubjects}
        selected=choices[ordinal].id;generate(length:3)
        let epoch=generationEpoch
        do {try await waitForReview()}
        catch {
            // The outer review can be cancelled while the session is still
            // generating. Stop its child job before propagating cancellation.
            if Task.isCancelled,generationEpoch==epoch {stopTracking()}
            throw error
        }
        guard let result else{throw JournalLiftError.noSubjects}
        // The caller owns the frozen result; do not retain a second generated
        // animation in a session that only needs the original candidate frame.
        self.result=nil
        return result
    }

    private func waitForReview() async throws {
        while working {try Task.checkCancellation();try await Task.sleep(for:.milliseconds(30))}
        try Task.checkCancellation()
    }

    func load(_ provider:NSItemProvider) {
        cancel();candidates=[];selected=nil;source=nil;result=nil;error=nil
        working=true
        task=Task { @MainActor in
            defer {if !Task.isCancelled {working=false;task=nil}}
            do {
                let picked=try await PaperBackgroundLoader.load(provider)
                try await prepare(picked)
            } catch {if !Task.isCancelled {self.error=error.localizedDescription;discardDirectory()}}
        }
    }
    func load(_ picked:PickedPaperBackground) {
        cancel();candidates=[];selected=nil;source=nil;result=nil;error=nil
        working=true
        task=Task { @MainActor in
            defer {if !Task.isCancelled {working=false;task=nil}}
            do {try await prepare(picked)}
            catch {if !Task.isCancelled {self.error=error.localizedDescription;discardDirectory()}}
        }
    }
    private func prepare(_ picked:PickedPaperBackground,review:Bool=true) async throws {
        guard let movie=picked.movie else{throw JournalLiftError.invalidPhoto}
        try Task.checkCancellation()
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        directory=dir;self.picked=picked
        let url=dir.appendingPathComponent("source.mov")
        let writer=Task.detached(priority:.userInitiated){try movie.write(to:url,options:.atomic)}
        try await withTaskCancellationHandler(operation:{try await writer.value},onCancel:{writer.cancel()})
        try Task.checkCancellation()
        let asset=AVURLAsset(url:url)
        let loadedDuration=try await asset.load(.duration).seconds
        try Task.checkCancellation()
        guard loadedDuration.isFinite,loadedDuration>0,(acceptsLongVideo || loadedDuration<=10) else{throw JournalLiftError.invalidPhoto}
        duration=loadedDuration
        if review {try await sampleSelection(time:0)}
    }
    func seek(_ time:Double) {
        guard !working,directory != nil,time.isFinite,duration.isFinite,duration>0 else{return}
        let time=max(0,min(duration-0.001,time))
        working=true;error=nil;result=nil;selected=nil;candidates=[];selectionSourceData=nil
        task=Task { @MainActor in
            defer{if !Task.isCancelled{working=false;task=nil}}
            do{try await sampleSelection(time:time)}
            catch{if !Task.isCancelled{self.error=error.localizedDescription}}
        }
    }
    private func generator()throws->AVAssetImageGenerator {
        guard let directory else{throw JournalLiftError.invalidPhoto}
        let generator=AVAssetImageGenerator(asset:AVURLAsset(url:directory.appendingPathComponent("source.mov")))
        generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:640,height:640)
        generator.requestedTimeToleranceBefore=CMTime(seconds:0.02,preferredTimescale:600)
        generator.requestedTimeToleranceAfter=CMTime(seconds:0.02,preferredTimescale:600)
        return generator
    }
    private func frame(_ generator:AVAssetImageGenerator,time:Double)async throws->UIImage {
        let image=try await generator.image(at:CMTime(seconds:max(0,min(duration-0.001,time)),preferredTimescale:600))
        try Task.checkCancellation()
        return UIImage(cgImage:image.image)
    }
    private func sampleSelection(time:Double)async throws {
        guard let directory else{throw JournalLiftError.invalidPhoto}
        let generator=try generator();defer{generator.cancelAllCGImageGeneration()}
        let image=try await frame(generator,time:time)
        guard let cg=image.cgImage else{throw JournalLiftError.invalidPhoto}
        let encoder=Task.detached(priority:.userInitiated){try JournalSubjectLiftService.encodePNG(cg)}
        let data=try await withTaskCancellationHandler(operation:{try await encoder.value},onCancel:{encoder.cancel()})
        // A cancelled task may resume after a different source has loaded.
        // Never remove that source's candidate directory or publish stale state.
        try Task.checkCancellation()
        if let candidateDirectory {try? FileManager.default.removeItem(at:candidateDirectory);self.candidateDirectory=nil}
        let output=directory.appendingPathComponent("selection-"+UUID().uuidString,isDirectory:true)
        var retained=false
        defer {if !retained {try? FileManager.default.removeItem(at:output)}}
        guard let batch=try await JournalSubjectLiftService.extractAll(data,into:output,filterFragments:true),
              batch.cutouts.count==batch.sourceBounds.count else{throw JournalLiftError.noSubjects}
        try Task.checkCancellation()
        let bounds=batch.sourceBounds,urls=batch.cutouts
        let decoder=Task.detached(priority:.userInitiated) {
            try JournalSubjectLiftService.previewCutouts(urls)
        }
        let images=try await withTaskCancellationHandler(operation:{try await decoder.value},onCancel:{decoder.cancel()})
        try Task.checkCancellation()
        guard bounds.count==images.count,!images.isEmpty else{throw JournalLiftError.noSubjects}
        candidates=zip(bounds,urls).enumerated().map {index,pair in
            Candidate(id:index,bounds:pair.0,url:pair.1,preview:UIImage(cgImage:images[index]))
        }
        source=image;selectionSampleTime=time;selectionSourceData=data
        candidateDirectory=output;retained=true
    }
    nonisolated static func frameCount(length:Double,remaining:Double)->Int? {
        guard length.isFinite,remaining.isFinite,length>0,remaining>0 else{return nil}
        let count=Int(floor(min(3,length,remaining)*12))
        return count>=2 ? count:nil
    }
    func generate(length:Double) {
        guard !working,let selected,let first=candidates.first(where:{$0.id==selected}),let picked,let movie=picked.movie,let directory else{return}
        generationEpoch=UUID();working=true;error=nil;progress=0;result=nil
        task=Task { @MainActor in
            defer {if !Task.isCancelled {working=false;task=nil}}
            do {
                let fps=12
                guard let count=Self.frameCount(length:length,remaining:duration-selectionSampleTime),let source else{throw JournalLiftError.invalidPhoto}
                let generator=try generator();defer{generator.cancelAllCGImageGeneration()}
                let firstURL=first.url
                let firstCG=try await Task.detached(priority:.userInitiated){try JournalSubjectLiftService.decodeCutout(firstURL)}.value
                try Task.checkCancellation()
                let firstData=try await Task.detached(priority:.userInitiated){try JournalSubjectLiftService.encodePNG(firstCG)}.value
                try Task.checkCancellation()
                var previous=first.bounds,samples:[(bounds:CGRect,cutout:Data)]=[(first.bounds,firstData)]
                for i in 1..<count {
                    try Task.checkCancellation()
                    let image=try await frame(generator,time:selectionSampleTime+Double(i)/Double(fps))
                    guard let cg=image.cgImage else{throw JournalLiftError.invalidPhoto}
                    let png=try await Task.detached(priority:.userInitiated){try JournalSubjectLiftService.encodePNG(cg)}.value
                    try Task.checkCancellation()
                    let output=directory.appendingPathComponent(UUID().uuidString,isDirectory:true)
                    defer{try? FileManager.default.removeItem(at:output)}
                    guard let batch=try await JournalSubjectLiftService.extractAll(png,into:output,filterFragments:true),
                          batch.sourceBounds.count==batch.cutouts.count else{throw JournalLiftError.noSubjects}
                    try Task.checkCancellation()
                    // Reject weak or ambiguous tracks rather than substitute a different subject.
                    let ranked=batch.sourceBounds.indices.map { index -> (Int,CGFloat) in
                        let box=batch.sourceBounds[index],iou=DynamicStickerFeasibility.overlap(box,previous)
                        let distance=hypot(box.midX-previous.midX,box.midY-previous.midY)
                        let ratio=(box.width*box.height)/max(0.00001,previous.width*previous.height)
                        let score=iou-distance*0.6-abs(log(max(0.00001,ratio)))*0.12
                        return (index,score)
                    }.sorted{$0.1>$1.1}
                    guard let best=ranked.first,best.1>=0.16,
                          ranked.count==1 || best.1-ranked[1].1>=0.08 else{throw JournalLiftError.noSubjects}
                    let cutout=try await Task.detached(priority:.userInitiated){try Data(contentsOf:batch.cutouts[best.0],options:.mappedIfSafe)}.value
                    try Task.checkCancellation()
                    previous=batch.sourceBounds[best.0]
                    samples.append((bounds:previous,cutout:cutout))
                    progress=Double(i)/Double(count)
                }
                let union=samples.reduce(CGRect.null){$0.union($1.bounds)}
                    .insetBy(dx:-0.025,dy:-0.025).intersection(CGRect(x:0,y:0,width:1,height:1))
                guard !union.isEmpty,!union.isNull else{throw JournalLiftError.invalidMask}
                let scale=min(1,640/max(union.width*source.size.width,union.height*source.size.height))
                let size=CGSize(width:max(1,ceil(union.width*source.size.width*scale)),height:max(1,ceil(union.height*source.size.height*scale)))
                let edge=JournalFreeStickerImport.baseEdge(subjectPixels:Double(max(union.width*source.size.width,union.height*source.size.height)),sourcePixels:Double(max(source.size.width,source.size.height)))
                let renderer=Task.detached(priority:.userInitiated) {
                    try JournalSubjectLiftService.renderAnimationFrames(samples,union:union,size:size,sourceBaseEdge:edge)
                }
                let frames=try await withTaskCancellationHandler(operation:{try await renderer.value},onCancel:{renderer.cancel()})
                try Task.checkCancellation()
                result=DynamicStickerResult(frames:frames,still:picked.still,movie:movie,fps:fps)
                progress=1
            } catch {if !Task.isCancelled {self.error="Tracking failed. Choose the subject again or a shorter clip. "+error.localizedDescription}}
        }
    }
}
/// Prepared media is value-only until the layout import transaction commits.
/// No collection or page is written while subject detection is running.
enum JournalLayoutPreparedSticker {
    case still(original:Data,cutout:Data)
    case motion(DynamicStickerResult)
    var byteCount:Int {
        switch self {
        case .still(let original,let cutout):return original.count+cutout.count
        case .motion(let result):return result.still.count+result.movie.count+result.frames.reduce(0){$0+$1.count}
        }
    }
    /// Automatic review uses every valid subject, never the dominant-subject heuristic.
    /// The existing single-result API remains available for explicit legacy callers.
    @MainActor static func extractForReview(_ picked:PickedPaperBackground, budget:Int) async throws -> [Self] {
        try Task.checkCancellation()
        var results:[Self]=[]
        var occupied=picked.still.count+(picked.movie?.count ?? 0)
        guard occupied<=budget else{throw PersonalStorageError.invalid}
        func append(_ value:Self)throws {
            let derived:Int
            switch value {
            case .still(_,let cutout):derived=cutout.count
            case .motion(let result):derived=result.frames.reduce(0){$0+$1.count}
            }
            guard derived<=max(0,budget-occupied) else{throw PersonalStorageError.invalid}
            occupied+=derived;results.append(value)
        }
        if picked.movie != nil {
            let session=DynamicStickerSession()
            session.acceptsLongVideo=true
            defer {session.cancel()}
            session.load(picked)
            while session.working {try Task.checkCancellation();try await Task.sleep(for:.milliseconds(30))}
            if session.candidates.isEmpty && session.duration>0.4 {
                session.seek(session.duration*0.25)
                while session.working {try Task.checkCancellation();try await Task.sleep(for:.milliseconds(30))}
            }
            try Task.checkCancellation()
            let candidates=session.candidates.sorted{$0.id<$1.id}
            guard !candidates.isEmpty else{throw JournalLiftError.noSubjects}
            // Preserve motion. If a track is unreliable, report this source as
            // needing recovery rather than silently omitting or flattening it.
            for candidate in candidates {
                try Task.checkCancellation()
                session.selected=candidate.id
                session.generate(length:3)
                while session.working {try Task.checkCancellation();try await Task.sleep(for:.milliseconds(30))}
                try Task.checkCancellation()
                guard let result=session.result else{throw JournalLiftError.noSubjects}
                try append(.motion(result))
            }
        } else {
            if let image=CGImageSourceCreateWithData(picked.still as CFData,nil),
               CGImageSourceGetCount(image)>1 {throw JournalLiftError.invalidPhoto}
            let directory=FileManager.default.temporaryDirectory.appendingPathComponent("SubjectReview-"+UUID().uuidString,isDirectory:true)
            defer {try? FileManager.default.removeItem(at:directory)}
            guard let batch=try await JournalSubjectLiftService.extractAll(picked.still,into:directory,filterFragments:true),
                  batch.cutouts.count==batch.sourceBounds.count else{throw JournalLiftError.noSubjects}
            for url in batch.cutouts {
                try Task.checkCancellation()
                let cutout=try await Task.detached(priority:.userInitiated){try Data(contentsOf:url)}.value
                try Task.checkCancellation()
                try append(.still(original:picked.still,cutout:cutout))
            }
        }
        guard !results.isEmpty else{throw JournalLiftError.noSubjects}
        return results
    }

    @MainActor static func extract(_ picked:PickedPaperBackground) async throws -> Self {
        try Task.checkCancellation()
        if picked.movie != nil {
            let session=DynamicStickerSession()
            session.acceptsLongVideo=true
            defer {session.cancel()}
            session.load(picked)
            while session.working {
                try Task.checkCancellation()
                try await Task.sleep(for:.milliseconds(30))
            }
            try Task.checkCancellation()
            if session.candidates.isEmpty && session.duration>0.4 {
                session.seek(session.duration*0.25)
                while session.working {
                    try Task.checkCancellation()
                    try await Task.sleep(for:.milliseconds(30))
                }
            }
            let ranked=session.candidates.sorted {
                let lhs=$0.bounds.width*$0.bounds.height,rhs=$1.bounds.width*$1.bounds.height
                return lhs==rhs ? $0.id<$1.id:lhs>rhs
            }
            guard let subject=ranked.first else{throw JournalLiftError.noSubjects}
            if ranked.count>1 {
                let runner=ranked[1].bounds.width*ranked[1].bounds.height
                guard subject.bounds.width*subject.bounds.height>=runner*1.2 else{throw JournalLiftError.noSubjects}
            }
            session.selected=subject.id
            session.generate(length:3)
            while session.working {
                try Task.checkCancellation()
                try await Task.sleep(for:.milliseconds(30))
            }
            try Task.checkCancellation()
            guard let result=session.result else{throw JournalLiftError.noSubjects}
            return .motion(result)
        }
        // Do not silently flatten a multi-frame image into a static sticker.
        // The current motion model requires a real source video.
        if let image=CGImageSourceCreateWithData(picked.still as CFData,nil),CGImageSourceGetCount(image)>1 {
            throw JournalLiftError.invalidPhoto
        }
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("LayoutLift-"+UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        guard let batch=try await JournalSubjectLiftService.extractAll(picked.still,into:directory,filterFragments:true),
              batch.sourceBounds.count==batch.cutouts.count else{throw JournalLiftError.noSubjects}
        try Task.checkCancellation()
        let ranked=batch.sourceBounds.indices.sorted {
            let lhs=batch.sourceBounds[$0],rhs=batch.sourceBounds[$1]
            return lhs.width*lhs.height>rhs.width*rhs.height
        }
        guard let best=ranked.first else{throw JournalLiftError.noSubjects}
        if ranked.count>1 {
            let first=batch.sourceBounds[best],second=batch.sourceBounds[ranked[1]]
            guard first.width*first.height>=second.width*second.height*1.2 else{throw JournalLiftError.noSubjects}
        }
        let url=batch.cutouts[best]
        let cutout=try await Task.detached(priority:.userInitiated){try Data(contentsOf:url)}.value
        try Task.checkCancellation()
        return .still(original:picked.still,cutout:cutout)
    }
}

enum JournalLayoutPreparedMedia {
    case photo(PickedPaperBackground)
    case sticker(JournalLayoutPreparedSticker)

    /// Identical immutable source bytes are shared by all cutouts. Keep the
    /// resource ceiling while avoiding charging one photo N times.
    static func uniqueByteCounts(_ media:[Self])->[Int] {
        var seen=Set<Data>(),counts:[Int]=[]
        func add(_ data:Data) {
            if seen.insert(data).inserted {counts.append(data.count)}
        }
        for item in media {
            switch item {
            case .photo(let source):
                add(source.still);if let movie=source.movie {add(movie)}
            case .sticker(.still(let original,let cutout)):
                add(original);add(cutout)
            case .sticker(.motion(let result)):
                add(result.still);add(result.movie)
                for frame in result.frames {add(frame)}
            }
        }
        return counts
    }
    static func reviewThumbnails(_ media:[Self]) async throws -> [CGImage?] {
        let worker=Task.detached(priority:.userInitiated) {
            try media.map {item -> CGImage? in
                try Task.checkCancellation()
                let bytes:Data?
                switch item {
                case .photo(let source):bytes=source.still
                case .sticker(.still(_,let cutout)):bytes=cutout
                case .sticker(.motion(let result)):bytes=result.frames.first
                }
                return bytes.flatMap{JournalImportPreview.thumbnail($0,maxPixel:256)}
            }
        }
        let images=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return images
    }
    // Keep batch-wide byte comparisons off the interaction actor, retaining
    // the same exact deduplication and budget semantics as the store.
    static func uniqueByteCountsAsync(_ media:[Self]) async throws -> [Int] {
        let worker=Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            let counts=uniqueByteCounts(media)
            try Task.checkCancellation()
            return counts
        }
        return try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
    }
    var byteCount:Int {
        switch self {
        case .photo(let item):return item.still.count+(item.movie?.count ?? 0)
        case .sticker(let item):return item.byteCount
        }
    }
}

/// An exceptional recovery path, not a second picker. The original item
/// stays fixed and choosing a subject returns bytes to the pending import.
struct JournalLayoutStaticSubjectPicker:View {
    let source:PickedPaperBackground
    let save:(Data)throws->Void
    @Environment(\.dismiss) private var dismiss
    @State private var options:[Option]=[]
    @State private var selected:Int?
    @State private var busy=true
    @State private var message:String?
    private struct Option:Identifiable {
        let id:Int
        let image:UIImage
        let data:Data
    }
    // Concrete leaf views keep the manual recovery screen within both the
    // Debug and iPhoneOS Release compiler's type-check budget.
    private func subjectTile(_ option:Option)->some View {
        let chosen=selected==option.id
        let tint:Color=chosen ? Color.accentColor.opacity(0.15):Color.secondary.opacity(0.08)
        return Button {selected=option.id} label:{
            Image(uiImage:option.image).resizable().scaledToFit()
                .frame(height:92).frame(maxWidth:.infinity)
                .padding(8).background(tint,in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain)
            .accessibilityLabel(studioText("主体","Subject")+" "+String(option.id+1))
            .accessibilityAddTraits(chosen ? .isSelected:[])
    }
    private var subjectGrid:some View {
        LazyVGrid(columns:[GridItem(.adaptive(minimum:100),spacing:12)],spacing:12) {
            ForEach(options) {option in subjectTile(option)}
        }
    }
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:16) {
                    if let preview=JournalImportPreview.thumbnail(source.still,maxPixel:512) {
                        Image(uiImage:UIImage(cgImage:preview)).resizable().scaledToFit().frame(maxHeight:200)
                    }
                    if busy {ProgressView();Text(studioText("正在寻找主体","Finding subjects")).font(.caption)}
                    if !options.isEmpty {
                        subjectGrid
                        Button {
                            guard let option=options.first(where:{$0.id==selected}) else{return}
                            do {try save(option.data);dismiss()} catch {message=error.localizedDescription}
                        } label:{Text(studioText("使用选中主体","Use selected subject")).frame(maxWidth:.infinity,minHeight:44)}
                            .buttonStyle(.borderedProminent).disabled(selected==nil)
                    }
                    if let message {Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)}
                }.padding(20)
            }.navigationTitle(studioText("选择主体","Choose subject"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.cancellationAction){Button(MomentL10n.text("Cancel")){dismiss()}}}
        }.task {
            let dir=FileManager.default.temporaryDirectory.appendingPathComponent("LayoutManual-"+UUID().uuidString,isDirectory:true)
            defer {try? FileManager.default.removeItem(at:dir)}
            do {
                guard let result=try await JournalSubjectLiftService.extractAll(source.still,into:dir,filterFragments:false),
                      !result.cutouts.isEmpty else{throw JournalLiftError.noSubjects}
                try Task.checkCancellation()
                var next:[Option]=[]
                var bytes=0
                for (index,url) in result.cutouts.enumerated() {
                    try Task.checkCancellation()
                    let data=try await Task.detached(priority:.userInitiated){try Data(contentsOf:url)}.value
                    guard data.count<=40_000_000-bytes,let cg=JournalImportPreview.thumbnail(data,maxPixel:200) else{continue}
                    bytes+=data.count;next.append(Option(id:index,image:UIImage(cgImage:cg),data:data))
                }
                guard !next.isEmpty else{throw JournalLiftError.noSubjects}
                options=next;selected=next.count==1 ? next.first?.id:nil;busy=false
            } catch {
                guard !Task.isCancelled else{return}
                busy=false;message=studioText("未找到可分离主体。返回后可以改为原图导入。","No separable subject. Go back to import the original instead.")
            }
        }
    }
}

/// Production multi-selection path. The same tracking session used by the
/// manual editor processes one source at a time and rejects ambiguous tracks.
@MainActor
struct DynamicStickerBatchEditor:View {
    var initialSources:[PickedPaperBackground]=[]
    let save:([JournalLayoutPreparedMedia])throws->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var picker=false
    @State private var pickerSelection:[JournalImportSelection]=[]
    @State private var manual=false
    @State private var started=false
    @State private var task:Task<Void,Never>?
    @State private var token=UUID()
    private enum Input {
        case provider(JournalImportSelection)
        case picked(PickedPaperBackground)
    }
    @State private var inputs:[Input]=[]
    @State private var sourceCache:[Int:PickedPaperBackground]=[:]
    @State private var sessions:[Int:DynamicStickerSession]=[:]
    @State private var tiles:[JournalSubjectReviewTile]=[]
    @State private var selection=JournalSubjectReviewSelection()
    @State private var results:[JournalSubjectReviewID:JournalLayoutPreparedMedia]=[:]
    @State private var failedSources:Set<Int>=[]
    @State private var failedTracks:Set<JournalSubjectReviewID>=[]
    @State private var motionChoice=JournalSubjectMotionChoice()
    @State private var showRecovery=false
    @State private var completed=0
    @State private var count=0
    @State private var tracking=false
    @State private var loadingSubjects=false
    @State private var trackingHasMotion=false
    @State private var message:String?
    @State private var manualIndex:Int?
    @State private var manualCandidate:JournalSubjectReviewID?
    @State private var manualCommitted=false

    var body:some View {
        NavigationStack {
            reviewContent.navigationTitle(studioText("贴纸预览","Preview stickers"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {
                        Button(MomentL10n.text("Cancel")) {stop();dismiss()}
                    }
                    ToolbarItem(placement:.primaryAction) {
                        Button {picker=true} label:{Image(systemName:"photo.on.rectangle")}
                            .accessibilityLabel(studioText("选择实况照片","Choose Live Photos")).disabled(task != nil)
                    }
                }
        }
        .presentationDetents([.fraction(0.64),.large])
        .sheet(isPresented:$picker) {
            NavigationStack {
                JournalInlinePhotoPicker(limit:JournalFreeStickerImport.limit,mixed:false,preselected:pickerSelection) {pickerSelection=$0}
                    .navigationTitle(studioText("选择实况照片","Choose Live Photos")).navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement:.cancellationAction) {Button(MomentL10n.text("Cancel")) {picker=false;pickerSelection=[]}}
                        ToolbarItem(placement:.confirmationAction) {
                            Button(studioText("添加","Add")) {
                                let inputs=pickerSelection.map(Input.provider)
                                picker=false;pickerSelection=[];begin(inputs)
                            }.disabled(pickerSelection.isEmpty)
                        }
                    }
            }
        }
        .sheet(isPresented:$manual,onDismiss:{if manualCommitted {dismiss()}}) {
            DynamicStickerEditor(initialSource:manualIndex.flatMap{sourceCache[$0]},allowSourceChange:manualIndex==nil) {result in
                guard let index=manualIndex else {try save([.sticker(.motion(result))]);manualCommitted=true;return}
                let media=JournalLayoutPreparedMedia.sticker(.motion(result))
                if let id=manualCandidate {
                    guard failedTracks.contains(id),JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(Array(results.values)+[media])) else{throw PersonalStorageError.invalid}
                    results[id]=media;failedTracks.remove(id);motionChoice.overrides[id]=true
                    let preview=result.frames.first.flatMap{JournalImportPreview.thumbnail($0,maxPixel:256)}
                    if let position=tiles.firstIndex(where:{$0.id==id}) {
                        tiles[position]=JournalSubjectReviewTile(id:id,preview:preview,motion:true,original:false)
                    }
                    return
                }
                let id=JournalSubjectReviewID(source:index,ordinal:0)
                let other=Array(results.filter{$0.key.source != index}.values)
                guard JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(other+[media])) else{throw PersonalStorageError.invalid}
                sessions[index]?.cancel();sessions[index]=nil
                results=results.filter{$0.key.source != index};results[id]=media
                tiles.removeAll{$0.id.source==index}
                let preview=result.frames.first.flatMap{JournalImportPreview.thumbnail($0,maxPixel:256)}
                tiles.append(JournalSubjectReviewTile(id:id,preview:preview,motion:true,original:false))
                selection.replace(source:index,count:1,limit:JournalFreeStickerImport.limit)
                if !selection.selected.contains(id) {selection.toggle(id,limit:JournalFreeStickerImport.limit)}
                failedSources.remove(index);failedTracks=failedTracks.filter{$0.source != index}
            }
        }
        .onAppear {
            if !started {
                started=true
                if initialSources.isEmpty {picker=true}
                else {begin(Array(initialSources.prefix(JournalFreeStickerImport.limit)).map(Input.picked))}
            }
        }
        .onChange(of:phase) {_,value in
            if value == .background && task != nil {
                interrupt()
                failedSources.formUnion(inputs.indices.filter{index in
                    !tiles.contains(where:{$0.id.source==index})
                })
                message=studioText("处理已中断，可继续重试。","Processing interrupted. You can retry.")
            }
        }
        .onDisappear {if !manual && !picker {stop()}}
    }

    private var reviewContent:some View {
        VStack(spacing:0) {
            JournalSubjectReviewHeader(found:tiles.count,selected:selection.selected.count,
                allSelected:selection.selected.count==min(selection.available.count,JournalFreeStickerImport.limit),showToggle:!tiles.isEmpty,disabled:tracking,
                toggle:{selection.toggleAll(limit:JournalFreeStickerImport.limit)})
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    JournalSubjectReviewGrid(tiles:displayTiles,selected:selection.selected,toggle:{id in
                        guard !tracking else{return}
                        selection.toggle(id,limit:JournalFreeStickerImport.limit)
                        UISelectionFeedbackGenerator().selectionChanged()
                    },toggleMotion:{id in changeMode(id)})
                    if task==nil && tiles.isEmpty {
                        Text(studioText("未找到可用贴纸","No usable stickers found")).font(.subheadline)
                            .foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:80)
                        if !failedSources.isEmpty {
                            Button(studioText("重试","Retry")) {load(failedSources.sorted())}.frame(minHeight:44)
                        } else if inputs.isEmpty {
                            Button(studioText("选择实况照片","Choose Live Photos")) {picker=true}.frame(minHeight:44)
                        }
                    }
                    if task==nil && (!failedSources.isEmpty || !failedTracks.isDisjoint(with:selection.selected)) {
                        DisclosureGroup(isExpanded:$showRecovery) {
                            reviewRecovery
                        } label:{
                            Text(studioText("查看未完成的素材","View unfinished items")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.padding(.horizontal,16).padding(.vertical,8)
            }.scrollIndicators(.hidden)
            reviewFooter
        }
    }
    @ViewBuilder private var reviewStatus:some View {
        if task != nil {
            ProgressView(value:Double(completed),total:Double(max(1,count)))
            Text(progressLabel).font(.caption).foregroundStyle(.secondary)
        }
        if let message {Text(message).font(.caption).foregroundStyle(.secondary)}
    }
    private var progressLabel:String {
        let phase=tracking
            ? (trackingHasMotion ? studioText("正在生成动态贴纸","Creating dynamic stickers"):studioText("正在准备贴纸","Preparing stickers"))
            : studioText("正在提取主体","Extracting subjects")
        return "\(phase) \(completed)/\(count)"
    }
    @ViewBuilder private var reviewRecovery:some View {
        if !failedSources.isEmpty {
            Text(studioText("未能识别的素材","Unavailable sources")+" \(failedSources.count)")
                .font(.caption).foregroundStyle(.secondary)
            Button(studioText("重试失败项","Retry unavailable items")) {load(failedSources.sorted())}
                .frame(minHeight:44).disabled(task != nil)
        }
        ForEach(failedTracks.intersection(selection.selected).sorted(),id:\.self) {id in
            JournalSubjectTrackRecovery(id:id,disabled:task != nil,still:{useStatic(id)},retry:{
                track([id],submitWhenReady:false)
            },manual:{
                manualIndex=id.source;manualCandidate=id;manual=true
            })
        }
        if task == nil && tiles.isEmpty && inputs.isEmpty {
            Button(studioText("选择实况照片","Choose Live Photos")) {picker=true}.frame(minHeight:44)
        }
        if task == nil,let index=failedSources.sorted().first(where:{sourceCache[$0] != nil}) {
            Button(studioText("手动选择主体","Choose subject manually")) {
                manualIndex=index;manualCandidate=nil;manual=true
            }.frame(minHeight:44)
        }
    }
    private var reviewFooter:some View {
        VStack(spacing:8) {
            reviewStatus
            if selection.selected.contains(where:{sessions[$0.source] != nil}) {
                JournalSubjectReviewModePicker(motion:motionChoice.batch ?? true,change:{changeMode(batch:$0)})
                    .disabled((task != nil && !loadingSubjects) || tracking)
                let dynamicCount=selection.ordered.filter{sessions[$0.source] != nil && wantsMotion($0)}.count
                if dynamicCount>0 && dynamicCount<selection.selected.count {
                    Text(studioText("静态 \(selection.selected.count-dynamicCount) · 动态 \(dynamicCount)","Still \(selection.selected.count-dynamicCount) · Dynamic \(dynamicCount)"))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Text("\(selection.selected.count) / \(JournalFreeStickerImport.limit)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Button {
                if canUseReady {
                    selection.restore(Set(readyIDs),explicitSingleChoice:selection.explicitSingleChoice,autoSelectNew:selection.autoSelectNew)
                }
                confirm()
            } label:{
                Text(canUseReady ? studioText("仅使用已就绪的 \(readyIDs.count) 张","Use \(readyIDs.count) ready stickers")
                     : loadingSubjects ? studioText("使用已选的 \(selection.selected.count) 张","Use \(selection.selected.count) selected")
                     : studioText("确认使用","Use stickers")+" (\(selection.selected.count))")
                    .font(.body.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.borderedProminent).buttonBorderShape(.roundedRectangle(radius:12))
                .disabled((task != nil && !loadingSubjects) || tracking || selection.selected.isEmpty || selection.selected.count>JournalFreeStickerImport.limit)
                .accessibilityIdentifier("subject-review-confirm")
        }.padding(.horizontal,16).padding(.vertical,12).background(.regularMaterial)
    }

    private func wantsMotion(_ id:JournalSubjectReviewID)->Bool {motionChoice.motion(id,defaultMotion:true)}
    private func ready(_ id:JournalSubjectReviewID)->JournalLayoutPreparedMedia? {
        guard let media=results[id] else{return nil}
        if sessions[id.source] != nil && !motionChoice.matches(media,id:id,defaultMotion:true) {return nil}
        return media
    }
    private var readyIDs:[JournalSubjectReviewID] {selection.ordered.filter{ready($0) != nil}}
    private var canUseReady:Bool {task==nil && !failedTracks.isDisjoint(with:selection.selected) && !readyIDs.isEmpty}
    private func changeMode(_ id:JournalSubjectReviewID?=nil,batch:Bool?=nil) {
        guard (task==nil || loadingSubjects),!tracking else{return}
        if let id {motionChoice.toggle(id,defaultMotion:true);failedTracks.remove(id)}
        else if let batch {motionChoice.setBatch(batch);failedTracks.removeAll()}
        results=results.filter {id,media in
            sessions[id.source]==nil || motionChoice.matches(media,id:id,defaultMotion:true)
        }
    }
    private var displayTiles:[JournalSubjectReviewTile] {
        tiles.sorted{$0.id<$1.id}.map {tile in
            let selectable=sessions[tile.id.source] != nil
            return JournalSubjectReviewTile(id:tile.id,preview:tile.preview,motion:selectable ? wantsMotion(tile.id):tile.motion,original:false,failed:failedTracks.contains(tile.id),motionSelectable:selectable && (task==nil || loadingSubjects) && !tracking)
        }
    }
    private func useStatic(_ id:JournalSubjectReviewID) {
        guard task==nil,phase == .active,failedTracks.contains(id),let session=sessions[id.source] else{return}
        do {
            let media=JournalLayoutPreparedMedia.sticker(try session.staticReviewCandidate(id.ordinal))
            guard JournalImportBudget.fits(adding:0,occupied:JournalLayoutPreparedMedia.uniqueByteCounts(Array(results.values)+[media])) else{throw PersonalStorageError.invalid}
            motionChoice.overrides[id]=false
            results[id]=media;failedTracks.remove(id);message=nil
        } catch {message=error.localizedDescription}
    }

    private func interrupt() {
        token=UUID();task?.cancel();task=nil;tracking=false;loadingSubjects=false
        for session in sessions.values where session.working {session.stopTracking()}
    }
    private func stop() {
        interrupt()
        for session in sessions.values {session.cancel()}
        sessions=[:]
    }
    private func begin(_ next:[Input]) {
        guard task==nil,!next.isEmpty else{return}
        stop()
        inputs=next;sourceCache=[:];tiles=[];selection = .init();results=[:]
        failedSources=[];failedTracks=[];message=nil;motionChoice = .init();showRecovery=false
        load(Array(inputs.indices))
    }
    private func load(_ indices:[Int]) {
        guard task==nil,!indices.isEmpty else{return}
        let epoch=UUID();token=epoch;completed=0;count=indices.count;message=nil;loadingSubjects=true
        task=Task { @MainActor in
            defer {if token==epoch {task=nil;loadingSubjects=false}}
            for index in indices {
                guard !Task.isCancelled,token==epoch,inputs.indices.contains(index) else{return}
                do {
                    let picked:PickedPaperBackground
                    if let cached=sourceCache[index] {picked=cached}
                    else {
                        switch inputs[index] {
                        case .provider(let item):
                            if item.sweepAsset,let id=item.assetID {picked=try await PaperBackgroundLoader.loadSweepAsset(id,photosOnly:false,mixed:false)}
                            else {picked=try await PaperBackgroundLoader.load(item.provider)}
                        case .picked(let value):picked=value
                        }
                        guard !Task.isCancelled,token==epoch else{return}
                        let occupied=sourceCache.values.map{$0.still.count+($0.movie?.count ?? 0)}
                        guard JournalImportBudget.fits(adding:picked.still.count+(picked.movie?.count ?? 0),occupied:occupied) else{throw PersonalStorageError.invalid}
                        sourceCache[index]=picked
                    }
                    let session=try await DynamicStickerSession.reviewSource(picked,acceptsLongVideo:false)
                    guard !Task.isCancelled,token==epoch else{session.cancel();return}
                    let thumbnails:[CGImage?]
                    do {thumbnails=try await session.reviewThumbnails()}
                    catch {session.cancel();throw error}
                    guard !Task.isCancelled,token==epoch else{session.cancel();return}
                    sessions[index]?.cancel();sessions[index]=session
                    let choices=session.reviewCandidates
                    tiles.removeAll{$0.id.source==index}
                    tiles.append(contentsOf:choices.indices.map {ordinal in
                        JournalSubjectReviewTile(id:.init(source:index,ordinal:ordinal),preview:thumbnails[ordinal],motion:true,original:false)
                    })
                    selection.replace(source:index,count:choices.count,limit:JournalFreeStickerImport.limit)
                    failedSources.remove(index)
                } catch {
                    guard !Task.isCancelled,token==epoch else{return}
                    failedSources.insert(index)
                }
                completed+=1
            }
        }
    }

    private func confirm() {
        let ids=selection.ordered
        guard (task==nil || loadingSubjects),!tracking,phase == .active,(1...JournalFreeStickerImport.limit).contains(ids.count) else{return}
        if loadingSubjects {
            interrupt()
            failedSources.formUnion(inputs.indices.filter{index in !tiles.contains(where:{$0.id.source==index})})
            selection.restore(Set(ids),explicitSingleChoice:selection.explicitSingleChoice,autoSelectNew:false)
        }
        let unresolved=ids.filter{ready($0)==nil}
        if unresolved.isEmpty {
            let chosen=ids.compactMap(ready)
            guard chosen.count==ids.count else{return}
            do {try save(chosen);stop();dismiss()}
            catch {message=error.localizedDescription}
            return
        }
        track(unresolved,submitWhenReady:true)
    }

    private func track(_ unresolved:[JournalSubjectReviewID],submitWhenReady:Bool) {
        guard task==nil,!unresolved.isEmpty else{return}
        let epoch=UUID();token=epoch;tracking=true;trackingHasMotion=false;completed=0;count=unresolved.count;message=nil
        failedTracks.subtract(unresolved)
        task=Task { @MainActor in
            defer {if token==epoch {task=nil;tracking=false}}
            for id in unresolved {
                guard !Task.isCancelled,token==epoch else{return}
                do {
                    guard let session=sessions[id.source] else{throw JournalLiftError.noSubjects}
                    let media:JournalLayoutPreparedMedia
                    if wantsMotion(id) {
                        media = .sticker(.motion(try await session.prepareDeferredReviewCandidate(id.ordinal)))
                    } else {
                        media = .sticker(try await session.prepareStaticReviewCandidate(id.ordinal))
                    }
                    guard !Task.isCancelled,token==epoch else{return}
                    let occupied=try await JournalLayoutPreparedMedia.uniqueByteCountsAsync(Array(results.values)+[media])
                    guard !Task.isCancelled,token==epoch else{return}
                    guard JournalImportBudget.fits(adding:0,occupied:occupied) else{throw PersonalStorageError.invalid}
                    results[id]=media
                } catch {
                    guard !Task.isCancelled,token==epoch else{return}
                    failedTracks.insert(id)
                }
                completed+=1
            }
            guard !Task.isCancelled,token==epoch else{return}
            task=nil;tracking=false
            if submitWhenReady,failedTracks.isDisjoint(with:selection.selected) {confirm()}
        }
    }
}

struct DynamicStickerEditor:View {
    var initialSource:PickedPaperBackground?=nil
    var allowSourceChange=true
    let save:(DynamicStickerResult)throws->Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session=DynamicStickerSession()
    @State private var picker=false
    @State private var time=0.0
    @State private var length=2.0
    @State private var saveError:String?
    @State private var didLoadInitialSource=false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:14) {
                    if let source=session.source {
                        Image(uiImage:source).resizable().scaledToFit().frame(maxHeight:200)
                        if session.duration>0.3 {
                            Slider(value:$time,in:0...max(0.01,session.duration-0.25),onEditingChanged:{active in if !active{session.seek(time)}})
                                .disabled(session.working)
                            Text("Start: "+String(format:"%.1f",time)+" s").font(.caption)
                        }
                        Text("Choose the subject to track").font(.headline)
                        ScrollView(.horizontal){
                            HStack {
                                ForEach(session.candidates){candidate in
                                    Button {
                                        if session.selected != candidate.id {session.result=nil;saveError=nil}
                                        session.selected=candidate.id
                                    } label:{
                                        Image(uiImage:candidate.preview).resizable().scaledToFit().frame(width:76,height:76)
                                            .padding(5).background(session.selected==candidate.id ? Color.accentColor.opacity(0.18):Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
                                    }.buttonStyle(.plain).disabled(session.working)
                                        .accessibilityLabel("Subject "+String(candidate.id+1))
                                        .accessibilityAddTraits(session.selected==candidate.id ? .isSelected:[])
                                }
                            }
                        }
                        Slider(value:$length,in:0.25...3,step:0.25).disabled(session.working)
                            .onChange(of:length){_,_ in session.result=nil;saveError=nil}
                        Text("Clip: "+String(format:"%.2f",length)+" s").font(.caption)
                        Button("Generate dynamic sticker"){session.generate(length:length)}.buttonStyle(.borderedProminent)
                            .disabled(session.selected==nil || session.working)
                    }
                    if let result=session.result {
                        let paused=scenePhase != .active || reducedMotion
                        TimelineView(.animation(minimumInterval:1/Double(result.fps),paused:paused)){context in
                            let i=paused ? 0:Int(context.date.timeIntervalSinceReferenceDate*Double(result.fps))%result.frames.count
                            if let image=UIImage(data:result.frames[i]){Image(uiImage:image).resizable().scaledToFit().frame(height:140)}
                        }
                        Button("Add to journal"){do{try save(result);dismiss()}catch{saveError=error.localizedDescription}}.buttonStyle(.borderedProminent)
                    }
                    if session.working {ProgressView(value:session.progress);Text("Processing locally").font(.caption)}
                    if let error=session.error ?? saveError {Text(error).font(.footnote).foregroundStyle(.red)}
                    if allowSourceChange {Button("Choose Live Photo"){picker=true}.disabled(session.working)}
                }.padding()
            }.navigationTitle("Dynamic Sticker").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){session.cancel();dismiss()}}}
        }.sheet(isPresented:$picker){PaperBackgroundPicker(kind:.live) { provider in
             picker=false
             if let provider {time=0;session.load(provider)}
         }}
            .onAppear {
                guard !didLoadInitialSource,let initialSource else{return}
                didLoadInitialSource=true;session.acceptsLongVideo = !allowSourceChange;session.load(initialSource)
            }
            .onChange(of:scenePhase){_,phase in
                if phase == .background && session.working {
                    session.cancel();saveError="Processing interrupted. Choose the Live Photo again."
                }
            }
            .onDisappear{session.cancel()}
    }
}
enum JournalDynamicPlayback {
    /// Decode only the resolution actually needed by the rendered artwork.
    /// All active items can play; large pages don't allocate full-size frames
    /// for each small sticker.
    static func tier(logical:CGSize,unit:CGFloat,displayScale:CGFloat)->JournalPreviewTier {
        let edge=max(logical.width,logical.height)*unit*displayScale
        return edge.isFinite && edge<=160 ? .small:.medium
    }

    static func index(elapsed:Double,fps:Int,count:Int)->Int? {
        guard elapsed.isFinite,elapsed>=0,(1...12).contains(fps),(2...36).contains(count) else{return nil}
        let period=Double(count)/Double(fps)
        let phase=elapsed.truncatingRemainder(dividingBy:period)
        return min(count-1,Int(phase*Double(fps)))
    }
}

@MainActor
struct JournalDynamicStickerFrame:View {
    let motion:JournalDynamicSticker
    let store:PersonalStore
    let still:UIImage
    let layer:PersonalLayer
    let unit:CGFloat
    var playing=true
    @State private var frame:UIImage?
    @State private var frameKey:String?
    @State private var frameOwner:String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.journalMotionLoad) private var motionLoad
    @Environment(\.notebookPlaybackScope) private var notebookPlayback
    @State private var playbackToken:UUID?
    private var continuityKey:String? {
        notebookPlayback?.key("sticker|"+layer.id.uuidString+"|"+motion.frames.joined(separator:",")+"|"+String(motion.fps))
    }
    private struct Playback:Equatable {
        let motion:JournalDynamicSticker
        let tier:JournalPreviewTier
        let active:Bool
        let sampleRate:Int
        let owner:String
    }
    var body:some View {
        // Notebook sheets change geometry continuously; keep one frame
        // tier through browse/zoom/read so a threshold crossing cannot
        // cancel decoding. Editing still uses the size-adaptive tier.
        let tier:JournalPreviewTier=notebookPlayback == nil
            ? JournalDynamicPlayback.tier(logical:layer.logicalSize(),unit:unit,displayScale:displayScale)
            : .medium
        let owner=continuityKey ?? ("editor|"+layer.id.uuidString+"|"+motion.frames.joined(separator:",")+"|"+String(motion.fps))
        let playback=Playback(motion:motion,tier:tier,active:playing && scenePhase == .active && !reducedMotion,
            sampleRate:JournalPlaybackBudget.sampleRate(activeCount:motionLoad,preferred:motion.fps),owner:owner)
        let retained=continuityKey.flatMap { notebookPlayback?.continuity.lastFrame($0) }
        let localValid=frameOwner==owner && frame != nil && motion.frames.contains(frameKey ?? "")
        let candidateKey=localValid ? frameKey:retained?.key
        let candidate=localValid ? frame:retained?.image
        // When a visible sheet exits the decoder budget, hold its cached
        // presentation instead of visibly jumping back to its poster.
        let canHold=notebookPlayback != nil && scenePhase == .active && !reducedMotion
        let showingFrame=(playback.active || canHold) && candidate != nil && motion.frames.contains(candidateKey ?? "")
        let image=showingFrame ? (candidate ?? still):still
        let cropped=JournalStickerAlpha.crop(image,trim:layer.templateStickerTrim) ?? image
        let visible=JournalStickerRefineRaster.apply(cropped,recipe:layer.refinement,key:(showingFrame ? (candidateKey ?? layer.sticker):layer.sticker)+String(describing:layer.templateStickerTrim))
        PersonalCutout(image:JournalStickerGradeRaster.apply(visible,layer:layer,frameKey:showingFrame ? candidateKey:nil),whiteEdge:layer.whiteEdge,edge:layer.displayEdge,
            width:layer.displayEdgeWidth,hasShadow:layer.displayShadow,customTint:layer.customEdge?.color,
            backingTint:layer.backing?.color,raised:layer.raisedShadow==true,outlinePattern:layer.outlinePattern,
            outlineGap:layer.outlineGap ?? 0,outlineUnit:unit*layer.displayScale,material:layer.material,materialUnit:unit*layer.displayScale)
            .task(id:playback) {
                let token=UUID()
                playbackToken=token
                // Cadence, tier and route changes are not a new asset. Keep
                // the valid sample until a replacement has actually decoded.
                if frameOwner != playback.owner {
                    frame=nil;frameKey=nil;frameOwner=playback.owner
                }
                defer {if playbackToken==token {playbackToken=nil}}
                guard playback.active,playback.motion.valid else {
                    // Inactive sheets use the bounded shared last-frame cache.
                    // Do not retain decoded pixels in every mounted page.
                    frame=nil;frameKey=nil
                    return
                }
                let span=JournalTrace.begin("DynamicStickerPlayback")
                defer {JournalTrace.end(span)}
                let started=ProcessInfo.processInfo.systemUptime
                let scope=notebookPlayback
                let sharedKey=continuityKey
                if let scope,let sharedKey {
                    _=scope.continuity.elapsed(sharedKey,now:started)
                    if let cached=scope.continuity.lastFrame(sharedKey),playback.motion.frames.contains(cached.key) {
                        if frame==nil {frame=cached.image;frameKey=cached.key}
                    }
                }
                let clock=ContinuousClock()
                let tick=Duration.nanoseconds(Int64(1_000_000_000/playback.sampleRate))
                while !Task.isCancelled,playbackToken==token {
                    let deadline=clock.now+tick
                    let now=ProcessInfo.processInfo.systemUptime
                    let elapsed:TimeInterval
                    if let scope,let sharedKey {elapsed=scope.continuity.elapsed(sharedKey,now:now)}
                    else {elapsed=now-started}
                    if let index=JournalDynamicPlayback.index(elapsed:elapsed,fps:playback.motion.fps,count:playback.motion.frames.count) {
                        let key=playback.motion.frames[index]
                        if key != frameKey,let decoded=await store.paperImage(key,tier:playback.tier) {
                            guard !Task.isCancelled,playbackToken==token else{return}
                            frame=decoded;frameKey=key;frameOwner=playback.owner
                            if let scope,let sharedKey {scope.continuity.remember(decoded,frame:key,for:sharedKey)}
                        }
                    }
                    // Retain the last valid frame on a transient decode miss;
                    // elapsed time skips late frames rather than queuing work.
                    do {try await clock.sleep(until:max(deadline,clock.now + tick/2))}
                    catch {return}
                }
            }.allowsHitTesting(false)
    }
}
