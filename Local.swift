import SwiftUI
import CryptoKit

struct Weight:Identifiable,Equatable,Sendable {
    let id:String, label:String, bytes:Int64, revision:String, hash:String
    static let options = [
        Weight(id:"0.6B",label:"轻量",bytes:396705472,revision:"50968a4468ef4233ed78cd7c3de230dd1d61a56b",hash:"ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a"),
        Weight(id:"1.7B",label:"推荐",bytes:1107409472,revision:"d7f544eead698dbd1f15126ef60b45a1e1933222",hash:"b139949c5bd74937ad8ed8c8cf3d9ffb1e99c866c823204dc42c0d91fa181897"),
        Weight(id:"4B",label:"均衡",bytes:2497281312,revision:"22c9fc8a8c7700b76a1789366280a6a5a1ad1120",hash:"f6f851777709861056efcdad3af01da38b31223a3ba26e61a4f8bf3a2195813a"),
        Weight(id:"8B",label:"高质量",bytes:5027784512,revision:"a6adef130ffb23ddaf1a62fec9dced968c9bc482",hash:"120307ba529eb2439d6c430d94104dabd578497bc7bfe7e322b5d9933b449bd4")
    ]
    static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/bieclick/Models",isDirectory:true)
    var name:String {"Qwen3-"+id+"-Q4_K_M.gguf"}
    var file:URL {Self.folder.appendingPathComponent(name)}
    var size:String {ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)}
    var installed:Bool {(try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize) == Int(bytes)}
    func remote(_ mirror:Bool)->URL {
        URL(string:"https://\(mirror ? "hf-mirror.com":"huggingface.co")/unsloth/Qwen3-\(id)-GGUF/resolve/\(revision)/\(name)?download=true")!
    }
    func verify(_ tmp:URL) throws {
        guard (try tmp.resourceValues(forKeys:[.fileSizeKey])).fileSize == Int(bytes) else {throw Notice("文件不完整，请切换下载源后重试。")}
        let file = try FileHandle(forReadingFrom:tmp)
        defer {try? file.close()}
        var h = SHA256()
        while let d = try file.read(upToCount:4*1024*1024),!d.isEmpty {
            try Task.checkCancellation()
            h.update(data:d)
        }
        guard h.finalize().map({String(format:"%02x",$0)}).joined() == hash else {throw Notice("模型校验失败，未安装。请切换下载源后重试。")}
    }
}
private final class DownloadProgress:NSObject,URLSessionDownloadDelegate,@unchecked Sendable {
    let update:@Sendable (Int64)->Void
    var last:Int64 = 0
    init(_ block:@escaping @Sendable (Int64)->Void){update = block}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didFinishDownloadingTo location:URL){}
    func urlSession(_ session:URLSession,downloadTask:URLSessionDownloadTask,didWriteData bytes:Int64,totalBytesWritten total:Int64,totalBytesExpectedToWrite expected:Int64) {
        if total-last > 524288 || total == expected {last = total; update(total)}
    }
}
@MainActor final class LocalModels:ObservableObject {
    @Published var active:String {didSet {UserDefaults.standard.set(active,forKey:"localChoice")}}
    @Published var downloading:Weight?
    @Published var progress = 0.0
    @Published var message = ""
    @Published var verifying = false
    var task:Task<Void,Never>?
    init(){active = UserDefaults.standard.string(forKey:"localChoice") ?? ""}
    var selected:Weight? {Weight.options.first{$0.id == active && $0.installed}}
    func download(_ item:Weight,mirror:Bool) {
        guard downloading == nil,!item.installed else{return}
        downloading = item;progress = 0;message = "";verifying = false
        let delegate = DownloadProgress{[weak self] total in
            Task { @MainActor in
                guard let self,self.downloading == item else{return}
                self.progress = min(1,Double(total)/Double(item.bytes))
            }
        }
        task = Task {
            defer {downloading = nil;verifying = false;task = nil}
            do {
                try FileManager.default.createDirectory(at:Weight.folder,withIntermediateDirectories:true)
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForResource = 14400
                config.timeoutIntervalForRequest = 90
                config.httpShouldSetCookies = false
                let session = URLSession(configuration:config)
                defer { session.invalidateAndCancel() }
                let (tmp,res) = try await session.download(from:item.remote(mirror),delegate:delegate)
                defer {try? FileManager.default.removeItem(at:tmp)}
                guard (res as? HTTPURLResponse)?.statusCode == 200 else {throw Notice("下载源未返回模型，请更换来源后重试。")}
                verifying = true
                let worker = Task.detached(priority:.utility){try item.verify(tmp)}
                try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
                try Task.checkCancellation()
                if FileManager.default.fileExists(atPath:item.file.path) {
                    _ = try FileManager.default.replaceItemAt(item.file,withItemAt:tmp)
                } else {try FileManager.default.moveItem(at:tmp,to:item.file)}
                if selected == nil {active = item.id}
                message = active == item.id ? "已启用 Qwen3 "+item.id : "下载完成，点击「使用」可切换。"
            } catch {message = Task.isCancelled ? "已取消下载" : "下载失败，"+error.localizedDescription}
        }
    }
    func remove(_ w:Weight) {
        do {
            try FileManager.default.trashItem(at:w.file,resultingItemURL:nil)
            if active == w.id {active = ""}
            message = "已移至废纸篓"
        } catch {message = error.localizedDescription}
    }
}
struct LocalPicker:View {
    @ObservedObject var local:LocalModels
    @AppStorage("mirror") var mirror = false
    @State var remove:Weight?
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("英文查词已内置。下载一个模型，即可离线解释和翻译句子，无需密钥。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            ForEach(Weight.options) { w in
                HStack(spacing:9){
                    Text("Qwen3 "+w.id).fontWeight(.medium).frame(width:92,alignment:.leading)
                    Text(w.label).font(.caption).foregroundStyle(w.id == "1.7B" ? sea : .secondary)
                    Spacer()
                    if local.downloading == w {
                        if local.verifying {Text("校验中…")} else {
                            ProgressView(value:local.progress).frame(width:80)
                            Text(local.progress,format:.percent.precision(.fractionLength(0))).monospacedDigit()
                        }
                        Button("取消"){local.task?.cancel()}
                    } else {
                        Text(w.size).foregroundStyle(.secondary).font(.callout)
                        if w.installed {
                            if w.id == local.active {Label("已启用",systemImage:"checkmark").foregroundStyle(sea)}
                            else {Button("使用"){local.active = w.id;local.message = ""}}
                            Tool("trash","移至废纸篓"){remove = w}
                        } else {
                            Button("下载"){local.download(w,mirror:mirror)}.disabled(local.downloading != nil)
                        }
                    }
                }.frame(height:25)
            }
            Picker("下载源",selection:$mirror){Text("Hugging Face").tag(false);Text("国内镜像 · hf-mirror.com").tag(true)}.disabled(local.downloading != nil)
            if !local.message.isEmpty {Text(local.message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)}
        }.alert("将这个模型移至废纸篓？",isPresented:Binding(get:{remove != nil},set:{if !$0 {remove = nil}}),presenting:remove){w in
            Button("移至废纸篓",role:.destructive){local.remove(w)}
            Button("取消",role:.cancel){}
        } message:{w in Text("Qwen3 "+w.id+"  ·  "+w.size)}
    }
}

enum LocalInference {
    static func generate(_ w:Weight,instruction:String,input:String,update:@escaping @MainActor(String)->Void) async throws -> String {
        guard input.utf8.count < 6500 else {throw Notice("本地模式适合短文，请分段选择。")}
        guard let binary = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("llama-completion"),w.installed else {throw Notice("请先下载一个本地模型。")}
        let clean = input.replacingOccurrences(of:"<|",with:"< |")
        let prompt = "<|im_start|>system\n\(instruction) /no_think<|im_end|>\n<|im_start|>user\n\(clean)<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"
        let child = Process(),stdin = Pipe(),stdout = Pipe()
        child.executableURL = binary
        child.arguments = ["-m",w.file.path,"-f","/dev/stdin","--no-conversation","--no-display-prompt","--no-escape","--simple-io","--color","off","--no-warmup","--no-perf","--temp","0.3","-c","8192","-n","1024"]
        child.standardInput = stdin;child.standardOutput = stdout;child.standardError = FileHandle.nullDevice
        try Task.checkCancellation()
        try child.run()
        return try await withTaskCancellationHandler {
            defer {if child.isRunning {child.terminate()}}
            try stdin.fileHandleForWriting.write(contentsOf:Data(prompt.utf8))
            try stdin.fileHandleForWriting.close()
            var data = Data(),last = Date.distantPast
            for try await byte in stdout.fileHandleForReading.bytes {
                try Task.checkCancellation()
                data.append(byte)
                if Date().timeIntervalSince(last) > 0.06,let s = String(data:data,encoding:.utf8) {
                    await update(s.components(separatedBy:" [end of text]").first?.clean ?? "");last = Date()
                }
            }
            try Task.checkCancellation()
            child.waitUntilExit()
            let answer = String(decoding:data,as:UTF8.self).replacingOccurrences(of:"[end of text]",with:"").clean
            guard child.terminationStatus == 0,!answer.isEmpty else {throw Notice("本地模型未返回内容，请改用较小模型或缩短选文。")}
            return answer
        } onCancel: {if child.isRunning {child.terminate()}}
    }
}
