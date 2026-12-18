import Foundation

/// Exact logical section boundaries mapped to the same frozen preview pixels.
/// Return nil rather than drop user content outside any section.
enum CompositionSectionExport {
    static func pixelRects(sections:[CGRect],extent:CGRect,artwork:[CGRect],pixelWidth:Int,pixelHeight:Int)->[CGRect]? {
        guard (2...100).contains(sections.count),pixelWidth>0,pixelHeight>0,
              extent.width>0,extent.height>0,!extent.isInfinite,
              [extent.minX,extent.minY,extent.maxX,extent.maxY].allSatisfy(\.isFinite),
              sections.allSatisfy({ $0.width>0 && $0.height>0 && extent.contains($0) &&
                  abs($0.minX-extent.minX)<0.001 && abs($0.width-extent.width)<0.001 }),
              zip(sections,sections.dropFirst()).allSatisfy({$0.maxY<=$1.minY}),
              artwork.allSatisfy({ box in !box.isNull && !box.isInfinite && sections.contains(where:{$0.contains(box)}) }) else{return nil}
        let scale=CGFloat(pixelHeight)/extent.height
        var result:[CGRect]=[]
        for section in sections {
            let top=Int(((section.minY-extent.minY)*scale).rounded())
            let bottom=Int(((section.maxY-extent.minY)*scale).rounded())
            guard top>=0,bottom<=pixelHeight,bottom>top else{return nil}
            result.append(CGRect(x:0,y:top,width:pixelWidth,height:bottom-top))
        }
        return result
    }
}
