import Foundation
import AVFoundation
import UIKit

/// Offline feasibility probe only: never modifies a journal or exposes a
/// production animated sticker. Sampled transparent PNGs are temporary.
enum DynamicStickerFeasibility {
    struct Report {
        let sampled:Int
        let tracked:Int
        let meanOverlap:CGFloat?
        let pngBytes:Int
        let elapsed:TimeInterval
        let frames:[URL]
    }
    static func overlap(_ a:CGRect,_ b:CGRect)->CGFloat {
        let intersection=a.intersection(b)
        guard !intersection.isNull,!intersection.isEmpty else{return 0}
        let common=intersection.width*intersection.height
        let union=a.width*a.height+b.width*b.height-common
        return union>0 ? common/union:0
    }
    static func matching(_ boxes:[CGRect],previous:CGRect?)->Int? {
        if let previous {
            guard let best=boxes.indices.max(by:{overlap(boxes[$0],previous)<overlap(boxes[$1],previous)}),
                  overlap(boxes[best],previous)>=0.15 else{return nil}
            return best
        }
        return boxes.indices.max(by:{boxes[$0].width*boxes[$0].height<boxes[$1].width*boxes[$1].height})
    }
    static func probe(movie:URL,output:URL) async throws -> Report {
        let asset=AVURLAsset(url:movie)
        let duration=try await asset.load(.duration).seconds
        guard duration.isFinite,duration>0,duration<=10 else{throw JournalLiftError.invalidPhoto}
        let generator=AVAssetImageGenerator(asset:asset)
        generator.appliesPreferredTrackTransform=true
        generator.maximumSize=CGSize(width:640,height:640)
        let count=min(12,max(2,Int(ceil(duration*4))))
        let start=ProcessInfo.processInfo.systemUptime
        var previous:CGRect?,overlaps:[CGFloat]=[],frames:[URL]=[],bytes=0
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
        for index in 0..<count {
            try Task.checkCancellation()
            let time=CMTime(seconds:duration*(Double(index)+0.5)/Double(count),preferredTimescale:600)
            guard let image=try? generator.copyCGImage(at:time,actualTime:nil),
                  let data=UIImage(cgImage:image).pngData() else{continue}
            let directory=output.appendingPathComponent("sample-\(index)")
            guard let source=try await JournalSubjectLiftService.extractAll(data,into:directory,filterFragments:true),
                  source.sourceBounds.count==source.cutouts.count,
                  let chosen=matching(source.sourceBounds,previous:previous) else{continue}
            let box=source.sourceBounds[chosen]
            if let previous {overlaps.append(overlap(previous,box))}
            previous=box
            let frame=source.cutouts[chosen]
            bytes += (try? frame.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0
            frames.append(frame)
        }
        return Report(sampled:count,tracked:frames.count,meanOverlap:overlaps.isEmpty ? nil:overlaps.reduce(0,+)/CGFloat(overlaps.count),pngBytes:bytes,elapsed:ProcessInfo.processInfo.systemUptime-start,frames:frames)
    }
}
