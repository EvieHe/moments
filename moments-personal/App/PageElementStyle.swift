import Foundation

/// Each key has its own inheritance and override. Values are limited to the
/// registry's typed Codable fields; an encoded nil is an explicit setting.
enum PageElementStyleProperty: String, CaseIterable, Codable, Hashable {
    case photoShape, photoCorners, photoBorderWidth, photoBorderColor, photoShadow, photoOpacity
    case stickerEdge, stickerEdgeWidth, stickerEdgeColor, stickerShadow, stickerOpacity, stickerPattern, stickerGap, stickerBacking
    case textColor, decorOpacity

    var category:PageStyleCategory {
        switch self {
        case .photoShape,.photoCorners,.photoBorderWidth,.photoBorderColor,.photoShadow,.photoOpacity:return .photos
        case .stickerEdge,.stickerEdgeWidth,.stickerEdgeColor,.stickerShadow,.stickerOpacity,.stickerPattern,.stickerGap,.stickerBacking:return .stickers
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
    private struct EdgeBox:Codable {
        var value:StickerEdge?
        var whiteEdge:Bool?
    }
    private struct ShadowBox:Codable {
        var enabled:Bool?
        var raised:Bool?
    }
    private struct ShapeBox:Codable {
        var shape:JournalPhotoShape?
        var contour:JournalPhotoContour?
    }
    private var field:Field {
        switch self {
        case .photoShape:
            return Field(get:{layer in
                let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
                return try? encoder.encode(ShapeBox(shape:layer.photoShape,contour:layer.photoContour))
            },isPresent:{$0.photoShape != nil || $0.photoContour != nil},set:{bytes,layer in
                if let bytes {
                    guard bytes.count<=4096,let value=try? JSONDecoder().decode(ShapeBox.self,from:bytes) else{return false}
                    layer.photoShape=value.shape;layer.photoContour=value.contour
                } else {layer.photoShape=nil;layer.photoContour=nil}
                if !layer.displayPhotoShape.isRectangular && layer.photoFrame?.requiresRectangle == true {layer.photoFrame = .white}
                return true
            })
        case .photoCorners:return Self.field(\.cornerFraction)
        case .photoBorderWidth:return Self.field(\.photoBorderWidth)
        case .photoBorderColor:return Self.field(\.photoBorderColor)
        case .photoShadow:return Self.field(\.shadow)
        case .stickerShadow:
            return Field(get:{layer in
                let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
                return try? encoder.encode(ShadowBox(enabled:layer.shadow,raised:layer.raisedShadow))
            },isPresent:{$0.shadow != nil || $0.raisedShadow != nil},set:{bytes,layer in
                if let bytes {
                    guard bytes.count<=256,let value=try? JSONDecoder().decode(ShadowBox.self,from:bytes) else{return false}
                    layer.shadow=value.enabled;layer.raisedShadow=value.raised
                } else {layer.shadow=nil;layer.raisedShadow=nil}
                return true
            })
        case .stickerPattern:return Self.field(\.outlinePattern)
        case .stickerGap:return Self.field(\.outlineGap)
        case .stickerBacking:return Self.field(\.backing)
        case .photoOpacity,.stickerOpacity,.decorOpacity:return Self.field(\.objectOpacity)
        case .stickerEdge:
            return Field(get:{layer in
                let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
                return try? encoder.encode(EdgeBox(value:layer.edge,whiteEdge:layer.whiteEdge))
            },isPresent:{$0.edge != nil || !$0.whiteEdge},set:{bytes,layer in
                if let bytes {
                    guard bytes.count<=256,let value=try? JSONDecoder().decode(EdgeBox.self,from:bytes) else{return false}
                    layer.edge=value.value
                    layer.whiteEdge=value.whiteEdge ?? (value.value != .original)
                } else {layer.edge=nil;layer.whiteEdge=true}
                return true
            })
        case .stickerEdgeWidth:return Self.field(\.edgeWidth)
        case .stickerEdgeColor:return Self.field(\.customEdge)
        case .textColor:return Self.field(\.customInk)
        }
    }
    func supports(_ layer:PersonalLayer)->Bool {
        category.accepts(layer) && (self != .photoCorners ||
            (layer.displayPhotoShape.isRectangular && (layer.photoContour == nil || layer.photoContour?.kind == .rounded)))
    }
    func value(_ layer:PersonalLayer)->Data? {field.get(layer)}
    func displayValue(_ layer:PersonalLayer)->Data? {
        var displayed=layer
        switch self {
        case .photoCorners:displayed.cornerFraction=layer.cornerFraction ?? 0
        case .photoBorderWidth:displayed.photoBorderWidth=layer.photoBorderWidth ?? 0
        case .photoShadow:
            displayed.shadow=layer.shadow == true
        case .stickerShadow:
            displayed.shadow=layer.displayShadow
            displayed.raisedShadow=layer.displayShadow && layer.raisedShadow == true
        case .stickerEdge:
            displayed.edge=layer.displayEdge
            displayed.whiteEdge=layer.displayEdge != .original
        case .photoOpacity,.stickerOpacity,.decorOpacity:displayed.objectOpacity=layer.displayOpacity
        case .stickerEdgeWidth:displayed.edgeWidth=layer.displayEdgeWidth
        case .stickerGap:displayed.outlineGap=layer.outlineGap ?? 0
        default:break
        }
        return value(displayed)
    }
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

extension PersonalPage {
    /// Materialization is shared by editor, reader, thumbnail and export:
    /// they already read the same persisted PersonalLayer appearance.
    mutating func setElementStyle(_ property:PageElementStyleProperty,value:Data,selected:Set<UUID>) {
        if selected.isEmpty {
            var defaults=elementStyleDefaults ?? [:]
            defaults[property]=value
            elementStyleDefaults=defaults
        }
        func update(_ original:PersonalLayer)->PersonalLayer {
            var layer=original
            guard layer.locked != true,property.supports(layer),
                  selected.isEmpty || selected.contains(layer.id) else{return original}
            var local=layer.resolvedLocalStyle
            if selected.isEmpty && local.contains(property) {return original}
            guard property.write(value,to:&layer),layer.editorPropertiesValid else{return original}
            if !selected.isEmpty {local.insert(property)}
            layer.localStyleProperties=local
            return layer
        }
        let paper=fixedBounds
        items=items.map { original in
            PaperBoardGeometry.authoredEdit(update(original),previous:original,in:paper)
        }
        if selected.isEmpty {offPaperMedia=offPaperMedia.map(update)}
    }

    mutating func restoreStyle(_ property:PageElementStyleProperty,at index:Int) {
        let before=items[index]
        var layer=before
        guard layer.locked != true,property.supports(layer) else{return}
        var local=layer.resolvedLocalStyle
        guard local.contains(property) else{return}
        local.remove(property)
        guard property.write(elementStyleDefaults?[property],to:&layer),layer.editorPropertiesValid else{return}
        layer.localStyleProperties=local
        items[index]=PaperBoardGeometry.authoredEdit(layer,previous:before,in:fixedBounds)
    }

    /// Existing single-element tools can keep their ordinary update path.
    /// Infer only properties actually changed, not every materialized value.
    mutating func resolveStyleBeforeSave(previous:PersonalPage?) {
        let defaults=elementStyleDefaults ?? [:]
        let previousItems=Dictionary(grouping:previous?.retainedItems ?? [],by:\.id)
        for i in items.indices {
            var layer=items[i]
            guard layer.locked != true,layer.calendarLabelDate==nil,layer.calendarHeaderRole==nil,
                  layer.studioOrnament != true,layer.compositionGenerated != true, !layer.isEmptyPhotoFrame else{continue}
            if let old=previousItems[layer.id]?.first {
                if previous?.elementStyleDefaults == elementStyleDefaults,
                   previous?.studio == studio,
                   previous?.calendarSheet == calendarSheet,
                   previous?.frozenLayout == frozenLayout,
                   old.calendarSlotDate == layer.calendarSlotDate,
                   old.localStyleProperties == layer.localStyleProperties {
                    var local=old.resolvedLocalStyle
                    let changed=PageElementStyleProperty.allCases.filter {
                        $0.supports(layer) && $0.value(old) != $0.value(layer)
                    }
                    if !changed.isEmpty {
                        local.formUnion(changed)
                        layer.localStyleProperties=local
                    }
                }
                // A nonrectangular photo ignores the page radius. When later
                // made rectangular, an inherited radius becomes applicable.
                if let corners=defaults[.photoCorners],
                   !PageElementStyleProperty.photoCorners.supports(old),
                   PageElementStyleProperty.photoCorners.supports(layer),
                   !(layer.localStyleProperties ?? []).contains(.photoCorners) {
                    let backup=layer
                    if PageElementStyleProperty.photoCorners.write(corners,to:&layer),
                       layer.editorPropertiesValid {
                        layer.localStyleProperties=backup.resolvedLocalStyle.subtracting([.photoCorners])
                    } else {layer=backup}
                }
            } else if !defaults.isEmpty && layer.localStyleProperties == nil {
                // New ordinary additions inherit defaults, even when their
                // source-library preview supplied baseline visual values.
                var applied=false
                for property in PageElementStyleProperty.allCases where property.supports(layer) {
                    guard let bytes=defaults[property] else{continue}
                    let old=layer
                    if property.write(bytes,to:&layer),layer.editorPropertiesValid {applied=true}
                    else {layer=old}
                }
                if applied {layer.localStyleProperties=[]}
            }
            items[i]=layer
        }
    }
}
