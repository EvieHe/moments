import Foundation

/// Resource contract for the frozen V1 kit. Pure value types: no store writes,
/// media duplication or editor-specific UI. The existing page store is the
/// eventual consumer; these proposals are not persisted pages.
enum VectorKitError: Error, Equatable {
    case invalidCatalog, invalidTemplate, invalidSticker, overlappingSlots
}

struct VectorKitPhotoLayout: Decodable {
    let aspectRatio:Double
    let slots:[[Double]]
    let defaultInCutoutTemplates:Bool
    var valid:Bool {
        guard aspectRatio.isFinite,(0.5...3).contains(aspectRatio),
              (1...3).contains(slots.count),!defaultInCutoutTemplates,
              slots.allSatisfy({ s in s.count==4 && s.allSatisfy(\.isFinite) &&
                  s[0]>=0 && s[1]>=0 && s[2]>0 && s[3]>0 &&
                  s[0]+s[2]<=1.000001 && s[1]+s[3]<=1.000001 }) else { return false }
        let rects=frames(width:280)
        for (i,r) in rects.enumerated() {
            for other in rects.prefix(i) {
                let hit=r.intersection(other)
                if !hit.isNull && hit.width>0.0001 && hit.height>0.0001 { return false }
            }
        }
        return true
    }
    func frames(width:CGFloat)->[CGRect] {
        let height=width/aspectRatio
        return slots.compactMap { s in
            guard s.count==4 else { return nil }
            return CGRect(x:s[0]*width,y:s[1]*height,width:s[2]*width,height:s[3]*height)
        }
    }
}

struct VectorKitCatalog: Decodable {
    struct Asset: Decodable {
        let id, name, category, kind, svg, xcodeAssetName, colorMode: String
        let aspectRatio: Double
        let viewBox: [Double]?
        let layout: VectorKitPhotoLayout?
        let editableFields: [String]
        let transparent: Bool
    }
    let schemaVersion: Int
    let assets: [Asset]

    static func decode(_ data: Data) throws -> Self {
        let catalog = try JSONDecoder().decode(Self.self, from: data)
        let allowedCategories = ["editorial", "food-weekly", "shared", "photo-layout"]
        let allowedKinds = ["vector", "component", "text-style", "layout"]
        guard catalog.schemaVersion == 1, catalog.assets.count == 187,
              Set(catalog.assets.map(\.id)).count == catalog.assets.count,
              Set(catalog.assets.map(\.xcodeAssetName)).count == catalog.assets.count,
              catalog.assets.filter({ $0.kind=="layout" }).count==10,
              catalog.assets.allSatisfy({ asset in
                  asset.id.range(of: "^[a-e]-[0-9]{2}(-ui)?$", options: .regularExpression) != nil &&
                  allowedCategories.contains(asset.category) && allowedKinds.contains(asset.kind) &&
                  (asset.kind=="layout" ? (asset.category=="photo-layout" && asset.editableFields==["media"] && asset.layout?.valid==true) : asset.layout==nil) &&
                  asset.aspectRatio.isFinite && asset.aspectRatio > 0 && asset.transparent &&
                  (asset.viewBox.map { box in box.count == 4 && box.allSatisfy(\.isFinite) && box[2]>0 && box[3]>0 } ?? true) &&
                  asset.svg == "vectors/" + asset.id + ".svg" &&
                  asset.xcodeAssetName == "moments-decoration-" + asset.id
              })
        else { throw VectorKitError.invalidCatalog }
        return catalog
    }
}

struct VectorKitTemplate: Decodable {
    struct Paper: Decodable {
        let width, height: Double
        let background, units: String
    }
    struct Slot: Decodable {
        let x, y, w, h, rotation: Double
        let fit: String

        var valid: Bool {
            [x,y,w,h,rotation].allSatisfy(\.isFinite) &&
            x >= 0 && y >= 0 && w > 0 && h > 0 &&
            x + w <= 1.000001 && y + h <= 1.000001 &&
            abs(rotation) <= 360 && ["contain", "stretch-rule-only"].contains(fit)
        }

        func frame(in size: CGSize) -> CGRect {
            CGRect(x: CGFloat(x)*size.width, y: CGFloat(y)*size.height,
                   width: CGFloat(w)*size.width, height: CGFloat(h)*size.height)
        }
    }
    struct Element: Decodable {
        let kind, text, style, assetId, editableText, background: String?
        let rect: Slot
        let rotation: Double?
    }
    struct Variant: Decodable {
        let slots: [Slot]
        let elements: [Element]
    }

    let schemaVersion: Int
    let id, name: String
    let canvas: Paper
    let maxStickersPerPage: Int
    let variants: [String: Variant]

    static func decode(_ data: Data, assetIDs: Set<String>) throws -> Self {
        let t = try JSONDecoder().decode(Self.self, from: data)
        let caps = ["compression":12, "objects":16, "food-notes":12]
        guard t.schemaVersion == 1, caps[t.id] == t.maxStickersPerPage,
              t.canvas.units == "normalized", t.canvas.width == 900, t.canvas.height == 1200,
              t.variants.count == t.maxStickersPerPage else { throw VectorKitError.invalidTemplate }
        for count in 1...t.maxStickersPerPage {
            guard let v = t.variants[String(count)], v.slots.count == count,
                  v.slots.allSatisfy({ $0.valid && $0.fit == "contain" && abs($0.rotation) <= 6 }),
                  v.elements.allSatisfy({ e in
                      guard e.rect.valid, e.rotation?.isFinite ?? true else { return false }
                      if let id = e.assetId { return assetIDs.contains(id) && e.text == nil }
                      return e.kind == "text" && e.text != nil && e.rect.fit == "contain"
                  }) else { throw VectorKitError.invalidTemplate }
        }
        return t
    }
}

enum VectorKitPlanner {
    struct Sticker {
        let mediaID: String
        /// Visible alpha extent after non-destructive trimming; caller keeps
        /// original asset and maps the trim back to source coordinates.
        let visibleSize: CGSize
    }
    struct Placement {
        let mediaID: String
        let selectionIndex: Int
        let center: CGPoint
        let size: CGSize
        let rotation: Double
        let collisionFrame: CGRect

        /// Some original slots are smaller than the legacy sticker base
        /// permits at 0.25 scale. Preserve the exact planned size by storing
        /// a per-instance base edge rather than enlarging the visual slot.
        func editorSizing() throws -> (baseEdge: Double?, scale: Double) {
            let target=Double(max(size.width,size.height))
            let standard=340.0*0.32
            guard target.isFinite, target>0 else { throw VectorKitError.invalidSticker }
            let base=target/standard < 0.25 ? target*3.5 : standard
            let scale=target/base
            guard (0.5...standard).contains(base), (0.25...2.5).contains(scale) else { throw VectorKitError.invalidTemplate }
            return (base == standard ? nil : base,scale)
        }
    }
    struct Page {
        let number: Int
        let canvasSize: CGSize
        let stickers: [Placement]
        let elements: [VectorKitTemplate.Element]
    }

    static func plan(_ selection: [Sticker], template: VectorKitTemplate,
                     logicalWidth: CGFloat = 340, edgeAllowance: CGFloat = 2) throws -> [Page] {
        guard logicalWidth.isFinite, logicalWidth > 0,
              edgeAllowance.isFinite, edgeAllowance >= 0,
              selection.allSatisfy({
                  !$0.mediaID.isEmpty && $0.visibleSize.width.isFinite && $0.visibleSize.height.isFinite &&
                  $0.visibleSize.width > 0 && $0.visibleSize.height > 0
              }) else { throw VectorKitError.invalidSticker }
        guard !selection.isEmpty else { return [] }
        let canvas = CGSize(width: logicalWidth, height: logicalWidth * CGFloat(template.canvas.height / template.canvas.width))
        var pages: [Page] = []
        let capacity = template.maxStickersPerPage
        guard capacity > 0 else { throw VectorKitError.invalidTemplate }
        for start in stride(from: 0, to: selection.count, by: capacity) {
            let end = min(selection.count, start + capacity)
            guard let v = template.variants[String(end-start)], v.slots.count == end-start else {
                throw VectorKitError.invalidTemplate
            }
            var placements: [Placement] = []
            for (offset, slot) in v.slots.enumerated() {
                let sticker = selection[start+offset]
                let frame = slot.frame(in: canvas)
                let inner = frame.insetBy(dx: edgeAllowance, dy: edgeAllowance)
                guard inner.width > 0, inner.height > 0 else { throw VectorKitError.invalidTemplate }
                let radians = slot.rotation * .pi / 180
                let c = CGFloat(abs(cos(radians))), s = CGFloat(abs(sin(radians)))
                // Normalize first to avoid overflow on unusually large source dimensions.
                let major = max(sticker.visibleSize.width, sticker.visibleSize.height)
                let w = sticker.visibleSize.width / major, h = sticker.visibleSize.height / major
                let rotatedW = c*w + s*h, rotatedH = s*w + c*h
                let scale = min(inner.width/rotatedW, inner.height/rotatedH)
                let center = CGPoint(x: frame.midX, y: frame.midY)
                let size = CGSize(width: w*scale, height: h*scale)
                let bounds = CGRect(x: center.x-rotatedW*scale/2-edgeAllowance,
                                    y: center.y-rotatedH*scale/2-edgeAllowance,
                                    width: rotatedW*scale+2*edgeAllowance,
                                    height: rotatedH*scale+2*edgeAllowance)
                placements.append(Placement(mediaID: sticker.mediaID, selectionIndex: start+offset,
                                            center: center, size: size, rotation: slot.rotation,
                                            collisionFrame: bounds))
            }
            // Preserve the reference slot centers. Only shrink the two
            // conflicting stickers, and never by more than 15%. AABB checks
            // are conservative even for transparent cutouts.
            for i in placements.indices {
                for j in 0..<i {
                    let a = placements[i], b = placements[j]
                    let overlap = a.collisionFrame.intersection(b.collisionFrame)
                    guard !overlap.isNull, overlap.width > 0.01, overlap.height > 0.01 else { continue }
                    let halfW = (a.collisionFrame.width + b.collisionFrame.width) / 2 - 2*edgeAllowance
                    let halfH = (a.collisionFrame.height + b.collisionFrame.height) / 2 - 2*edgeAllowance
                    guard halfW > 0, halfH > 0 else { throw VectorKitError.overlappingSlots }
                    let fx = (abs(a.center.x-b.center.x)-2*edgeAllowance-0.01)/halfW
                    let fy = (abs(a.center.y-b.center.y)-2*edgeAllowance-0.01)/halfH
                    let factor = min(1,max(fx,fy))
                    guard factor >= 0.85 else { throw VectorKitError.overlappingSlots }
                    for index in [i,j] {
                        let p = placements[index]
                        let w = (p.collisionFrame.width-2*edgeAllowance)*factor+2*edgeAllowance
                        let h = (p.collisionFrame.height-2*edgeAllowance)*factor+2*edgeAllowance
                        placements[index] = Placement(mediaID:p.mediaID, selectionIndex:p.selectionIndex,
                            center:p.center, size:CGSize(width:p.size.width*factor,height:p.size.height*factor),
                            rotation:p.rotation, collisionFrame:CGRect(x:p.center.x-w/2,y:p.center.y-h/2,width:w,height:h))
                    }
                }
            }
            pages.append(Page(number: pages.count+1, canvasSize: canvas, stickers: placements, elements: v.elements))
        }
        return pages
    }
}
