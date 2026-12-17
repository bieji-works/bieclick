import SwiftUI
import AppKit
import ServiceManagement

struct Setup:View {
    @ObservedObject var m:Model
    @AppStorage("first") var first = "简体中文"
    @AppStorage("second") var second = "英语"
    @AppStorage("online") var online = false
    @AppStorage("floatButton") var auto = false
    @AppStorage("fontSize") var size = 16.0
    @AppStorage("excluded") var excluded = ""
    @State var start = SMAppService.mainApp.status == .enabled
    @State var status = ""
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                VStack(alignment:.leading,spacing:11) {
                    Picker("模型",selection:$m.useLocal) {
                        Text("本地模型").tag(true)
                        Text("API 服务").tag(false)
                    }.pickerStyle(.segmented).labelsHidden()
                    if m.useLocal {LocalPicker(local:m.local)}
                    else {ServiceSettings(m:m)}
                }.card()
                VStack(alignment:.leading,spacing:12) {
                    Label("划词与阅读",systemImage:"character.cursor.ibeam").font(.headline)
                    HStack{
                        Picker("主语言",selection:$first){ForEach(langs,id:\.self){Text($0)}}
                        Picker("互译",selection:$second){ForEach(langs,id:\.self){Text($0)}}
                    }
                    if first==second {Text("请选择两种不同的语言。").foregroundStyle(.orange)}
                    HStack{Text("字号");Slider(value:$size,in:13...23,step:1);Text("\(Int(size)) pt")}
                    Toggle("查词时补充在线英英释义和例句",isOn:$online)
                    Text("通过 Free Dictionary API 查询所选的英文单词或短语。关闭后仅查询本地词库。").foregroundStyle(.secondary).font(.caption).fixedSize(horizontal:false,vertical:true)
                    Toggle("划词时显示独立工具栏",isOn:$auto).onChange(of:auto){_,v in
                        if v && !AXIsProcessTrusted(){askAccessibility()}
                    }
                    if auto {
                        TextField("排除的应用名，以逗号分隔",text:$excluded).textFieldStyle(.roundedBorder)
                        Button("检查辅助功能权限"){askAccessibility()}
                    }
                    Text("已有 PopClip 时可关闭独立工具栏。使用系统服务或 PopClip 查词，无需额外辅助功能权限。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    Button("安装 PopClip 划词扩展…"){installExtension()}
                    Toggle("登录 Mac 时启动",isOn:$start).onChange(of:start){_,v in
                        do { if v {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()} }
                        catch {status = error.localizedDescription}
                    }
                    if !status.isEmpty {Text(status).font(.callout)}
                    Link("ECDICT 词库与许可",destination:URL(string:"https://github.com/skywind3000/ECDICT")!)
                }.card()
            }.padding(14)
        }
    }
    func askAccessibility(){
        let allowed = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
        status = allowed ? "已允许辅助功能":"请在系统设置中允许 bieclick 使用辅助功能。"
    }
}
func installExtension() {
    if let u = Bundle.main.url(forResource:"bieclick",withExtension:"popcliptxt"){NSWorkspace.shared.open(u)}
}
struct LibraryView:View {
    @ObservedObject var m:Model
    @ObservedObject var book:Notebook
    @State var filter = ""
    @State var review = false
    @State var flipped = false
    @State var pending:Card?
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("生词本").font(.title2.bold());Text("\(book.cards.count)").foregroundStyle(.secondary)
                Spacer()
                Button(review ? "查看全部":"开始复习"){review.toggle();flipped = false}.disabled(book.cards.isEmpty)
                Button("导出 Anki…"){book.export()}.disabled(book.cards.isEmpty)
            }
            if !book.message.isEmpty {Text(book.message).foregroundStyle(.secondary).font(.callout)}
            if review {
                TimelineView(.periodic(from:.now,by:30)) {clock in
                    let due = book.cards.filter{$0.due <= clock.date}.sorted{$0.due<$1.due}
                    ScrollView {
                        if let c = due.first {
                            VStack(alignment:.leading,spacing:14) {
                                Text("待复习  \(due.count)").font(.caption).foregroundStyle(.secondary)
                                HStack{Text(c.word).font(.title.bold());Tool("speaker.wave.2","发音"){m.speak(c.word,lang:"en-US")}}
                                if !c.context.isEmpty {Text(c.context).font(.title3).lineSpacing(4)}
                                if flipped {
                                    Divider()
                                    Text(c.back).textSelection(.enabled).lineSpacing(4)
                                    HStack {
                                        Button("再学一次 · 10 分钟"){book.grade(c,false);flipped = false}
                                        Button("记住了"){book.grade(c,true);flipped = false}.buttonStyle(.borderedProminent)
                                    }
                                } else {Button("显示答案"){flipped = true}.buttonStyle(.borderedProminent)}
                            }.card()
                        } else {Text("本轮复习完成").font(.title3).card()}
                    }
                }
            } else {
                TextField("搜索单词、释义或原句",text:$filter).textFieldStyle(.roundedBorder)
                ScrollView {
                    if book.cards.isEmpty {
                        Text("查词后点「+ 生词本」，就能在这里复习原句和释义。").foregroundStyle(.secondary).card()
                    }
                    LazyVStack(alignment:.leading,spacing:10) {
                        ForEach(book.cards.filter{filter.isEmpty || ($0.word + $0.context + $0.back).localizedCaseInsensitiveContains(filter)}) { c in
                            VStack(alignment:.leading,spacing:8) {
                                HStack {
                                    Text(c.word).font(.title3.bold())
                                    Tool("speaker.wave.2","朗读"){m.speak(c.word,lang:"en-US")}
                                    Spacer()
                                    Button("查词"){m.source = c.context.isEmpty ? c.word:c.context;m.page = .work;m.lookup(c.word)}
                                    Tool("trash","移除"){pending = c}
                                }
                                if !c.context.isEmpty {Text(c.context).lineLimit(3).foregroundStyle(.secondary)}
                                DisclosureGroup("查看释义"){ Text(c.back).textSelection(.enabled).lineSpacing(4).frame(maxWidth:.infinity,alignment:.leading) }
                                Text("下次复习  " + c.due.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)
                            }.card()
                        }
                    }
                }
            }
        }.padding(16).alert("从生词本移除此条？",isPresented:Binding(get:{pending != nil},set:{if !$0 {pending = nil}}),presenting:pending){c in
            Button("移除",role:.destructive){book.commit(book.cards.filter{$0.id != c.id})}
            Button("取消",role:.cancel){}
        } message:{c in Text(c.word)}
    }
}
