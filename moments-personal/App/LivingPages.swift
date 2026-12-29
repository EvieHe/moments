import SwiftUI

/// Source order is stable even when there are empty slots. A split print is
/// one photograph with two complementary masks, never two imported assets.
enum LivingPage: String, Codable, CaseIterable {
    case morning, coffee, city, peony, field, rain, year

    var title: String {
        switch self {
        case .morning: return studioText("赖床五分钟", "Five more minutes")
        case .coffee: return studioText("等咖啡凉一点", "Slow mornings")
        case .city: return studioText("夜色慢慢亮", "City after dark")
        case .peony: return studioText("窗台上的芍药", "Peony light")
        case .field: return studioText("花田散步", "In this scent")
        case .rain: return studioText("晚霞雨", "Sunset rain")
        case .year: return studioText("十二个月", "Twelve months")
        }
    }

    var capacity: Int { self == .year ? 12 : 1 }
    var foregroundCount: Int {
        switch self {
        case .year: return 14
        case .city: return 4
        case .rain, .peony: return 0
        default: return 1
        }
    }
    func role(_ index: Int) -> String { "living-\(rawValue)-\(index)" }
    static let foregroundIDs: Set<UUID> = Set(allCases.flatMap { page in
        (0..<page.foregroundCount).map { PersonalPage.stableID("studio-foreground-" + page.role($0)) }
    })

    var paper: JournalRGB {
        switch self {
        case .rain: return JournalRGB(r:0.67,g:0.76,b:0.86)
        case .peony: return JournalRGB(r:0.89,g:0.70,b:0.67)
        case .field: return JournalRGB(r:0.24,g:0.32,b:0.25)
        case .city: return JournalRGB(r:0.14,g:0.18,b:0.25)
        default: return JournalRGB(r:0.25,g:0.20,b:0.17)
        }
    }

    func recipe(date: Date) -> MomentTemplate {
        var value = MomentTemplate(.cafe, date:date)
        value.living = self
        value.editableForeground = true
        value.paperMaterialDefined = true
        value.color = paper
        value.slots = (0..<capacity).map { i in
            let frame: CGRect
            switch self {
            case .year:
                frame = CGRect(x:Double(i%3)/3, y:Double(i/3)/4, width:1.0/3, height:0.25)
            case .field: frame = CGRect(x:0,y:0.42,width:1,height:0.58)
            default: frame = CGRect(x:0,y:0,width:1,height:1)
            }
            var slot = MomentTemplate.Slot(frame:frame)
            slot.role = .photo
            slot.shape = .original
            slot.corner = 0
            slot.border = 0
            slot.shadow = false
            if self == .rain { slot.contour = JournalPhotoContour(kind:.sunsetPair) }
            if self == .peony { slot.contour = JournalPhotoContour(kind:.petalPair) }
            return slot
        }
        return value
    }

    // Catalog-only photography. None of these keys enters the user's page.
    func sample(_ index: Int) -> String {
        switch self {
        case .peony: return "moments-winter-quiet-art"
        case .rain: return "moments-voyage-ocean"
        case .field: return "moments-voyage-forest"
        case .morning: return "DecemberMist"
        case .coffee: return "DecemberFocus"
        case .city: return "TimePrint/night-portrait.jpg"
        case .year:
            let keys = ["DecemberMist", "TimePrint/night-portrait.jpg", "moments-voyage-forest",
                        "moments-winter-quiet-art", "TimePrint/sea-portrait.jpg", "DecemberFocus",
                        "moments-voyage-ocean", "TimePrint/tree-portrait.jpg", "TimePrint/nine-portrait.jpg",
                        "moments-voyage-forest", "DecemberFocus", "TimePrint/night-portrait.jpg"]
            return keys[index % keys.count]
        }
    }
}
