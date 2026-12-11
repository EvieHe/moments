import Foundation

enum JournalCameraAspect: String, CaseIterable {
    case standard = "4:3", square = "1:1", wide = "16:9"
    // Portrait capture; camera labels express the conventional landscape ratio.
    var portraitRatio: Double {
        switch self {case .standard:3.0/4;case .square:1;case .wide:9.0/16}
    }
    func window(source:Double)->CGRect? {
        guard source.isFinite,source>0 else{return nil}
        let w=min(1,portraitRatio/source),h=min(1,source/portraitRatio)
        return CGRect(x:(1-w)/2,y:(1-h)/2,width:w,height:h)
    }
}
