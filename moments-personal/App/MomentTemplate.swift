import SwiftUI
import UIKit

/// V4 approved geometry; sample photography is never a page layer.
/// All named assets must be locally bundled before replacing the old Life shelf.
enum WinterLifeTemplate:String,Codable,CaseIterable {
    case goodnight,winterwish,moon,quiet,forest
    var title:String {
        switch self {
        case .goodnight:return "goodnight."
        case .winterwish:return "winter wish"
        case .moon:return "moon."
        case .quiet:return "quiet days"
        case .forest:return "in this scent"
        }
    }
    var defaultCaption:String {
        switch self {
        case .goodnight:return "goodnight."
        case .moon:return "moon."
        case .forest:return "In this scent, I breathed in freedom."
        default:return ""
        }
    }
    var frames:[CGRect] {
        func f(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->CGRect {
            CGRect(x:x/100,y:y/100,width:w/100,height:h/100)
        }
        switch self {
        case .goodnight:return [f(50,16.2,32,32),f(50,51.8,32,32)]
        case .winterwish:return [f(0,45.3,100,54.7)]
        case .moon:return [f(0,0,100,33.33),f(0,66.66,100,33.34)]
        case .quiet:return [f(27,8.2,46,26),f(27,36.6,46,26.5),f(26.5,66.4,47,27)]
        case .forest:return [f(0,42.6,100,57.4)]
        }
    }
    var sampleIDs:[Int] {
        switch self {
        case .goodnight:return [4544732,4544733]
        case .winterwish:return [35412876]
        case .moon:return [34918973,37311125]
        case .quiet:return [32850353,30925512,30536462]
        case .forest:return [31180711]
        }
    }
    var posterName:String {"moments-winter-poster-"+rawValue}
    static let quietBackground="moments-winter-quiet-art"
    static let moonAsset="ds2-ins-winter-full-moon"
    static let crescentAsset="ds2-ins-winter-crescent"
    static let heartAsset="ds2-ins-winter-silver-heart"
    // The preparation tool writes a receipt only after operator review.
    // Resolve once, never repeatedly decode the asset pack during scrolling.
    static let assetsReady:Bool = {
        guard Bundle.main.url(forResource:"winter-v4-approved",withExtension:"json") != nil else{return false}
        let posters=allCases.map(\.posterName)
        guard (posters+[quietBackground]).allSatisfy({UIImage(named:$0) != nil}) else{return false}
        return [moonAsset,crescentAsset,heartAsset].allSatisfy{ id in
            guard let asset=VectorKitBundle.asset(id) else{return false}
            return UIImage(named:asset.xcodeAssetName) != nil
        }
    }()
}



/// Authored Life recipes use the same slot/foreground transactions as the
/// existing winter shelf. Catalog samples are composite artwork only.
enum CafeLifeTemplate:String,Codable,CaseIterable {
    case warmPause = "special-blend"
    case keepFrame = "freeze"
    case tableForOne = "quiet"
    case greenThings = "green-walk"
    case afterglow = "afterglow"
    case betweenShowers = "rain-map"
    case moonNotes = "moon-clock"
    case rainPieces = "rain-drop"
    case afternoonStill = "freeze-poster"
    case dailyPour = "blend-poster"
    case takeItSlow = "coffee-time"
    var title:String {
        switch self {
        case .warmPause:return "a warm pause."
        case .keepFrame:return "KEEP THIS FRAME."
        case .tableForOne:return "a table for one."
        case .greenThings:return "little green things."
        case .afterglow:return "the last warm light."
        case .betweenShowers:return "between showers."
        case .moonNotes:return "moon notes."
        case .rainPieces:return "rain in pieces."
        case .afternoonStill:return "AFTERNOON STILL."
        case .dailyPour:return "a daily pour."
        case .takeItSlow:return "take it slow."
        }
    }
    var posterName:String {"moments-cafe-poster-"+rawValue}
    var paperColor:JournalRGB? {
        switch self {
        case .warmPause:return JournalRGB(r:0.933333,g:0.894118,b:0.823529)
        case .keepFrame:return JournalRGB(r:0.341176,g:0.231373,b:0.180392)
        case .tableForOne:return JournalRGB(r:0.537255,g:0.52549,b:0.482353)
        case .greenThings:return JournalRGB(r:0.145098,g:0.180392,b:0.156863)
        case .afterglow:return nil
        case .betweenShowers:return JournalRGB(r:0.258824,g:0.372549,b:0.513725)
        case .moonNotes:return JournalRGB(r:0.270588,g:0.403922,b:0.537255)
        case .rainPieces:return JournalRGB(r:1.0,g:1.0,b:1.0)
        case .afternoonStill:return JournalRGB(r:0.45098,g:0.317647,b:0.239216)
        case .dailyPour:return JournalRGB(r:0.913725,g:0.85098,b:0.713725)
        case .takeItSlow:return JournalRGB(r:1.0,g:1.0,b:1.0)
        }
    }
    var ink:JournalRGB {
        switch self {
        case .warmPause:return JournalRGB(r:0.286275,g:0.207843,b:0.156863)
        case .keepFrame:return JournalRGB(r:0.933333,g:0.878431,b:0.776471)
        case .tableForOne:return JournalRGB(r:0.968627,g:0.945098,b:0.901961)
        case .greenThings:return JournalRGB(r:0.901961,g:0.898039,b:0.796078)
        case .afterglow:return JournalRGB(r:1.0,g:0.945098,b:0.819608)
        case .betweenShowers:return JournalRGB(r:0.976471,g:0.964706,b:0.92549)
        case .moonNotes:return JournalRGB(r:0.980392,g:0.972549,b:0.905882)
        case .rainPieces:return JournalRGB(r:0.392157,g:0.701961,b:0.784314)
        case .afternoonStill:return JournalRGB(r:0.94902,g:0.898039,b:0.85098)
        case .dailyPour:return JournalRGB(r:0.129412,g:0.113725,b:0.090196)
        case .takeItSlow:return JournalRGB(r:0.901961,g:0.87451,b:0.6)
        }
    }
    var frames:[CGRect] {
        func f(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->CGRect {
            CGRect(x:x/100,y:y/100,width:w/100,height:h/100)
        }
        switch self {
        case .warmPause:return [f(0,50,100,50)]
        case .keepFrame:return [f(10,20,25,18.75),f(37.5,20,25,18.75),f(65,20,25,18.75),f(0,50,100,50)]
        case .tableForOne:return [f(0,0,50,50),f(0,50,50,50),f(50,50,50,50)]
        case .greenThings:return [f(41,12,39,22),f(8,30,27,18),f(35,38,38,35),f(72,69,22,16.5)]
        case .afterglow:return [f(19,20,20,15),f(61,20,20,15),f(19,36.5,20,15),f(40,36.5,20,15),f(61,36.5,20,15)]
        case .betweenShowers:return [f(35,30,19,8),f(65,43,19,8),f(17,55,20,8.5),f(51,68,19,8)]
        case .moonNotes:return [f(0,0,100,100)]
        case .rainPieces:return [f(6,4,88,92)]
        case .afternoonStill:return [f(8,22,24,18),f(38,22,24,18),f(68,22,24,18),f(0,51,100,49)]
        case .dailyPour:return [f(0,43.55,100,56.45)]
        case .takeItSlow:return [f(13.8,8.3,72.4,33.4),f(0,50,100,50)]
        }
    }
    struct Label {
        let value:String
        let x,y,size:Double
        let face:String
    }
    var labels:[Label] {
        switch self {
        case .warmPause:return [.init(value:"A warm pause",x:50,y:34,size:5.3,face:"hand"),.init(value:"a little sip of today.",x:50,y:41,size:3.8,face:"hand")]
        case .keepFrame:return [.init(value:"KEEP THIS FRAME.",x:50,y:11.5,size:3.7,face:"condensed")]
        case .tableForOne:return [.init(value:"A table for one",x:75,y:25.5,size:2.5,face:"clean")]
        case .greenThings:return [.init(value:"(first sip)",x:58,y:8,size:2.9,face:"type"),.init(value:"(at noon)",x:22,y:50,size:2.5,face:"type"),.init(value:"(in bloom)",x:55,y:75,size:2.5,face:"type"),.init(value:"(last bite)",x:84,y:87,size:2.3,face:"type")]
        case .afterglow:return [.init(value:"A pocket\nof sunlight",x:50,y:27.5,size:2.7,face:"book"),.init(value:"The light lingers.",x:50,y:56.2,size:2.4,face:"book"),.init(value:"Some colors stay with us.",x:50,y:59.1,size:1.9,face:"book")]
        case .betweenShowers:return [.init(value:"* Between showers",x:43,y:20,size:3.8,face:"type"),.init(value:"somewhere / 04",x:68,y:83,size:3.1,face:"type"),.init(value:"(",x:31.5,y:34,size:4.2,face:"map-parens"),.init(value:")",x:57.5,y:34,size:4.2,face:"map-parens"),.init(value:"(",x:61.5,y:47,size:4.2,face:"map-parens"),.init(value:")",x:87.5,y:47,size:4.2,face:"map-parens"),.init(value:"(",x:13.5,y:59.25,size:4.2,face:"map-parens"),.init(value:")",x:40.5,y:59.25,size:4.2,face:"map-parens"),.init(value:"(",x:47.5,y:72,size:4.2,face:"map-parens"),.init(value:")",x:73.5,y:72,size:4.2,face:"map-parens")]
        case .moonNotes:return [.init(value:"moon notes.",x:50,y:23,size:4.5,face:"hand")]
        case .rainPieces:return [.init(value:"(drizzle)",x:40,y:31,size:3.8,face:"drop-type"),.init(value:"(a pause)",x:78,y:32,size:3.6,face:"drop-type")]
        case .afternoonStill:return [.init(value:"AFTERNOON STILL.",x:50,y:10.8,size:3.4,face:"condensed")]
        case .dailyPour:return [.init(value:"a daily pour.",x:50,y:22,size:3.05,face:"type")]
        case .takeItSlow:return [.init(value:"take it slow.",x:50,y:77,size:5.8,face:"coffee-type")]
        }
    }
    struct Artwork {
        let id:String
        let x,y,w,h:Double
        let subtle:Bool
        let brown:Bool
    }
    var artwork:[Artwork] {
        switch self {
        case .warmPause:return [.init(id:"ds2-ins-cafe-chalk-star-brown-a",x:48.5,y:18.625,w:7,h:5.25,subtle:false,brown:true),.init(id:"ds2-ins-cafe-chalk-star-brown-c",x:56.9,y:20.425,w:3.8,h:2.85,subtle:false,brown:true)]
        case .betweenShowers:return [.init(id:"ds2-ins-cafe-chalk-route",x:40.5,y:50,w:61,h:100,subtle:false,brown:false),.init(id:"ds2-ins-cafe-chalk-raindrops",x:13,y:53,w:10,h:8,subtle:false,brown:false),.init(id:"ds2-ins-cafe-chalk-star-blue",x:62.6,y:28.2,w:3.2,h:2.4,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-blue",x:86.75,y:57.3125,w:3.5,h:2.625,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-a",x:40.5,y:64.125,w:3,h:2.25,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-blue",x:70.4,y:79.05,w:2.8,h:2.1,subtle:true,brown:false)]
        case .moonNotes:return [.init(id:"ds2-ins-cafe-chalk-frame-a",x:50,y:50,w:84,h:86,subtle:false,brown:false),.init(id:"ds2-ins-cafe-chalk-frame-b",x:51,y:50,w:74,h:76,subtle:false,brown:false),.init(id:"ds2-ins-cafe-chalk-clock",x:50.5,y:47,w:39,h:30,subtle:false,brown:false),.init(id:"ds2-ins-cafe-chalk-star-a",x:17.5,y:10.875,w:5,h:3.75,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-b",x:77.6,y:14.95,w:5.2,h:3.9,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-c",x:90.1,y:43.575,w:4.2,h:3.15,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-b",x:13.25,y:66.6875,w:4.5,h:3.375,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-a",x:34.5,y:88.875,w:5,h:3.75,subtle:true,brown:false),.init(id:"ds2-ins-cafe-chalk-star-c",x:76.25,y:85.6875,w:4.5,h:3.375,subtle:true,brown:false)]
        default:return []
        }
    }
    static let assetIDs=["ds2-ins-cafe-chalk-clock","ds2-ins-cafe-chalk-frame-a","ds2-ins-cafe-chalk-frame-b","ds2-ins-cafe-chalk-raindrops","ds2-ins-cafe-chalk-route","ds2-ins-cafe-chalk-star-a","ds2-ins-cafe-chalk-star-b","ds2-ins-cafe-chalk-star-blue","ds2-ins-cafe-chalk-star-c","ds2-ins-cafe-chalk-star-brown-a","ds2-ins-cafe-chalk-star-brown-c"]
    static let assetsReady:Bool = {
        allCases.allSatisfy{UIImage(named:$0.posterName) != nil} &&
        assetIDs.allSatisfy { id in
            guard let asset=VectorKitBundle.asset(id) else{return false}
            return UIImage(named:asset.xcodeAssetName) != nil
        }
    }()
    /// Stable semantic roles are portable across save/reopen and template reuse.
    var roleNames:[String] {
        labels.indices.map{"cafe-"+rawValue+"-label-"+String($0)} +
        artwork.indices.map{"cafe-"+rawValue+"-art-"+String($0)}
    }
}


/// The nine approved Little Paws compositions. Photography in catalog posters
/// is never a user layer. Busy Day is intentionally deferred.
enum PetLifeTemplate:String,Codable,CaseIterable {
    case adventure,trouble,mews,issue,peek,smallLove="small-love",hours,darling,chaos,busyDay="busy-day"

    var title:String {
        switch self {
        case .adventure:return "A little adventure"
        case .trouble:return "Tiny trouble"
        case .mews:return "Breaking mews"
        case .issue:return "The cat issue"
        case .peek:return "Peek!"
        case .smallLove:return "My small love"
        case .hours:return "24 hours of you"
        case .darling:return "Hello, darling"
        case .chaos:return "Soft little chaos"
        case .busyDay:return "A very busy day"
        }
    }
    var posterName:String {"moments-pet-poster-"+rawValue}
    static func rgb(_ value:UInt32)->JournalRGB {CompositionPaperStyle.rgb(value)}
    var paperColor:JournalRGB {
        Self.rgb({
            switch self {
            case .adventure:return 0x487FA5
            case .trouble:return 0xE9E4CE
            case .mews:return 0xB9272E
            case .issue:return 0x4D86AF
            case .peek:return 0x15576A
            case .smallLove:return 0xAE9AAE
            case .hours:return 0x536C4F
            case .darling:return 0xFCF4ED
            case .chaos:return 0xE9E1CE
            case .busyDay:return 0x536C4F
            }
        }())
    }
    var paperMaterial:JournalMaterial? {
        switch self {
        case .adventure:return .init(preset:.finePaper,strength:0.24)
        case .trouble:return .init(preset:.handmade,strength:0.65)
        case .mews:return .init(preset:.finePaper,strength:0.32)
        case .issue:return nil
        case .peek:return .init(preset:.matte,strength:0.95)
        case .smallLove:return .init(preset:.finePaper,strength:0.65)
        case .hours,.busyDay:return .init(preset:.linen,strength:0.9)
        case .darling:return .init(preset:.finePaper,strength:0.45)
        case .chaos:return .init(preset:.handmade,strength:0.9)
        }
    }
    static func frame(_ x:Double,_ y:Double,_ w:Double,_ h:Double)->CGRect {
        CGRect(x:x/100,y:y/100,width:w/100,height:h/100)
    }
    static let busyCenters:[CGPoint] = [
        .init(x:70,y:24),.init(x:80,y:37),.init(x:81,y:50),.init(x:77,y:64),
        .init(x:67,y:77),.init(x:49,y:83),.init(x:28,y:77),.init(x:18,y:64),
        .init(x:17,y:50),.init(x:20,y:35),.init(x:30,y:23),.init(x:50,y:19)
    ]
    static let busyNumbers:[CGPoint] = [
        .init(x:75,y:15),.init(x:90,y:30),.init(x:94,y:46),.init(x:91,y:63),
        .init(x:79,y:82),.init(x:49,y:93),.init(x:17,y:84),.init(x:8,y:66),
        .init(x:6,y:49),.init(x:10,y:29),.init(x:25,y:15),.init(x:50,y:9)
    ]
    static let busyTitleFont="BradleyHandITCTT-Bold"
    static let busyHandAsset="ds2-paper-pet-busy-hand"
    static let busyHandRoles=["pet-busy-day-minute","pet-busy-day-hour","pet-busy-day-hub"]
    var frames:[CGRect] {
        switch self {
        case .adventure:return [Self.frame(12,32,76,51)]
        case .trouble:return [Self.frame(19,17,63,64)]
        case .mews:return [Self.frame(8,26,85,50)]
        case .issue:return [Self.frame(0,0,100,100)]
        case .peek:return [Self.frame(18,29,64,40)]
        case .smallLove:return [Self.frame(23,30,54,34)]
        case .hours:return (1...12).map { i in
            let a=Double(i-3)*Double.pi/6
            return Self.frame(50+39*cos(a)-10,50+35*sin(a)-7.5,20,15)
        }
        // Deliberately oversized subject composition, but keep the logical
        // center and the slot inside the paper for compatible fixed geometry.
        case .busyDay:return Self.busyCenters.map{Self.frame($0.x-10,$0.y-7.5,20,15)}
        case .darling:return [Self.frame(10,36,90,64)]
        case .chaos:return [Self.frame(0,29,68,71)]
        }
    }
    var slots:[MomentTemplate.Slot] {
        frames.map { frame in
            var slot=MomentTemplate.Slot(frame:frame)
            slot.shape = .original;slot.corner=0;slot.border=0;slot.shadow=false
            guard self != .issue else{return slot}
            slot.whiteEdge=true;slot.outline = .cream;slot.outlineWidth=1
            slot.outlineColor=Self.rgb(0xFFF8E9)
            switch self {
            case .adventure:slot.angle=19;slot.outlineWidth=1.2;slot.outlineColor=Self.rgb(0xF2E7D4)
            case .trouble:slot.whiteEdge=false;slot.outline = .original;slot.outlineWidth=nil;slot.outlineColor=nil
                slot.stickerFilter = .init(preset:.mono)
            case .mews:break
            case .peek:slot.angle=156;slot.outline = .cream;slot.outlineWidth=1.8;slot.outlineColor=Self.rgb(0xF5ECDD)
                slot.stickerFilter = .init(preset:.film)
            case .smallLove:slot.outlineWidth=1.1;slot.outlineColor=Self.rgb(0xE6DCCA)
                slot.stickerFilter = .init(preset:.warm)
            case .hours:slot.outlineWidth=1;slot.stickerFilter = .init(preset:.warm)
            case .busyDay:slot.outline = .cream;slot.outlineWidth=0.9;slot.outlineColor=Self.rgb(0xFEF2D8);slot.stickerFilter = .init(preset:.warm)
            case .darling:slot.outlineWidth=2;slot.outlineColor=Self.rgb(0xC8869D)
            case .chaos:slot.outlineWidth=2;slot.outlineColor=Self.rgb(0x53624D);slot.stickerFilter = .init(preset:.mono)
            case .issue:break
            }
            return slot
        }
    }
    struct Label {
        let value:String
        let x,y,width,size:Double
        let font:String
        let ink:UInt32
        var angle:Double=0
        var behind:Bool=false
    }
    var labels:[Label] {
        let cream:UInt32=0xFFF8E9, dark:UInt32=0x1E2118, white:UInt32=0xFFFFFF, pink:UInt32=0xBA4C75, moss:UInt32=0x53624D
        switch self {
        case .adventure:return [
            .init(value:"little paws.",x:50,y:13,width:86,size:14,font:"Georgia-BoldItalic",ink:cream),
            .init(value:"猫のいる風景",x:50,y:25,width:75,size:6,font:"HiraginoMinchoProN-W3",ink:cream),
            .init(value:"A LITTLE PHOTO EXHIBITION · 2026",x:50,y:30.5,width:90,size:2.7,font:"Georgia",ink:cream),
            .init(value:"FIELD NOTES  /  001",x:50,y:91.5,width:85,size:2.7,font:"Georgia",ink:cream)]
        case .trouble:return [
            .init(value:"VOL. 01 / THE HOUSE CAT",x:50,y:6.5,width:88,size:2.7,font:"CourierNewPSMT",ink:dark),
            .init(value:"OH, NO!",x:50,y:35,width:90,size:17.5,font:"AvenirNext-Heavy",ink:dark,angle:-8,behind:true),
            .init(value:"tiny trouble.",x:50,y:84.5,width:86,size:11.5,font:"AvenirNext-Heavy",ink:dark),
            .init(value:"A VERY SMALL FORCE OF NATURE.",x:50,y:93.5,width:85,size:3,font:"Georgia",ink:dark)]
        case .mews:return [
            .init(value:"THE DAILY PAW  /  SPECIAL EDITION",x:50,y:6.5,width:90,size:3,font:"AvenirNext-Medium",ink:cream),
            .init(value:"BREAKING",x:50,y:17,width:90,size:14.5,font:"AvenirNext-Heavy",ink:cream),
            .init(value:"MEWS!",x:50,y:84,width:86,size:20,font:"AvenirNext-Heavy",ink:cream),
            .init(value:"UNREASONABLY CUTE SINCE DAY ONE.",x:50,y:95,width:86,size:2.5,font:"AvenirNext-Medium",ink:cream)]
        case .issue:return [
            .init(value:"A JOURNAL OF SMALL COMPANIONS",x:50,y:4.5,width:90,size:2.8,font:"AvenirNext-Medium",ink:white),
            .init(value:"ねこの日々",x:50,y:14,width:94,size:16,font:"HiraginoSans-W3",ink:white),
            .init(value:"猫のいる暮らし",x:50,y:82.5,width:90,size:7,font:"HiraginoMinchoProN-W3",ink:white),
            .init(value:"ISSUE 07 · SLOW LIVING · PAWS & PEOPLE",x:50,y:94,width:92,size:2.4,font:"AvenirNext-Medium",ink:white)]
        case .peek:return [.init(value:"PEEK!!",x:50,y:80.5,width:75,size:19,font:"ArialRoundedMTBold",ink:cream,angle:-3)]
        case .smallLove:return [.init(value:"my small love.",x:50,y:66.3,width:58,size:6,font:"Noteworthy-Light",ink:0xF4EBD7)]
        case .hours:
            let numbers=(1...12).map { i -> Label in
                let a=Double(i-3)*Double.pi/6
                return .init(value:String(i),x:50+27*cos(a),y:50+25*sin(a),width:9,size:5,font:"ChalkboardSE-Regular",ink:cream)
            }
            return numbers+[.init(value:"all day, every day.",x:50,y:50,width:44,size:4.5,font:"Noteworthy-Light",ink:cream)]
        case .busyDay:
            let numbers=Self.busyNumbers.enumerated().map { i,p in
                Label(value:String(i+1),x:p.x,y:p.y,width:10,size:5.3,font:"ChalkboardSE-Regular",ink:0xB51D25,angle:Double(i%3-1)*3)
            }
            return numbers+[
                .init(value:"a very",x:50,y:54,width:38,size:6.6,font:Self.busyTitleFont,ink:0x1C2D44),
                .init(value:"busy",x:50,y:60.5,width:40,size:12.5,font:Self.busyTitleFont,ink:0x1C2D44),
                .init(value:"day",x:50,y:67.5,width:36,size:7.2,font:Self.busyTitleFont,ink:0x1C2D44)]
        case .darling:return [
            .init(value:"THE GOOD COMPANY CLUB",x:50,y:8.5,width:76,size:3,font:"Noteworthy-Light",ink:pink),
            .init(value:"Hello, darling.",x:50,y:20.5,width:87,size:13,font:"SnellRoundhand-Bold",ink:pink),
            .init(value:"YOU LOOK ABSOLUTELY PURRFECT.",x:50,y:30.5,width:80,size:3,font:"AvenirNext-Medium",ink:pink)]
        case .chaos:return [
            .init(value:"A FIELD GUIDE TO FEELINGS",x:50,y:7.5,width:88,size:3.2,font:"Noteworthy-Light",ink:moss),
            .init(value:"SOFT CHAOS",x:50,y:19,width:90,size:13,font:"ChalkboardSE-Bold",ink:0xB66D62),
            .init(value:"a little louder\nthan love.",x:82.5,y:50,width:30,size:4,font:"Noteworthy-Light",ink:moss),
            .init(value:"NOTE 01\nKEEP CLOSE",x:82.5,y:79,width:25,size:3,font:"Noteworthy-Light",ink:moss)]
        }
    }
    var backdropAsset:String? {
        switch self {
        case .trouble:return "ds2-paper-pet-lime-burst"
        case .mews:return "ds2-paper-pet-cream-burst"
        case .darling:return "ds2-paper-pet-pink-grid"
        case .busyDay:return "ds2-paper-pet-busy-face"
        default:return nil
        }
    }
    var backdropRole:String {"pet-"+rawValue+"-backdrop"}
    func labelRole(_ index:Int)->String {"pet-"+rawValue+"-label-"+String(index)}
    var roleNames:[String] {labels.indices.map(labelRole)+(backdropAsset == nil ? []:[backdropRole])+(self == .busyDay ? Self.busyHandRoles:[])}
    var backRoleIDs:Set<UUID> {
        let roles=labels.indices.filter{labels[$0].behind}.map(labelRole)+(backdropAsset == nil ? []:[backdropRole])
        return Set(roles.map{PersonalPage.stableID("studio-foreground-"+$0)}).union(NoelCatalog.foregroundIDs)
    }
    static let assetsReady:Bool = {
        allCases.allSatisfy{UIImage(named:$0.posterName) != nil} &&
        (allCases.compactMap(\.backdropAsset)+[busyHandAsset]).allSatisfy{ id in
            guard let asset=VectorKitBundle.asset(id) else{return false}
            return UIImage(named:asset.xcodeAssetName) != nil
        }
    }()
}

/// Instance-only similarity in the same 340-point paper coordinate system
/// as PersonalLayer.at (stored normalized by 340). Never mutate a preset
/// to record the movement of a single work.
struct StudioInstanceTransform: Codable, Equatable {
    var x:Double=0
    var y:Double=0
    var factor:Double=1
    var angle:Double=0
    var valid:Bool {
        [x,y,factor,angle].allSatisfy(\.isFinite) &&
        abs(x)<=10 && abs(y)<=10 && (0.25...2.5).contains(factor) && abs(angle)<=360
    }
    func point(_ p:LayerPoint)->LayerPoint {
        let radians=angle*Double.pi/180
        return LayerPoint(x:x+factor*(p.x*cos(radians)-p.y*sin(radians)),
                          y:y+factor*(p.x*sin(radians)+p.y*cos(radians)))
    }
    func unproject(_ p:LayerPoint)->LayerPoint {
        let radians = -angle*Double.pi/180
        let dx=(p.x-x)/factor,dy=(p.y-y)/factor
        return LayerPoint(x:dx*cos(radians)-dy*sin(radians),y:dx*sin(radians)+dy*cos(radians))
    }
    func followed(by delta:Self)->Self {
        let origin=delta.point(LayerPoint(x:x,y:y))
        return Self(x:origin.x,y:origin.y,factor:factor*delta.factor,
                    angle:(angle+delta.angle).truncatingRemainder(dividingBy:360))
    }
    /// Derive the actual (possibly clamped) whole-group transform from the
    /// gesture's saved geometry, not its raw touch delta.
    static func between(_ old:PersonalLayer,_ new:PersonalLayer)->Self {
        let scale=new.displayScale/old.displayScale
        let turn=(new.angle-old.angle).truncatingRemainder(dividingBy:360)
        var delta=Self(factor:scale,angle:turn)
        let moved=delta.point(old.at)
        delta.x=new.at.x-moved.x;delta.y=new.at.y-moved.y
        return delta
    }
    func applying(to item:PersonalLayer)throws->PersonalLayer {
        guard valid else{throw PersonalStorageError.invalid}
        var next=item
        next.at=point(item.at)
        next.angle=(item.angle+angle).truncatingRemainder(dividingBy:360)
        let desired=item.displayScale*factor
        next.scale=min(2.5,max(0.25,desired))
        if item.isSticker && (desired<0.25 || desired>2.5) {
            next.templateStickerBaseEdge=max(JournalFreeStickerImport.minimumStoredEdge,
                (item.templateStickerBaseEdge ?? 108.8)*desired/next.displayScale)
        }
        guard next.editorPropertiesValid else{throw PersonalStorageError.invalid}
        return next
    }
    func slotBounds(_ slot:MomentTemplate.Slot,in paper:CGRect)->CGRect {
        let f=slot.frame
        let center=point(LayerPoint(x:f.midX*paper.width/340,y:f.midY*paper.height/340))
        let w=f.width*paper.width*factor,h=f.height*paper.height*factor
        let radians=(slot.angle+angle)*Double.pi/180
        let width=abs(w*cos(radians))+abs(h*sin(radians))
        let height=abs(w*sin(radians))+abs(h*cos(radians))
        return CGRect(x:center.x*340-width/2,y:center.y*340-height/2,width:width,height:height)
    }
}

/// Portable description. No asset keys, filenames, source photos or page identifiers.
struct MomentTemplate: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case lamp, summer, coast, winter, cafe, pet, noel
        var title: String {
            switch self {
            case .lamp: return studioText("灯下月历","Lamplight")
            case .summer: return studioText("留在夏天","Summer")
            case .coast: return studioText("海边来信","By the sea")
            case .winter: return studioText("冬日","Winter")
            case .cafe: return studioText("日常片段","Café & Color Walk")
            case .pet: return "Little Paws"
            case .noel: return studioText("冬日来信","Letters from Noël")
            }
        }
    }
    struct Slot: Codable, Equatable {
        var frame: CGRect
        var angle: Double = 0
        var contour: JournalPhotoContour?
        var shape: JournalPhotoShape?
        var corner: Double?
        var border: Double?
        var borderColor: JournalRGB?
        var style: PhotoFrameStyle?
        var crop: PhotoCrop?
        var opacity:Double?
        var flipX:Bool?
        var flipY:Bool?
        var shadow:Bool?
        var outline:StickerEdge?
        var outlineWidth:Double?
        var outlineColor:JournalRGB?
        var outlinePattern:JournalStrokePattern?
        var whiteEdge:Bool?
        var filter:JournalPhotoFilter?
        var grade:ArtStudioColorGrade?
        var photoShade:Double?
        var brightness:Double?
        var saturation:Double?
        var stickerFilter:JournalPhotoFilter?
        var role:StudioMediaRole?
        var loop:StudioLoop?
        var appearanceValid:Bool {
            guard crop?.valid ?? true, outlineColor?.valid ?? true,filter?.valid ?? true,
                  grade?.journalValid ?? true, stickerFilter?.valid ?? true else{return false}
            return (opacity.map{(0.15...1).contains($0)} ?? true) &&
                   (outlineWidth.map{(1...6).contains($0)} ?? true) &&
                   (brightness.map{(-0.25...0.25).contains($0)} ?? true) &&
                   (saturation.map{(0...2).contains($0)} ?? true)
        }
        var valid: Bool {
            guard appearanceValid,photoShade.map({(0...1).contains($0)}) ?? true else{return false}
            let f = frame
            return [f.origin.x,f.origin.y,f.width,f.height].allSatisfy { $0.isFinite } &&
                f.width > 0 && f.height > 0 && f.width <= 2 && f.height <= 2 &&
                (0...1).contains(f.midX) && (0...1).contains(f.midY) && angle.isFinite &&
                (contour?.valid ?? true) && (borderColor?.valid ?? true) &&
                (corner.map { (0...0.5).contains($0) } ?? true) &&
                (border.map { (0...12).contains($0) } ?? true)
        }
    }
    // Optional period-driven definition; old preset packages decode unchanged.
    var calendarDefinition:JournalCalendarRecipe?
    // Optional for backward-compatible decoding of every existing preset.
    var winterLife:WinterLifeTemplate?
    var cafeLife:CafeLifeTemplate?
    var living:LivingPage?
    var petLife:PetLifeTemplate?
    var noelID:String?
    var customSlotGeometry:Bool?
    // Nil for historical recipes. An explicit nil material is a portable choice.
    var paperMaterial:JournalMaterial?
    var paperMaterialDefined:Bool?
    // Lamplight is a fixed artwork with a regular date grid. Adjust media
    // inside the cells, not the title, date anchors or decorative grid.
    struct LampMediaSettings:Codable,Equatable {
        var gapX:Double=0
        var gapY:Double=0
        var shape:JournalRecipeGeometry.Shape?
        var corner:Double?
        var valid:Bool {(0...20).contains(gapX) && (0...20).contains(gapY) && (corner.map{(0...0.5).contains($0)} ?? true)}
    }
    var lampMediaSettings:LampMediaSettings?
    var supportsStructureAdjustment:Bool {calendarDefinition != nil || kind == .lamp}
    // Saved period-driven presets retain their composition without freezing a month's slots.
    var initialTransform:StudioInstanceTransform?
    // Only deterministic generated role IDs, never page or media identities.
    var hiddenForegroundRoles:Set<UUID>?
    // A sanitized role-relative patch, not a page layer or a frozen date.
    struct ForegroundOverride:Codable,Equatable {
        var style:PersonalLayer
        var dx:Double
        var dy:Double
        var rotation:Double
        var factor:Double
        var widthFactor:Double?
        var heightFactor:Double?
        var customContent:String?
        var valid:Bool {
            guard let clean=style.studioFixed(at:.center),style.sticker.isEmpty else{return false}
            var normalized=clean;normalized.id=style.id
            return normalized==style && style.at == .center && style.angle==0 && style.scale==1 && style.content==nil && style.editorPropertiesValid && (style.decoration?.valid ?? true) &&
                [dx,dy,rotation,factor].allSatisfy(\.isFinite) && abs(dx)<=2 && abs(dy)<=2 && abs(rotation)<=720 && (0.05...10).contains(factor) &&
                (widthFactor.map{(0.05...10).contains($0)} ?? true) && (heightFactor.map{(0.05...10).contains($0)} ?? true) && (customContent?.count ?? 0)<=10000
        }
        func applying(to base:PersonalLayer)->PersonalLayer {
            guard style.objectKind==base.objectKind else{return base}
            var result=style
            result.id=base.id;result.at=LayerPoint(x:base.at.x+dx,y:base.at.y+dy)
            result.angle=(base.angle+rotation).truncatingRemainder(dividingBy:360)
            result.scale=min(2.5,max(0.25,base.displayScale*factor))
            result.content=customContent ?? base.content
            result.calendarHeaderRole=base.calendarHeaderRole;result.calendarLabelDate=base.calendarLabelDate
            result.studioOrnament=base.studioOrnament;result.studioInstanceMember=base.studioInstanceMember
            if let original=base.decoration,var grid=result.decoration,base.isLamplightGrid {
                grid.width=original.width*(widthFactor ?? 1);grid.height=original.height*(heightFactor ?? 1)
                grid.lamplightGridRows=original.lamplightGridRows;result.decoration=grid
            }
            return result.editorPropertiesValid && (result.decoration?.valid ?? true) ? result:base
        }
    }
    var foregroundOverrides:[UUID:ForegroundOverride]?
    var editableForeground:Bool?
    var fixed:[PersonalLayer]?
    var background:PaperBackgroundAsset?
    var framing:PaperBackgroundFraming?
    var strokes:[Stroke]?
    var kind: Kind
    var year = 2026
    var month = 11
    var slots: [Slot] = []
    var color: JournalRGB?
    var ornaments = true
    // Portable override: nil follows historical ornaments behavior.
    var lamplightGridIncluded: Bool?
    var caption: String
    var motion: JournalPageRevealRecipe
    init(_ kind: Kind, date: Date = Date()) {
        self.kind = kind
        let parts = Self.calendar.dateComponents([.year,.month], from: date)
        year = parts.year ?? 2026
        month = parts.month ?? 11
        motion = .initial
        motion.order = .layers
        switch kind {
        case .lamp,.winter,.cafe,.pet,.noel: caption = ""; motion.effect = .cascade; motion.stagger = 0.043
        case .summer: caption = "Stay in summer."; motion.effect = .pop; motion.stagger = 0.105
        case .coast: caption = "A better\nview, just\none ladder\naway."; motion.effect = .drift; motion.coastalWipe = true
        }
    }
    init(winter definition:WinterLifeTemplate,date:Date=Date()) {
        self.init(.winter,date:date)
        winterLife=definition
        editableForeground=true
        caption=definition.defaultCaption
        slots=definition.frames.map { frame in
            var value=Slot(frame:frame)
            value.shape = .original
            value.corner=0
            value.border=0
            value.shadow=false
            return value
        }
        motion.effect = .cascade
        motion.stagger=0.043
    }
    static func winterCatalog(date:Date=Date())->[Self] {
        WinterLifeTemplate.allCases.map{Self(winter:$0,date:date)}
    }
    init(cafe definition:CafeLifeTemplate,date:Date=Date()) {
        self.init(.cafe,date:date)
        cafeLife=definition; editableForeground=true
        color=definition.paperColor
        slots=definition.frames.map { frame in
            var value=Slot(frame:frame)
            value.shape = .original; value.corner=0; value.border=0; value.shadow=false
            if definition == .rainPieces {value.contour=JournalPhotoContour(kind:.rainPair)}
            return value
        }
        motion.effect = .cascade; motion.stagger=0.043
    }
    static func cafeCatalog(date:Date=Date())->[Self] {
        CafeLifeTemplate.allCases.map{Self(cafe:$0,date:date)}
    }
    init(pet definition:PetLifeTemplate,date:Date=Date()) {
        self.init(.pet,date:date)
        petLife=definition;editableForeground=true;color=definition.paperColor
        paperMaterial=definition.paperMaterial;paperMaterialDefined=true
        slots=definition.slots
        motion.effect = .cascade;motion.stagger=0.043
    }
    static func petCatalog(date:Date=Date())->[Self] {
        PetLifeTemplate.allCases.map{Self(pet:$0,date:date)}
    }
    init(calendar definition:JournalCalendarRecipe) {
        self.init(.summer,date:definition.date ?? Date())
        calendarDefinition=definition
        editableForeground=true
        caption=""
        switch definition.kind {
        case .quiet:color=JournalRGB(r:0.929,g:0.941,b:0.914)
        case .blue:color=JournalRGB(r:0.396,g:0.353,b:0.302)
        case .week:color=JournalRGB(r:0.953,g:0.933,b:0.902)
        case .year:color=JournalRGB(r:0.945,g:0.929,b:0.898)
        }
    }
    static func builtIn(_ kind:Kind,date:Date=Date())->Self {
        var value=Self(kind,date:date)
        value.editableForeground=true
        return value
    }
    static func catalog(date:Date=Date())->[Self] {
        // Retire the legacy Life shelf only as an atomic replacement.
        // Keep the old enum cases and definitions available to saved works.
        let life=WinterLifeTemplate.assetsReady ? winterCatalog(date:date):[builtIn(.summer,date:date),builtIn(.coast,date:date)]
        var current=[builtIn(.lamp,date:date)] + life
        if CafeLifeTemplate.assetsReady {current += cafeCatalog(date:date)}
        if PetLifeTemplate.assetsReady {current += petCatalog(date:date)}
        current += JournalCalendarRecipe.Kind.allCases.map{kind in
            var definition=JournalCalendarRecipe(kind:kind,date:date)
            definition.weekStartsSunday=true
            return Self(calendar:definition)
        }
        return current + noelCatalog(date:date)
    }
    var catalogID:String {if let living {return "living-"+living.rawValue};if let timePrint {return "time-"+timePrint.rawValue};if let noelID {return noelID};return calendarDefinition.map{"calendar-"+$0.kind.rawValue} ?? winterLife.map{"winter-"+$0.rawValue} ?? cafeLife.map{"cafe-"+$0.rawValue} ?? petLife.map{"pet-"+$0.rawValue} ?? kind.rawValue}
    var displayTitle:String {if let living {return living.title};if let timePrint {return timePrint.title};if let design=noel{return studioText(design.title,design.english)};return calendarDefinition?.kind.rawValue ?? winterLife?.title ?? cafeLife?.title ?? petLife?.title ?? kind.title}
    var periodDriven:Bool {calendarDefinition != nil || kind == .lamp || noelID=="noel-21"}
    var periodTitle:String {
        if let definition=calendarDefinition {
            switch definition.kind {
            case .week:return definition.subtitle
            case .year:return String(definition.year)
            default:return "\(definition.year) / \(definition.month)"
            }
        }
        return "\(year) / \(month)"
    }
    func settingPeriod(_ date:Date)->Self {
        var next=self
        if var definition=calendarDefinition {
            let parts=definition.calendar.dateComponents([.year,.month,.day],from:date)
            definition.year=parts.year ?? definition.year
            definition.month=parts.month ?? definition.month
            definition.day=parts.day ?? definition.day
            next.calendarDefinition=definition
        }
        let parts=Self.calendar.dateComponents([.year,.month],from:date)
        next.year=parts.year ?? year;next.month=parts.month ?? month
        return next
    }
    func shiftedPeriod(_ delta:Int)->Self? {
        guard periodDriven else{return nil}
        let cal=calendarDefinition?.calendar ?? Self.calendar
        let unit:Calendar.Component=calendarDefinition?.kind == .week ? .weekOfYear:calendarDefinition?.kind == .year ? .year:.month
        guard let date=cal.date(byAdding:unit,value:delta,to:calendarDefinition?.date ?? first) else{return nil}
        let value=settingPeriod(date)
        return value.valid ? value:nil
    }

    static var calendar: Calendar { Calendar(identifier: .gregorian) }
    static var portableForegroundRoleIDs:Set<UUID> {
        let names=["title","subtitle","calendar-grid","caption","heading","quote","mantra","winter-goodnight-caption","winter-goodnight-moon","winter-goodnight-star","winter-winterwish-tree","winter-moon-caption","winter-moon-crescent","winter-moon-star","winter-quiet-heart","winter-forest-caption"] + (0..<7).map{"weekday-\($0)"} + (0..<31).map{"date-\($0)"}
        return Set((names+CafeLifeTemplate.allCases.flatMap(\.roleNames)+PetLifeTemplate.allCases.flatMap(\.roleNames)).map{PersonalPage.stableID("studio-foreground-"+$0)}).union(NoelCatalog.foregroundIDs).union(MomentTemplate.printFrameIDs).union(LivingPage.foregroundIDs)
    }
    var valid: Bool {
        if kind == .noel {
            guard let design=noel,editableForeground==true,calendarDefinition==nil,slots.count==design.slots.count,
                  zip(slots,design.slots).allSatisfy({$0.0.role==$0.1.role}) else{return false}
        } else if noelID != nil {return false}
        guard extrasValid,
              (kind == .winter) == (winterLife != nil),
              (kind == .cafe) == (cafeLife != nil || living != nil),
              living.map({cafeLife == nil && calendarDefinition == nil && editableForeground == true &&
                          slots.count == $0.capacity && slots.allSatisfy { $0.role == .photo }}) ?? true,
              (kind == .pet) == (petLife != nil),
              paperMaterial?.valid ?? true,
              petLife.map({calendarDefinition == nil && cafeLife == nil && winterLife == nil && editableForeground == true && slots.count == $0.frames.count}) ?? true,
              cafeLife.map({calendarDefinition == nil && winterLife == nil && editableForeground == true && slots.count == $0.frames.count}) ?? true,
              winterLife.map({calendarDefinition == nil && !slots.isEmpty && editableForeground == true && slots.count == $0.frames.count}) ?? true,
              hiddenForegroundRoles?.isSubset(of:Self.portableForegroundRoleIDs) ?? true,
              initialTransform.map({$0.valid && periodDriven}) ?? true,
              lampMediaSettings.map({$0.valid && kind == .lamp && calendarDefinition == nil}) ?? true,
              calendarDefinition?.valid ?? true else{return false}
        if let overrides=foregroundOverrides {
            guard Set(overrides.keys).isSubset(of:Self.portableForegroundRoleIDs),
                  overrides.allSatisfy({$0.key==$0.value.style.id && $0.value.valid}) else{return false}
        }
        return (1...9999).contains(year) && (1...12).contains(month) && caption.count<=300 &&
            (motion.stagger.map{(0...0.2).contains($0)} ?? true) && slots.count<=100 &&
            slots.allSatisfy(\.valid) && (color?.valid ?? true)
    }
    var first: Date { Self.calendar.date(from: DateComponents(year: year,month: month,day: 1,hour: 12)) ?? .distantPast }
    var offset: Int { Self.calendar.component(.weekday,from:first)-1 }
    var days: Int { Self.calendar.range(of:.day,in:.month,for:first)?.count ?? 28 }
    var rows: Int { (offset + days + 6)/7 }
    var cellHeight: Double { 765 / Double(max(5,rows)) }
    var capacity: Int {
        if let definition=calendarDefinition {return definition.capacity}
        return kind == .lamp ? days : slots.isEmpty ? (kind == .summer ? 4 : 1) : slots.count
    }
    func slot(_ i: Int, in paper:CGRect = JournalPaperRatio.portrait.extent) -> Slot {
        slot(i,in:paper,calendarSlots:calendarDefinition?.slots(in:paper))
    }

    // Rendering several cells of the same card should resolve one month
    // grid, not a complete calendar for each individual cell.
    func slot(_ i:Int,in paper:CGRect,calendarSlots:[JournalCalendarRecipe.Slot]?) -> Slot {
        if let definition=calendarDefinition,let generated=calendarSlots,generated.indices.contains(i) {
            let f=generated[i].frame
            var result=Slot(frame:CGRect(x:f.minX/paper.width,y:f.minY/paper.height,width:f.width/paper.width,height:f.height/paper.height))
            result.shape=definition.kind == .quiet ? .circle:definition.kind == .blue ? .square:.original
            result.corner=definition.kind == .week ? min(0.5,4/min(f.width,f.height)):definition.kind == .year ? min(0.5,5/min(f.width,f.height)):0
            if let style=definition.printStyle {
                if style == .nine {result.shape = .original}
                if style == .tree {result.corner=min(0.5,paper.width*0.025/min(f.width,f.height))}
                result.shadow=false;result.border=0
            }
            if let shape=definition.shape,shape != .natural {
                result.shape=shape == .circle ? .circle:shape == .star ? .star:shape == .square ? .square:.original
                result.corner=shape == .rounded ? definition.corner ?? 0.15:0
            }
            return result
        }
        if slots.indices.contains(i) {
            var slot=slots[i]
            if customSlotGeometry != true,let design=noel,design.slots.indices.contains(i),paper.width>0,paper.height>0 {
                let f=design.rect(design.slots[i],in:paper)
                slot.frame=CGRect(x:f.minX/paper.width,y:f.minY/paper.height,width:f.width/paper.width,height:f.height/paper.height)
            }
            return slot
        }
        let box: CGRect
        var contour: JournalPhotoContour?
        switch kind {
        case .lamp:
            let j = offset+i
            box = CGRect(x:85 + Double(j%7)*152.5,y:762 + Double(j/7)*cellHeight,width:152.5,height:cellHeight)
        case .winter,.cafe,.pet,.noel:
            // Only reached for a malformed recipe; valid winter slots are explicit.
            box = CGRect(x:0,y:0,width:1290,height:1720)
        case .summer:
            let boxes = [CGRect(x:316,y:217,width:381,height:509),CGRect(x:194,y:699,width:444,height:320),
                         CGRect(x:676,y:792,width:443,height:354),CGRect(x:452,y:1066,width:278,height:370)]
            box = boxes[i%4]
        case .coast:
            // Intersect the bleed with the sheet before storing so fixed-paper bounds still hold.
            box = CGRect(x:0,y:0,width:1290,height:785)
            let edge: [(Double,Double)] = [(55,0),(39,143),(59,251),(40,308),(78,388),(82,440),(101,507),(135,551),(139,590),(155,625),(190,649),(217,688),(262,695),(328,721),(500,729),(562,750),(616,760),(735,785),(799,767),(848,743),(932,751),(1000,737),(1098,694),(1140,684),(1174,652),(1196,586),(1234,574),(1290,525),(1290,0)]
            contour = JournalPhotoContour(kind:.custom,points:edge.map { .init(x:$0.0/1290,y:$0.1/785) })
        }
        var result=Slot(frame:CGRect(x:box.minX/1290,y:box.minY/1720,width:box.width/1290,height:box.height/1720),contour:contour)
        if kind == .lamp,let settings=lampMediaSettings {
            let f=result.frame
            let dx=min(f.width*0.35,settings.gapX/(2*paper.width))
            let dy=min(f.height*0.35,settings.gapY/(2*paper.height))
            var frame=f.insetBy(dx:dx,dy:dy)
            if let shape=settings.shape,shape != .natural {
                if shape == .circle || shape == .square || shape == .star {
                    let edge=min(frame.width*paper.width,frame.height*paper.height)
                    frame=CGRect(x:frame.midX-edge/(2*paper.width),y:frame.midY-edge/(2*paper.height),width:edge/paper.width,height:edge/paper.height)
                }
                result.shape=shape == .circle ? .circle:shape == .star ? .star:shape == .square ? .square:.original
                result.corner=shape == .rounded ? settings.corner ?? 0.15:0
            }
            result.frame=frame
        }
        return result
    }
    func arranged(_ item: PersonalLayer, index: Int, in bounds: CGRect) throws -> PersonalLayer {
        guard index>=0,index < capacity,fitsRole(index,sticker:item.isSticker) else {throw PersonalStorageError.paperOverflow}
        let spec = slot(index,in:bounds), f = spec.frame
        let w = f.width*bounds.width, h = f.height*bounds.height
        var result = item
        result.studioSlotIndex=index;result.studioInstanceMember=true;result.clearDirectLayoutGroup()
        if result.isSticker {
            result.decorationMotion=spec.loop.map{JournalDecorationMotion(studio:$0,phase:Double(index%7)/7)}
        }
        result.at = LayerPoint(x:f.midX,y:f.midY*bounds.height/340)
        result.angle = spec.angle
        result.scale = 1
        if slots.indices.contains(index) {
            result.objectOpacity=spec.opacity
            result.flippedX=spec.flipX;result.flippedY=spec.flipY;result.shadow=spec.shadow
            result.outlinePattern=spec.outlinePattern
            if result.isPhoto {
                result.studioPhotoShade=spec.photoShade;result.photoGrade=spec.grade;result.photoFilter=spec.filter
                result.photoBrightness=spec.brightness;result.photoSaturation=spec.saturation
            } else {
                if let white=spec.whiteEdge {
                    result.whiteEdge=white;result.edge=spec.outline
                    result.edgeWidth=spec.outlineWidth;result.customEdge=spec.outlineColor
                }
                if petLife != nil || spec.stickerFilter != nil {result.stickerFilter=spec.stickerFilter}
            }
        }
        if result.isPhoto {
            result.photoShape = spec.shape ?? .original
            result.photoContour = spec.contour
            result.cornerFraction = spec.corner ?? 0
            result.photoFrame = spec.style ?? .original
            result.photoBorderWidth = spec.border
            result.photoBorderColor = spec.borderColor
            let pad = result.photoPadding
            let width = max(12,w-2*pad.side), height = max(12,h-pad.side-pad.bottom)
            result.photoFrameWidth = width
            result.photoFrameHeight = height
            result.photoRatioLocked = true
            // Keep the authored source-space crop, not the previous slot's
            // derived viewport. effectivePhotoCrop adapts it to the current
            // frame when rendered. Baking the derived window here makes
            // A -> B -> A progressively crop away original content.
            result.crop = item.crop ?? spec.crop
        } else {
            let size = result.logicalSize()
            let factor = min(w/size.width,h/size.height)
            result.scale = min(2.5,max(0.25,factor))
            // A small subject may occupy only a few percent of its source.
            // Rebase the instance at *both* zoom limits so it still fits its
            // authored frame. Never change the collection's original size.
            if factor < 0.25 || factor > 2.5 {
                result.templateStickerBaseEdge = max(JournalFreeStickerImport.minimumStoredEdge,
                    max(size.width,size.height)*factor/result.displayScale)
            }
        }
        guard result.editorPropertiesValid else {throw PersonalStorageError.invalid}
        return result
    }
    func apply(to source: PersonalPage, preserveLamplightGrid: Bool = false) throws -> PersonalPage {
        guard valid, source.calendarSheet == nil, source.compositionPaper == nil else {throw PersonalStorageError.invalid}
        if noelID != nil,!NoelCatalog.ready {throw PersonalStorageError.unavailable}
        if winterLife != nil, !WinterLifeTemplate.assetsReady {throw PersonalStorageError.unavailable}
        if cafeLife != nil, !CafeLifeTemplate.assetsReady {throw PersonalStorageError.unavailable}
        if petLife != nil, !PetLifeTemplate.assetsReady {throw PersonalStorageError.unavailable}
        if let definition=calendarDefinition {
            let paper=(source.paperRatio ?? .portrait).extent
            guard definition.slots(in:paper)?.count==capacity,capacity>0 else{throw PersonalStorageError.paperOverflow}
        }
        guard source.items.filter(\.studioMedia).count <= capacity else {throw PersonalStorageError.paperOverflow}
        var next = source
        let ratio = source.paperRatio ?? .portrait
        next.paperRatio = ratio
        next.studio = self
        next.studioInstanceTransform = initialTransform
        next.studioForegroundTombstones=nil
        next.frozenLayout = nil
        next.paperBackground = background
        next.backgroundFraming = framing
        next.paperColor = color
        if paperMaterialDefined == true || petLife != nil {next.paperMaterial=paperMaterial}
        next.revealRecipe = motion
        let targets=try self.targets(Array(0..<capacity),for:source.items.filter(\.studioMedia))
        var index = 0
        for i in source.items.indices where source.items[i].studioMedia {
            let arrangedItem=try arranged(source.items[i], index:targets[index], in:ratio.extent)
            next.items[i] = try (initialTransform ?? StudioInstanceTransform()).applying(to:arrangedItem)
            index += 1
        }
        // Month navigation preserves the grid edit or its tombstone. Selecting a
        // preset is a separate action even when it happens to change the month.
        let keepsCurrentGrid = preserveLamplightGrid && kind == .lamp && source.studio?.kind == .lamp
        next.items.removeAll {
            $0.locked != true && ($0.isLamplightGrid || ($0.studioOrnament == true && ($0.isDecoration || $0.isText)))
        }
        try placeFixed(in:&next,bounds:ratio.extent)
        let existing=Set(next.items.map(\.id))
        next.items.append(contentsOf:try generatedForeground(in:ratio.extent).filter{!existing.contains($0.id)}.map{
            try (initialTransform ?? StudioInstanceTransform()).applying(to:$0)
        })
        if cafeLife == .betweenShowers, let i=next.items.firstIndex(where:{$0.id == PersonalPage.stableID("studio-foreground-cafe-rain-map-art-0") && $0.locked != true}) {
            let route=next.items.remove(at:i);next.items.insert(route,at:0)
        }
        orderPetBackdrop(in:&next)
        next.lamplightGridManaged = kind == .lamp ? true : nil
        if kind == .lamp {
            var authoredGrid = next.items.first(where: { $0.isLamplightGrid && $0.locked != true })
            next.items.removeAll(where: { $0.isLamplightGrid && $0.locked != true })
            if next.items.contains(where: \.isLamplightGrid) {
                // An authored locked grid owns its current geometry.
            } else if keepsCurrentGrid {
                // Changing the period never resets a user's moved or deleted grid.
                var prior = source.items.first(where: \.isLamplightGrid)
                prior?.decoration?.lamplightGridRows = rows
                if let prior { next.items.insert(prior, at: 0) }
            } else if showsLamplightGrid {
                if authoredGrid == nil { authoredGrid = try (initialTransform ?? StudioInstanceTransform()).applying(to:lamplightGrid(in: ratio.extent)) }
                if let authoredGrid { next.items.insert(authoredGrid, at: 0) }
            }
        }
        guard next.fitsPaper else {throw PersonalStorageError.paperOverflow}
        return next
    }
    func orderPetBackdrop(in page:inout PersonalPage) {
        if noelID != nil {orderStudioArtwork(in:&page);return}
        guard let petLife else{return}
        let ids=petLife.backRoleIDs
        let back=page.items.filter{ids.contains($0.id) && $0.locked != true}
        page.items.removeAll{ids.contains($0.id) && $0.locked != true}
        page.items.insert(contentsOf:back,at:0)
    }
    static func capture(_ page: PersonalPage,includeBackground:Bool=true,includeAuthored:Bool?=nil) throws -> Self {
        guard let bounds = page.fixedBounds, page.calendarSheet == nil, page.compositionPaper == nil else {throw PersonalStorageError.invalid}
        var value = page.studio ?? Self(.summer)
        if page.studio == nil {value.ornaments = false; value.caption = ""}
        value.color = page.paperColor ?? (page.studio == nil ? JournalRGB(r:1,g:1,b:1) : nil)
        value.background=includeBackground ? page.paperBackground:nil
        value.framing=includeBackground ? page.backgroundFraming:nil
        value.paperMaterial=page.paperMaterial;value.paperMaterialDefined=true
        value.initialTransform=value.periodDriven ? page.studioInstanceTransform:nil
        if includeAuthored == false {
            value.caption=value.calendarDefinition == nil ? (value.winterLife?.defaultCaption ?? Self(value.kind).caption):""
            value.strokes=nil
        }
        if value.background != nil {value.color=nil}
        if value.kind == .lamp { value.lamplightGridIncluded = page.items.contains(where: \.isLamplightGrid) }
        // Compare with the unmodified generated roles. Geometry is stored
        // relative to the role, so subsequent periods can recompute dates.
        var baseDefinition=value;baseDefinition.foregroundOverrides=nil
        let baseLayers=baseDefinition.generatedForeground(in:bounds)
        let generated=Set(baseLayers.map(\.id))
        var overrides=value.foregroundOverrides ?? [:]
        let actual=Dictionary(uniqueKeysWithValues:page.items.map{($0.id,$0)})
        let transform=value.initialTransform ?? StudioInstanceTransform()
        for base in baseLayers {
            guard let item=actual[base.id],item.objectKind==base.objectKind else{continue}
            var cleanSource=item
            cleanSource.calendarHeaderRole=nil;cleanSource.calendarLabelDate=nil
            guard var style=cleanSource.studioFixed(at:.center) else{continue}
            style.id=base.id;style.angle=0;style.scale=1;style.content=nil
            if value.timePrint == nil,item.calendarLabelDate != nil {
                let faded=value.calendarDefinition?.kind.filledOpacity ?? 0.4
                if item.objectOpacity==faded || item.objectOpacity==(value.calendarDefinition?.kind.emptyOpacity ?? 0.9) {style.objectOpacity=base.objectOpacity}
            }
            let local=transform.unproject(item.at)
            let patch=ForegroundOverride(style:style,dx:local.x-base.at.x,dy:local.y-base.at.y,
                rotation:item.angle-transform.angle-base.angle,factor:item.displayScale/(transform.factor*base.displayScale),
                widthFactor:item.decoration.flatMap{d in base.decoration.map{d.width/max(0.01,$0.width)}},
                heightFactor:item.decoration.flatMap{d in base.decoration.map{d.height/max(0.01,$0.height)}},
                customContent:includeAuthored == true && item.content != base.content ? item.content:nil)
            guard patch.valid else{throw PersonalStorageError.invalid}
            overrides[base.id]=patch
        }
        if includeAuthored == false {
            for id in Array(overrides.keys) {overrides[id]?.customContent=nil}
        }
        value.foregroundOverrides=overrides.isEmpty ? nil:overrides
        let missing=generated.subtracting(Set(page.items.map(\.id)))
        let hidden=(value.hiddenForegroundRoles ?? []).union(page.studioForegroundTombstones ?? []).union(missing)
            .intersection(Self.portableForegroundRoleIDs)
        value.hiddenForegroundRoles=hidden.isEmpty ? nil:hidden
        value.fixed=page.items.compactMap { item in
            // Generated labels are represented by their recipe, never embedded
            // twice with instance IDs. A fixed layer is independent authored art.
            guard !generated.contains(item.id) else{return nil}
            if !(includeAuthored ?? (page.studio == nil)) && item.studioOrnament != true && !item.isLamplightGrid {return nil}
            return item.studioFixed(at:LayerPoint(x:item.at.x,y:item.at.y*340/bounds.height))
        }
        value.motion = page.revealRecipe ?? .initial
        func capturedSlot(_ item:PersonalLayer)->Slot {
            let size = item.logicalSize()
            let rect = CGRect(x:item.at.x-size.width/680,y:(item.at.y*340-size.height/2)/bounds.height,width:size.width/340,height:size.height/bounds.height)
            return Slot(frame:rect,angle:item.angle,contour:item.photoContour,shape:item.photoShape,corner:item.cornerFraction,border:item.photoBorderWidth,borderColor:item.photoBorderColor,style:item.photoFrame,
                        crop:item.crop,opacity:item.objectOpacity,flipX:item.flippedX,flipY:item.flippedY,
                        shadow:item.shadow,outline:item.edge,outlineWidth:item.edgeWidth,outlineColor:item.customEdge,
                        outlinePattern:item.outlinePattern,whiteEdge:item.isSticker ? item.whiteEdge:nil,
                        filter:item.photoFilter,grade:item.photoGrade,photoShade:item.studioPhotoShade,brightness:item.photoBrightness,saturation:item.photoSaturation,stickerFilter:item.stickerFilter)
        }
        if let definition=page.studio,!definition.periodDriven || definition.noelID != nil {
            if definition.noelID != nil {value.customSlotGeometry=true;value.initialTransform=nil}
            // A partly filled template is still its full structure. Unfilled
            // slots come from the instance geometry, not from private media.
            let transform=page.studioInstanceTransform ?? StudioInstanceTransform()
            value.slots=(0..<definition.capacity).map { index in
                if let media=page.items.first(where:{$0.studioMedia && $0.studioSlotIndex==index}) {
                    var slot=capturedSlot(media)
                    slot.role=definition.slots.indices.contains(index) ? definition.slots[index].role:nil
                    slot.loop=media.decorationMotion?.studioLoop
                    return slot
                }
                var spec=definition.slot(index,in:bounds)
                let frame=spec.frame
                let pageHeight=Double(bounds.height)
                let center=transform.point(LayerPoint(x:Double(frame.midX),y:Double(frame.midY)*pageHeight/340))
                let width=Double(frame.width)*transform.factor,height=Double(frame.height)*transform.factor
                spec.frame=CGRect(x:center.x-width/2,y:center.y*340/pageHeight-height/2,
                                  width:width,height:height)
                spec.angle=(spec.angle+transform.angle).truncatingRemainder(dividingBy:360)
                return spec
            }
        } else {
            // Free pages retain the existing capture semantics. Period-driven
            // templates require their own generated-definition contract.
            value.slots=page.studio?.periodDriven == true ? []:page.items.filter(\.studioMedia).map(capturedSlot)
        }
        guard value.valid else {throw PersonalStorageError.invalid}
        return value
    }
}
extension MomentTemplate {
    /// Foreground is real editable paper content. Stable semantic IDs let
    /// period updates distinguish a deleted generated label from a new slot.
    func generatedForeground(in paper:CGRect)->[PersonalLayer] {
        guard editableForeground == true, ornaments else{return []}
        if let noel {return resolvedForeground(noel.foreground(self,in:paper))}
        var result:[PersonalLayer]=[]
        let dark=JournalRGB(r:0.24,g:0.21,b:0.18)
        let white=JournalRGB(r:1,g:1,b:1)
        func text(_ role:String,_ value:String,_ center:CGPoint,_ width:Double,_ size:Double,
                  _ ink:JournalRGB,font:String?=nil,opacity:Double=1,header:String?=nil,date:String?=nil,angle:Double=0) {
            var layer=PersonalLayer(sticker:"",at:LayerPoint(x:center.x/340,y:center.y/340),kind:.text)
            layer.id=PersonalPage.stableID("studio-foreground-"+role)
            layer.content=value;layer.primaryNote=false;layer.templateCompactText=true;layer.autoTextWidth=false
            layer.typeface=font.flatMap(JournalFontCatalog.fallbackTypeface(for:)) ?? (size>16 ? .serif:.mono)
            layer.fontPostScriptName=font;layer.customInk=ink;layer.alignment = .center
            let pointSize=max(11,min(36,size));layer.fontSize=pointSize;layer.scale=max(0.25,size/pointSize)
            layer.textWidth=min(320,max(36,width/layer.displayScale));layer.objectOpacity=opacity
            layer.angle=angle;layer.studioOrnament=true;layer.studioInstanceMember=true
            layer.calendarHeaderRole=header;layer.calendarLabelDate=date
            result.append(layer)
        }
        if let definition=calendarDefinition,let generated=definition.slots(in:paper) {
            if let style=definition.printStyle {
                let w=paper.width,h=paper.height
                let month=definition.calendar.monthSymbols[definition.month-1]
                let ink=NoelCatalog.rgb(style == .tree ? "#413831":style == .sea ? "#192B32":style == .night ? "#FFF8EB":"#FFFFFF")
                let news="Newsreader-Regular",bold="Newsreader-ExtraBold"
                let sans="DMSans-Regular",mono="DMMono-Regular"
                switch style {
                case .nine:
                    let distance=min(w*0.408+h*0.095,h*0.42)
                    let script=JournalFontCatalog.isInstalled("Sansino") ? "Sansino":"Licorice-Regular"
                    text("title","little moments",CGPoint(x:w/2,y:h/2-distance),w*0.78,w*0.078,NoelCatalog.rgb("#F5F4F4"),font:script,header:"title")
                    text("subtitle",month,CGPoint(x:w/2,y:h/2+distance),w*0.75,w*0.0375,NoelCatalog.rgb("#EEEEEE"),font:sans,header:"subtitle")
                    result[result.count-1].letterSpacing=w*0.0375*0.15
                    for (i,slot) in generated.enumerated() {
                        let f=slot.frame
                        var frame=PersonalLayer(sticker:"",at:LayerPoint(x:f.midX/340,y:f.midY/340),kind:.decoration)
                        frame.id=Self.printFrameIDs[i]
                        frame.decoration=JournalDecoration(kind:.rectangle,width:f.width,height:f.height,stroke:0.65,color:ink,corner:0)
                        frame.objectOpacity=0.72;frame.studioOrnament=true;frame.studioInstanceMember=true
                        result.append(frame)
                        text("date-\(i)",slot.label,slot.labelCenter,36,0.029*w,ink,font:sans,opacity:0.8)
                    }
                case .tree:
                    text("title",String(definition.year),CGPoint(x:w/2,y:0.129*h),0.46*w,w*0.074,ink,font:bold,header:"title")
                    for (i,slot) in generated.enumerated() {
                        text("date-\(i)",slot.label,slot.labelCenter,slot.frame.width,w*0.0238,ink,font:bold,date:slot.key)
                        result[result.count-1].letterSpacing=0.22
                    }
                case .sea,.night:
                    guard let grid=definition.monthGrid(in:paper) else{return []}
                    let sea=style == .sea
                    let titleY=sea ? h*0.149:grid.rect.minY-0.073*h
                    text("title",month,CGPoint(x:w/2,y:titleY),w*0.9,w*(sea ? 0.067:0.0448),ink,font:sea ? "D-DIN":"Fraunces-Regular",header:"title")
                    if sea {result[result.count-1].letterSpacing=w*0.067*0.12}
                    let weekdays=sea ? ["日","一","二","三","四","五","六"]:["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
                    let pitch=grid.rect.width/7
                    for j in 0..<7 {
                        let name=weekdays[(j+definition.calendar.firstWeekday-1)%7]
                        let point=CGPoint(x:grid.rect.minX+(Double(j)+0.5)*pitch,y:sea ? 0.24*h:grid.rect.minY-0.0195*h)
                        text("weekday-\(j)",name,point,pitch,w*(sea ? 0.03:0.0213),ink,font:sea ? sans:mono,header:"weekday-\(j)")
                    }
                    if !sea {
                        let f=grid.rect
                        var gridLayer=PersonalLayer(sticker:"",at:LayerPoint(x:f.midX/340,y:f.midY/340),kind:.decoration)
                        gridLayer.id=PersonalPage.stableID("studio-foreground-calendar-grid")
                        var lines=JournalDecoration(kind:.rectangle,width:f.width,height:f.height,stroke:0.5,color:ink)
                        lines.lamplightGridRows=grid.rows
                        gridLayer.decoration=lines;gridLayer.objectOpacity=0.26
                        gridLayer.studioOrnament=true;gridLayer.studioInstanceMember=true
                        result.insert(gridLayer,at:0)
                    }
                    for (i,slot) in generated.enumerated() {
                        text("date-\(i)",slot.label,slot.labelCenter,18,w*(sea ? 0.022:0.0172),ink,font:sea ? news:mono,date:slot.key)
                    }
                }
                return resolvedForeground(result)
            }
            let ink:JournalRGB
            switch definition.kind {
            case .quiet:ink=JournalRGB(r:0.231,g:0.282,b:0.251)
            case .blue:ink=JournalRGB(r:1,g:0.973,b:0.925)
            case .week:ink=JournalRGB(r:0.353,g:0.294,b:0.255)
            case .year:ink=JournalRGB(r:0.322,g:0.282,b:0.235)
            }
            let safe=definition.safeRect(in:paper)
            let detailFont=definition.kind == .year ? "CourierNewPSMT":"IBMPlexMono"
            let firstSlotY=generated.map{$0.frame.minY}.min() ?? safe.midY
            let referenceY=(definition.kind == .blue ? 127.0:55.0)*paper.height/453.333
            let y=max(safe.minY+14,min(referenceY-8,firstSlotY-42))
            text("title",definition.title,CGPoint(x:safe.midX,y:y),safe.width,definition.kind == .blue ? 24:29,ink,font:definition.kind.titleFont,header:"title")
            text("subtitle",definition.subtitle,CGPoint(x:safe.midX,y:y+22),safe.width,8,ink,font:detailFont,opacity:0.75,header:"subtitle")
            if let monthGrid=definition.monthGrid(in:paper) {
                let weekdays=["SUN","MON","TUE","WED","THU","FRI","SAT"]
                let cellWidth=monthGrid.rect.width/7
                for i in 0..<7 {
                    let label=weekdays[(i+definition.calendar.firstWeekday-1)%7]
                    text("weekday-\(i)",label,CGPoint(x:monthGrid.rect.minX+(Double(i)+0.5)*cellWidth,y:monthGrid.rect.minY-7),cellWidth,6.8,ink,font:detailFont,opacity:0.85,header:"weekday-\(i)")
                }
            }
            if definition.kind == .blue,let monthGrid=definition.monthGrid(in:paper) {
                let rect=monthGrid.rect,rows=monthGrid.rows
                var layer=PersonalLayer(sticker:"",at:LayerPoint(x:rect.midX/340,y:rect.midY/340),kind:.decoration)
                layer.id=PersonalPage.stableID("studio-foreground-calendar-grid")
                var grid=JournalDecoration(kind:.rectangle,width:rect.width,height:rect.height,stroke:0.5,color:ink)
                grid.lamplightGridRows=rows
                layer.decoration=grid;layer.objectOpacity=0.32;layer.studioOrnament=true;layer.studioInstanceMember=true
                result.insert(layer,at:0)
            }
            for (i,slot) in generated.enumerated() {
                let size=definition.kind == .week ? 9.0:definition.kind == .year ? 8.0:definition.kind == .blue ? 6.6:7.0
                let width=definition.kind == .week ? 64.0:definition.kind == .year ? 36.0:min(22,slot.frame.width)
                text("date-\(i)",slot.label,slot.labelCenter,width,size,ink,font:detailFont,opacity:definition.kind.emptyOpacity,date:slot.key)
            }
            return resolvedForeground(result)
        }
        if let pet=petLife {
            if let id=pet.backdropAsset,let asset=VectorKitBundle.asset(id) {
                var item=PersonalLayer(sticker:"",at:LayerPoint(x:paper.midX/340,y:paper.midY/340),kind:.decoration)
                item.id=PersonalPage.stableID("studio-foreground-"+pet.backdropRole)
                var value=VectorKitBundle.decoration(asset)
                let scale=2.5
                value.width=paper.width/scale;value.height=paper.height/scale
                item.decoration=value;item.scale=scale;item.studioOrnament=true;item.studioInstanceMember=true
                result.append(item)
            }
            if pet == .busyDay,let asset=VectorKitBundle.asset(PetLifeTemplate.busyHandAsset) {
                let hub=CGPoint(x:paper.width*0.48,y:paper.height*0.48)
                let ink=PetLifeTemplate.rgb(0x1C2D44)
                for (index,angle,length) in [(0,13.0,Double(paper.height)*0.17),(1,250.0,Double(paper.width)*0.18)] {
                    let radians=angle*Double.pi/180
                    let center=CGPoint(x:hub.x+sin(radians)*length/2,y:hub.y-cos(radians)*length/2)
                    var hand=PersonalLayer(sticker:"",at:LayerPoint(x:center.x/340,y:center.y/340),kind:.decoration)
                    hand.id=PersonalPage.stableID("studio-foreground-"+PetLifeTemplate.busyHandRoles[index])
                    var art=VectorKitBundle.decoration(asset);art.width=length*0.20;art.height=length
                    hand.decoration=art;hand.angle=angle;hand.scale=1;hand.studioOrnament=true;hand.studioInstanceMember=true
                    result.append(hand)
                }
                var center=PersonalLayer(sticker:"",at:LayerPoint(x:hub.x/340,y:hub.y/340),kind:.decoration)
                center.id=PersonalPage.stableID("studio-foreground-"+PetLifeTemplate.busyHandRoles[2])
                var disk=JournalDecoration(kind:.ellipse,width:max(12,paper.width*0.035),height:max(12,paper.width*0.035),stroke:0.5,color:ink)
                disk.filled=true;center.decoration=disk;center.studioOrnament=true;center.studioInstanceMember=true
                result.append(center)
            }
            for (i,label) in pet.labels.enumerated() {
                let center=CGPoint(x:label.x*paper.width/100,y:label.y*paper.height/100)
                let w=label.width*paper.width/100
                text(pet.labelRole(i),label.value,center,w,label.size*paper.width/100,PetLifeTemplate.rgb(label.ink),font:label.font,angle:label.angle)
                if let j=result.indices.last {
                    if label.font.contains("Snell") || label.font.contains("Noteworthy") || label.font.contains("Chalkboard") || label.font.contains("BradleyHand") {result[j].typeface = .handwritten}
                    else if label.font.contains("Mincho") || label.font.contains("Georgia") {result[j].typeface = .serif}
                    else if label.font.contains("Courier") {result[j].typeface = .mono}
                    else {result[j].typeface = .system}
                }
            }
            return resolvedForeground(result)
        }
        if let page = living, slots.count == page.capacity {
            let w = paper.width, h = paper.height
            let cream = JournalRGB(r:1,g:0.96,b:0.82)
            func moving(_ i:Int, _ words:String, _ x:Double, _ y:Double, _ angle:Double) {
                let floating = page == .city
                var item = PersonalLayer(sticker:"",at:LayerPoint(x:x*w/340,y:y*h/340),kind:.decoration)
                item.id = PersonalPage.stableID("studio-foreground-" + page.role(i))
                var shape = JournalSystemMotionPreset.typographyRing.placement(day:"")
                shape.width = w * (floating ? 0.26 : 0.96)
                shape.height = floating ? w * 0.14 : w * 0.96
                var motion = JournalDecorationMotion(speed:floating ? 0.74 : 0.5,systemPreset:.typographyRing)
                motion.ringText = words
                motion.perspective = page == .morning ? 0.29 : 0.38
                motion.letterStyle = floating ? .floating : .orbit
                item.decoration = shape
                item.decorationMotion = motion
                item.angle = floating ? angle : 0
                item.studioOrnament = true
                item.studioInstanceMember = true
                result.append(item)
            }
            switch page {
            case .year:
                let months = ["Jan.","Feb.","Mar.","Apr.","May.","June.","July.","Aug.","Sep.","Oct.","Nov.","Dec."]
                for (i,name) in months.enumerated() {
                    let frame = slots[i].frame
                    text(page.role(i),name,CGPoint(x:frame.midX*w,y:frame.midY*h),w*0.31,w*0.103,white,font:"Licorice-Regular")
                }
                for i in 0...1 {
                    let title = (i == 0 ? "Hello " : "Bye ") + String(year)
                    text(page.role(12+i),title,CGPoint(x:w*(i == 0 ? 0.16:0.84),y:h*(i == 0 ? 0.045:0.954)),w*0.29,w*0.031,white,font:"AvenirNextCondensed-DemiBold")
                }
            case .morning: moving(0,"still in bed",0.5,0.5,-9)
            case .coffee: moving(0,"slow mornings",0.5,0.5,-12)
            case .city:
                moving(0,"after",0.55,0.10,8)
                moving(1,"city",0.82,0.31,7)
                moving(2,"dark",0.75,0.69,13)
                moving(3,"after",0.25,0.86,-5)
            case .field:
                text(page.role(0),"In this scent, I breathed in freedom.",CGPoint(x:w/2,y:h*0.21),w*0.94,w*0.037,cream,font:"DMMono-Regular")
            case .rain, .peony: break
            }
            return resolvedForeground(result)
        }
        if let cafe=cafeLife {
            func center(_ x:Double,_ y:Double)->CGPoint {
                CGPoint(x:x*paper.width/100,y:y*paper.height/100)
            }
            for (i,label) in cafe.labels.enumerated() {
                let face:String
                switch label.face {
                case "hand":face="Noteworthy-Light"
                case "condensed":face="AvenirNextCondensed-DemiBold"
                case "type":face="CourierNewPSMT"
                case "book":face="Georgia"
                default:face="AvenirNext-Regular"
                }
                let role="cafe-"+cafe.rawValue+"-label-"+String(i)
                let width=min(paper.width*0.90,max(paper.width*0.07,paper.width*label.size/100*Double(label.value.count)*0.66))
                text(role,label.value,center(label.x,label.y),width,label.size*paper.width/100,cafe.ink,font:face)
                if let j=result.indices.last {
                    switch label.face {
                    case "hand":result[j].typeface = .handwritten
                    case "type":result[j].typeface = .mono
                    case "book":result[j].typeface = .serif
                    default:result[j].typeface = .system
                    }
                }
            }
            for (i,art) in cafe.artwork.enumerated() {
                guard let asset=VectorKitBundle.asset(art.id) else{continue}
                let p=center(art.x,art.y)
                var item=PersonalLayer(sticker:"",at:LayerPoint(x:p.x/340,y:p.y/340),kind:.decoration)
                item.id=PersonalPage.stableID("studio-foreground-cafe-"+cafe.rawValue+"-art-"+String(i))
                var value=VectorKitBundle.decoration(asset)
                let w=art.w*paper.width/100,h=art.h*paper.height/100
                let scale=min(2.5,max(0.25,min(w,h)/12))
                value.width=w/scale;value.height=h/scale
                item.decoration=value;item.scale=scale
                if art.subtle {var motion=JournalDecorationMotion(effect:.sparkle);motion.subtleShimmer=true;item.decorationMotion=motion}
                item.studioOrnament=true;item.studioInstanceMember=true
                result.append(item)
            }
            return resolvedForeground(result)
        }
        if let winter=winterLife {
            func center(_ x:Double,_ y:Double)->CGPoint {
                CGPoint(x:x*paper.width/100,y:y*paper.height/100)
            }
            func title(_ role:String,_ x:Double,_ y:Double,_ w:Double,_ percent:Double,_ ink:JournalRGB,font:String?=nil) {
                text(role,caption,center(x,y),w*paper.width/100,percent*paper.width/100,ink,font:font)
                if font == nil,let i=result.indices.last {result[i].typeface = .system}
            }
            func decoration(_ role:String,_ value:JournalDecoration,_ x:Double,_ y:Double,scale:Double=1,motion:JournalDecorationMotion?=nil) {
                let p=center(x,y)
                var item=PersonalLayer(sticker:"",at:LayerPoint(x:p.x/340,y:p.y/340),kind:.decoration)
                item.id=PersonalPage.stableID("studio-foreground-"+role)
                item.decoration=value;item.scale=scale;item.decorationMotion=motion
                item.studioOrnament=true;item.studioInstanceMember=true
                result.append(item)
            }
            func bitmap(_ role:String,_ assetID:String,_ x:Double,_ y:Double,_ w:Double,_ h:Double,motion:JournalDecorationMotion?=nil) {
                guard let asset=VectorKitBundle.asset(assetID) else{return}
                var value=VectorKitBundle.decoration(asset)
                value.width=w*paper.width/100;value.height=h*paper.height/100
                decoration(role,value,x,y,motion:motion)
            }
            func star(_ role:String,_ x:Double,_ y:Double,_ ink:JournalRGB) {
                var value=JournalDecoration(kind:.ellipse,width:12,height:12,stroke:0.5,color:ink)
                value.filled=true
                decoration(role,value,x,y,scale:0.25)
            }
            switch winter {
            case .goodnight:
                bitmap("winter-goodnight-moon",WinterLifeTemplate.moonAsset,27,32.875,8.2,6.15)
                star("winter-goodnight-star",36.45,36.4625,JournalRGB(r:1,g:0.855,b:0.333))
                title("winter-goodnight-caption",33.8,68,29,4.2,JournalRGB(r:0.969,g:0.961,b:0.933))
            case .winterwish:
                var value=JournalSystemMotionPreset.christmasTrace.placement(day:PersonalDay.today)
                value.width=paper.width*0.36;value.height=paper.height*0.27
                decoration("winter-winterwish-tree",value,50,21.3,motion:.init(systemPreset:.christmasTrace))
            case .moon:
                bitmap("winter-moon-crescent",WinterLifeTemplate.crescentAsset,50.9,47.125,7,5.25)
                star("winter-moon-star",58.75,51.1875,JournalRGB(r:0.898,g:0.957,b:0.902))
                title("winter-moon-caption",41.9,55.3,25,3.8,JournalRGB(r:0.965,g:0.863,b:0.514))
            case .quiet:
                bitmap("winter-quiet-heart",WinterLifeTemplate.heartAsset,75.9,42.3,18.2,13.2,motion:.winterSilverHeart)
            case .forest:
                title("winter-forest-caption",50,21.45,86,3.85,JournalRGB(r:0.973,g:0.961,b:0.914),font:"OfficeTypeWritter")
            }
            return resolvedForeground(result)
        }
        func design(_ x:Double,_ y:Double)->CGPoint {CGPoint(x:x*paper.width/1290,y:y*paper.height/1720)}
        let u=paper.width/1290
        switch kind {
        case .lamp:
            let name=caption.isEmpty ? Self.calendar.monthSymbols[min(11,max(0,month-1))]:caption
            text("title",name,design(619,650),300*u,56*u,white,header:"title")
            for i in 0..<7 {text("weekday-\(i)",["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][i],design(115+Double(i)*152.5,728),100*u,26*u,white,header:"weekday-\(i)")}
            for i in 0..<days {
                let j=offset+i
                text("date-\(i)",String(i+1),design(112+Double(j%7)*152.5,781+Double(j/7)*cellHeight),50*u,22*u,white,opacity:0.9,date:String(format:"%04d-%02d-%02d",year,month,i+1))
            }
        case .winter,.cafe,.pet,.noel: break // Authored by the winter definition above.
        case .summer:
            text("caption",caption,design(903,641),294*u,18*u,dark)
            text("heading","The wild places",design(884,278),340*u,36*u,white,font:"SnellRoundhand")
            text("quote","“"+caption+"”",design(291,1399),298*u,23*u,dark)
            text("mantra","Today’s mood: blooming like wildflowers.\nRemember: you’re allowed to grow softly.\nToday’s mantra: progress > perfection.",design(925,1220),600*u,23*u,dark)
        case .coast:
            text("caption",caption,design(1042,1270),304*u,32*u,dark,font:"ChalkboardSE-Regular",angle:-16)
        }
        return resolvedForeground(result)
    }
    private func resolvedForeground(_ layers:[PersonalLayer])->[PersonalLayer] {
        layers.filter{!(hiddenForegroundRoles ?? []).contains($0.id)}.map{foregroundOverrides?[$0.id]?.applying(to:$0) ?? $0}
    }
    var showsLamplightGrid: Bool { kind == .lamp && (lamplightGridIncluded ?? ornaments) }
    var lamplightGridDesignFrame: CGRect {
        CGRect(x:85,y:762,width:1067.5,height:Double(rows)*cellHeight)
    }

    func lamplightGrid(in paper: CGRect) -> PersonalLayer {
        let design = lamplightGridDesignFrame
        let unit = paper.width / 1290
        let objectHeight = design.height * paper.height / 1720
        var value = JournalDecoration(kind: .rectangle, width:design.width*unit,
             height:objectHeight, stroke:2*unit, color:JournalRGB(r:1,g:1,b:1))
        value.lamplightGridRows = rows
        var layer = PersonalLayer(sticker:"", at:LayerPoint(x:design.midX/1290,
            y:design.midY/1720*paper.height/340), kind:.decoration)
        layer.id = PersonalPage.stableID("studio-lamplight-grid")
        layer.decoration = value
        layer.objectOpacity = 0.48
        layer.studioOrnament = true
        return layer
    }
}

extension PersonalPage {
    mutating func migrateLamplightGridIfNeeded() {
        guard let studio, studio.kind == .lamp, lamplightGridManaged != true else { return }
        lamplightGridManaged = true
        guard studio.showsLamplightGrid, !items.contains(where: \.isLamplightGrid) else { return }
        items.insert(studio.lamplightGrid(in: fixedBounds ?? JournalPaperRatio.portrait.extent), at: 0)
    }
}

extension PersonalLayer {
    var isLamplightGrid: Bool { isDecoration && decoration?.lamplightGridRows != nil }
    var studioMedia: Bool { (isPhoto || isSticker) && locked != true && !isEmptyPhotoFrame }
}
func studioText(_ zh:String,_ en:String) -> String {
    MomentL10n.locale.identifier.hasPrefix("zh") ? zh : en
}

extension PersonalPage {
    /// Import only fills an existing page template. Choosing a template is
    /// an explicit editor action, never a side effect of adding media.
    func studioBatch(_ items: [PersonalLayer], stickers: Bool = false, automatic: Bool = false, fillTemplate:Bool = false) throws -> [PersonalLayer] {
        guard fillTemplate, let studio, let bounds = fixedBounds else {
            if automatic && items.count>=2 {return try JournalDirectLayout.initial(items,on:self)}
            return try stickers ? arrangedBatch(items,columns:3) : centeredMediaBatch(items)
        }
        let slots=studioVacantIndices
        guard items.count<=slots.count else {throw PersonalStorageError.paperOverflow}
        return try zip(studio.targets(slots,for:items),items).map { index,item in
            let placed=try studio.arranged(item,index:index,in:bounds)
            return try (studioInstanceTransform ?? StudioInstanceTransform()).applying(to:placed)
        }
    }
}

extension MomentTemplate {
    static let defaultKey = "moments.studio.default.v1"
    static let savedKey = "moments.studio.saved.v1"
    static let libraryKey = "moments.studio.library.v2"
}

/// Independent portable definitions. The old single saved preset is read
/// only until a library is first written; deleting the last preset must not
/// resurrect the legacy value.
struct StudioSavedPreset:Codable,Equatable,Identifiable {
    var id=UUID()
    var name:String
    var recipe:MomentTemplate
    var valid:Bool {!name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count<=60 && recipe.valid}
    static func library(_ data:Data,legacy:Data)->[Self] {
        if !data.isEmpty {
            guard let values=try? JSONDecoder().decode([Self].self,from:data),
                  values.count<=100,Set(values.map(\.id)).count==values.count else{return []}
            return values.filter(\.valid)
        }
        if let value=try? JSONDecoder().decode(MomentTemplate.self,from:legacy),value.valid {
            return [Self(id:PersonalPage.stableID("studio-saved-legacy"),name:value.displayTitle,recipe:value)]
        }
        return []
    }
    static func encoded(_ values:[Self])throws->Data {
        guard values.count<=100,Set(values.map(\.id)).count==values.count,values.allSatisfy(\.valid) else{throw PersonalStorageError.invalid}
        return try JSONEncoder().encode(values)
    }
    static func remember(_ recipe:MomentTemplate)throws {
        let defaults=UserDefaults.standard
        var values=library(defaults.data(forKey:MomentTemplate.libraryKey) ?? Data(),legacy:defaults.data(forKey:MomentTemplate.savedKey) ?? Data())
        if !values.contains(where:{$0.recipe==recipe}) {values.append(Self(name:recipe.displayTitle,recipe:recipe))}
        defaults.set(try encoded(values),forKey:MomentTemplate.libraryKey)
    }
}

struct StudioArtwork: View, Animatable {
    let recipe: MomentTemplate
    var foreground = false
    var progress: CGFloat = 1
    var drawLamplightGrid = true
    var previewGeneratedText = false
    var previewPetBackdropOnly = false
    var previewFilledSlots:Set<Int>? = nil
    var previewPaper:CGRect? = nil
    var animatableData:CGFloat {
        get {progress}
        set {progress=newValue}
    }
    var body: some View {
        Canvas { context, size in
            let previewContext=context
            context.scaleBy(x:size.width/1290,y:size.height/1720)
            let paper = CGRect(x:0,y:0,width:1290,height:1720)
            if foreground {
                if drawLamplightGrid && recipe.showsLamplightGrid { drawGrid(&context) }
                if recipe.ornaments && recipe.noelID==nil && recipe.calendarDefinition == nil && recipe.winterLife == nil && recipe.cafeLife == nil && recipe.living == nil && recipe.petLife == nil { drawMarks(&context,artworkOnly:recipe.editableForeground == true) }
                if previewGeneratedText && recipe.editableForeground == true {
                    let paper=previewPaper ?? JournalPaperRatio.portrait.extent
                    let u=size.width/paper.width
                    let foreground=recipe.generatedForeground(in:paper).compactMap{layer -> PersonalLayer? in
                        guard let transform=recipe.initialTransform else{return layer}
                        return try? transform.applying(to:layer)
                    }
                    if recipe.calendarDefinition?.kind == .blue {
                        for layer in foreground where layer.isLamplightGrid {
                            guard let decoration=layer.decoration,let rows=decoration.lamplightGridRows else{continue}
                            let dimensions=layer.logicalSize()
                            var grid=previewContext
                            grid.translateBy(x:layer.at.x*340*u,y:layer.at.y*340*u)
                            grid.rotate(by:.degrees(layer.angle))
                            let frame=CGRect(x:-dimensions.width*u/2,y:-dimensions.height*u/2,width:dimensions.width*u,height:dimensions.height*u)
                            let path=LamplightGridShape(rows:rows).path(in:frame)
                            grid.stroke(path,with:.color(decoration.color.color.opacity(layer.displayOpacity)),lineWidth:decoration.stroke*u*layer.displayScale)
                        }
                    }
                    let dateIndices=Dictionary(uniqueKeysWithValues:(0..<recipe.capacity).map{(PersonalPage.stableID("studio-foreground-date-\($0)"),$0)})
                    let petBack=recipe.petLife?.backRoleIDs ?? []
                    for layer in foreground where layer.isText && (previewPetBackdropOnly ? petBack.contains(layer.id):!petBack.contains(layer.id)) {
                        var opacity=layer.displayOpacity
                        if let index=dateIndices[layer.id],previewFilledSlots?.contains(index)==true {
                            opacity=recipe.calendarDefinition?.kind.filledOpacity ?? 0.4
                        }
                        var label=previewContext
                        label.translateBy(x:layer.at.x*340*u,y:layer.at.y*340*u)
                        label.rotate(by:.degrees(layer.angle))
                        let size=(layer.fontSize ?? 11)*layer.displayScale*u
                        let design:Font.Design=layer.typeface == .mono ? .monospaced:layer.typeface == .system ? .default:layer.typeface == .handwritten ? .rounded:.serif
                        let font=layer.fontPostScriptName.flatMap{JournalFontCatalog.resolve($0,size:size)}.map{Font.custom($0.fontName,size:size)} ?? Font.system(size:size,design:design)
                        let value=Text(verbatim:layer.content ?? "").font(font).foregroundColor((layer.customInk?.color ?? .white).opacity(opacity))
                        label.draw(value,at:.zero)
                    }
                }
                for stroke in previewPetBackdropOnly ? []:(recipe.strokes ?? []) {
                    var line=Path()
                    line.addLines(stroke.points.map {CGPoint(x:$0.x*1290,y:$0.y*1720)})
                    context.stroke(line,with:.color(recipe.kind == .coast ? Color(red:0.24,green:0.21,blue:0.18) : .white),style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                }
            } else {
                if recipe.cafeLife == .afterglow {
                    context.fill(Path(paper),with:.linearGradient(Gradient(colors:[Color(red:0.914,green:0.682,blue:0.576),Color(red:0.851,green:0.529,blue:0.349),Color(red:0.616,green:0.318,blue:0.220),Color(red:0.314,green:0.231,blue:0.204)]),startPoint:.zero,endPoint:CGPoint(x:0,y:1720)))
                    context.fill(Path(CGRect(x:516,y:344,width:258,height:258)),with:.color(Color(red:0.85,green:0.48,blue:0.216)))
                    return
                }
                if let color=recipe.color {context.fill(Path(paper),with:.color(color.color));return}
                if let image=recipe.timePrint?.ground(size) {
                    var backgroundContext=previewContext
                    backgroundContext.draw(Image(uiImage:image),in:CGRect(origin:.zero,size:size))
                    return
                }
                if let design=recipe.noel {NoelCatalog.draw(design.paper,in:&context,rect:paper);return}
                if let winter=recipe.winterLife {
                    func tone(_ r:Double,_ g:Double,_ b:Double)->Color {Color(red:r/255,green:g/255,blue:b/255)}
                    let base:Color
                    switch winter {
                    case .goodnight:base=tone(251,250,246)
                    case .winterwish:base=tone(84,116,154)
                    case .moon:base=tone(78,113,155)
                    case .quiet:base=tone(53,53,51)
                    case .forest:base=tone(62,81,61)
                    }
                    context.fill(Path(paper),with:.color(base))
                    if winter == .goodnight {
                        context.fill(Path(CGRect(x:0,y:0,width:967.5,height:1720)),with:.color(tone(90,120,158)))
                    } else if winter == .quiet,WinterLifeTemplate.assetsReady {
                        // The source is pre-cropped to 3:4. Cover, never stretch,
                        // when an existing notebook uses another supported ratio.
                        var imageContext=previewContext
                        imageContext.clip(to:Path(CGRect(origin:.zero,size:size)))
                        let width=max(size.width,size.height*0.75),height=width/0.75
                        imageContext.draw(Image(WinterLifeTemplate.quietBackground),
                            in:CGRect(x:(size.width-width)/2,y:(size.height-height)/2,width:width,height:height))
                    }
                    return
                }
                let colors: [Color]
                switch recipe.kind {
                case .winter,.cafe,.pet,.noel: colors = [.white]
                case .summer: colors = [Color(red:0.75,green:0.80,blue:0.77),Color(red:0.66,green:0.78,blue:0.68),Color(red:0.39,green:0.58,blue:0.35)]
                case .coast: colors = [Color(red:0.97,green:0.94,blue:0.87),Color(red:0.95,green:0.92,blue:0.85)]
                case .lamp: colors = [Color(red:0.13,green:0.07,blue:0.03),Color(red:0.52,green:0.33,blue:0.16),Color(red:0.35,green:0.26,blue:0.19)]
                }
                context.fill(Path(paper),with:.linearGradient(Gradient(colors:colors),startPoint:.zero,endPoint:CGPoint(x:0,y:1720)))
                if recipe.kind == .lamp {lamp(&context)}
                else {
                    var grain=context
                    grain.opacity=0.065
                    grain.blendMode = .softLight
                    grain.draw(Image("moments-voyage-forest"),in:paper)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func drawGrid(_ c: inout GraphicsContext) {
        if let layer = recipe.fixed?.first(where: \.isLamplightGrid), let value = layer.decoration {
            guard value.pattern != .none else { return }
            let ratio: CGFloat = 1290/340
            let size = layer.logicalSize()
            var grid = c
            grid.translateBy(x:layer.at.x*1290,y:layer.at.y*1720)
            grid.rotate(by:.degrees(layer.angle))
            let rect = CGRect(x:-size.width*ratio/2,y:-size.height*ratio/2,
                              width:size.width*ratio,height:size.height*ratio)
            let stroke = value.stroke*ratio*layer.displayScale
            let path = LamplightGridShape(rows:value.lamplightGridRows ?? recipe.rows).path(in:rect)
            grid.stroke(path,with:.color(value.color.color.opacity(layer.displayOpacity)),
                style:StrokeStyle(lineWidth:stroke,dash:value.pattern.dashArray(width:stroke,spacing:value.spacing)))
        } else {
            let path = LamplightGridShape(rows:recipe.rows).path(in:recipe.lamplightGridDesignFrame)
            c.stroke(path,with:.color(.white.opacity(0.48)),lineWidth:2)
        }
    }

    private func drawMarks(_ c: inout GraphicsContext,artworkOnly:Bool=false) {
        let ink = Color(red:0.24,green:0.21,blue:0.18)
        func label(_ s:String,_ size:CGFloat,_ color:Color = .white) -> Text {
            Text(verbatim:s).font(.system(size:size,design:.serif)).foregroundColor(color)
        }
        switch recipe.kind {
        case .lamp:
            guard !artworkOnly else{return}
            let name = recipe.caption.isEmpty ? Calendar(identifier:.gregorian).monthSymbols[min(11,max(0,recipe.month-1))] : recipe.caption
            c.draw(label(name,56),at:CGPoint(x:619,y:650))
            let h = recipe.cellHeight
            for i in 0..<7 {
                let x = 85+Double(i)*152.5
                c.draw(label(["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][i],26),at:CGPoint(x:x+9,y:728),anchor:.leading)
            }
            let offset = recipe.offset
            for i in 0..<recipe.days {
                let j = offset+i
                c.draw(label(String(i+1),22,.white.opacity(0.78)),at:CGPoint(x:96+Double(j%7)*152.5,y:781+Double(j/7)*h),anchor:.leading)
            }
        case .winter,.cafe,.pet,.noel: return // All ornaments are real editable objects.
        case .summer:
            c.opacity=progress
            var tape = c
            tape.translateBy(x:329,y:226)
            tape.rotate(by:.degrees(-43))
            tape.fill(Path(CGRect(x:-70,y:-17,width:140,height:34)),with:.color(Color(red:0.83,green:0.66,blue:0.43).opacity(0.92)))
            guard !artworkOnly else{return}
            c.fill(Path(CGRect(x:744,y:427,width:318,height:319)),with:.color(.white))
            c.draw(label(recipe.caption,18,ink),in:CGRect(x:756,y:572,width:294,height:138))
            c.draw(Text("The wild places").font(.custom("SnellRoundhand",size:36)).foregroundColor(.white),at:CGPoint(x:884,y:278))
            c.draw(label("“"+recipe.caption+"”",23),in:CGRect(x:142,y:1338,width:298,height:122))
            c.draw(label("Today’s mood: blooming like wildflowers.\nRemember: you’re allowed to grow softly.\nToday’s mantra: progress > perfection.",23),at:CGPoint(x:925,y:1220))
        case .coast:
            var p = Path()
            func line(_ x:Double,_ y:Double,_ a:Double,_ b:Double) {
                p.move(to:CGPoint(x:x,y:y));p.addLine(to:CGPoint(x:a,y:b))
            }
            line(684,763,684,908);line(786,756,786,906)
            line(698,863,839,863);line(699,863,724,836);line(724,836,811,836);line(811,836,839,863)
            line(734,863,633,1095);line(786,863,692,1164)
            for j in 0...11 {
                let i = Double(j)
                line(731-8.7*i,870+20*i,784-6.3*i,872+20*i)
            }
            p.addEllipse(in:CGRect(x:810,y:805,width:14,height:16))
            line(817,821,808,851);line(808,851,830,855);line(830,855,834,891)
            line(817,824,822,847);line(822,847,840,858);line(840,858,842,889)
            for i in 0..<3 {
                let x = 840+Double(i)*28,y = 961-Double(i)*20
                p.move(to:CGPoint(x:x,y:y))
                p.addCurve(to:CGPoint(x:x+52,y:y),control1:CGPoint(x:x+16,y:y-11),control2:CGPoint(x:x+34,y:y+11))
            }
            c.stroke(p.trimmedPath(from:0,to:progress),with:.color(ink),style:StrokeStyle(lineWidth:3,lineCap:.round,lineJoin:.round))
            guard !artworkOnly else{return}
            c.opacity=max(0,progress*2-1)
            c.translateBy(x:890,y:1080);c.rotate(by:.degrees(-16))
            c.draw(Text(verbatim:recipe.caption).font(.custom("ChalkboardSE-Regular",size:32)).tracking(3).foregroundColor(ink),in:CGRect(x:0,y:0,width:304,height:380))
        }
    }
}
