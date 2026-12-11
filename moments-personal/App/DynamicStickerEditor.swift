import SwiftUI
import AVFoundation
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
struct DynamicStickerResult {
    let frames:[Data]
    let still:Data
    let movie:Data
    let fps:Int
}
@MainActor final class DynamicStickerSession:ObservableObject {
    struct Candidate:Identifiable {
        let id:Int
        let bounds:CGRect
        let image:UIImage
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
    private var picked:PickedPaperBackground?
    private var directory:URL?
    private var task:Task<Void,Never>?
    private var selectionSampleTime:Double=0
    func cancel() {
        task?.cancel();task=nil;working=false
        if let directory {try? FileManager.default.removeItem(at:directory)}
        directory=nil
        picked=nil;source=nil;candidates=[];selected=nil;result=nil
        duration=0;progress=0;selectionSampleTime=0
    }
    func load(_ provider:NSItemProvider) {
        cancel();candidates=[];selected=nil;source=nil;result=nil;error=nil
        working=true
        task=Task { @MainActor in
            defer {if !Task.isCancelled {working=false;task=nil}}
            do {
                let picked=try await PaperBackgroundLoader.load(provider)
                guard let movie=picked.movie else{throw JournalLiftError.invalidPhoto}
                try Task.checkCancellation()
                let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
                directory=dir;self.picked=picked
                let url=dir.appendingPathComponent("source.mov")
                try movie.write(to:url,options:.atomic)
                let asset=AVURLAsset(url:url)
                duration=try await asset.load(.duration).seconds
                guard duration.isFinite,duration>0,duration<=10 else{throw JournalLiftError.invalidPhoto}
                try await sampleSelection(time:0)
            } catch {if !Task.isCancelled {self.error=error.localizedDescription}}
        }
    }
    func seek(_ time:Double) {
        guard !working,directory != nil else{return}
        working=true;error=nil;result=nil;selected=nil;candidates=[]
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
        guard let data=image.pngData() else{throw JournalLiftError.invalidPhoto}
        let output=directory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer{try? FileManager.default.removeItem(at:output)}
        guard let batch=try await JournalSubjectLiftService.extractAll(data,into:output,filterFragments:true),
              batch.cutouts.count==batch.sourceBounds.count else{throw JournalLiftError.noSubjects}
        try Task.checkCancellation()
        source=image;selectionSampleTime=time
        candidates=zip(batch.sourceBounds,batch.cutouts).enumerated().compactMap { index,pair in
            guard let image=UIImage(contentsOfFile:pair.1.path) else{return nil}
            return Candidate(id:index,bounds:pair.0,image:image)
        }
        guard !candidates.isEmpty else{throw JournalLiftError.noSubjects}
    }
    func generate(length:Double) {
        guard !working,let selected,let first=candidates.first(where:{$0.id==selected}),let picked,let movie=picked.movie,let directory else{return}
        working=true;error=nil;progress=0;result=nil
        task=Task { @MainActor in
            defer {if !Task.isCancelled {working=false;task=nil}}
            do {
                let span=min(3,length,duration-selectionSampleTime)
                let fps=12,count=min(36,Int(floor(span*Double(fps))))
                guard count>=2,let source else{throw JournalLiftError.invalidPhoto}
                let generator=try generator();defer{generator.cancelAllCGImageGeneration()}
                var previous=first.bounds,samples:[Sample]=[Sample(bounds:first.bounds,cutout:first.image)]
                for i in 1..<count {
                    try Task.checkCancellation()
                    let image=try await frame(generator,time:selectionSampleTime+Double(i)/Double(fps))
                    guard let png=image.pngData() else{throw JournalLiftError.invalidPhoto}
                    let output=directory.appendingPathComponent(UUID().uuidString,isDirectory:true)
                    defer{try? FileManager.default.removeItem(at:output)}
                    guard let batch=try await JournalSubjectLiftService.extractAll(png,into:output,filterFragments:true),
                          batch.sourceBounds.count==batch.cutouts.count else{throw JournalLiftError.noSubjects}
                    // Reject weak or ambiguous tracks rather than substitute a different subject.
                    let ranked=batch.sourceBounds.indices.map { index -> (Int,CGFloat) in
                        let box=batch.sourceBounds[index],iou=DynamicStickerFeasibility.overlap(box,previous)
                        let distance=hypot(box.midX-previous.midX,box.midY-previous.midY)
                        let ratio=(box.width*box.height)/max(0.00001,previous.width*previous.height)
                        let score=iou-distance*0.6-abs(log(max(0.00001,ratio)))*0.12
                        return (index,score)
                    }.sorted{$0.1>$1.1}
                    guard let best=ranked.first,best.1>=0.16,
                          ranked.count==1 || best.1-ranked[1].1>=0.08,
                          let cutout=UIImage(contentsOfFile:batch.cutouts[best.0].path) else{throw JournalLiftError.noSubjects}
                    previous=batch.sourceBounds[best.0]
                    samples.append(Sample(bounds:previous,cutout:cutout))
                    progress=Double(i)/Double(count)
                }
                let union=samples.reduce(CGRect.null){$0.union($1.bounds)}
                    .insetBy(dx:-0.025,dy:-0.025).intersection(CGRect(x:0,y:0,width:1,height:1))
                guard !union.isEmpty,!union.isNull else{throw JournalLiftError.invalidMask}
                let scale=min(1,640/max(union.width*source.size.width,union.height*source.size.height))
                let size=CGSize(width:max(1,ceil(union.width*source.size.width*scale)),height:max(1,ceil(union.height*source.size.height*scale)))
                let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
                var frames:[Data]=[],total=0
                for sample in samples {
                    try Task.checkCancellation()
                    let data=UIGraphicsImageRenderer(size:size,format:format).pngData { _ in
                        let b=sample.bounds
                        sample.cutout.draw(in:CGRect(x:(b.minX-union.minX)/union.width*size.width,
                            y:(b.minY-union.minY)/union.height*size.height,width:b.width/union.width*size.width,height:b.height/union.height*size.height))
                    }
                    total+=data.count;guard total<=24_000_000 else{throw JournalLiftError.invalidMask}
                    frames.append(data)
                }
                result=DynamicStickerResult(frames:frames,still:picked.still,movie:movie,fps:fps)
                progress=1
            } catch {if !Task.isCancelled {self.error="Tracking failed. Choose the subject again or a shorter clip. "+error.localizedDescription}}
        }
    }
}
struct DynamicStickerEditor:View {
    let save:(DynamicStickerResult)throws->Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var session=DynamicStickerSession()
    @State private var picker=false
    @State private var time=0.0
    @State private var length=2.0
    @State private var saveError:String?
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
                                        Image(uiImage:candidate.image).resizable().scaledToFit().frame(width:76,height:76)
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
                    Button("Choose Live Photo"){picker=true}.disabled(session.working)
                }.padding()
            }.navigationTitle("Dynamic Sticker").navigationBarTitleDisplayMode(.inline)
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){session.cancel();dismiss()}}}
        }.sheet(isPresented:$picker){PaperBackgroundPicker(liveOnly:true){provider in picker=false;if let provider{time=0;session.load(provider)}}}
            .onChange(of:scenePhase){_,phase in
                if phase == .background && session.working {
                    session.cancel();saveError="Processing interrupted. Choose the Live Photo again."
                }
            }
            .onDisappear{session.cancel()}
    }
}
struct JournalDynamicStickerFrame:View {
    let motion:JournalDynamicSticker
    let store:PersonalStore
    let still:UIImage
    let layer:PersonalLayer
    let unit:CGFloat
    @State private var frame:UIImage?
    @State private var frameKey:String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    var body:some View {
        let image=frame ?? still
        let cropped=JournalStickerAlpha.crop(image,trim:layer.templateStickerTrim) ?? image
        let visible=JournalStickerRefineRaster.apply(cropped,recipe:layer.refinement,key:(frameKey ?? layer.sticker)+String(describing:layer.templateStickerTrim))
        PersonalCutout(image:visible,whiteEdge:layer.whiteEdge,edge:layer.displayEdge,
            width:layer.displayEdgeWidth,hasShadow:layer.displayShadow,customTint:layer.customEdge?.color,
            backingTint:layer.backing?.color,raised:layer.raisedShadow==true,outlinePattern:layer.outlinePattern,
            outlineGap:layer.outlineGap ?? 0,outlineUnit:unit*layer.displayScale)
            .task(id:scenePhase == .active && !reducedMotion ? motion.frames:[]) {
                guard scenePhase == .active,!reducedMotion,motion.valid else{frame=nil;frameKey=nil;return}
                let started=ProcessInfo.processInfo.systemUptime
                while !Task.isCancelled {
                    let index=Int((ProcessInfo.processInfo.systemUptime-started)*Double(motion.fps))%motion.frames.count
                    let image=await store.paperImage(motion.frames[index],tier:.medium)
                    guard !Task.isCancelled else{return}
                    frame=image;frameKey=image == nil ? nil:motion.frames[index]
                    try? await Task.sleep(nanoseconds:UInt64(1_000_000_000/motion.fps))
                }
            }.onDisappear{frame=nil}.allowsHitTesting(false)
    }
}
