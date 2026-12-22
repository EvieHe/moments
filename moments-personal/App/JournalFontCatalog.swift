import UIKit

/// User-selected title faces. Their identities are retained, but font binaries
/// are not embedded without explicit app-distribution and UGC licensing.
/// If an exact face is installed later, existing text resolves to it unchanged.
enum JournalFontCatalog {
    struct Requested:Identifiable,Equatable {
        let id:String
        let displayName:String
        let aliases:[String]
        let fallback:NoteTypeface
        let shelf:JournalDeviceFonts.Shelf
    }

    static let requested:[Requested] = [
        .init(id:"SouthParadise",displayName:"South Paradise",
              aliases:["SouthParadise","South Paradise","SouthParadise-Regular"],
              fallback:.handwritten,shelf:.handwritten),
        .init(id:"SilenceRocken",displayName:"Silence Rocken",
              aliases:["SilenceRocken","Silence Rocken","SilenceRocken-Regular"],
              fallback:.serif,shelf:.vintage),
        .init(id:"OfficeTypeWritter",displayName:"Office Type Writter",
              aliases:["OfficeTypeWritter","OfficeTypewriter","Office Type Writter","Office Typewriter"],
              fallback:.mono,shelf:.typewriter),
        .init(id:"GamaHand",displayName:"GamaHand",
              aliases:["GamaHand","Gama Hand","GamaHand-Regular"],
              fallback:.handwritten,shelf:.handwritten),
        .init(id:"Sansino",displayName:"Sansino",
              aliases:["Sansino","Sansino-Regular"],
              fallback:.system,shelf:.playful)
    ]

    static func requestedFont(_ name:String)->Requested? {
        requested.first {
            $0.id==name || $0.displayName.caseInsensitiveCompare(name) == .orderedSame || $0.aliases.contains(name)
        }
    }

    static func fallbackTypeface(for name:String)->NoteTypeface? {
        requestedFont(name)?.fallback
    }

    static func resolve(_ name:String,size:CGFloat)->UIFont? {
        let candidates=requestedFont(name).map{$0.aliases} ?? [name]
        return candidates.compactMap{UIFont(name:$0,size:size)}.first
    }

    static func isInstalled(_ name:String)->Bool { resolve(name,size:16) != nil }
}
