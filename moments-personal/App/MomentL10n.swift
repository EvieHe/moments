import Foundation

/// UI copy only: persisted enum values, keys and user-authored text never enter
/// this lookup. English is the default until the Chinese copy is approved.
enum MomentL10n {
    static let preference = "momentsLanguage"
    static var language: String {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if env["MOMENTS_UI_RUN"] != nil { return env["MOMENTS_UI_LANGUAGE"] ?? "en" }
        #endif
        return UserDefaults.standard.string(forKey: preference) ?? "en"
    }
    static var locale: Locale {
        switch language {
        case "zh-Hans": return Locale(identifier: "zh_Hans_CN")
        case "system": return .current
        default: return Locale(identifier: "en_US")
        }
    }
    private static var bundle: Bundle {
        let chinese = locale.identifier.lowercased().hasPrefix("zh")
        guard chinese, let path = Bundle.main.path(forResource: "zh-Hans", ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }
    static func text(_ key: String) -> String {
        if !locale.identifier.lowercased().hasPrefix("zh") { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
    static func format(_ key: String, _ values: CVarArg...) -> String {
        String(format: text(key), locale: locale, arguments: values)
    }
}
