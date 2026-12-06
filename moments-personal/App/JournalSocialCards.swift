import SwiftUI
import UIKit

enum JournalShareTemplate:String,CaseIterable,Identifiable {
    case original="Original"
    case square="1:1"
    case portrait="4:5"
    var id:String { rawValue }
    var ratio:CGFloat { self == .square ? 1 : 1.25 }
}

@MainActor
enum JournalSocialCards {
    struct Plan:Equatable {
        let width:Int
        let height:Int
        let margin:Int
        let footer:Int
        let slices:[Range<Int>]
    }
    /// Adjacent source-row intervals preserve the complete composition.
    static func plan(sourceWidth:Int,sourceHeight:Int,template:JournalShareTemplate,brand:Bool)throws->Plan {
        guard sourceWidth>0,sourceHeight>0,sourceWidth<=12000,sourceHeight<=12000,template != .original
        else { throw PersonalStorageError.invalid }
        var width=min(2160,sourceWidth+max(1,sourceWidth/8))
        for _ in 0..<10 {
            let height=Int((CGFloat(width)*template.ratio).rounded())
            let margin=max(1,Int(CGFloat(width)*0.065))
            let footer=brand ? max(12,Int(CGFloat(width)*0.055)) : 0
            let contentWidth=width-2*margin,contentHeight=height-2*margin-footer
            guard contentWidth>0,contentHeight>0 else { throw PersonalStorageError.invalid }
            let rows=max(1,Int(Double(contentHeight)*Double(sourceWidth)/Double(contentWidth)))
            let count=(sourceHeight+rows-1)/rows
            if count<=48 && width*height*count<=24_000_000 {
                var ranges:[Range<Int>]=[],y=0
                while y<sourceHeight {
                    let end=min(sourceHeight,y+rows)
                    ranges.append(y..<end);y=end
                }
                return Plan(width:width,height:height,margin:margin,footer:footer,slices:ranges)
            }
            width=Int(Double(width)*0.75)
            if width<128 { break }
        }
        throw PersonalStorageError.invalid
    }

    static func render(_ image:UIImage,template:JournalShareTemplate,brand:Bool)throws->[UIImage] {
        if template == .original { return [image] }
        guard let raster=image.cgImage else { throw PersonalStorageError.invalid }
        let plan=try plan(sourceWidth:raster.width,sourceHeight:raster.height,template:template,brand:brand)
        let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=true
        let size=CGSize(width:CGFloat(plan.width),height:CGFloat(plan.height))
        let margin=CGFloat(plan.margin),footer=CGFloat(plan.footer),contentWidth=size.width-margin*2
        return try plan.slices.map { rows in
            guard let slice=raster.cropping(to:CGRect(x:0,y:CGFloat(rows.lowerBound),width:CGFloat(raster.width),height:CGFloat(rows.count)))
            else { throw PersonalStorageError.invalid }
            return UIGraphicsImageRenderer(size:size,format:f).image { context in
                UIColor(red:0.98,green:0.97,blue:0.95,alpha:1).setFill()
                context.fill(CGRect(origin:.zero,size:size))
                let contentHeight=CGFloat(rows.count)*contentWidth/CGFloat(raster.width)
                let available=size.height-margin*2-footer
                let y=margin+max(0,(available-contentHeight)/2)
                UIImage(cgImage:slice).draw(in:CGRect(x:margin,y:y,width:contentWidth,height:contentHeight))
                if brand {
                    let attrs:[NSAttributedString.Key:Any]=[
                        .font:UIFont.systemFont(ofSize:max(9,size.width*0.024),weight:.medium),
                        .foregroundColor:UIColor(red:0.39,green:0.37,blue:0.33,alpha:1)]
                    ("Moments" as NSString).draw(at:CGPoint(x:margin,y:size.height-margin-footer*0.75),withAttributes:attrs)
                }
            }
        }
    }
}
