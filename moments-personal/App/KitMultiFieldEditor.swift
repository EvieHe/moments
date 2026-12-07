import SwiftUI

/// Only decorative state is edited here: no real music, rename or retry action.
struct KitMultiFieldEditor: View {
    let spec:KitComponentSpec
    let data:KitComponentData
    let change:(KitComponentData)->Void
    private func update(_ mutate:(inout KitComponentData)->Void) {
        var next=data;mutate(&next);if next.valid(for:spec) { change(next) }
    }
    private func field(_ key:String,_ label:String,limit:Int=60)->some View {
        TextField(MomentL10n.text(label),text:Binding(get:{data.strings[key] ?? ""},set:{ v in
            update { $0.strings[key]=String(v.prefix(limit)) }
        })).textFieldStyle(.roundedBorder).accessibilityIdentifier("kit-field-"+key)
    }
    private func dateField(_ key:String,_ label:String)->some View {
        DatePicker(MomentL10n.text(label),selection:Binding(get:{PersonalDay.date(data.strings[key] ?? "") ?? .now},set:{ date in
            update { next in
                let value=PersonalDay.key(date)
                next.strings[key]=value
                if key=="startDate",let end=next.strings["endDate"],value>end { next.strings["endDate"]=value }
                if key=="endDate",let start=next.strings["startDate"],value<start { next.strings["startDate"]=value }
            }
        }),displayedComponents:.date).accessibilityIdentifier("kit-field-"+key)
    }
    private var progress:some View {
        VStack(alignment:.leading,spacing:2) {
            Text("Progress · \(Int((data.scalar ?? 0)*100))%").font(.caption)
            Slider(value:Binding(get:{data.scalar ?? 0},set:{v in update { $0.scalar=v }}),in:0...1,step:0.01)
                .accessibilityIdentifier("kit-field-progress")
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            switch spec.family {
            case .progress: progress
            case .weekRange:
                dateField("startDate","Start date")
                dateField("endDate","End date")
            case .tracker:
                if let flags=data.flags,flags.count==7 {
                    HStack(spacing:3) {
                        ForEach(0..<7,id:\.self) { i in
                            Button { update { $0.flags?[i].toggle() } } label: {
                                VStack(spacing:3) {
                                    Text(["M","T","W","T","F","S","S"][i]).font(.caption2)
                                    Image(systemName:flags[i] ? "checkmark.circle.fill" : "circle").font(.title3)
                                }.frame(maxWidth:.infinity,minHeight:44)
                            }.buttonStyle(.plain)
                                .accessibilityIdentifier("kit-day-\(i)")
                                .accessibilityAddTraits(flags[i] ? .isSelected : [])
                        }
                    }
                }
            case .checklist:
                if let items=data.items,items.count==3 {
                    ForEach(items.indices,id:\.self) { i in
                        HStack(spacing:6) {
                            Button { update { $0.items?[i].checked.toggle() } } label: {
                                Image(systemName:items[i].checked ? "checkmark.circle.fill" : "circle").frame(width:44,height:44)
                            }.buttonStyle(.plain).accessibilityIdentifier("kit-check-\(i)")
                            TextField("Item",text:Binding(get:{items[i].text},set:{ text in
                                update { $0.items?[i].text=String(text.prefix(60)) }
                            })).textFieldStyle(.roundedBorder).accessibilityIdentifier("kit-item-\(i)")
                        }
                    }
                }
            case .count:
                Stepper(value:Binding(get:{data.scalar ?? 0},set:{v in update { $0.scalar=v }}),in:0...9999,step:0.5) {
                    Text(data.displayScalar)
                }.accessibilityIdentifier("kit-field-value")
                field("unit","Unit",limit:12)
            case .music:
                field("title","Title")
                field("subtitle","Artist")
                progress
            case .dictionary:
                field("title","Title")
                field("definition","Definition",limit:140)
            case .renamePanel:
                field("title","Title")
                field("value","Value")
            case .retryPanel:
                field("title","Title")
                field("message","Message",limit:140)
            default: EmptyView()
            }
        }
    }
}
