import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

final class JournalTextEditorTests:XCTestCase {
    func testEraserFeedbackMatchesInverseMaskCoordinatesAndAvoidsCursor() {
        let center=CGPoint(x:170,y:210)
        for kind in [PaperObjectKind.sticker,.text,.photo,.decoration] {
            var layer=PersonalLayer(sticker:"test",at:.center,kind:kind)
            if kind == .text {layer.content="test"}
            if kind == .photo {layer.photoAspect=0.7}
            if kind == .decoration {layer.sticker="";layer.decoration = .preset(.rectangle,date:"") }
            layer.stickerAspect=0.7
            layer.scale=1.35
            for angle in [0.0,37,90,270] {
                layer.angle=angle
                for flipped in [false,true] {
                    if kind == .sticker {layer.flippedX=flipped;layer.flippedY=flipped}
                    for unit:CGFloat in [0.5,1,2.7] {
                        let screen=CGPoint(x:185,y:194)
                        let local=layer.eraserLocalPoint(screen,center:center,unit:unit)
                        let result=JournalEraserFeedback.point(local,target:layer,center:center,unit:unit)
                        XCTAssertEqual(result.x,screen.x,accuracy:0.00001)
                        XCTAssertEqual(result.y,screen.y,accuracy:0.00001)
                    }
                }
            }
        }
        let visible=CGRect(x:20,y:50,width:260,height:400)
        let left=JournalEraserFeedback.lensFrame(visible:visible,cursor:CGPoint(x:250,y:350))
        let right=JournalEraserFeedback.lensFrame(visible:visible,cursor:CGPoint(x:35,y:65))
        XCTAssertTrue(visible.contains(left))
        XCTAssertTrue(visible.contains(right))
        XCTAssertLessThan(left.midX,right.midX)
        XCTAssertFalse(right.contains(CGPoint(x:35,y:65)))
        XCTAssertEqual(JournalEraserFeedback.lensFrame(visible:CGRect(x:0,y:0,width:40,height:40),cursor:.zero),.zero)
    }

    func testMaterialMapsAreBoundedDistinctAndSeamless() throws {
        var unique=Set<Data>()
        for preset in JournalMaterialPreset.allCases {
            let map=JournalMaterialMap.rgba(preset)
            XCTAssertEqual(map.count,JournalMaterialMap.side*JournalMaterialMap.side*4)
            XCTAssertEqual(map,JournalMaterialMap.rgba(preset))
            XCTAssertTrue(unique.insert(Data(map)).inserted)
            var bounded=true
            for i in stride(from:0,to:map.count,by:4) {
                let r=map[i],g=map[i+1],b=map[i+2],a=map[i+3]
                if r != g || r != b || r > a || a > 72 {bounded=false;break}
            }
            XCTAssertTrue(bounded)
            for i in 0..<16 {
                let t=Double(i)/16
                let a=JournalMaterialMap.channels(preset,u:0,v:t)
                let b=JournalMaterialMap.channels(preset,u:1,v:t)
                let c=JournalMaterialMap.channels(preset,u:t,v:0)
                let d=JournalMaterialMap.channels(preset,u:t,v:1)
                XCTAssertEqual(a.height,b.height,accuracy:1e-8);XCTAssertEqual(a.albedo,b.albedo,accuracy:1e-8)
                XCTAssertEqual(c.height,d.height,accuracy:1e-8);XCTAssertEqual(c.albedo,d.albedo,accuracy:1e-8)
            }
        }
        XCTAssertFalse(JournalMaterial(preset:.linen,strength:1.2).valid)
        XCTAssertFalse(JournalMaterial(preset:.linen,strength:0).active)
    }

    @MainActor func testMaterialCompositorKeepsTransparentAndFractionalAlpha() throws {
        func pixels(_ material:JournalMaterial?)throws->[UInt8] {
            let renderer=ImageRenderer(content:
                Rectangle().fill(Color(red:0.68,green:0.37,blue:0.23).opacity(0.5))
                    .frame(width:100,height:100).padding(14)
                    .journalMaterial(material,unit:1))
            renderer.scale=1
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            var bytes=[UInt8](repeating:0,count:image.width*image.height*4)
            try bytes.withUnsafeMutableBytes {raw in
                let cg=try XCTUnwrap(CGContext(data:raw.baseAddress,width:image.width,height:image.height,bitsPerComponent:8,
                    bytesPerRow:image.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                cg.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
            }
            return bytes
        }
        let original=try pixels(nil)
        for preset in JournalMaterialPreset.allCases {
            XCTAssertEqual(try pixels(.init(preset:preset,strength:0)),original)
            let textured=try pixels(.init(preset:preset,strength:0.6))
            XCTAssertEqual(textured.count,original.count)
            XCTAssertNotEqual(textured,original,"Material must visibly affect content")
            var maxAlphaError=0
            for i in stride(from:3,to:original.count,by:4) {
                maxAlphaError=max(maxAlphaError,abs(Int(original[i])-Int(textured[i])))
            }
            XCTAssertLessThanOrEqual(maxAlphaError,1,"Material must not paint transparent pixels")
        }
    }

    private func note(_ value:String)->PersonalLayer {
        var item=PersonalLayer(sticker:"",at:.center,kind:.text)
        item.content=value;item.explicitTextLines=true
        return item
    }

    func testFontCoverageDoesNotTreatMissingFaceOrSystemCascadeAsTheSelectedFont() {
        XCTAssertFalse(JournalDeviceFonts.covers("Little moments", font: "UnavailableMomentsTestFace"))
        XCTAssertTrue(JournalDeviceFonts.covers("Little moments 123", font: "CourierNewPSMT"))
        XCTAssertFalse(JournalDeviceFonts.covers("手帐", font: "CourierNewPSMT"))
    }

    func testEveryTextPresetPreservesPlacementTextLayoutAndEraserHistory() {
        var item = note("记录\nLittle moments")
        item.angle = 27
        item.scale = 1.3
        item.lineSpacing = -4
        item.verticalText = true
        item.textMask = [.init(points: [.center], radius: 8, hardness: 1, restore: false)]
        item.fontPostScriptName = "CourierNewPSMT"
        for preset in JournalTextPreset.allCases {
            let styled = preset.apply(to: item)
            XCTAssertEqual(styled.id, item.id)
            XCTAssertEqual(styled.content, item.content)
            XCTAssertEqual(styled.at, item.at)
            XCTAssertEqual(styled.angle, item.angle)
            XCTAssertEqual(styled.scale, item.scale)
            XCTAssertEqual(styled.lineSpacing, item.lineSpacing)
            XCTAssertEqual(styled.verticalText, item.verticalText)
            XCTAssertEqual(styled.textMask, item.textMask)
            XCTAssertEqual(preset.apply(to: styled), styled)
            let preview = preset.preview(of: item, sample: "Moments")
            XCTAssertEqual(preview.textAppearance, styled.textAppearance)
            XCTAssertEqual(preview.textBackground, styled.textBackground)
            XCTAssertNil(preview.textMask)
        }
        XCTAssertNil(JournalTextPreset.plain.apply(to: JournalTextPreset.softLabel.apply(to: item)).textBackground)
    }

    func testExplicitSpacingExtremesAndMixedScriptKeepCompleteGlyphBounds() {
        var item = note("ffi, 中\r\ne\u{301} + 12 👩‍👩‍👧‍👦\n短")
        item.fontSize = 72
        item.italic = true
        for vertical in [false, true] {
            item.verticalText = vertical
            for alignment in NoteAlignment.allCases {
                item.alignment = alignment
                for sign in [-1.0, 0.0, 1.0] {
                    item.letterSpacing = sign * item.letterSpacingLimit
                    item.lineSpacing = sign * item.lineSpacingLimit
                    let layout = JournalTextMetrics.explicitLayout(item)
                    XCTAssertEqual(layout.lines.map(\.text), ["ffi, 中", "e\u{301} + 12 👩‍👩‍👧‍👦", "短"])
                    let frame = CGRect(origin: .zero, size: layout.size)
                    for run in layout.runs where !run.rect.isEmpty {
                        XCTAssertTrue(frame.contains(run.rect), "\(run.text) escaped \(frame)")
                    }
                    if vertical {
                        XCTAssertTrue(layout.runs.contains { $0.text.contains("12") && $0.rotated })
                        XCTAssertTrue(layout.runs.contains { $0.text == "👩‍👩‍👧‍👦" && !$0.rotated })
                    }
                }
            }
        }
    }

    @MainActor func testTextMaskOnlyErasesTheFullStyledForegroundAndCanRestoreIt() throws {
        var layer = note("Moments\n记录")
        layer.fontSize = 32
        layer.textBackground = JournalRGB(r: 0.9, g: 0.7, b: 0.3)
        layer.changeTextEffects {
            $0.strokeEnabled = true
            $0.stroke = 2
            $0.shadowEnabled = true
            $0.shadow = 0
            $0.shadowDistance = 8
            $0.glowEnabled = true
            $0.padding = 6
            $0.corner = 3
            $0.opacity = 0.5
        }
        func pixels(_ item: PersonalLayer?) throws -> Data {
            let renderer = ImageRenderer(content: ZStack {
                Color.blue
                if let item {
                    PaperObjectArt(layer: item, image: nil, unit: 1)
                        .rotationEffect(.degrees(23))
                }
            }.frame(width: 280, height: 220))
            renderer.scale = 1
            return try XCTUnwrap(renderer.uiImage?.pngData())
        }
        let untouched = try pixels(nil)
        let visible = try pixels(layer)
        XCTAssertNotEqual(untouched, visible)
        let erase = JournalTextMaskStroke(points: [.init(x: 0, y: 0)], radius: 400, hardness: 1, restore: false)
        var restore = erase
        restore.restore = true
        layer.textMask = [erase]
        XCTAssertEqual(try pixels(layer), untouched)
        layer.textMask = [erase, restore]
        XCTAssertEqual(try pixels(layer), visible)
    }

    @MainActor func testRotatedMediaArtworkRetainsCornersAndStickerMaskRestores() throws {
        let image=UIGraphicsImageRenderer(size:CGSize(width:100,height:200)).image { ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:100,height:200))
        }
        for kind in [PaperObjectKind.photo,.sticker] {
            var layer=PersonalLayer(sticker:"test",at:.center,kind:kind)
            layer.stickerAspect=0.5;layer.photoAspect=0.5
            layer.shadow=false;layer.whiteEdge=false
            let size=layer.logicalSize()
            func pixels(_ value:PersonalLayer,angle:Double)throws->[UInt8] {
                let renderer=ImageRenderer(content:
                    PaperObjectArt(layer:value,image:image,unit:1,rasterGrade:true)
                        .journalRotatedArtwork(size:size,angle:angle)
                        .frame(width:680,height:680))
                renderer.scale=1
                let cg=try XCTUnwrap(renderer.uiImage?.cgImage)
                var bytes=[UInt8](repeating:0,count:cg.width*cg.height*4)
                try bytes.withUnsafeMutableBytes { raw in
                    let context=try XCTUnwrap(CGContext(data:raw.baseAddress,width:cg.width,height:cg.height,bitsPerComponent:8,
                        bytesPerRow:cg.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(cg,in:CGRect(x:0,y:0,width:cg.width,height:cg.height))
                }
                return bytes
            }
            let reference=try pixels(layer,angle:0)
            func area(_ bytes:[UInt8])->Int {stride(from:0,to:bytes.count,by:4).filter{bytes[$0]>180 && bytes[$0+3]>180}.count}
            XCTAssertGreaterThan(area(reference),0)
            for angle in [15.0,45,90,135,270] {
                let envelope=JournalArtworkRotationGeometry.envelope(size,angle:angle)
                XCTAssertGreaterThan(envelope.width,0);XCTAssertGreaterThan(envelope.height,0)
                let actual=try pixels(layer,angle:angle)
                XCTAssertEqual(Double(area(actual)),Double(area(reference)),accuracy:Double(area(reference))*0.04)
            }
            if kind == .sticker || kind == .photo {
                let erase=JournalTextMaskStroke(points:[.init(x:0,y:0)],radius:400,hardness:1,restore:false)
                var restore=erase;restore.restore=true
                let visible=try pixels(layer,angle:45)
                layer.eraserHistory=[erase]
                XCTAssertEqual(area(try pixels(layer,angle:45)),0)
                layer.eraserHistory=[erase,restore]
                XCTAssertEqual(try pixels(layer,angle:45),visible)
            }
        }
    }

    @MainActor func testVectorMaskAndMovieFrameUseIdenticalLocalAlpha() throws {
        var decor=PersonalLayer(sticker:"",at:.center,kind:.decoration)
        decor.decoration = .preset(.rectangle,date:"")
        decor.decorationMotion=JournalDecorationMotion(effect:.pulse,speed:1)
        let erase=JournalTextMaskStroke(points:[.init(x:0,y:0)],radius:400,hardness:1,restore:false)
        var restore=erase;restore.restore=true
        func pixels(_ layer:PersonalLayer,image:UIImage?=nil,time:Double?)throws->[UInt8] {
            let size=layer.logicalSize()
            let renderer=ImageRenderer(content:PaperObjectArt(layer:layer,image:image,unit:1,rasterGrade:true,decorationSampleTime:time)
                .frame(width:size.width,height:size.height))
            renderer.scale=1
            let cg=try XCTUnwrap(renderer.uiImage?.cgImage)
            var bytes=[UInt8](repeating:0,count:cg.width*cg.height*4)
            try bytes.withUnsafeMutableBytes { raw in
                let context=try XCTUnwrap(CGContext(data:raw.baseAddress,width:cg.width,height:cg.height,bitsPerComponent:8,
                    bytesPerRow:cg.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(cg,in:CGRect(x:0,y:0,width:cg.width,height:cg.height))
            }
            return bytes
        }
        func alpha(_ bytes:[UInt8])->Int {stride(from:3,to:bytes.count,by:4).reduce(0){$0+Int(bytes[$1])}}
        for t in [0.0,0.625,1.25] {
            decor.elementMask=nil
            let visible=try pixels(decor,time:t)
            XCTAssertGreaterThan(alpha(visible),0)
            decor.elementMask=[erase]
            XCTAssertEqual(alpha(try pixels(decor,time:t)),0)
            decor.elementMask=[erase,restore]
            XCTAssertEqual(try pixels(decor,time:t),visible)
        }
        let red=UIGraphicsImageRenderer(size:CGSize(width:100,height:80)).image{ctx in UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:100,height:80))}
        let blue=UIGraphicsImageRenderer(size:CGSize(width:100,height:80)).image{ctx in UIColor.blue.setFill();ctx.fill(CGRect(x:0,y:0,width:100,height:80))}
        var photo=PersonalLayer(sticker:"poster",at:.center,kind:.photo)
        photo.photoAspect=1.25;photo.photoMovie="clip";photo.elementMask=[erase]
        var page=PersonalPage();page.items=[photo]
        for frame in [red,blue] {
            let sampled=try StudioMovie.sampledInputs(page:page,images:["poster":red],trim:[:],samples:["clip":frame],time:0,frameData:{_ in nil})
            let item=try XCTUnwrap(sampled.page.items.first)
            XCTAssertEqual(item.elementMask,[erase])
            XCTAssertEqual(alpha(try pixels(item,image:sampled.images[item.sticker],time:nil)),0)
        }
    }

    func testHardRestoreOnlyBypassesMaskWhenWholeCurrentCanvasIsCovered() {
        var restore=JournalTextMaskStroke(points:[.init(x:0,y:0)],radius:100,hardness:1,restore:true)
        XCTAssertTrue(restore.restoresEntireCanvas(size:CGSize(width:100,height:100),factor:1))
        XCTAssertFalse(restore.restoresEntireCanvas(size:CGSize(width:220,height:100),factor:1),"Growing text must reveal retained history")
        XCTAssertFalse(restore.restoresEntireCanvas(size:CGSize(width:100,height:100),factor:0.5))
        restore.points=[.init(x:90,y:0)]
        XCTAssertFalse(restore.restoresEntireCanvas(size:CGSize(width:100,height:100),factor:1))
        restore.points=[.init(x:0,y:0)];restore.hardness=0.5
        XCTAssertFalse(restore.restoresEntireCanvas(size:CGSize(width:100,height:100),factor:1))
        restore.hardness=1;restore.restore=false
        XCTAssertFalse(restore.restoresEntireCanvas(size:CGSize(width:100,height:100),factor:1))
    }

    func testTextTransformSeparatesRadialScaleAndArcRotation() throws {
        let center=CGPoint(x:100,y:100),start=CGPoint(x:140,y:100)
        let radial=try XCTUnwrap(JournalTextTransform.resolve(start:start,current:CGPoint(x:160,y:100),
            center:center,scale:1,angle:1.5))
        XCTAssertEqual(radial.scale,1.5,accuracy:0.0001)
        XCTAssertEqual(radial.angle,1.5,accuracy:0.0001,"Radial drag must not snap existing rotation")
        let arc=try XCTUnwrap(JournalTextTransform.resolve(start:start,current:CGPoint(x:100,y:140),
            center:center,scale:1,angle:0))
        XCTAssertEqual(arc.scale,1,accuracy:0.0001)
        XCTAssertEqual(arc.angle,90,accuracy:0.0001)
        XCTAssertNil(JournalTextTransform.resolve(start:start,current:center,center:center,scale:1,angle:0))
    }

    func testTextHandleKeepsContinuousRotationSnapAndFixedCenterBounds() throws {
        let center=CGPoint(x:100,y:100),start=CGPoint(x:140,y:100)
        func handle(_ degrees:Double,radius:Double=60,previous:Double?=nil)throws->(scale:Double,angle:Double,snapped:Bool) {
            let angle=degrees*Double.pi/180
            return try XCTUnwrap(JournalTextTransform.resolve(start:start,
                current:CGPoint(x:center.x+radius*cos(angle),y:center.y+radius*sin(angle)),
                center:center,scale:1,angle:0,previousAngle:previous))
        }
        let combined=try handle(88)
        XCTAssertEqual(combined.scale,1.5,accuracy:0.0001)
        XCTAssertEqual(combined.angle,90)
        XCTAssertTrue(combined.snapped)
        XCTAssertEqual(try handle(94,previous:90).angle,90)
        XCTAssertEqual(try handle(96,previous:90).angle,96,accuracy:0.0001)
        XCTAssertEqual(try handle(188,previous:177).angle,188,accuracy:0.0001)
        XCTAssertEqual(try handle(370,previous:355).angle,370,accuracy:0.0001)
        let fitted=try XCTUnwrap(JournalTextTransform.containedScale(2,rotatedSize:CGSize(width:120,height:40),
            center:CGPoint(x:30,y:100),paper:CGRect(x:0,y:0,width:340,height:450)))
        XCTAssertEqual(fitted,1,accuracy:0.0001)
    }

    func testPaperPairRejectsCrossObjectLockedOrEmptyTextTouches() {
        let text=UUID(),photo=UUID(),locked=UUID()
        let editable:Set<UUID>=[text,photo]
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:text,editable:editable,group:nil,insideGroup:false),.object(text))
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:photo,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:locked,second:locked,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:nil,editable:editable,group:nil,insideGroup:false),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:nil,second:nil,editable:editable,group:nil,insideGroup:false),.viewport)
        let selected=PaperPairGeometry.TextTarget(id:text,firstInReach:true,secondInReach:true)
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:nil,editable:editable,group:nil,insideGroup:false,selectedText:selected),.object(text))
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:photo,editable:editable,group:nil,insideGroup:false,selectedText:selected),.viewport)
        XCTAssertEqual(PaperPairGeometry.owner(first:nil,second:nil,editable:editable,group:nil,insideGroup:false,selectedText:selected),.viewport)
        let outOfReach=PaperPairGeometry.TextTarget(id:text,firstInReach:true,secondInReach:false)
        XCTAssertEqual(PaperPairGeometry.owner(first:text,second:nil,editable:editable,group:nil,insideGroup:false,selectedText:outOfReach),.viewport)
    }

    func testAuthoredTextPairTransformAllowsVisibleEdgeCropWithoutMovingCenterBack() throws {
        var page=PersonalPage()
        page.paperRatio = .portrait
        var item=note("A wide handwritten title")
        item.at=LayerPoint(x:0.95,y:0.5)
        page.items=[item]
        let paper=try XCTUnwrap(page.fixedBounds)
        let transformed=try PaperPairGeometry.transformed(page,ids:[item.id],
            anchor:CGPoint(x:item.at.x*340,y:item.at.y*340),factor:1.4,rotation:Double.pi/6,translation:.zero)
        let result=try XCTUnwrap(transformed.items.first)
        XCTAssertEqual(result.at.x,item.at.x,accuracy:0.0001)
        XCTAssertEqual(result.at.y,item.at.y,accuracy:0.0001)
        XCTAssertEqual(result.displayScale,item.displayScale*1.4,accuracy:0.0001)
        XCTAssertTrue(transformed.fitsPaper)
        XCTAssertGreaterThan(PaperBoardGeometry.occupied([result]).maxX,paper.maxX)
        var generated=transformed
        generated.items[0].compositionGenerated=true
        XCTAssertFalse(generated.fitsPaper,"Generated template geometry must not silently relax its containment")
    }

    func testSignedSpacingPreservesRatioAsFontChanges() {
        var item=note("a\nb")
        item.fontSize=16;item.letterSpacing = -4;item.lineSpacing=10
        item.resizeTextFont(32)
        XCTAssertEqual(item.letterSpacing ?? 0,-8,accuracy:0.0001)
        XCTAssertEqual(item.lineSpacing ?? 0,20,accuracy:0.0001)
        XCTAssertTrue(item.editorPropertiesValid)
        item.resizeTextFont(72)
        XCTAssertTrue(item.editorPropertiesValid)
        item.resizeTextFont(8)
        XCTAssertTrue(item.editorPropertiesValid)
        var legacy=item
        legacy.explicitTextLines=nil;legacy.fontSize=16
        legacy.letterSpacing=4;legacy.lineSpacing=10
        legacy.resizeTextFont(32)
        XCTAssertEqual(legacy.letterSpacing,4)
        XCTAssertEqual(legacy.lineSpacing,10)
    }

    func testEffectExtentAndBrushEndpoint() {
        var item=note("Test")
        item.changeTextEffects {
            $0.stroke=3;$0.strokeEnabled=true
            $0.shadow=8;$0.shadowEnabled=true;$0.shadowDistance=16
        }
        XCTAssertGreaterThanOrEqual(item.textEffects.explicitExtent,43)
        let size=JournalTextMetrics.explicitSize(item)
        XCTAssertEqual(item.logicalSize().width,(size.width+item.textEffects.explicitExtent*2)*item.displayScale,accuracy:0.001)
        var stroke=JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:10,hardness:0.5,restore:false)
        stroke.append(LayerPoint(x:0.1,y:0.1),force:true)
        XCTAssertEqual(stroke.points.count,2)
        stroke.append(LayerPoint(x:Double.infinity,y:0),force:true)
        XCTAssertEqual(stroke.points.count,2)
        XCTAssertTrue(stroke.valid)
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

    func testBackgroundBoundsIgnoreTrailingWhitespaceInBothDirections() throws {
        var item=note("Hello   \n   \n  World")
        for vertical in [false,true] {
            item.verticalText=vertical
            for alignment in [NoteAlignment.leading,.center,.trailing] {
                item.alignment=alignment
                let layout=JournalTextMetrics.explicitLayout(item)
                let first=try XCTUnwrap(layout.lines[0].backgroundRect)
                let last=try XCTUnwrap(layout.lines[2].backgroundRect)
                XCTAssertNil(layout.lines[1].backgroundRect)
                XCTAssertEqual(first.origin,layout.lines[0].rect.origin)
                XCTAssertEqual(last.origin,layout.lines[2].rect.origin)
                if vertical {
                    XCTAssertLessThan(first.height,layout.lines[0].rect.height)
                } else {
                    XCTAssertLessThan(first.width,layout.lines[0].rect.width)
                }
            }
        }
    }

    func testBrushSkipsRepeatedPreviewSamplesButKeepsEndpoint() {
        var stroke=JournalTextMaskStroke(points:[],radius:10,hardness:0.5,restore:false)
        XCTAssertTrue(stroke.append(LayerPoint(x:0,y:0)))
        XCTAssertFalse(stroke.append(LayerPoint(x:0,y:0),force:true))
        XCTAssertFalse(stroke.append(LayerPoint(x:0.1,y:0.1)))
        XCTAssertTrue(stroke.append(LayerPoint(x:0.1,y:0.1),force:true))
        XCTAssertEqual(stroke.points.count,2)
        XCTAssertTrue(stroke.valid)
    }

    func testBrushHistoryBudgetAndLongStrokeCorners() {
        let tap=JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:1,hardness:1,restore:false)
        let many=Array(repeating:tap,count:JournalTextMaskStroke.maxStrokes-1)
        XCTAssertTrue(JournalTextMaskStroke.validHistory(many))
        XCTAssertTrue(JournalTextMaskStroke.canStart(many))
        XCTAssertFalse(JournalTextMaskStroke.canStart(many+[tap]))
        XCTAssertFalse(JournalTextMaskStroke.validHistory(many+[tap,tap]))
        var stroke=JournalTextMaskStroke(points:[],radius:1,hardness:1,restore:false)
        for i in 0..<5000 {
            stroke.append(LayerPoint(x:Double(i),y:i==999 ? 100:0),force:true)
        }
        XCTAssertLessThanOrEqual(stroke.points.count,JournalTextMaskStroke.maxPoints)
        XCTAssertEqual(stroke.points.first?.x,0)
        XCTAssertEqual(stroke.points.last?.x,4999)
        XCTAssertTrue(stroke.points.contains{$0.x==999 && $0.y==100})
        XCTAssertTrue(stroke.valid)
        var full=tap
        full.points=Array(repeating:LayerPoint(x:0,y:0),count:JournalTextMaskStroke.maxPoints)
        let history=Array(repeating:full,count:256)
        XCTAssertTrue(JournalTextMaskStroke.validHistory(history))
        XCTAssertFalse(JournalTextMaskStroke.canStart(history))
        XCTAssertFalse(JournalTextMaskStroke.validHistory(history+[tap]))
    }

    func testBackgroundDoesNotBridgeDisjointTouchingRows() {
        let path=JournalTextBackgroundGeometry.path(rectangles:[
            CGRect(x:0,y:0,width:20,height:20),
            CGRect(x:30,y:20,width:20,height:20)
        ],radius:3,vertical:false)
        XCTAssertTrue(path.contains(CGPoint(x:10,y:10)))
        XCTAssertTrue(path.contains(CGPoint(x:40,y:30)))
        XCTAssertFalse(path.contains(CGPoint(x:25,y:20)))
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

    @MainActor func testExplicitOutlineDoesNotDependOnGlyphOpacity() throws {
        var item=note("O")
        item.fontSize=32
        item.changeTextEffects {
            $0.glyphOpacity=0
            $0.stroke=2
            $0.strokeEnabled=true
            $0.strokeColor=JournalRGB(r:1,g:0,b:0)
            $0.strokeOpacity=1
        }
        func alphaSum(_ value:PersonalLayer)throws->Int {
            let renderer=ImageRenderer(content:JournalExplicitTextArt(layer:value,unit:1))
            renderer.scale=1
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            let width=image.width,height=image.height
            var bytes=[UInt8](repeating:0,count:width*height*4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            }
            return stride(from:3,to:bytes.count,by:4).reduce(0){$0+Int(bytes[$1])}
        }
        let outlined=try alphaSum(item)
        XCTAssertGreaterThan(outlined,1000)
        item.changeTextEffects{$0.strokeOpacity=0}
        XCTAssertEqual(try alphaSum(item),0)
    }

    @MainActor func testTextShadowSurvivesZeroGlyphOpacityAndDisablesIndependently() throws {
        var item=note("Aa")
        item.fontSize=32
        item.changeTextEffects {
            $0.glyphOpacity=0
            $0.shadowEnabled=true
            $0.shadowColor=JournalRGB(r:0.2,g:0.2,b:0.2)
            $0.shadowOpacity=1
            $0.shadow=4
            $0.shadowDistance=8
        }
        func alphaSum(_ value:PersonalLayer)throws->Int {
            let renderer=ImageRenderer(content:JournalExplicitTextArt(layer:value,unit:1))
            renderer.scale=1
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            let width=image.width,height=image.height
            var bytes=[UInt8](repeating:0,count:width*height*4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            }
            return stride(from:3,to:bytes.count,by:4).reduce(0){$0+Int(bytes[$1])}
        }
        XCTAssertGreaterThan(try alphaSum(item),1000)
        item.changeTextEffects{$0.shadowOpacity=0}
        XCTAssertEqual(try alphaSum(item),0)
    }

    @MainActor func testGlyphAndBackgroundOpacityStayIndependentForAuthoredAndCompactText() throws {
        func maximumAlpha(_ value:PersonalLayer)throws->UInt8 {
            let content=PaperObjectArt(layer:value,image:nil,unit:1)
            let renderer=ImageRenderer(content:content)
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            let width=image.width,height=image.height
            var bytes=[UInt8](repeating:0,count:width*height*4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:width,height:height,bitsPerComponent:8,
                    bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            }
            return stride(from:3,to:bytes.count,by:4).map{bytes[$0]}.max() ?? 0
        }
        for compact in [false,true] {
            var item=note("Moments")
            item.fontSize=32;item.templateCompactText=compact
            item.textBackground=JournalRGB(r:0.7,g:0.8,b:0.9)
            item.changeTextEffects{$0.glyphOpacity=0;$0.opacity=0.25;$0.padding=3}
            XCTAssertEqual(Double(try maximumAlpha(item)),64,accuracy:2)
            item.changeTextEffects{$0.backgroundEnabled=false}
            XCTAssertEqual(try maximumAlpha(item),0)
            item.changeTextEffects{$0.glyphOpacity=1}
            XCTAssertGreaterThan(try maximumAlpha(item),200)
        }
    }

    @MainActor func testCachedMaskHistoryMatchesVectorAndInvalidatesOnEdit() throws {
        // Asymmetric positions catch vertical flips; a mixed prefix exercises
        // destinationOut, restoration and the soft-ring transparency group.
        func stroke(_ x:Double,_ y:Double,_ radius:Double,_ hardness:Double,_ restore:Bool)->JournalTextMaskStroke {
            JournalTextMaskStroke(points:[LayerPoint(x:x,y:y)],radius:radius,hardness:hardness,restore:restore)
        }
        var commands=[
            stroke(-16,-12,9,1,false),stroke(-16,-12,3,1,true),
            stroke(13,15,11,0.3,false),stroke(13,15,4,0.4,true),
            stroke(20,-20,4,1,false),stroke(-22,17,3,1,false),
            stroke(0,0,6,0.6,false),stroke(0,0,2,1,true),
            stroke(25,0,3,1,false)
        ]
        func pixels(_ commands:[JournalTextMaskStroke],cached:Bool)throws->[UInt8] {
            let view=JournalTextAlphaMask(strokes:commands,factor:1,cacheHistory:cached)
                .frame(width:64,height:64).environment(\.displayScale,1)
            let renderer=ImageRenderer(content:view)
            renderer.scale=1
            let image=try XCTUnwrap(renderer.uiImage?.cgImage)
            var bytes=[UInt8](repeating:0,count:64*64*4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context=try XCTUnwrap(CGContext(data:buffer.baseAddress,width:64,height:64,bitsPerComponent:8,bytesPerRow:64*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image,in:CGRect(x:0,y:0,width:64,height:64))
            }
            return stride(from:3,to:bytes.count,by:4).map{bytes[$0]}
        }
        func compare(_ commands:[JournalTextMaskStroke])throws {
            let vector=try pixels(commands,cached:false)
            let cached=try pixels(commands,cached:true)
            XCTAssertEqual(vector.count,cached.count)
            let differences=zip(vector,cached).map{abs(Int($0.0)-Int($0.1))}
            XCTAssertLessThan(Double(differences.reduce(0,+))/Double(differences.count),3,
                              "Cached screen mask must match vector coverage")
            XCTAssertLessThan(differences.filter{$0>24}.count,64,
                              "Allow antialiasing differences, not flipped or lost strokes")
        }
        try compare(commands)
        // Change an interior command while keeping the boundary hash equal.
        // Exact prefix equality must invalidate the cached image.
        commands[2]=stroke(9,-18,11,0.3,false)
        try compare(commands)
        commands[8]=stroke(-25,0,3,1,true)
        try compare(commands)
        // Each newly committed stroke extends the previous exact cached prefix.
        commands.append(stroke(5,22,7,0.2,false))
        try compare(commands)
        commands.append(stroke(5,22,2,0.8,true))
        try compare(commands)
        XCTAssertNil(JournalTextMaskPrefixCache.image(strokes:commands,size:CGSize(width:4096,height:4096),factor:1,displayScale:3))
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
