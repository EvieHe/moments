import Foundation

/// Centralized compatibility rules for the combined capture/composition schema.
enum MomentsSchema {
    static func backupVersion(capture:Bool,composition:Bool,v31:Bool,art:Bool=false)->Int {
        art ? 6 : composition ? 5 : capture ? 4 : v31 ? 3 : 2
    }
    static func acceptsBackup(_ version:Int,capture:Bool,composition:Bool,art:Bool=false)->Bool {
        (1...6).contains(version) && (!capture || version>=4) && (!composition || version>=5) && (!art || version>=6)
    }
    static func archiveVersion(capture:Bool,composition:Bool,v31:Bool,art:Bool=false)->Int {
        art ? 7 : composition ? 6 : capture ? 5 : v31 ? 4 : 3
    }
    static func acceptsArchive(_ version:Int,capture:Bool,composition:Bool,art:Bool=false)->Bool {
        (3...7).contains(version) && (!capture || version>=5) && (!composition || version>=6) && (!art || version>=7)
    }
    static func workVersion(extendedPage:Bool)->Int {extendedPage ? 2:1}
    static func acceptsWork(_ version:Int,minimumReader:Int,extendedPage:Bool)->Bool {
        version==minimumReader && (1...2).contains(version) && (!extendedPage || version==2)
    }
}
