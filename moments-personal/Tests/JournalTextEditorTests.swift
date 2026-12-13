import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

final class JournalTextEditorTests:XCTestCase {
    private func note(_ value:String)->PersonalLayer {
        var item=PersonalLayer(sticker:"",at:.center,kind:.text)
        item.content=value;item.explicitTextLines=true
        return item
    }

    func testExplicitLinesDoNotWrapAndKeepCenter() throws {
        var item=note(String(repeating:"W",count:60)+"\nsecond")
        let layout=JournalTextMetrics.explicitLayout(item)
        XCTAssertEqual(layout.lines.count,2)
        XCTAssertGreaterThan(layout.size.width,320)
        XCTAssertEqual(item.reflowingText("changed").at,item.at)
        item.fontSize=64
        XCTAssertTrue(item.editorPropertiesValid)
        XCTAssertEqual(item.noteSize,64)
        var legacy=item
        legacy.explicitTextLines=nil;legacy.fontSize=16;legacy.textWidth=140;legacy.autoTextWidth=false
        XCTAssertEqual(legacy.noteWidth,140)
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(item)),item)
    }

    func testNegativeSpacingAndVerticalColumns() {
        var item=note("今日ABC\n生活👩‍👩‍👧‍👦")
        let before=JournalTextMetrics.explicitLayout(item)
        item.lineSpacing = -10;item.letterSpacing = -2
        let tight=JournalTextMetrics.explicitLayout(item)
        XCTAssertLessThan(tight.size.height,before.size.height)
        XCTAssertTrue(item.editorPropertiesValid)
        item.verticalText=true
        let vertical=JournalTextMetrics.explicitLayout(item)
        XCTAssertGreaterThan(vertical.lines[0].rect.minX,vertical.lines[1].rect.minX)
        XCTAssertTrue(vertical.runs.contains{$0.text=="ABC" && $0.rotated})
        XCTAssertTrue(vertical.runs.contains{$0.text=="👩‍👩‍👧‍👦" && !$0.rotated})
        item.reverseTextColumns=true
        let reversed=JournalTextMetrics.explicitLayout(item)
        XCTAssertLessThan(reversed.lines[0].rect.minX,reversed.lines[1].rect.minX)
        XCTAssertEqual(reversed.size,vertical.size)
    }

    func testBackgroundUnionRetainsSteppedOutlineAndSeparateRows() {
        let path=JournalTextBackgroundGeometry.path(rectangles:[
            CGRect(x:0,y:0,width:100,height:30),
            CGRect(x:20,y:20,width:60,height:30),
            CGRect(x:30,y:70,width:40,height:20)
        ],radius:3,vertical:false)
        XCTAssertTrue(path.contains(CGPoint(x:50,y:25)))
        XCTAssertTrue(path.contains(CGPoint(x:50,y:45)))
        XCTAssertFalse(path.contains(CGPoint(x:5,y:45)))
        XCTAssertFalse(path.contains(CGPoint(x:50,y:60)))
        XCTAssertTrue(path.contains(CGPoint(x:50,y:80)))
        let vertical=JournalTextBackgroundGeometry.path(rectangles:[
            CGRect(x:0,y:0,width:30,height:100),
            CGRect(x:20,y:20,width:30,height:60)
        ],radius:3,vertical:true)
        XCTAssertTrue(vertical.contains(CGPoint(x:25,y:50)))
        XCTAssertFalse(vertical.contains(CGPoint(x:45,y:5)))
    }

    func testMaskRoundTripCopyAndIndependentAppearance() throws {
        var item=note("hello")
        let stroke=JournalTextMaskStroke(points:[LayerPoint(x:-4,y:0),LayerPoint(x:4,y:0)],radius:3,hardness:0.8,restore:false)
        item.textMask=[stroke]
        item.changeTextEffects{$0.glyphOpacity=0.4;$0.backgroundEnabled=true;$0.shadowEnabled=true;$0.shadowAngle=180}
        XCTAssertTrue(item.editorPropertiesValid)
        var edited=item.reflowingText("new title\nsecond line")
        edited.angle=45;edited.scale=1.4;edited.typeface = .serif
        XCTAssertEqual(edited.textMask,item.textMask)
        var copy=edited
        copy.textMask?.append(JournalTextMaskStroke(points:[.center],radius:2,hardness:1,restore:true))
        XCTAssertEqual(copy.textMask?.count,2)
        XCTAssertEqual(edited.textMask?.count,1)
        XCTAssertEqual(try JSONDecoder().decode(PersonalLayer.self,from:JSONEncoder().encode(edited)),edited)
        XCTAssertFalse(JournalTextMaskStroke(points:[],radius:1,hardness:1,restore:false).valid)
    }

    @MainActor func testMaskRenderErasesAndRestoresOnlyItsLocalRegion() throws {
        let erase=JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:10,hardness:1,restore:false)
        let restore=JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:3,hardness:1,restore:true)
        func pixel(_ strokes:[JournalTextMaskStroke],x:Int,y:Int)throws->UInt8 {
            let renderer=ImageRenderer(content:JournalTextAlphaMask(strokes:strokes,factor:1).frame(width:64,height:64))
            renderer.scale=1
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            var bytes=[UInt8](repeating:0,count:64*64*4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:64,height:64,bitsPerComponent:8,bytesPerRow:64*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image,in:CGRect(x:0,y:0,width:64,height:64))
            }
            return bytes[(y*64+x)*4+3]
        }
        XCTAssertLessThan(try pixel([erase],x:32,y:32),10)
        XCTAssertGreaterThan(try pixel([erase],x:4,y:4),245)
        XCTAssertGreaterThan(try pixel([erase,restore],x:32,y:32),245)
        XCTAssertLessThan(try pixel([erase,restore],x:38,y:32),10)
    }
}
