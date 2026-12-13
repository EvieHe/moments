import Foundation

/// Recover only an import's recorded newly-created content-addressed files.
/// A manifest or history reference always wins. Invalid journals fail closed.
enum JournalImportRecovery {
    // A 12-item dynamic batch can contain up to 36 frames plus its
    // original and movie per item. Keep the sidecar bounded accordingly.
    static let maximumKeys=512
    static func validKey(_ key:String)->Bool {
        key.count==64 && key.allSatisfy{$0.isASCII && $0.isHexDigit}
    }

    static func recover(marker:URL,media:URL,retained:Set<String>) throws {
        let fm=FileManager.default
        guard fm.fileExists(atPath:marker.path) else{return}
        let file=try FileHandle(forReadingFrom:marker)
        defer {try? file.close()}
        guard let bytes=try file.read(upToCount:40_001),bytes.count<=40_000 else{throw CocoaError(.fileReadCorruptFile)}
        let keys=try JSONDecoder().decode([String].self,from:bytes)
        guard keys.count<=maximumKeys,keys.allSatisfy(validKey) else{throw CocoaError(.fileReadCorruptFile)}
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
