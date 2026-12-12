import Foundation

/// Each key has its own inheritance and override. Values are limited to the
/// registry's typed Codable fields; an encoded nil is an explicit setting.
enum PageElementStyleProperty: String, CaseIterable, Codable {
    case photoCorners, photoBorderWidth, photoBorderColor, photoShadow, photoOpacity
    case stickerEdge, stickerEdgeWidth, stickerEdgeColor, stickerShadow, stickerOpacity
    case textColor, decorOpacity

    var category:PageStyleCategory {
        switch self {
        case .photoCorners,.photoBorderWidth,.photoBorderColor,.photoShadow,.photoOpacity:return .photos
        case .stickerEdge,.stickerEdgeWidth,.stickerEdgeColor,.stickerShadow,.stickerOpacity:return .stickers
        case .textColor:return .text
        case .decorOpacity:return .decor
        }
    }

    private struct Box<Value: Codable>: Codable { var value:Value? }
    private struct Field {
        let get:(PersonalLayer)->Data?
        let isPresent:(PersonalLayer)->Bool
        let set:(Data?,inout PersonalLayer)->Bool
    }
    private static func field<Value:Codable>(_ path:WritableKeyPath<PersonalLayer,Value?>)->Field {
        Field(get:{ layer in
            let encoder=JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return try? encoder.encode(Box(value:layer[keyPath:path]))
        },isPresent:{ $0[keyPath:path] != nil },set:{ bytes,layer in
            guard let bytes else {layer[keyPath:path]=nil;return true}
            guard bytes.count<=256,let value=try? JSONDecoder().decode(Box<Value>.self,from:bytes)
            else{return false}
            layer[keyPath:path]=value.value
            return true
        })
    }
    private var field:Field {
        switch self {
        case .photoCorners:return Self.field(\.cornerFraction)
        case .photoBorderWidth:return Self.field(\.photoBorderWidth)
        case .photoBorderColor:return Self.field(\.photoBorderColor)
        case .photoShadow,.stickerShadow:return Self.field(\.shadow)
        case .photoOpacity,.stickerOpacity,.decorOpacity:return Self.field(\.objectOpacity)
        case .stickerEdge:return Self.field(\.edge)
        case .stickerEdgeWidth:return Self.field(\.edgeWidth)
        case .stickerEdgeColor:return Self.field(\.customEdge)
        case .textColor:return Self.field(\.customInk)
        }
    }
    func supports(_ layer:PersonalLayer)->Bool {
        category.accepts(layer) && (self != .photoCorners || layer.displayPhotoShape.isRectangular)
    }
    func value(_ layer:PersonalLayer)->Data? {field.get(layer)}
    func isAuthored(_ layer:PersonalLayer)->Bool {field.isPresent(layer)}
    @discardableResult
    func write(_ bytes:Data?,to layer:inout PersonalLayer)->Bool {
        field.set(bytes,&layer)
    }
}

extension PersonalLayer {
    /// Missing markers are legacy: only explicitly represented values count
    /// as authored. Modern objects explicitly track a zero/none override.
    var resolvedLocalStyle:Set<PageElementStyleProperty> {
        localStyleProperties ?? Set(PageElementStyleProperty.allCases.filter{$0.supports(self) && $0.isAuthored(self)})
    }
}
