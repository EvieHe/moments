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
        let markerValues=try marker.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
        guard markerValues.isRegularFile==true,markerValues.isSymbolicLink != true else{throw CocoaError(.fileReadCorruptFile)}
        let mediaValues=try media.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey])
        guard mediaValues.isDirectory==true,mediaValues.isSymbolicLink != true else{throw CocoaError(.fileReadCorruptFile)}
        let file=try FileHandle(forReadingFrom:marker)
        defer {try? file.close()}
        var bytes=Data()
        while bytes.count<40_001 {
            guard let chunk=try file.read(upToCount:40_001-bytes.count),!chunk.isEmpty else{break}
            bytes.append(chunk)
        }
        guard bytes.count<=40_000 else{throw CocoaError(.fileReadCorruptFile)}
        let keys=try JSONDecoder().decode([String].self,from:bytes)
        guard keys.count<=maximumKeys,keys.allSatisfy(validKey) else{throw CocoaError(.fileReadCorruptFile)}
        // Validate the entire deletion set before removing a single file.
        // A damaged entry must not cause order-dependent partial recovery.
        var removable:[URL]=[]
        for key in Set(keys).sorted() where !retained.contains(key) {
            let url=media.appendingPathComponent(key)
            guard fm.fileExists(atPath:url.path) else{continue}
            let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard values.isRegularFile==true,values.isSymbolicLink != true else{throw CocoaError(.fileReadCorruptFile)}
            removable.append(url)
        }
        for url in removable {try fm.removeItem(at:url)}
        try fm.removeItem(at:marker)
    }
}

/// Account for prepared output and every retained retry source without overflow.
enum JournalImportBudget {
    static let limit=128_000_000
    static func fits(adding:Int,occupied:[Int])->Bool {
        guard adding>=0,adding<=limit else{return false}
        var remaining=limit-adding
        for count in occupied {
            guard count>=0,count<=remaining else{return false}
            remaining-=count
        }
        return true
    }
}
