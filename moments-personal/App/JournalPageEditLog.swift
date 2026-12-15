import Foundation

/// Bounded redo log for page-local edits. No asset bytes or external user
/// data are stored here. The full manifest checkpoint UUID prevents replay
/// of stale patches after compaction, undo, archive import or recovery.
struct JournalPageEditLog:Codable {
    static let maximumBytes=2*1024*1024
    let checkpoint:UUID
    var pages:[String:Patch]=[:]
    var books:[UUID:JournalBook]=[:]
    var hasDraftFinishes=false
    struct DiaryAnchor:Codable {let key:String?}
    var diaryAnchor:DiaryAnchor?

    struct Patch:Codable {
        let page:PersonalPage?
        let draft:String?
        let finish:PaperFinish?
        let book:JournalBook?
        static func make(day:String,before:PersonalNotebook,after:PersonalNotebook)->Patch? {
            // The fast path is intentionally an allowlist, verified against
            // the complete mutation. No future schema field can disappear.
            let book:JournalBook?
            if case .notebook(let id,_)?=PageRef(key:day) {
                book=after.books?.first(where:{$0.id==id})
            } else {book=nil}
            let patch=Patch(page:after.pages[day],draft:after.drafts[day],finish:after.draftFinishes?[day],book:book)
            var projected=before
            patch.apply(day:day,to:&projected,hasDraftFinishes:after.draftFinishes != nil)
            if let book,let i=projected.books?.firstIndex(where:{$0.id==book.id}) {projected.books?[i]=book}
            return projected==after ? patch:nil
        }
        func apply(day:String,to notebook:inout PersonalNotebook,hasDraftFinishes:Bool) {
            notebook.pages[day]=page
            notebook.drafts[day]=draft
            if hasDraftFinishes {
                if notebook.draftFinishes==nil {notebook.draftFinishes=[:]}
                notebook.draftFinishes?[day]=finish
            } else {notebook.draftFinishes=nil}
        }
    }

    static func read(at url:URL,checkpoint:UUID?)throws->Self? {
        guard FileManager.default.fileExists(atPath:url.path) else{return nil}
        let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        guard size>0,size<=maximumBytes else{throw PersonalStorageError.invalid}
        let value=try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        guard let checkpoint else{throw PersonalStorageError.invalid}
        guard value.checkpoint==checkpoint else{return nil}
        guard value.pages.count<=8,value.books.count<=16 else{throw PersonalStorageError.invalid}
        return value
    }

    func apply(to notebook:inout PersonalNotebook)throws {
        if let diaryAnchor {notebook.diaryLastPage=diaryAnchor.key}
        for (day,patch) in pages {
            patch.apply(day:day,to:&notebook,hasDraftFinishes:hasDraftFinishes)
        }
        // Last book value wins even if several pages of one book were edited.
        for (id,book) in books {
            guard id==book.id,let i=notebook.books?.firstIndex(where:{$0.id==id}) else{throw PersonalStorageError.invalid}
            notebook.books?[i]=book
        }
    }
}

/// Atomic replacement changes the underlying file identity. Verify the
/// checkpoint before acknowledging a delta or promoting a prepared snapshot.
struct JournalCheckpointStamp:Equatable {
    let inode:UInt64
    let device:UInt64
    let bytes:UInt64
    let modified:Date
    static func read(_ url:URL)throws->Self {
        let a=try FileManager.default.attributesOfItem(atPath:url.path)
        guard a[.type] as? FileAttributeType == .typeRegular,
              let inode=a[.systemFileNumber] as? NSNumber,
              let bytes=a[.size] as? NSNumber,
              let modified=a[.modificationDate] as? Date else{throw PersonalStorageError.invalid}
        return .init(inode:inode.uint64Value,device:(a[.systemNumber] as? NSNumber)?.uint64Value ?? 0,
                     bytes:bytes.uint64Value,modified:modified)
    }
}
