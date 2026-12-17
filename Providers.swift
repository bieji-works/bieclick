import SwiftUI

struct Provider:Identifiable {
    let id:String, url:String, suggestions:[String]
    init(_ name:String,_ base:String,_ examples:[String] = []){id = name;url = base;suggestions = examples}
    static let all = [
        Provider("DeepSeek","https://api.deepseek.com/v1",["deepseek-flash","deepseek-v4-pro"]),
        Provider("通义千问 · 百炼","https://dashscope.aliyuncs.com/compatible-mode/v1",["qwen-plus","qwen-flash","qwen-max"]),
        Provider("智谱 GLM","https://open.bigmodel.cn/api/paas/v4",["glm-5.4","glm-4.7-flash"]),
        Provider("Kimi · 月之暗面","https://api.moonshot.cn/v1",["kimi-k3.1-pro","kimi-k2.5"]),
        Provider("豆包 · 火山方舟","https://ark.cn-beijing.volces.com/api/v3",["doubao-seed-2-2-turbo-261215"]),
        Provider("硅基流动","https://api.siliconflow.cn/v1",["Qwen/Qwen3-8B","deepseek-ai/DeepSeek-V3"]),
        Provider("OpenAI","https://api.openai.com/v1",["gpt-4.1-mini","gpt-4o-mini"]),
        Provider("Google Gemini","https://generativelanguage.googleapis.com/v1beta/openai",["gemini-3.1-flash-lite","gemini-2.5-flash"]),
        Provider("Anthropic Claude","https://api.anthropic.com/v1",["claude-sonnet-4-6","claude-haiku-4-5"]),
        Provider("xAI Grok","https://api.x.ai/v1",["grok-4.6"]),
        Provider("OpenRouter","https://openrouter.ai/api/v1",["openai/gpt-4.1-mini","openrouter/free"]),
        Provider("Ollama · 本机","http://localhost:11434/v1",["qwen3:1.7b","qwen3:4b","qwen3:8b"]),
        Provider("自定义","")
    ]
}
extension API {
    static func models(_ profile:Profile) async throws -> [String] {
        guard let url = profile.endpoint else {throw Notice("请先填写接口地址。")}
        let local = ["localhost","127.0.0.1","[::1]","::1"].contains(url.host ?? "")
        guard !profile.key.clean.isEmpty || local else {throw Notice("请先填写这个服务的 API Key。")}
        var req = URLRequest(url:url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("models"),timeoutInterval:18)
        if url.host == "api.anthropic.com" {
            req.setValue(profile.key.clean,forHTTPHeaderField:"x-api-key")
            req.setValue("2023-06-01",forHTTPHeaderField:"anthropic-version")
        } else if !profile.key.clean.isEmpty {req.setValue("Bearer "+profile.key.clean,forHTTPHeaderField:"Authorization")}
        let (data,response) = try await session.data(for:req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 {throw Notice("服务拒绝了请求，请检查密钥及权限。")}
        guard code == 200,let root = try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let models = root["data"] as? [[String:Any]] else {throw Notice("此接口未提供兼容的模型列表，请手动填写模型名。")}
        let ids = Set(models.compactMap{($0["id"] as? String)?.clean}.filter{!$0.isEmpty})
        guard !ids.isEmpty else {throw Notice("没有可列出的模型，请手动填写。")}
        return ids.sorted()
    }
}
struct ServiceSettings:View {
    @ObservedObject var m:Model
    @State private var provider:String
    @State private var fetched:[String] = []
    @State private var status = ""
    @State private var operation = ""
    @State private var work:Task<Void,Never>?
    @State private var drafts:[String:Profile] = [:]
    @State private var token = UUID()
    init(m:Model) {
        self.m = m
        _provider = State(initialValue:Provider.all.first{$0.url == m.profile.address}?.id ?? "自定义")
    }
    var options:[String] {fetched.isEmpty ? Provider.all.first{$0.id == provider}?.suggestions ?? [] : fetched}
    func clear() {
        token = UUID();work?.cancel();operation = "";status = "";m.settingsNote = "";fetched = []
    }
    func choose(_ name:String) {
        guard name != provider,let service = Provider.all.first(where:{$0.id == name}) else{return}
        drafts[provider] = m.profile
        provider = name;clear()
        if let saved = drafts[name] {m.profile = saved;return}
        var p = Profile(address:service.url,model:"",streaming:true,key:"")
        if let path = p.endpoint?.absoluteString {
            p.model = UserDefaults.standard.string(forKey:"model."+path) ?? service.suggestions.first ?? ""
            p.key = Vault.read(path)
            p.streaming = UserDefaults.standard.object(forKey:"streaming."+path) as? Bool ?? true
        }
        m.profile = p
    }
    func request(_ list:Bool) {
        clear()
        let id = token,p = m.profile
        operation = list ? "正在获取…":"正在测试…"
        work = Task {
            defer {if id == token {operation = ""}}
            do {
                if list {
                    let result = try await API.models(p)
                    guard id == token else{return}
                    fetched = result
                    status = "获取到 \(result.count) 个模型，请选择支持文本对话的模型。"
                } else {
                    _ = try await API.generate(p,instruction:"Reply only OK.",input:"Hello"){_ in}
                    if id == token {status = "连接成功 · " + p.model}
                }
            } catch {if id == token {status = error.localizedDescription}}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:11){
            Grid(alignment:.leading,horizontalSpacing:10,verticalSpacing:10) {
                GridRow {Text("服务商");Picker("",selection:Binding(get:{provider},set:choose)){ForEach(Provider.all){p in Text(p.id).tag(p.id)}}.labelsHidden()}
                if provider == "自定义" {
                    GridRow {Text("接口地址");TextField("https://…/v1",text:Binding(get:{m.profile.address},set:{new in
                        let old = m.profile.endpoint;m.profile.address = new
                        if m.profile.endpoint != old {clear();m.profile.key = ""}
                    }))}
                }
                GridRow {Text("API Key");SecureField("本机免密服务可留空",text:$m.profile.key).onChange(of:m.profile.key){_,_ in clear()}}
                GridRow {
                    Text("模型")
                    HStack(spacing:5) {
                        TextField("模型 ID 或接入点 ID",text:$m.profile.model)
                        if !options.isEmpty {
                            Menu {
                                Text(fetched.isEmpty ? "常用示例，请核对账号权限":"服务商返回的模型")
                                ForEach(options,id:\.self){name in Button(name){m.profile.model = name;status = "";m.settingsNote = ""}}
                            } label: {Image(systemName:"chevron.down")}.menuIndicator(.hidden).fixedSize().help("选择模型")
                        }
                        Button("获取列表"){request(true)}.disabled(!operation.isEmpty)
                    }
                }
            }.textFieldStyle(.roundedBorder)
            HStack {
                Toggle("流式输出",isOn:$m.profile.streaming)
                Spacer()
                Button("测试连接"){request(false)}.disabled(!operation.isEmpty)
                Button("保存设置"){status = "";m.saveProfile()}.buttonStyle(.borderedProminent).keyboardShortcut("s",modifiers:.command)
            }
            Text("密钥按接口保存在钥匙串中。测试连接会发送 Hello，可能产生费用。").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if !operation.isEmpty {Text(operation).font(.callout)}
            if !status.isEmpty {Text(status).font(.callout).textSelection(.enabled)}
            if !m.settingsNote.isEmpty {Text(m.settingsNote).font(.callout).foregroundStyle(m.transient ? Color.orange:sea)}
        }.onDisappear{work?.cancel()}
    }
}
