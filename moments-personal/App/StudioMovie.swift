import SwiftUI
import AVFoundation

extension JournalPageRevealRecipe {
    func progress(at seconds:Double, order:Int)->Double {
        guard effect != .none else{return 1}
        let t=min(1,max(0,(seconds-delay(order))/duration))
        return 1-pow(1-t,3)
    }
}

struct StudioSample:ViewModifier {
    let seconds:Double?
    let recipe:JournalPageRevealRecipe?
    let order:Int
    @ViewBuilder func body(content:Content)->some View {
        if let seconds,let recipe {
            let t=recipe.progress(at:seconds,order:order)
            content.opacity(t)
                .scaleEffect(recipe.scale+(1-recipe.scale)*t)
                .offset(y:recipe.lift*(1-t))
                .modifier(StudioSampleWipe(active:recipe.coastalWipe == true && t<1,progress:t))
        } else {content}
    }
}

private struct StudioSampleWipe:ViewModifier {
    let active:Bool
    let progress:Double
    @ViewBuilder func body(content:Content)->some View {
        if active {content.mask {Rectangle().scaleEffect(x:1,y:progress,anchor:.top)}}
        else {content}
    }
}

/// Freeze the original artwork and layout when the share sheet opens.
/// Sample movie time, sticker frames and reveal time from one monotonic clock.
@MainActor
enum StudioMovie {
    /// Shared by export and the paper eyedropper. Substitution is local to
    /// this frame; never change the stored page or another layer's poster.
    static func sampledInputs(page:PersonalPage,images:[String:UIImage],trim:[UUID:UIImage],
                              samples:[String:UIImage],time:Double,frameData:(String)->Data?)
        throws -> (page:PersonalPage,images:[String:UIImage],trim:[UUID:UIImage]) {
        var rendered=page,media=images,frameTrim=trim
        if let bg=page.paperBackground,let key=bg.movie {
            guard let sample=samples[key] else{throw PersonalStorageError.invalid}
            // The background poster may also be used by a static layer.
            // Give only the temporary background its own sampled pixels.
            let key = "movie-background-" + bg.id
            media[key] = sample
            rendered.paperBackground = PaperBackgroundAsset(still: key, movie: nil)
        }
        for (i,item) in page.items.enumerated() where item.motionPaused != true {
            let key=item.id.uuidString
            if let movie=item.photoMovie {
                guard let sample=samples[movie] else{throw PersonalStorageError.invalid}
                media[key]=sample
            } else if let sequence=item.dynamicSticker,sequence.valid {
                guard let index=JournalDynamicPlayback.index(elapsed:time,fps:sequence.fps,count:sequence.frames.count),
                      let bytes=frameData(sequence.frames[index]) else{throw PersonalStorageError.invalid}
                media[key]=try StickerShareExport.decode(bytes,maximum:512)
            } else {continue}
            rendered.items[i].sticker=key
            // A cached cover crop belongs to the still, not the sampled frame.
            // The normalized layer trim is applied to each sample exactly once.
            frameTrim.removeValue(forKey:item.id)
        }
        return (rendered,media,frameTrim)
    }

    static func renderFrame(page:PersonalPage,theme:PaperTheme,images:[String:UIImage],trim:[UUID:UIImage],
                            samples:[String:UIImage],time:Double,frameData:(String)->Data?)throws->UIImage {
        let frame=try sampledInputs(page:page,images:images,trim:trim,samples:samples,time:time,frameData:frameData)
        return try JournalExport.render(day:"",page:frame.page,theme:theme,images:frame.images,trimmedImages:frame.trim,sampleTime:time)
    }

    static func previewDuration(page:PersonalPage,store:PersonalStore) async throws -> Double {
        var duration:Double=0
        var keys=Set<String>()
        if let key=page.paperBackground?.movie {keys.insert(key)}
        for layer in page.items where layer.motionPaused != true {
            if let decoration=layer.decorationMotion,decoration.valid,!decoration.paused {duration=max(duration,decoration.cycleDuration/decoration.speed)}
            if let movie=layer.photoMovie {keys.insert(movie)}
            else if let sequence=layer.dynamicSticker,sequence.valid {
                duration=max(duration,Double(sequence.frames.count)/Double(sequence.fps))
            }
        }
        for key in keys.sorted() {
            try Task.checkCancellation()
            guard let url=store.paperMovieURL(key) else {throw PersonalStorageError.unavailable}
            let length=try await AVURLAsset(url:url).load(.duration).seconds
            guard length.isFinite,length>0 else{throw PersonalStorageError.invalid}
            duration=max(duration,length)
        }
        guard duration.isFinite,duration>0 else{throw PersonalStorageError.invalid}
        return duration
    }

    static func previewMovieSamples(page:PersonalPage,store:PersonalStore,time:Double) async throws -> [String:UIImage] {
        guard time.isFinite,time>=0 else {throw PersonalStorageError.invalid}
        var keys=Set(page.items.filter{$0.motionPaused != true}.compactMap(\.photoMovie))
        if let key=page.paperBackground?.movie {keys.insert(key)}
        let side=min(640,max(128,Int(sqrt(2_000_000.0/Double(max(1,keys.count))))))
        var samples:[String:UIImage]=[:]
        for key in keys.sorted() {
            try Task.checkCancellation()
            guard let url=store.paperMovieURL(key) else {throw PersonalStorageError.unavailable}
            let asset=AVURLAsset(url:url)
            let length=try await asset.load(.duration).seconds
            guard length.isFinite,length>0 else {throw PersonalStorageError.invalid}
            let generator=AVAssetImageGenerator(asset:asset)
            generator.appliesPreferredTrackTransform=true
            generator.maximumSize=CGSize(width:side,height:side)
            generator.requestedTimeToleranceBefore=CMTime(value:1,timescale:24)
            generator.requestedTimeToleranceAfter=generator.requestedTimeToleranceBefore
            let moment=CMTime(seconds:time.truncatingRemainder(dividingBy:length),preferredTimescale:600)
            let sample=try await generator.image(at:moment)
            try Task.checkCancellation()
            samples[key]=UIImage(cgImage:sample.image)
        }
        return samples
    }

    static func export(page:PersonalPage, store:PersonalStore, theme:PaperTheme,
                       images:[String:UIImage],trim:[UUID:UIImage]) async throws -> URL {
        guard let bounds=page.fixedBounds else {throw PersonalStorageError.invalid}
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mp4")
        let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
        let width=900,height=Int((450*bounds.height/bounds.width).rounded())*2
        let input=AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height])
        let adapter=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height])
        guard writer.canAdd(input) else {throw PersonalStorageError.unavailable}
        writer.add(input)
        defer {
            if writer.status != .completed {
                if writer.status == .writing {writer.cancelWriting()}
                try? FileManager.default.removeItem(at:url)
            }
        }
        var clips:[String:(AVAssetImageGenerator,Double)]=[:]
        var movieKeys=Set(page.items.filter{$0.motionPaused != true}.compactMap(\.photoMovie))
        if let key=page.paperBackground?.movie {movieKeys.insert(key)}
        let maxSide=min(1280,Int(sqrt(12_000_000.0/Double(max(1,movieKeys.count)))))
        for key in movieKeys {
            guard let path=store.paperMovieURL(key) else {throw PersonalStorageError.unavailable}
            let asset=AVURLAsset(url:path)
            let duration=try await asset.load(.duration).seconds
            guard duration.isFinite,duration>0 else{throw PersonalStorageError.invalid}
            let g=AVAssetImageGenerator(asset:asset)
            g.appliesPreferredTrackTransform=true
            g.maximumSize=CGSize(width:maxSide,height:maxSide)
            g.requestedTimeToleranceBefore=CMTime(value:1,timescale:24)
            g.requestedTimeToleranceAfter=g.requestedTimeToleranceBefore
            clips[key]=(g,duration)
        }
        guard writer.startWriting() else {throw PersonalStorageError.unavailable}
        writer.startSession(atSourceTime:.zero)
        guard let pool=adapter.pixelBufferPool else {throw PersonalStorageError.unavailable}
        for frame in 0..<96 {
            try Task.checkCancellation()
            let time=Double(frame)/24
            var samples:[String:UIImage]=[:]
            for (key,(generator,length)) in clips {
                let moment=CMTime(seconds:time.truncatingRemainder(dividingBy:length),preferredTimescale:600)
                let sample=try await generator.image(at:moment)
                samples[key]=UIImage(cgImage:sample.image)
            }
            let start=Date()
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing,Date().timeIntervalSince(start)<15 else{throw PersonalStorageError.unavailable}
                try await Task.sleep(nanoseconds:5_000_000)
            }
            try autoreleasepool {
                let image=try renderFrame(page:page,theme:theme,images:images,trim:trim,
                    samples:samples,time:time,frameData:{store.bytes($0)})
                var target:CVPixelBuffer?
                guard let raster=image.cgImage,CVPixelBufferPoolCreatePixelBuffer(nil,pool,&target)==kCVReturnSuccess,
                      let target,CVPixelBufferLockBaseAddress(target,[])==kCVReturnSuccess else {throw PersonalStorageError.unavailable}
                do {
                    defer {CVPixelBufferUnlockBaseAddress(target,[])}
                    guard let context=CGContext(data:CVPixelBufferGetBaseAddress(target),width:width,height:height,bitsPerComponent:8,
                        bytesPerRow:CVPixelBufferGetBytesPerRow(target),space:CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo:CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)
                    else {throw PersonalStorageError.unavailable}
                    context.draw(raster,in:CGRect(x:0,y:0,width:width,height:height))
                }
                guard adapter.append(target,withPresentationTime:CMTime(value:Int64(frame),timescale:24)) else {throw PersonalStorageError.unavailable}
            }
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {throw PersonalStorageError.unavailable}
        return url
    }
}
