import SwiftUI

/// Direct layout controls: the real page is the preview and each completed
/// interaction is one validated, undoable transaction.
@MainActor
struct PageLayoutPanel:View {
    let source:PersonalPage
    let store:PersonalStore
    let theme:PaperTheme
    let apply:(PersonalPage)->Void
    @State private var options=JournalFixedLayout.Options()
    @State private var previews:[Int:PersonalPage]=[:]
    @State private var error:String?

    private var ratio:JournalPaperRatio {source.paperRatio ?? .portrait}
    private var variantIDs:[Int] {Array(0..<max(1,min(6,source.items.filter{$0.hasMedia && $0.locked != true}.count)))}
    private func proposal(_ variant:Int)throws->PersonalPage {
        var settings=options;settings.variant=variant
        return try JournalFixedLayout.arrange(source,ratio:ratio,options:settings)
    }
    private func commit(_ variant:Int) {
        options.variant=variant
        do {let result=try proposal(variant);error=nil;apply(result)}
        catch {self.error=MomentL10n.text("The stickers need more space")}
    }

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach(variantIDs,id:\.self) {id in
                        Button {commit(id)} label:{
                            VStack(spacing:3) {
                                if let page=previews[id] {
                                    let extent=page.boardExtent()
                                    let unit=min(64/max(1,extent.width),84/max(1,extent.height))
                                    let board=PaperBoardGeometry(extent:extent,unit:unit)
                                    JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,store:store)
                                        .background(page.paperColor?.color ?? Color.white)
                                        .frame(width:64,height:84)
                                        .allowsHitTesting(false)
                                } else {
                                    RoundedRectangle(cornerRadius:4).fill(theme.ink.opacity(0.05)).frame(width:64,height:84)
                                }
                            }.padding(4)
                                .background(theme.ink.opacity(options.variant==id ? 0.14:0.04),in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain)
                            .accessibilityLabel(MomentL10n.text("Layout")+" "+String(id+1))
                            .accessibilityIdentifier("fixed-layout-variant-"+String(id))
                            .accessibilityAddTraits(options.variant==id ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden)
            HStack {
                Button {commit((options.variant+1)%max(1,variantIDs.count))} label:{
                    Label(MomentL10n.text("Try another layout"),systemImage:"shuffle").font(.caption)
                }.buttonStyle(.plain).frame(minHeight:44).accessibilityIdentifier("layout-rearrange")
                Spacer()
                Toggle(MomentL10n.text("Allow overlap"),isOn:$options.allowsOverlap)
                    .font(.caption).fixedSize(horizontal:true,vertical:false)
                    .onChange(of:options.allowsOverlap){_,_ in commit(options.variant)}
                    .accessibilityIdentifier("fixed-layout-overlap")
            }
            HStack {
                Text(MomentL10n.text("Spacing")).font(.caption)
                Slider(value:$options.spread,in:0...1,onEditingChanged:{if !$0 {commit(options.variant)}})
                    .accessibilityIdentifier("compose-density")
            }
            HStack {
                Text(MomentL10n.text("Margin")).font(.caption)
                Slider(value:$options.margin,in:8...48,onEditingChanged:{if !$0 {commit(options.variant)}})
                    .accessibilityIdentifier("fixed-layout-margin")
            }
            if let error {Text(error).font(.caption2).foregroundStyle(.secondary)}
        }.foregroundStyle(theme.ink)
            .task(id:source) {
                var result:[Int:PersonalPage]=[:]
                for id in variantIDs {
                    guard !Task.isCancelled else {return}
                    if let page=try? proposal(id){result[id]=page}
                    await Task.yield()
                }
                guard !Task.isCancelled else {return}
                previews=result
            }
    }
}
