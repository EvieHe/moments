import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

/// Deterministic, original irregular raster fixtures generated only in the
/// unit-test target. No sample photograph or third-party asset is shipped.
/// The supplied demo-only cutouts remain outside the public repository.
@MainActor
final class VectorKitRenderEvidenceTests:XCTestCase {
    private func fixture(_ index:Int) throws -> Data {
        let dimensions:[CGSize]=[
            CGSize(width:110,height:210),CGSize(width:220,height:115),
            CGSize(width:170,height:170),CGSize(width:120,height:230),
            CGSize(width:240,height:100),CGSize(width:150,height:185)
        ]
        let size=dimensions[index % dimensions.count]
        let format=UIGraphicsImageRendererFormat();format.scale=2;format.opaque=false
        let image=UIGraphicsImageRenderer(size:size,format:format).image { ctx in
            let c=ctx.cgContext
            let w=size.width-24,h=size.height-30
            c.translateBy(x:7+CGFloat(index%4),y:11+CGFloat(index%3))
            let color=UIColor(hue:CGFloat(index)/30,saturation:0.67,brightness:0.76,alpha:1)
            c.setFillColor(color.cgColor)
            let shape=CGMutablePath()
            switch index%4 {
            case 0:
                shape.move(to:CGPoint(x:w*0.35,y:0))
                shape.addQuadCurve(to:CGPoint(x:w,y:h*0.38),control:CGPoint(x:w*0.98,y:h*0.01))
                shape.addLine(to:CGPoint(x:w*0.72,y:h))
                shape.addQuadCurve(to:CGPoint(x:0,y:h*0.62),control:CGPoint(x:0,y:h*0.95))
                shape.closeSubpath()
            case 1:
                for point in 0..<12 {
                    let angle=CGFloat(point)*CGFloat.pi/6
                    let radius:CGFloat=point%2==0 ? 0.48:0.23
                    let p=CGPoint(x:w*(0.5+radius*cos(angle)),y:h*(0.5+radius*sin(angle)))
                    if point==0 { shape.move(to:p) } else { shape.addLine(to:p) }
                }
                shape.closeSubpath()
            case 2:
                shape.addEllipse(in:CGRect(x:0,y:h*0.15,width:w*0.67,height:h*0.85))
                shape.addEllipse(in:CGRect(x:w*0.34,y:0,width:w*0.66,height:h*0.74))
            default:
                shape.move(to:CGPoint(x:0,y:0))
                shape.addLines(between:[CGPoint(x:w,y:0),CGPoint(x:w,y:h*0.28),
                    CGPoint(x:w*0.34,y:h*0.28),CGPoint(x:w*0.34,y:h),
                    CGPoint(x:0,y:h)])
                shape.closeSubpath()
            }
            c.addPath(shape);c.fillPath()
            // Unique contrasting details; no text or stock photos.
            c.setFillColor(UIColor(white:0.96,alpha:0.78).cgColor)
            c.fillEllipse(in:CGRect(x:w*0.24,y:h*0.24,width:w*0.12,height:h*0.10))
        }
        return try XCTUnwrap(image.pngData())
    }

    private func attach(_ image:UIImage,_ name:String) {
        let attachment=XCTAttachment(image:image)
        attachment.name=name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testAllTemplateCountsNativeRenderAndTwelveStickerExportEvidence() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root)
        let sourceDay="2024-10-05",day="2024-10-06"
        var keys:[String]=[]
        var originals:[String:Data]=[:]
        var images:[String:UIImage]=[:]
        for i in 0..<30 {
            let bytes=try fixture(i)
            let layer=try store.place(bytes,original:nil,day:sourceDay,at:.center).layer
            keys.append(layer.sticker)
            originals[layer.sticker]=bytes
            images[layer.sticker]=try XCTUnwrap(UIImage(data:bytes))
        }
        XCTAssertEqual(Set(keys).count,30)
        let source=store.displayPage(day)
        let before=store.notebook
        for id in ["compression","objects","food-notes"] {
            for count in [1,3,6,9,12,15,30] {
                let request=JournalTemplateRequest(day:day,source:source,
                    keys:Array(keys.prefix(count)),initialTemplate:id)
                let proposal=try await store.prepareVectorTemplate(request,templateID:id)
                XCTAssertEqual(store.notebook,before,"Preview must not persist")
                let layers=proposal.page.layers
                XCTAssertEqual(layers.map(\.sticker),request.keys)
                XCTAssertTrue(layers.allSatisfy { $0.templateStickerTrim?.valid==true })
                try autoreleasepool {
                    let extent=PaperBoardGeometry.extent(proposal.page.items)
                    let board=PaperBoardGeometry(extent:extent,unit:340/max(1,extent.width))
                    let preview=ImageRenderer(content:
                        JournalStaticCanvas(page:proposal.page,board:board,visibleHeight:board.size.height,images:images)
                            .background { PersonalPaper(theme:.coffee,finish:proposal.page.finish) })
                    preview.scale=2
                    let native=try XCTUnwrap(preview.uiImage,"Actual shared paper render: \(id)/\(count)")
                    XCTAssertGreaterThan(native.cgImage?.width ?? 0,0)
                    XCTAssertGreaterThan(native.cgImage?.height ?? 0,0)
                    if count==12 || count==30 { attach(native,"\(id)-\(count)-paper-native-2x") }
                    if count==12 {
                        var crops:[UUID:UIImage]=[:]
                        for layer in layers {
                            let cropped=try store.exportTrimmedSticker(layer,maximum:2160)
                            XCTAssertGreaterThan(cropped.cgImage?.width ?? 0,0)
                            XCTAssertGreaterThan(cropped.cgImage?.height ?? 0,0)
                            crops[layer.id]=cropped
                        }
                        let rendered=try JournalExport.render(day:day,page:proposal.page,theme:.coffee,
                            images:[:],trimmedImages:crops)
                        XCTAssertGreaterThan(rendered.cgImage?.width ?? 0,0)
                        attach(rendered,"\(id)-12-export-native")
                    }
                }
            }
        }
        let request=JournalTemplateRequest(day:day,source:source,keys:Array(keys.prefix(12)),initialTemplate:"compression")
        let proposal=try await store.prepareVectorTemplate(request,templateID:"compression")
        try store.applyVectorTemplate(proposal)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day),proposal.page)
        for key in keys { XCTAssertEqual(reopened.bytes(key),originals[key]) }
        try autoreleasepool {
            var crops:[UUID:UIImage]=[:]
            for layer in reopened.page(day).layers {
                crops[layer.id]=try reopened.exportTrimmedSticker(layer,maximum:2160)
            }
            let actual=try JournalExport.render(day:day,page:reopened.page(day),theme:.coffee,
                images:[:],trimmedImages:crops)
            attach(actual,"compression-12-cold-reopened-export")
        }
    }
}
