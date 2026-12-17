import SwiftUI
import AppKit

let sea = Color(red:0.03,green:0.49,blue:0.45)
let langs = ["简体中文","繁體中文","英语","日语","韩语","法语","德语","西班牙语","意大利语","俄语","葡萄牙语"]
extension View {
    func card() -> some View {
        padding(13).frame(maxWidth:.infinity,alignment:.leading).background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).stroke(.secondary.opacity(0.13)))
    }
}
struct Tool: View {
    let icon:String, hint:String
    let action:()->Void
    init(_ i:String,_ h:String,action:@escaping ()->Void) {icon=i;hint=h;self.action=action}
    var body:some View {
        Button(action:action){Image(systemName:icon).font(.system(size:14,weight:.medium)).frame(width:25,height:25).contentShape(Rectangle())}.buttonStyle(.plain).help(hint).accessibilityLabel(hint)
    }
}
private struct ResultMetrics: Equatable {
    var id = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var showID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var height: CGFloat = 0
}
private struct ResultHeight:PreferenceKey {
    static var defaultValue = ResultMetrics()
    static func reduce(value:inout ResultMetrics,nextValue:()->ResultMetrics){
        let next = nextValue()
        if next.height > 0 {value = next}
    }
}
struct Root:View {
    @ObservedObject var m:Model
    var resizeLayout:(Int)->Void
    var resizeResult:(CGFloat,UUID)->Void
    var layout:Int {m.page == .work ? m.workLayout : 2}
    var body:some View {
        VStack(spacing:0) {
            if m.page != .work {
                HStack {
                    Text(m.page == .book ? "生词本":"设置").font(.headline)
                    Spacer()
                    Button("完成"){m.page = .work}.buttonStyle(.borderless)
                }.padding(.horizontal,18).frame(height:42)
                Divider()
            }
            switch m.page {
            case .work:
                if layout == 0 {ManualInput(m:m)}
                else {ResultCard(m:m,book:m.book).id(m.lookupID)}
            case .settings: Setup(m:m)
            case .book: LibraryView(m:m,book:m.book)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).tint(sea)
        .background(Color(nsColor:.windowBackgroundColor)).ignoresSafeArea()
        .onChange(of:layout){_,value in resizeLayout(value)}
        .onPreferenceChange(ResultHeight.self){metrics in
            if metrics.height > 0 && layout == 1 {resizeResult(metrics.height,metrics.id)}
        }
    }
}
struct ManualInput:View {
    @ObservedObject var m:Model
    @FocusState var focused:Bool
    var body:some View {
        HStack(spacing:6) {
            TextField("输入文字，回车翻译",text:$m.source)
                .textFieldStyle(.plain).font(.system(size:16)).focused($focused)
                .onSubmit {m.run(.translate)}
                .onKeyPress(.return){m.run(.translate);return .handled}
            Tool("magnifyingglass.circle","解释"){m.run(.explain)}.disabled(m.source.clean.isEmpty)
            Tool("character.book.closed","翻译"){m.run(.translate)}.disabled(m.source.clean.isEmpty)
            Tool("gearshape","设置"){m.page = .settings}
        }.padding(.horizontal,15).onAppear{focused = true}
    }
}
struct ResultCard:View {
    @ObservedObject var m:Model
    @ObservedObject var book:Notebook
    @AppStorage("fontSize") var size = 16.0
    @State var more = false
    @State private var copied:UUID?
    private var cannotCopy:Bool {m.busy || m.copyText.isEmpty}
    private func copyResult() {
        if m.copyResult() {copied = UUID()}
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:8) {
                if let w = m.entry {
                    HStack(alignment:.firstTextBaseline,spacing:8) {
                        Text(w.word).font(.system(size:size+3,weight:.semibold)).textSelection(.enabled)
                        if !w.ipa.isEmpty {Text("/"+w.ipa+"/").font(.callout).foregroundStyle(.secondary).textSelection(.enabled)}
                        Spacer(minLength:0)
                    }.padding(.trailing,85)
                    if !w.zh.isEmpty {Text(w.zh).textSelection(.enabled)}
                    if m.mode == .explain && !w.en.isEmpty {Text(w.en).foregroundStyle(.secondary).textSelection(.enabled)}
                    if w.zh.isEmpty && m.result.isEmpty && !m.lookupTip.isEmpty {Text(m.lookupTip).font(.callout).foregroundStyle(.secondary)}
                    if w.zh.isEmpty || more {
                        if !w.forms.isEmpty {Text(w.forms).foregroundStyle(.secondary).font(.callout).textSelection(.enabled)}
                        if !w.en.isEmpty && m.mode != .explain {Text(w.en).textSelection(.enabled)}
                        if !w.online.isEmpty {
                            Text(w.online).textSelection(.enabled)
                            if let u = URL(string:w.origin),u.scheme == "https" {Link("词条来源",destination:u).font(.caption)}
                            Text(w.license).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                }
                if !m.result.isEmpty {Text(m.result).textSelection(.enabled)}
                else if m.busy {ProgressView().controlSize(.small)}
                if !m.error.isEmpty {
                    Text(m.error).font(.callout)
                    Button("打开设置"){m.page = .settings}.buttonStyle(.borderless)
                }
            }.lineSpacing(4).font(.system(size:size))
             .frame(maxWidth:.infinity,alignment:.leading).padding(.leading,17).padding(.trailing,m.entry == nil ? 102 : 17).padding(.vertical,16)
             .fixedSize(horizontal:false,vertical:true)
             .background(GeometryReader{g in Color.clear.preference(key:ResultHeight.self,value:ResultMetrics(id:m.lookupID,showID:m.showID,height:g.size.height))})
             .contentShape(Rectangle()).contextMenu{
                 Button("朗读结果"){m.speakResult()}.disabled(!m.canSpeak)
                 Button("复制结果"){copyResult()}.disabled(cannotCopy)
                 if let w = m.entry {
                     if !w.zh.isEmpty && (!w.online.isEmpty || !w.en.isEmpty || !w.forms.isEmpty) {
                         Button(more ? "收起释义":"更多释义"){more.toggle()}
                     }
                     Button("加入生词本"){book.save(w.word,m.context,m.note)}.disabled(m.note.isEmpty)
                 }
                 Button(m.pinned ? "取消置顶":"置顶"){m.pinned.toggle()}
                 Divider()
                 Button("重新输入"){m.reset();m.source = ""}
                 Button("设置…"){m.page = .settings}
             }
        }.scrollBounceBehavior(.basedOnSize)
         .overlay(alignment:.topTrailing) {
             HStack(spacing:4) {
                 Tool("speaker.wave.2",m.speakHint) {m.speakResult()}
                     .foregroundStyle(Color.secondary)
                     .disabled(!m.canSpeak)
                 Tool(copied == nil ? "doc.on.doc" : "checkmark",copied == nil ? "复制结果" : "已复制") {copyResult()}
                     .foregroundStyle(copied == nil ? Color.secondary : sea)
                     .disabled(cannotCopy)
                     .task(id:copied) {
                         guard copied != nil else {return}
                         do {try await Task.sleep(for:.seconds(1.2));copied = nil} catch {}
                     }
                 Tool(m.pinned ? "pin.fill" : "pin",m.pinned ? "取消置顶" : "置顶") {m.pinned.toggle()}
                     .foregroundStyle(m.pinned ? sea : Color.secondary)
                     .background(m.pinned ? sea.opacity(0.12) : Color.clear,in:Circle())
             }.padding(.top,15).padding(.trailing,11)
         }
    }
}
