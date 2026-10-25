import SwiftUI
import UniformTypeIdentifiers
import MoshuCore

struct JSONBackup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data = Data()
    init(data: Data = Data()) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var baseURL = ""
    @State private var aiModel = ""
    @State private var key = ""
    @State private var status = ""
    @State private var checking = false
    @State private var request: Task<Void, Never>?
    @State private var importing = false
    @State private var legacy = true
    @State private var exporting = false
    @State private var backup = JSONBackup()
    @State private var plan: ImportPlan?
    @State private var clearing = false
    @State private var deletingAI = false
    @State private var showingNotices = false
    var body: some View {
        Form {
            Section("学习") {
                Toggle("手动拼写", isOn: setting(\.preferences.spellingEnabled)).accessibilityIdentifier("spelling-toggle")
                Toggle("听音选择", isOn: setting(\.preferences.listeningEnabled)).accessibilityIdentifier("listening-toggle")
            }
            Section("AI 阅读配置") {
                Label(model.aiConfigured ? "已连接" : "未配置", systemImage: model.aiConfigured ? "checkmark.shield" : "key")
                if model.keyStored { Text(model.keyMask).font(.caption.monospaced()) }
                Menu("选择服务商") {
                    Button("MiniMax") { preset("https://api.minimaxi.com/anthropic", "MiniMax-M2.7") }
                    Button("OpenAI") { preset("https://api.openai.com/v1", "gpt-5-mini") }
                    Button("OpenRouter") { preset("https://openrouter.ai/api/v1", "openrouter/auto") }
                    Button("DeepSeek") { preset("https://api.deepseek.com/v1", "deepseek-v4-flash") }
                    Button("智谱 BigModel") { preset("https://open.bigmodel.cn/api/paas/v4", "glm-4.6") }
                    Button("月之暗面 Moonshot") { preset("https://api.moonshot.cn/v1", "kimi-k2.5") }
                    Button("Ollama") { preset("http://localhost:11434/v1", "llama3.2") }
                    Button("自定义") { preset("", "") }
                }
                TextField("Base URL", text: $baseURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("模型 ID", text: $aiModel).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField(model.keyStored ? "输入新 Key，留空保留" : "API Key", text: $key).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("保存 AI 配置") { save() }.disabled(checking)
                Button(checking ? "测试中…" : "测试连接") { verify() }.disabled(checking)
                if checking { Button("取消测试") { request?.cancel(); checking = false } }
                if !status.isEmpty { Text(status).font(.caption).foregroundStyle(.secondary) }
                Button("删除 AI 配置", role: .destructive) { deletingAI = true }
                Text("密钥保存在系统钥匙串。模型费用由服务商收取；仅在点击生成或测试连接时发出请求。本机 Ollama 可不填 Key。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("本地数据") {
                Button("导入旧版墨书文件夹") { legacy = true; importing = true }
                Button("导入原生备份") { legacy = false; importing = true }
                Button("导出原生备份") {
                    do { backup = JSONBackup(data: model.locked ? try Data(contentsOf: model.disk.stateURL) : try Codec.encoder().encode(model.state)); exporting = true }
                    catch { model.error = error.localizedDescription }
                }
                Button("清理学习数据", role: .destructive) { clearing = true }
                Text("导入和清理前先备份；原文件不变。导出不包含 API Key。清理背词记录、统计、收藏、移出列表和阅读，保留 AI 配置与学习偏好。")
                    .font(.caption).foregroundStyle(.secondary)
                Text("自动备份可在“文件 → 我的 iPhone → 墨书 → Moshu → Backups”中找到。").font(.caption).foregroundStyle(.secondary)
            }
            Section("关于") {
                Text("墨书 · 本地优先背单词").font(.headline)
                LabeledContent("版本", value: "1.0.0 · SwiftUI")
                Link("隐私政策", destination: URL(string: "https://gofenix.github.io/codeword/privacy/")!)
                Link("技术支持", destination: URL(string: "https://gofenix.github.io/codeword/support/")!)
                Link("数据与开源来源", destination: URL(string: "https://gofenix.github.io/codeword/support/")!)
                Button("查看随包许可证") { showingNotices = true }
            }
        }
        .paperScreen().navigationTitle("设置")
        .onAppear { baseURL = model.state.ai.baseURL; aiModel = model.state.ai.model }
        .onDisappear { request?.cancel() }
        .fileImporter(isPresented: $importing, allowedContentTypes: legacy ? [.folder] : [.json]) { result in
            do {
                let url = try result.get(), scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                plan = try legacy ? model.disk.prepareLegacyImport(from: url) : model.disk.prepareNativeImport(from: url)
            } catch { model.error = "未导入，当前数据未变。\(error.localizedDescription)" }
        }
        .fileExporter(isPresented: $exporting, document: backup, contentType: .json, defaultFilename: "moshu-backup-\(Codec.dayKey(Date()))") { result in
            switch result { case .success: model.notice = "备份已导出，不包含密钥。"; case .failure(let error): model.error = error.localizedDescription }
        }
        .sheet(item: $plan) { ImportConfirmation(plan: $0) }
        .sheet(isPresented: $showingNotices) { NoticesView() }
        .confirmationDialog("清理全部学习数据？", isPresented: $clearing) {
            Button("备份并清理", role: .destructive) { model.clearLearning() }
        } message: { Text("将清理背词记录、统计、收藏、移出词和阅读历史。AI 配置、当前词书和学习偏好会保留。") }
        .confirmationDialog("删除保存的 AI 配置和密钥？", isPresented: $deletingAI) {
            Button("删除", role: .destructive) {
                do { try Keychain.clear(); if model.commit({ $0.ai = AISettings() }) { model.keyStored = false; baseURL = model.state.ai.baseURL; aiModel = model.state.ai.model; key = ""; status = "密钥已删除。" } }
                catch { model.error = error.localizedDescription }
            }
        }
    }
    private func setting<T>(_ path: WritableKeyPath<UserState, T>) -> Binding<T> { Binding(get: { model.state[keyPath: path] }, set: { value in model.commit { $0[keyPath: path] = value } }) }
    private func preset(_ url: String, _ name: String) { baseURL = url; aiModel = name }
    private var config: AISettings {
        var s = AISettings(); s.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines); s.model = aiModel.trimmingCharacters(in: .whitespacesAndNewlines); return s
    }
    private func save() {
        do {
            let s = config
            _ = try ReadingClient.endpoint(s.baseURL, path: "models")
            guard !s.model.isEmpty else { throw MoshuError.message("请输入模型 ID。") }
            if !key.isEmpty { try Keychain.save(key.trimmingCharacters(in: .whitespacesAndNewlines), for: s.baseURL) }
            guard s.isLocal || Keychain.contains(for: s.baseURL) else { throw MoshuError.message("请填写此服务的 API Key。不同地址的密钥独立保存。") }
            if model.commit({ $0.ai = s }) { model.keyStored = Keychain.contains(for: s.baseURL); model.keyMask = Keychain.mask(for: s.baseURL); key = ""; status = "已保存。" }
        } catch { model.error = error.localizedDescription }
    }
    private func verify() {
        checking = true; status = ""
        let s = config, draft = key
        request = Task { @MainActor in
            defer { checking = false }
            do {
                let secret = draft.isEmpty ? try Keychain.load(for: s.baseURL) : draft
                try await model.readerClient.verify(settings: s, key: secret)
                try Task.checkCancellation(); status = "模型目录连接成功。"
            } catch is CancellationError { status = "已取消。" }
            catch { status = "模型目录连接失败，部分供应商不支持目录接口。\(error.localizedDescription)" }
        }
    }
}

struct ImportConfirmation: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: ImportPlan
    var body: some View {
        NavigationStack {
            List {
                Section("已先备份") { ForEach(plan.files, id: \.self) { Text($0).font(.caption) } }
                Section("将合并") {
                    LabeledContent("复习记录", value: "\(plan.incoming.reviews.count)")
                    LabeledContent("收藏", value: "\(plan.incoming.favorites.count)")
                    LabeledContent("阅读", value: "\(plan.incoming.articles.count)")
                    Text("保留较新的复习记录；统计取每日最大值；重复导入不累加。").font(.caption).foregroundStyle(.secondary)
                    Button("确认合并导入") { model.applyImport(plan); dismiss() }.buttonStyle(.borderedProminent)
                }
            }.paperScreen().navigationTitle("导入预览")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}

struct NoticesView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView { Text((try? Catalog.noticesURL.map { try String(contentsOf: $0, encoding: .utf8) }) ?? "词书来源：Qwerty Learner，GPL v3。完整许可证随源码与应用提供。").font(.footnote).textSelection(.enabled).padding() }
                .navigationTitle("开源说明").toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
