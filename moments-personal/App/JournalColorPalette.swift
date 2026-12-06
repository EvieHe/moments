import SwiftUI

/// One palette and recent-color persistence key for editor and share studio.
/// Recents contain only explicitly applied colors, never slider intermediates.
enum JournalColorPalette {
    static let storageKey = "moments.editor.recent-colors"
    static let defaults:[JournalRGB] = [
        .init(r:0.18,g:0.17,b:0.16), .init(r:0.47,g:0.30,b:0.22),
        .init(r:0.30,g:0.41,b:0.29), .init(r:0.56,g:0.36,b:0.48),
        .init(r:0.72,g:0.53,b:0.25), .init(r:0.21,g:0.38,b:0.52)
    ]
    static func colors(_ data:Data)->[JournalRGB] {
        let recent=(try? JSONDecoder().decode([JournalRGB].self,from:data)) ?? []
        var values:[JournalRGB]=[]
        for color in recent+defaults where color.valid && !values.contains(color) { values.append(color) }
        return Array(values.prefix(10))
    }
    static func remember(_ color:JournalRGB,in data:Data)->Data {
        guard color.valid else { return data }
        var recent=(try? JSONDecoder().decode([JournalRGB].self,from:data)) ?? []
        recent.removeAll { !$0.valid || $0==color }
        recent.insert(color,at:0)
        return (try? JSONEncoder().encode(Array(recent.prefix(4)))) ?? Data()
    }
    static func hex(_ color:JournalRGB)->String {
        guard color.valid else { return "#FFFFFF" }
        return String(format:"#%02X%02X%02X",Int((color.r*255).rounded()),Int((color.g*255).rounded()),Int((color.b*255).rounded()))
    }
    static func parse(_ text:String)->JournalRGB? {
        var digits=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.utf8.count==6,digits.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
            let value=UInt32(digits,radix:16) else { return nil }
        return JournalRGB(r:Double((value>>16)&255)/255,g:Double((value>>8)&255)/255,b:Double(value&255)/255)
    }
}

/// Editing a draft never mutates the share preview or recent colors until Apply.
@MainActor
struct ShareColorPicker:View {
    let title:String
    let initial:Color
    let apply:(JournalRGB)->Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(JournalColorPalette.storageKey) private var recent=Data()
    @State private var selected:Color = .white
    @State private var hex="#FFFFFF"

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Text(MomentL10n.text(title)).font(.headline)
                Spacer()
                Button("Apply") {
                    guard let color=JournalColorPalette.parse(hex) else { return }
                    recent=JournalColorPalette.remember(color,in:recent);apply(color);dismiss()
                }.disabled(JournalColorPalette.parse(hex)==nil)
            }.frame(minHeight:44)
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(Array(([JournalRGB(r:1,g:1,b:1)] + JournalColorPalette.colors(recent).filter{$0 != JournalRGB(r:1,g:1,b:1)}).enumerated()),id:\.offset) { _,color in
                        Button {
                            selected=color.color;hex=JournalColorPalette.hex(color)
                        } label: {
                            Circle().fill(color.color)
                                .overlay { Circle().strokeBorder(.black.opacity(0.12),lineWidth:1) }
                                .padding(5).overlay { if JournalColorPalette.parse(hex)==color { Circle().strokeBorder(.primary,lineWidth:1.5) } }
                                .frame(width:44,height:44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(JournalColorPalette.hex(color))
                    }
                }
            }.scrollIndicators(.hidden)
            ColorPicker("Custom color",selection:$selected,supportsOpacity:false)
                .onChange(of:selected) { _,value in
                    if let color=JournalRGB(color:value) { hex=JournalColorPalette.hex(color) }
                }
            HStack {
                Text("HEX").font(.caption)
                TextField("#RRGGBB",text:$hex).font(.system(.body,design:.monospaced))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .accessibilityIdentifier("share-color-hex")
                Button("Set") {
                    if let color=JournalColorPalette.parse(hex) { selected=color.color }
                }.disabled(JournalColorPalette.parse(hex)==nil)
            }
            RoundedRectangle(cornerRadius:10).fill(JournalColorPalette.parse(hex)?.color ?? selected).frame(height:36)
        }.padding(20)
            .onAppear {
                selected=initial;hex=JournalColorPalette.hex(JournalRGB(color:initial) ?? JournalRGB(r:1,g:1,b:1))
            }
            .presentationDetents([.height(310),.large]).presentationDragIndicator(.visible)
    }
}
