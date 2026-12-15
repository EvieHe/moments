import SwiftUI

/// Space only. No notebook, page, sticker style, creation defaults or motion.
struct SpacePalette: Codable, Equatable {
    var ink: JournalRGB
    var tint: JournalRGB
    var accent: JournalRGB
    var control: JournalRGB
    var valid: Bool { [ink,tint,accent,control].allSatisfy(\.valid) }
    static func rgb(_ hex: String) -> JournalRGB {
        JournalColorPalette.parse(hex) ?? JournalRGB(r:1,g:1,b:1)
    }
    init(_ ink: String, _ tint: String, _ accent: String, _ control: String = "#FFFFFF") {
        self.ink=Self.rgb(ink);self.tint=Self.rgb(tint);self.accent=Self.rgb(accent);self.control=Self.rgb(control)
    }
    static func legacy(_ theme: PaperTheme) -> Self {
        switch theme {
        case .coffee: return Self("#373531","#EBDDD1","#73503A")
        case .moss: return Self("#373531","#DEE8D9","#4A5E47")
        case .rose: return Self("#373531","#EBDCE6","#75526B")
        }
    }
    func foreground(for appearance: HomeAppearance) -> Color {
        if appearance.source == .solid && HomeAppearancePalette.dark(appearance.color) && HomeAppearancePalette.dark(ink) {
            return Color(red:1,green:0.98,blue:0.94)
        }
        return ink.color
    }
}

struct SpaceBackground: Codable, Equatable {
    var source: HomeBackgroundSource
    var color: JournalRGB
    var material: JournalMaterial?
    var photo: PaperBackgroundAsset?
    var sceneID: String?
    var blur: Double

    init(_ value: HomeAppearance) {
        source=value.source;color=value.color;material=value.material;photo=value.photo;sceneID=value.sceneID;blur=value.blur
    }
    func appearance(over base: HomeAppearance = HomeAppearance()) -> HomeAppearance {
        var result=base
        result.source=source;result.color=color;result.material=material;result.photo=photo;result.sceneID=sceneID;result.blur=blur
        return result
    }
    var valid: Bool { appearance().valid }
}

struct SpaceHome: Codable, Equatable {
    var background: SpaceBackground
    var calendar: HomeCalendarStyle
    var panel: Double?
    var cell: Double?
    var shape: HomeDayShape?
    init(_ value: HomeAppearance) {
        background=SpaceBackground(value);calendar=value.calendar
        panel=value.calendarPanelOpacity;cell=value.calendarDayOpacity;shape=value.calendarDayShape
    }
    func appearance(over base: HomeAppearance = HomeAppearance()) -> HomeAppearance {
        var value=background.appearance(over:base)
        value.calendar=calendar;value.calendarPanelOpacity=panel;value.calendarDayOpacity=cell;value.calendarDayShape=shape
        return value
    }
    var valid: Bool { appearance().valid }
}

struct SpaceThemeSnapshot: Codable, Equatable {
    var palette: SpacePalette
    var home: SpaceHome
    var library: SpaceBackground
    var valid: Bool { palette.valid && home.valid && library.valid }
    var assets: [PaperBackgroundAsset] { [home.background.photo,library.photo].compactMap{$0} }
}

struct SpaceThemeRecord: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var snapshot: SpaceThemeSnapshot
    var valid: Bool {
        !id.isEmpty && id.count<=100 && !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count<=80 && snapshot.valid
    }
}

enum BuiltInSpaceThemes {
    private static func make(_ id:String,_ name:String,_ home:String,_ library:String,_ palette:SpacePalette,
                             _ panel:Double,_ cell:Double,_ shape:HomeDayShape,_ material:JournalMaterialPreset?) -> SpaceThemeRecord {
        var h=HomeAppearance();h.source = .solid;h.color=SpacePalette.rgb(home)
        h.material=material.map{JournalMaterial(preset:$0,strength:0.48)}
        h.calendarPanelOpacity=panel;h.calendarDayOpacity=cell;h.calendarDayShape=shape
        var l=HomeAppearance();l.source = .solid;l.color=SpacePalette.rgb(library);l.material=h.material
        return .init(id:"builtin."+id,name:name,snapshot:.init(palette:palette,home:SpaceHome(h),library:SpaceBackground(l)))
    }
    static let all:[SpaceThemeRecord] = [
        make("coffee","Slow Coffee","#EFE6D8","#F3ECE3",.init("#73503A","#E1CFBB","#B7997C"),0.56,0.30,.rounded,.finePaper),
        make("forest","Forest Diary","#DCE7DA","#E8EEE1",.init("#405E48","#C9DAC2","#91A787"),0.40,0.25,.rounded,.finePaper),
        make("blue","Blue Hour","#DCE9F0","#E9F0F4",.init("#385B72","#C2D8E5","#86ABC2"),0.34,0.24,.circle,.matte),
        make("blush","Soft Blush","#EEE0E7","#F6EDF1",.init("#765368","#E5CDD9","#BF96AC"),0.45,0.28,.circle,.finePaper),
        make("ivory","Ivory","#F3F1EB","#FAF8F3",.init("#514E46","#E7E2D7","#B4AFA0"),0.24,0.16,.square,nil),
        make("december","December","#DCE5DA","#EFEDE2",.init("#405C49","#E5D4C3","#A6544E"),0.46,0.28,.rounded,.handmade)
    ]
}

extension PersonalNotebook {
    var currentSpaceTheme: SpaceThemeSnapshot {
        .init(palette:spacePalette ?? .legacy(theme),home:SpaceHome(homeAppearance ?? HomeAppearance()),
              library:SpaceBackground(libraryAppearance ?? HomeAppearance()))
    }
    var spaceThemes: [SpaceThemeRecord] { BuiltInSpaceThemes.all+(savedSpaceThemes ?? []) }
    var selectedSpaceTheme: SpaceThemeRecord? { spaceThemes.first{$0.id==activeSpaceThemeID} }
    var spaceThemeDirty: Bool {
        if activeSpaceThemeID != nil,let baseline=spaceThemeBaseline {return currentSpaceTheme != baseline}
        return spacePalette != nil || SpaceHome(homeAppearance ?? HomeAppearance()) != SpaceHome(HomeAppearance()) ||
            SpaceBackground(libraryAppearance ?? HomeAppearance()) != SpaceBackground(HomeAppearance())
    }
    var spaceThemeAssets:[PaperBackgroundAsset] {
        (spaceThemeBaseline?.assets ?? []) + (savedSpaceThemes ?? []).flatMap{ $0.snapshot.assets }
    }
    var spaceThemeValid:Bool {
        let saved=savedSpaceThemes ?? []
        return (spacePalette?.valid ?? true) && (spaceThemeBaseline?.valid ?? true) &&
            saved.count<=200 && saved.allSatisfy(\.valid) &&
            Set(saved.map(\.id)).count==saved.count && saved.allSatisfy{!$0.id.hasPrefix("builtin.")} &&
            (activeSpaceThemeID.map{id in spaceThemes.contains{$0.id==id}} ?? true) &&
            (defaultPaperColor?.valid ?? true)
    }
}

enum CreationPaperAppearance {
    static let warmIvory=SpacePalette.rgb("#F3EBDD")
    static let palette=[warmIvory,SpacePalette.rgb("#E5D9C5"),SpacePalette.rgb("#DCE3D6"),SpacePalette.rgb("#DCE4EA"),SpacePalette.rgb("#EADCD7"),SpacePalette.rgb("#F8F6F0")]
    static func material(for finish:PaperFinish)->JournalMaterial {
        let preset:JournalMaterialPreset
        switch finish {case .fine:preset = .finePaper;case .rough:preset = .handmade;case .frosted:preset = .matte}
        return .init(preset:preset,strength:0.48)
    }
}
