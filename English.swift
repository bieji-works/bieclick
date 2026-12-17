import AppKit
import SQLite3
import AVFoundation

extension String {
    var clean: String { trimmingCharacters(in:.whitespacesAndNewlines) }
    var wordKey: String { clean.trimmingCharacters(in:.punctuationCharacters).lowercased().replacingOccurrences(of:"’",with:"'") }
    var tokens: [String] {
        let rx = try! NSRegularExpression(pattern:"[A-Za-z]+(?:['’-][A-Za-z]+)*")
        var seen = Set<String>()
        return rx.matches(in:self,range:NSRange(startIndex...,in:self)).compactMap {
            guard let r = Range($0.range,in:self) else { return nil }
            let k = String(self[r]).wordKey
            return seen.insert(k).inserted ? k : nil
        }
    }
}
struct Sense {
    var word: String
    var ipa = "", zh = "", en = "", forms = "", tags = "", online = "", origin = "", license = "", audio = "", audioBy = ""
    var note: String {
        [ipa.isEmpty ? "" : "/\(ipa)/",zh,en,forms,online,origin,license].filter{!$0.isEmpty}.joined(separator:"\n")
    }
    var usable: Bool { !zh.isEmpty || !online.isEmpty }
}
enum DictionarySource {
    static func local(_ word: String) -> Sense {
        var item = Sense(word:word)
        var db: OpaquePointer?
        guard let file = Bundle.main.path(forResource:"English",ofType:"sqlite"),
              sqlite3_open_v2(file,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else {return item}
        defer {sqlite3_close(db)}
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db,"SELECT ipa,zh,forms,tags,en FROM words WHERE term=?",-1,&statement,nil) == SQLITE_OK else {return item}
        defer {sqlite3_finalize(statement)}
        sqlite3_bind_text(statement,1,word,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))
        guard sqlite3_step(statement) == SQLITE_ROW else {return item}
        func col(_ i:Int32)->String { sqlite3_column_text(statement,i).map{String(cString:$0)} ?? "" }
        item.ipa = col(0)
        item.zh = col(1)
        let labels = ["0":"原形","p":"过去式","d":"过去分词","i":"现在分词","3":"三单","s":"复数","r":"比较级","t":"最高级"]
        item.forms = col(2).split(separator:"/").compactMap { f -> String? in
            let a = f.split(separator:":",maxSplits:1)
            guard a.count == 2,let name = labels[String(a[0])] else {return nil}
            return name + " " + a[1]
        }.joined(separator:"   ")
        item.tags = col(3).uppercased()
        item.en = col(4)
        return item
    }
    static func enrich(_ seed:Sense) async throws -> Sense {
        let url = URL(string:"https://api.dictionaryapi.dev/api/v2/entries/en/")!.appendingPathComponent(seed.word)
        let (data,res) = try await API.session.data(for:URLRequest(url:url,timeoutInterval:9))
        guard (res as? HTTPURLResponse)?.statusCode == 200,
              let entries = try JSONSerialization.jsonObject(with:data) as? [[String:Any]], let top = entries.first else {throw Notice("在线词典暂无该词条。")}
        var item = seed, parts:[String] = []
        for entry in entries.prefix(3) {
            for sound in entry["phonetics"] as? [[String:Any]] ?? [] {
                if let t = sound["text"] as? String,!t.isEmpty,item.ipa.isEmpty {item.ipa = t.trimmingCharacters(in:CharacterSet(charactersIn:"/"))}
                if let a = sound["audio"] as? String,let u = URL(string:a),u.scheme == "https",u.host == "api.dictionaryapi.dev",item.audio.isEmpty || a.contains("-us.") {
                    item.audio = a
                    item.audioBy = [sound["sourceUrl"] as? String,(sound["license"] as? [String:String])?["name"]].compactMap{$0}.joined(separator:" · ")
                }
            }
            for m in (entry["meanings"] as? [[String:Any]] ?? []).prefix(4) {
                let defs = m["definitions"] as? [[String:Any]] ?? []
                let pos = m["partOfSpeech"] as? String ?? ""
                for d in defs.prefix(2) {
                    guard let meaning = d["definition"] as? String else { continue }
                    var s = pos + "   " + meaning
                    if let e = d["example"] as? String,!e.isEmpty { s += "\n“" + e + "”" }
                    parts.append(s)
                }
                let syn = (m["synonyms"] as? [String] ?? []).prefix(5)
                if !syn.isEmpty {parts.append("近义词   " + syn.joined(separator:", "))}
            }
        }
        item.online = parts.prefix(9).joined(separator:"\n\n")
        item.origin = (top["sourceUrls"] as? [String])?.first ?? "https://dictionaryapi.dev/"
        let lic = top["license"] as? [String:String]
        item.license = ["Wiktionary / Free Dictionary API",lic?["name"],lic?["url"]].compactMap{$0}.joined(separator:" · ")
        return item
    }
}

struct Card: Codable,Identifiable {
    var id = UUID()
    var word:String
    var context:String
    var back:String
    var due = Date()
    var level = 0
}
@MainActor final class Notebook: ObservableObject {
    @Published var cards:[Card] = []
    @Published var message = ""
    private let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/bieclick/words.json")
    private var readable = true
    init() {
        if FileManager.default.fileExists(atPath:file.path) {
            do { cards = try JSONDecoder().decode([Card].self,from:Data(contentsOf:file)) }
            catch { readable = false; message = "生词本无法读取，已暂停写入以保护原文件。" }
        }
    }
    func commit(_ new:[Card]) {
        guard readable else {return}
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(new).write(to:file,options:.atomic)
            cards = new; message = ""
        } catch { message = "保存失败：" + error.localizedDescription }
    }
    func save(_ word:String,_ context:String,_ note:String) {
        guard !word.isEmpty, !note.isEmpty else {return}
        var next = cards
        if let i = next.firstIndex(where:{$0.word == word && $0.context == context}) {
            next[i].back = note
        } else { next.insert(Card(word:word,context:context,back:note),at:0) }
        commit(next)
        if message.isEmpty {message = "已存入生词本"}
    }
    func grade(_ card:Card,_ knew:Bool) {
        var next = cards
        guard let i = next.firstIndex(where:{$0.id==card.id}) else {return}
        let days = [1,3,7,14,30,60]
        let step = knew ? min(days.count,card.level+1) : 0
        next[i].level = step
        next[i].due = step == 0 ? Date().addingTimeInterval(600) : Calendar.current.date(byAdding:.day,value:days[step-1],to:Date())!
        commit(next)
    }
    func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "bieclick-Anki.txt"
        guard panel.runModal() == .OK,let url = panel.url else {return}
        func html(_ t:String) -> String {
            t.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;").replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;").replacingOccurrences(of:"\t",with:" ").replacingOccurrences(of:"\r",with:"").replacingOccurrences(of:"\n",with:"<br>")
        }
        var s = "#separator:Tab\n#html:true\n#tags:bieclick\n"
        for card in cards.reversed() {
            s += "<b>" + html(card.word) + "</b>" + (card.context.isEmpty ? "" : "<br><br>" + html(card.context)) + "\t" + html(card.back) + "\n"
        }
        do {try s.write(to:url,atomically:true,encoding:.utf8);message = "已导出 \(cards.count) 条"}
        catch {message = error.localizedDescription}
    }
}
