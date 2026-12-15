import Foundation
import ImageIO

// Portable framed archive: magic, manifest length/data, media count, then
// repeated digest + length + raw bytes. At most one image is in memory.
// Manifest replacement is deliberately separate and atomic after validation.
enum PersonalArchive {
    static let magic = Data("MOMENTS3\n".utf8)
    static let v31Magic = Data("MOMENTS4\n".utf8)
    static let captureMagic = Data("MOMENTS5\n".utf8)
    static let compositionMagic = Data("MOMENTS6\n".utf8)
    static let artMagic = Data("MOMENTS7\n".utf8)
    static let paperMagic = Data("MOMENTS8\n".utf8)
    static let editorMagic = Data("MOMENTS9\n".utf8)
    static let offPaperMagic = Data("MOMENTS10\n".utf8)
    static let elementMaskMagic = Data("MOMENTS11\n".utf8)
    static let systemMotionMagic = Data("MOMENTS12\n".utf8)
    static let coffeeMotionMagic = Data("MOMENTS13\n".utf8)
    private static let prefixes=[3:magic,4:v31Magic,5:captureMagic,6:compositionMagic,7:artMagic,8:paperMagic,9:editorMagic,10:offPaperMagic,11:elementMaskMagic,12:systemMotionMagic,13:coffeeMotionMagic]
    private static let maxManifest = 64_000_000
    private static let maxAsset = 40_000_000
    private static let maxCount = 500_000

    enum Import {
        case archive(PersonalNotebook)
        case legacy(Data)
    }

    private static func number(_ value: Int) -> Data {
        var bytes = UInt64(value).bigEndian
        return withUnsafeBytes(of: &bytes) { Data($0) }
    }

    private static func readExact(_ file: FileHandle, _ count: Int) throws -> Data {
        guard count >= 0 else { throw PersonalStorageError.invalid }
        var value = Data()
        value.reserveCapacity(count)
        while value.count < count {
            try Task.checkCancellation()
            guard let next = try file.read(upToCount: min(1_048_576, count - value.count)),
                  !next.isEmpty else { throw PersonalStorageError.invalid }
            value.append(next)
        }
        return value
    }

    private static func readNumber(_ file: FileHandle, limit: Int) throws -> Int {
        let bytes = try readExact(file, 8)
        let value = bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        guard value <= UInt64(limit) else { throw PersonalStorageError.invalid }
        return Int(value)
    }

    private static func checkedMedia(_ data:Data,key:String,movie:Bool) throws {
        guard !data.isEmpty,data.count<=maxAsset,PersonalStore.digest(data)==key else {throw PersonalStorageError.invalid}
        if movie {guard PaperBackgroundAsset.validMovie(data) else {throw PersonalStorageError.invalid}}
        else {guard let source=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(source)>0 else {throw PersonalStorageError.invalid}}
    }

    static func export(_ notebook: PersonalNotebook, mediaDirectory: URL, to url: URL,
                       progress: (Double) -> Void = { _ in }) throws {
        try PersonalStore.validateNotebook(notebook)
        let manifest = try JSONEncoder().encode(notebook)
        let keys = PersonalStore.referencedKeys(notebook).sorted()
        let movies=PersonalStore.paperMovieKeys(notebook)
        guard manifest.count <= maxManifest, keys.count <= maxCount else { throw PersonalStorageError.invalid }
        let partial = url.appendingPathExtension("partial")
        guard FileManager.default.createFile(atPath: partial.path, contents: nil) else { throw PersonalStorageError.unavailable }
        defer { try? FileManager.default.removeItem(at: partial) }
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        let version=MomentsSchema.archiveVersion(capture:notebook.requiresCaptureReader,composition:notebook.requiresCompositionReader,v31:notebook.requiresV31Reader,art:notebook.requiresArtReader,paperBackground:notebook.requiresPaperBackgroundReader,editor:notebook.requiresEditorReader,offPaper:notebook.requiresOffPaperReader,elementMask:notebook.requiresElementMaskReader,systemMotion:notebook.requiresSystemMotionReader,coffeeMotion:notebook.requiresCoffeeMotionReader)
        guard let prefix=prefixes[version] else {throw PersonalStorageError.invalid}
        try handle.write(contentsOf:prefix)
        try handle.write(contentsOf: number(manifest.count))
        try handle.write(contentsOf: manifest)
        try handle.write(contentsOf: number(keys.count))
        for (index, key) in keys.enumerated() {
            try Task.checkCancellation()
            try autoreleasepool {
                let path = mediaDirectory.appendingPathComponent(key)
                let length = try path.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
                guard length > 0, length <= maxAsset else { throw PersonalStorageError.invalid }
                let data = try Data(contentsOf: path, options: .mappedIfSafe)
                try checkedMedia(data,key:key,movie:movies.contains(key))
                try handle.write(contentsOf: Data(key.utf8))
                try handle.write(contentsOf: number(data.count))
                try handle.write(contentsOf: data)
            }
            progress(Double(index + 1) / Double(max(1, keys.count)))
        }
        try Task.checkCancellation()
        try handle.synchronize()
        try handle.close()
        try FileManager.default.moveItem(at: partial, to: url)
        progress(1)
    }

    static func read(_ url: URL, stagingIn mediaDirectory: URL,
                     progress: (Double) -> Void = { _ in }) throws -> Import {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var prefix = try handle.read(upToCount: magic.count) ?? Data()
        if prefix == Data(offPaperMagic.dropLast()) || prefix == Data(elementMaskMagic.dropLast()) || prefix == Data(systemMotionMagic.dropLast()) || prefix == Data(coffeeMotionMagic.dropLast()) {
            prefix.append(try readExact(handle,1))
        }
        guard let version=prefixes.first(where:{$0.value==prefix})?.key else {
            // Legacy JSON import remains supported, with its old size limit.
            let length = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
            guard length > 0, length <= 180_000_000 else { throw PersonalStorageError.invalid }
            return .legacy(try Data(contentsOf: url, options: .mappedIfSafe))
        }
        let manifestLength = try readNumber(handle, limit: maxManifest)
        let manifest = try readExact(handle, manifestLength)
        let notebook = try JSONDecoder().decode(PersonalNotebook.self, from: manifest)
        guard MomentsSchema.acceptsArchive(version,capture:notebook.requiresCaptureReader,composition:notebook.requiresCompositionReader,art:notebook.requiresArtReader,paperBackground:notebook.requiresPaperBackgroundReader,editor:notebook.requiresEditorReader,offPaper:notebook.requiresOffPaperReader,elementMask:notebook.requiresElementMaskReader,systemMotion:notebook.requiresSystemMotionReader,coffeeMotion:notebook.requiresCoffeeMotionReader) else {throw PersonalStorageError.invalid}
        try PersonalStore.validateNotebook(notebook)
        let required = PersonalStore.referencedKeys(notebook)
        let movies=PersonalStore.paperMovieKeys(notebook)
        let count = try readNumber(handle, limit: maxCount)
        guard count == required.count else { throw PersonalStorageError.invalid }
        try FileManager.default.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        var seen = Set<String>()
        for index in 0..<count {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let key = String(data: try readExact(handle, 64), encoding: .ascii),
                      required.contains(key), seen.insert(key).inserted else { throw PersonalStorageError.invalid }
                let length = try readNumber(handle, limit: maxAsset)
                let data = try readExact(handle, length)
                try checkedMedia(data,key:key,movie:movies.contains(key))
                let path = mediaDirectory.appendingPathComponent(key)
                if let existing = try? Data(contentsOf: path, options: .mappedIfSafe),
                   PersonalStore.digest(existing) == key { return }
                try data.write(to: path, options: .atomic)
            }
            progress(Double(index + 1) / Double(max(1, count)))
        }
        guard seen == required, (try handle.read(upToCount: 1) ?? Data()).isEmpty else { throw PersonalStorageError.invalid }
        try Task.checkCancellation()
        progress(1)
        return .archive(notebook)
    }
}
