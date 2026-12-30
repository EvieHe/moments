import SwiftUI
import UIKit

/// A bounded, per-placement nondestructive alpha-mask recipe in the visible
/// sticker's normalized coordinates. The original and collection are untouched.
struct JournalStickerRefinement:Codable,Equatable {
    struct Point:Codable,Equatable {var x:Double;var y:Double
        var valid:Bool{x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y)}
    }
    struct Stroke:Codable,Equatable {
        var restore:Bool
        var radius:Double
        var points:[Point]
        var valid:Bool{radius.isFinite && (0.005...0.25).contains(radius) && (1...256).contains(points.count) && points.allSatisfy(\.valid)}
    }
    var strokes:[Stroke]=[]
    var valid:Bool{strokes.count<=128 && strokes.reduce(0,{$0+$1.points.count})<=4096 && strokes.allSatisfy(\.valid)}
    var nonEmpty:Self?{strokes.isEmpty ? nil:self}
}

@MainActor enum JournalStickerRefineRaster {
    private static let cache:NSCache<NSString,UIImage> = {
        let value=NSCache<NSString,UIImage>();value.totalCostLimit=32_000_000;return value
    }()
    static func apply(_ image:UIImage,recipe:JournalStickerRefinement?,key:String?=nil)->UIImage {
        guard let recipe,recipe.valid,!recipe.strokes.isEmpty,image.size.width>0,image.size.height>0 else{return image}
        let token:NSString?=key.flatMap {key in
            guard let data=try? JSONEncoder().encode(recipe) else{return nil}
            let width = String(describing: image.size.width)
            let height = String(describing: image.size.height)
            let encodedRecipe = data.base64EncodedString()
            let cacheKey = [key, width, height, encodedRecipe].joined(separator: "-")
            return cacheKey as NSString
        }
        if let token,let cached=cache.object(forKey:token){return cached}
        let size=image.size,format=UIGraphicsImageRendererFormat()
        format.scale=image.scale;format.opaque=false
        let mask=UIGraphicsImageRenderer(size:size,format:format).image{ctx in
            let cg=ctx.cgContext
            cg.setFillColor(UIColor.white.cgColor);cg.fill(CGRect(origin:.zero,size:size))
            for stroke in recipe.strokes {
                cg.setBlendMode(stroke.restore ? .copy:.clear)
                cg.setStrokeColor(UIColor.white.cgColor);cg.setFillColor(UIColor.white.cgColor)
                let radius=CGFloat(stroke.radius)*min(size.width,size.height)
                cg.setLineWidth(radius*2);cg.setLineCap(.round);cg.setLineJoin(.round)
                let points=stroke.points.map{CGPoint(x:$0.x*size.width,y:$0.y*size.height)}
                guard let first=points.first else{continue}
                if points.count==1 {cg.fillEllipse(in:CGRect(x:first.x-radius,y:first.y-radius,width:radius*2,height:radius*2))}
                else {cg.beginPath();cg.move(to:first);for point in points.dropFirst(){cg.addLine(to:point)};cg.strokePath()}
            }
        }
        let output=UIGraphicsImageRenderer(size:size,format:format).image{_ in
            image.draw(in:CGRect(origin:.zero,size:size))
            mask.draw(in:CGRect(origin:.zero,size:size),blendMode:.destinationIn,alpha:1)
        }
        if let token {cache.setObject(output,forKey:token,cost:(output.cgImage?.bytesPerRow ?? 0)*(output.cgImage?.height ?? 0))}
        return output
    }
}

struct JournalStickerRefineEditor:View {
    let image:UIImage
    let initial:JournalStickerRefinement?
    let save:(JournalStickerRefinement?)->Bool
    @Environment(\.dismiss) private var dismiss
    @State private var recipe=JournalStickerRefinement()
    @State private var restore=false
    @State private var radius=0.04
    @State private var zoom=1.0
    @State private var points:[JournalStickerRefinement.Point]=[]
    @State private var failure=false
    private var draft:JournalStickerRefinement {
        var value=recipe
        if !points.isEmpty {value.strokes.append(.init(restore:restore,radius:radius,points:points))}
        return value.valid ? value:recipe
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:12) {
                Picker("Brush",selection:$restore){Text("Erase").tag(false);Text("Restore").tag(true)}
                    .pickerStyle(.segmented)
                HStack{Text("Size");Slider(value:$radius,in:0.005...0.25);Text(String(format:"%.0f%%",radius*200)).font(.caption.monospacedDigit())}
                GeometryReader{geo in
                    let aspect=image.size.width/max(1,image.size.height)
                    let w=min(geo.size.width,geo.size.height*aspect)*zoom
                    let h=w/aspect
                    ScrollView([.horizontal,.vertical]) {
                        Image(uiImage:JournalStickerRefineRaster.apply(image,recipe:draft)).resizable()
                            .frame(width:w,height:h)
                            .background(Color.secondary.opacity(0.12))
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance:0).onChanged{v in
                                guard w>0,h>0,points.count<256,recipe.strokes.count<128 else{return}
                                let p=JournalStickerRefinement.Point(x:min(1,max(0,v.location.x/w)),y:min(1,max(0,v.location.y/h)))
                                if let last=points.last,hypot(last.x-p.x,last.y-p.y)<0.005{return}
                                points.append(p)
                            }.onEnded{_ in
                                recipe=draft;points=[];failure=false
                            })
                            .frame(minWidth:geo.size.width,minHeight:geo.size.height)
                    }
                }
                HStack{Text("Zoom");Slider(value:$zoom,in:1...3);Button("Undo"){if !recipe.strokes.isEmpty{recipe.strokes.removeLast()}}.disabled(recipe.strokes.isEmpty);Button("Reset"){recipe = .init();points=[]}}
                if failure{Text("Could not save. Retry or cancel.").font(.caption).foregroundStyle(.red)}
                if recipe.strokes.count>=128 || recipe.strokes.reduce(0,{$0+$1.points.count})>=4096 {Text("Brush limit reached. Undo or reset.").font(.caption)}
            }.padding().navigationTitle("Refine sticker").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("Done"){if save(recipe.nonEmpty){dismiss()}else{failure=true}}}
                }
        }.onAppear{recipe=initial ?? .init()}
    }
}
