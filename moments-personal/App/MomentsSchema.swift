import Foundation

/// New editor features use explicit reader versions so older apps cannot
/// silently discard authored frame geometry or page recipes.
enum MomentsSchema {
    static func backupVersion(capture:Bool,composition:Bool,v31:Bool,art:Bool=false,paperBackground:Bool=false,editor:Bool=false,offPaper:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Int {
        coffeeMotion ? 12 : systemMotion ? 11 : elementMask ? 10 : offPaper ? 9 : editor ? 8 : paperBackground ? 7 : art ? 6 : composition ? 5 : capture ? 4 : v31 ? 3 : 2
    }
    static func acceptsBackup(_ version:Int,capture:Bool,composition:Bool,art:Bool=false,paperBackground:Bool=false,editor:Bool=false,offPaper:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Bool {
        (1...(coffeeMotion ? 12 : systemMotion ? 11 : elementMask ? 10 : offPaper ? 9 : editor ? 8 : paperBackground ? 7:6)).contains(version) && (!coffeeMotion || version>=12) && (!systemMotion || version>=11) && (!elementMask || version>=10) && (!capture || version>=4) && (!composition || version>=5) && (!art || version>=6) && (!paperBackground || version>=7) && (!editor || version>=8) && (!offPaper || version>=9)
    }
    static func archiveVersion(capture:Bool,composition:Bool,v31:Bool,art:Bool=false,paperBackground:Bool=false,editor:Bool=false,offPaper:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Int {
        coffeeMotion ? 13 : systemMotion ? 12 : elementMask ? 11 : offPaper ? 10 : editor ? 9 : paperBackground ? 8 : art ? 7 : composition ? 6 : capture ? 5 : v31 ? 4 : 3
    }
    static func acceptsArchive(_ version:Int,capture:Bool,composition:Bool,art:Bool=false,paperBackground:Bool=false,editor:Bool=false,offPaper:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Bool {
        (3...(coffeeMotion ? 13 : systemMotion ? 12 : elementMask ? 11 : offPaper ? 10 : editor ? 9 : paperBackground ? 8:7)).contains(version) && (!coffeeMotion || version>=13) && (!systemMotion || version>=12) && (!elementMask || version>=11) && (!capture || version>=5) && (!composition || version>=6) && (!art || version>=7) && (!paperBackground || version>=8) && (!editor || version>=9) && (!offPaper || version>=10)
    }
    static func workVersion(extendedPage:Bool,paperBackground:Bool=false,editor:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Int {coffeeMotion ? 7 : systemMotion ? 6 : elementMask ? 5 : editor ? 4 : paperBackground ? 3 : extendedPage ? 2:1}
    static func acceptsWork(_ version:Int,minimumReader:Int,extendedPage:Bool,paperBackground:Bool=false,editor:Bool=false,elementMask:Bool=false,systemMotion:Bool=false,coffeeMotion:Bool=false)->Bool {
        version==minimumReader && (1...(coffeeMotion ? 7 : systemMotion ? 6 : elementMask ? 5 : editor ? 4 : paperBackground ? 3:2)).contains(version) && (!coffeeMotion || version>=7) && (!systemMotion || version>=6) && (!elementMask || version>=5) && (!extendedPage || version>=2) && (!paperBackground || version>=3) && (!editor || version>=4)
    }
}
