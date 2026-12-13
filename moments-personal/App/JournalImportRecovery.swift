import Foundation

/// Recover only an import's recorded newly-created content-addressed files.
/// A manifest or history reference always wins. Invalid journals fail closed.
enum JournalImportRecovery {
    static func validKey(_ key:String)->Bool {
        key.count==64 && key.allSatisfy{$0.isASCII && $0.isHexDigit}
    }

    static func recover(marker:URL,media:URL,retained:Set<String>) throws {
        let fm=FileManager.default
        guard fm.fileExists(atPath:marker.path) else{return}
        let keys=try JSONDecoder().decode([String].self,from:Data(contentsOf:marker))
        guard keys.count<=24,keys.allSatisfy(validKey) else{throw CocoaError(.fileReadCorruptFile)}
        for key in Set(keys) where !retained.contains(key) {
            let url=media.appendingPathComponent(key)
            guard fm.fileExists(atPath:url.path) else{continue}
            let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard values.isRegularFile==true,values.isSymbolicLink != true else{throw CocoaError(.fileReadCorruptFile)}
            try fm.removeItem(at:url)
        }
        try fm.removeItem(at:marker)
    }
}
