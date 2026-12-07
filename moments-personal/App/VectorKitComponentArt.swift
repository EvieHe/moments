import SwiftUI

/// Native versions of the two components used by the frozen V1 templates.
/// Geometry is taken from the original e-06/e-09 viewBoxes, not a flattened image.
struct VectorKitComponentArt: View {
    let value: JournalDecoration
    var body: some View {
        GeometryReader { geo in
            if value.kitAssetID == "e-09" {
                let unit = min(geo.size.width/216.4,geo.size.height/56.4)
                let w = 216.4*unit, h = 56.4*unit
                let colors = value.kitColors ?? JournalDecoration.originalKitColors
                ZStack {
                    ForEach(colors.indices,id:\.self) { i in
                        Circle().fill(colors[i].color)
                            .frame(width:54*unit,height:54*unit)
                            .position(x:(28.2+80*CGFloat(i))*unit,y:28.2*unit)
                    }
                }.frame(width:w,height:h).position(x:geo.size.width/2,y:geo.size.height/2)
            } else if value.kitAssetID == "e-06" {
                let unit = min(geo.size.width/245.4,geo.size.height/93.4)
                ZStack {
                    Ellipse().strokeBorder(value.color.color,lineWidth:3*unit)
                        .frame(width:243*unit,height:91*unit)
                    Text(value.kitText ?? "").font(.system(size:42*unit,weight:.bold))
                        .italic().foregroundStyle(value.color.color).lineLimit(1).minimumScaleFactor(0.2)
                        .frame(width:224*unit)
                }.frame(width:245.4*unit,height:93.4*unit).position(x:geo.size.width/2,y:geo.size.height/2)
            }
        }
    }
}
