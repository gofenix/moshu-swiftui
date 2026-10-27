import SwiftUI
import MoshuCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.openURL) private var openURL
    @State private var clearing = false
    var body: some View {
        TabPage(title: "设置") {
            SectionLabel("偏好设置")
            Text(verbatim: "只保留会影响学习体验的配置").font(Theme.paperFont(14, weight: .medium)).tracking(0.25).foregroundStyle(Theme.muted).frame(minHeight: 20, alignment: .leading).padding(.top, 12)
            SectionLabel("高级题型").padding(.top, 20)
            PaperCard(padding: 0) {
                VStack(spacing: 8) {
                    settingToggle("手动拼写", "输入完整英文单词", "keyboard_rounded", \.preferences.spellingEnabled, "spelling-toggle")
                    Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16)
                    settingToggle("听音选择", "听发音后选择正确释义", "hearing_rounded", \.preferences.listeningEnabled, "listening-toggle")
                }
            }.padding(.top, 8)
            SectionLabel("AI").padding(.top, 20)
            PaperCard(padding: 0) {
                Button { navigation.path.append(.aiSettings) } label: {
                    SettingsRow(icon: "bolt_rounded", title: "AI 阅读配置", subtitle: model.aiConfigured ? "\(model.state.ai.model) · \(model.keyMask)" : "需要自备模型 API Key，费用由服务商收取") {
                        HStack(spacing: 8) { Text(verbatim: model.aiConfigured ? "已连接" : "未配置").font(Theme.paperFont(12, weight: .semibold)).foregroundStyle(model.aiConfigured ? Theme.success : Theme.subtle); MIcon(name: "chevron_right_rounded", size: 20).foregroundStyle(Theme.subtle) }
                    }
                }.buttonStyle(ReplicaPressStyle())
            }.padding(.top, 8)
            SectionLabel("数据").padding(.top, 20)
            PaperCard(padding: 0) {
                VStack(spacing: 8) {
                    SettingsRow(icon: "folder_outlined", title: "本地数据", subtitle: "学习记录仅保存在此设备") { EmptyView() }
                    Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16)
                    Button { clearing = true } label: { SettingsRow(icon: "delete_outline_rounded", title: "清理学习数据", subtitle: "保留 AI 配置、当前词书和学习偏好", color: Theme.danger, destructive: true) { EmptyView() } }.buttonStyle(ReplicaPressStyle()).accessibilityIdentifier("clear-learning-data")
                }
            }.padding(.top, 8)
            SectionLabel("关于").padding(.top, 20)
            PaperCard(padding: 0) {
                VStack(spacing: 8) {
                    external("privacy_tip_outlined", "隐私政策", "了解数据处理和删除方式", "https://gofenix.github.io/codeword/privacy/")
                    Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16)
                    external("support_agent_rounded", "技术支持", "问题反馈与联系方式", "https://gofenix.github.io/codeword/support/")
                    Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16)
                    external("source_outlined", "数据与开源来源", "查看词书和开源组件说明", "https://gofenix.github.io/codeword/support/")
                }
            }.padding(.top, 8)
            VStack(spacing: 4) {
                Text(verbatim: "墨书 · 本地优先背单词").font(Theme.paperFont(12, weight: .medium))
                Text(verbatim: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.30")").font(Theme.paperFont(11, weight: .medium))
            }.foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(.top, 48)
        }.alert("清理学习数据", isPresented: $clearing) {
            Button("取消", role: .cancel) {}
            Button("清理", role: .destructive) { model.clearLearning() }
        } message: { Text(verbatim: "将清空背词记录、统计、收藏、已移除词和阅读历史。AI 配置、当前词书和学习偏好会保留。") }
    }
    private func settingToggle(_ title: String, _ subtitle: String, _ icon: String, _ key: WritableKeyPath<UserState, Bool>, _ id: String) -> some View {
        SettingsRow(icon: icon, title: title, subtitle: subtitle) {
            ReplicaSwitch(title: title, value: Binding(get: { model.state[keyPath: key] }, set: { value in model.commit { $0[keyPath: key] = value } }), identifier: id)
        }.contentShape(Rectangle()).onTapGesture { model.commit { $0[keyPath: key].toggle() } }
    }
    private func external(_ icon: String, _ title: String, _ subtitle: String, _ url: String) -> some View {
        Button { openURL(URL(string: url)!) } label: { SettingsRow(icon: icon, title: title, subtitle: subtitle) { MIcon(name: "chevron_right_rounded", size: 20).foregroundStyle(Theme.subtle) } }.buttonStyle(ReplicaPressStyle())
    }
}

struct SettingsRow<Trailing: View>: View {
    let icon: String
    let title: String
    let subtitle: String
    var color: Color = Theme.primary
    var destructive = false
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 16) {
            MIcon(name: icon).foregroundStyle(destructive ? Theme.danger : Theme.ink).frame(width: 40, height: 40).background(color.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(Theme.paperFont(16, weight: .semibold)).foregroundStyle(destructive ? Theme.danger : Theme.ink).tracking(0.25).frame(minHeight: 23, alignment: .leading)
                Text(verbatim: subtitle).font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted).tracking(0.25).lineSpacing(5).lineLimit(2).multilineTextAlignment(.leading).frame(minHeight: 17, alignment: .leading)
            }.frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }.padding(16).contentShape(Rectangle())
    }
}

struct AIProvider: Identifiable {
    let name: String, url: String, model: String, icon: String
    var id: String { name }
    var local: Bool { name == "Ollama（本地）" }
    static let all: [AIProvider] = [
        .init(name: "MiniMax", url: "https://api.minimaxi.com/anthropic", model: "MiniMax-M2.7", icon: "graphic_eq_rounded"),
        .init(name: "OpenAI", url: "https://api.openai.com/v1", model: "gpt-5-mini", icon: "hub_outlined"),
        .init(name: "OpenRouter", url: "https://openrouter.ai/api/v1", model: "openrouter/auto", icon: "alt_route_rounded"),
        .init(name: "DeepSeek", url: "https://api.deepseek.com/v1", model: "deepseek-v4-flash", icon: "water_rounded"),
        .init(name: "智谱 BigModel", url: "https://open.bigmodel.cn/api/paas/v4", model: "glm-4.6", icon: "auto_awesome_outlined"),
        .init(name: "月之暗面 Moonshot", url: "https://api.moonshot.cn/v1", model: "kimi-k2.5", icon: "nightlight_outlined"),
        .init(name: "Ollama（本地）", url: "http://localhost:11434/v1", model: "llama3.2", icon: "lan_outlined"),
        .init(name: "自定义", url: "", model: "", icon: "code_rounded")
    ]
    static func matching(_ url: String) -> AIProvider { all.first { !$0.url.isEmpty && $0.url.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() == url.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased() } ?? all.last! }
}

struct AISettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppNavigation.self) private var navigation
    @State private var baseURL = ""
    @State private var aiModel = ""
    @State private var key = ""
    @State private var provider = AIProvider.all[0]
    @State private var advanced = false
    @State private var obscure = true
    @State private var originalKey = ""
    @State private var keyError: String?
    @State private var modelError: String?
    @State private var endpointError: String?
    @State private var providers = false
    @State private var clearing = false
    @State private var discarding = false
    @State private var checking = false
    @State private var message: String?
    @State private var request: Task<Void, Never>?
    @State private var loaded = false
    private var dirty: Bool { baseURL != model.state.ai.baseURL || aiModel != model.state.ai.model || key != originalKey }
    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: "AI 阅读", leading: "arrow_back_ios_new_rounded") { if dirty { discarding = true } else if !checking { navigation.back() } }
                .overlay(alignment: .trailing) { if model.aiConfigured { Menu { Button("清空配置", role: .destructive) { clearing = true } } label: { MIcon(name: "more_vert_rounded").foregroundStyle(Theme.primary).frame(width: 48, height: 48) }.accessibilityLabel("更多") } }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if model.aiConfigured {
                        HStack(spacing: 8) { MIcon(name: dirty ? "info_outline_rounded" : "check_circle_outline", size: 20); Text(verbatim: dirty ? "更改尚未生效" : "已连接到 \(AIProvider.matching(model.state.ai.baseURL).name)").font(.system(size: 14, weight: .semibold)) }.foregroundStyle(dirty ? Theme.warning : Theme.success).padding(.bottom, 24)
                    }
                    fieldLabel("服务商")
                    Button { providers = true } label: {
                        HStack(spacing: 12) { MIcon(name: provider.icon, size: 22).foregroundStyle(Theme.primary); Text(verbatim: provider.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink); Spacer(); MIcon(name: "expand_more_rounded").foregroundStyle(Theme.muted) }.padding(16).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.divider, lineWidth: 1))
                    }.buttonStyle(.plain).padding(.top, 8).accessibilityIdentifier("ai-provider-selector")
                    if !provider.local {
                        fieldLabel("API Key").padding(.top, 24)
                        HStack {
                            Group { if obscure { SecureField("输入你的 \(provider.name) API Key", text: $key) } else { TextField("输入你的 \(provider.name) API Key", text: $key) } }.textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("ai-key")
                            Button { obscure.toggle() } label: { MIcon(name: obscure ? "visibility_outlined" : "visibility_off_outlined", size: 22).foregroundStyle(Theme.muted) }.accessibilityLabel(obscure ? "显示 API Key" : "隐藏 API Key")
                        }.modifier(ConfigFieldStyle()).padding(.top, 8)
                        if let keyError { fieldError(keyError) }
                        HStack(alignment: .top, spacing: 8) { MIcon(name: "lock_outline_rounded", size: 17); Text(verbatim: "API Key 加密保存在本机，仅用于向所选服务商发起请求。").font(.system(size: 12, weight: .medium)).lineSpacing(4) }.foregroundStyle(Theme.muted).padding(.top, 8)
                    } else { HStack(spacing: 8) { MIcon(name: "lan_outlined", size: 19); Text(verbatim: "Ollama 无需 API Key，仅支持本机 HTTP 地址。").font(.system(size: 13, weight: .medium)) }.foregroundStyle(Theme.muted).padding(.top, 24) }
                    fieldLabel("Model").padding(.top, 24)
                    HStack { TextField("输入模型名称", text: $aiModel).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityIdentifier("ai-model"); MIcon(name: "edit_outlined", size: 19).foregroundStyle(Theme.muted) }.modifier(ConfigFieldStyle()).padding(.top, 8)
                    if let modelError { fieldError(modelError) }
                    Button { withAnimation(.easeOut(duration: 0.24)) { advanced.toggle() } } label: {
                        HStack(spacing: 12) { MIcon(name: "settings_outlined", size: 21); VStack(alignment: .leading, spacing: 4) { Text(verbatim: "高级设置").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.ink); Text(verbatim: "Base URL").font(.system(size: 12, weight: .medium)) }; Spacer(); MIcon(name: advanced ? "expand_less_rounded" : "chevron_right_rounded") }.foregroundStyle(Theme.muted).padding(.vertical, 16).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.top, 32).accessibilityIdentifier("ai-advanced-toggle")
                    if advanced { TextField("https://api.example.com/v1", text: $baseURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().modifier(ConfigFieldStyle()).accessibilityIdentifier("ai-base-url"); if let endpointError { fieldError(endpointError) } }
                }.padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 32)
            }.scrollDismissesKeyboard(.interactively)
            FloatingBar {
                VStack(spacing: 12) {
                    if let message { HStack(alignment: .top, spacing: 8) { MIcon(name: "error_outline", size: 18); Text(verbatim: message).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading) }.foregroundStyle(Theme.danger) }
                    PrimaryButton(title: checking ? "正在验证" : "验证并保存", icon: checking ? nil : "verified_user_outlined", enabled: !checking) { verifyAndSave() }
                }
            }
        }.background(Color.clear)
            .onChange(of: key) { clearErrors() }.onChange(of: aiModel) { clearErrors() }
            .onChange(of: baseURL) { provider = AIProvider.matching(baseURL); clearErrors() }
            .onAppear {
            guard !loaded else { return }; loaded = true
            baseURL = model.state.ai.baseURL; aiModel = model.state.ai.model; provider = AIProvider.matching(baseURL); advanced = provider.name == "自定义"; key = model.keyStored ? (try? Keychain.load(for: baseURL)) ?? "" : ""; originalKey = key
        }.onDisappear { request?.cancel() }
            .sheet(isPresented: $providers) { providerSheet.presentationDetents([.fraction(0.4), .fraction(0.78), .fraction(0.95)]).presentationDragIndicator(.visible).presentationBackground(Theme.surface).presentationCornerRadius(16) }
            .alert("放弃未保存的更改？", isPresented: $discarding) { Button("继续编辑", role: .cancel) {}; Button("放弃更改", role: .destructive) { navigation.back() } } message: { Text(verbatim: "当前修改尚未验证和保存。") }
            .alert("清空 AI 配置？", isPresented: $clearing) { Button("取消", role: .cancel) {}; Button("清空", role: .destructive) { clear() } } message: { Text(verbatim: "将移除服务地址、API Key 和模型，本地学习数据不受影响。") }
    }
    private func clearErrors() { message = nil; keyError = nil; modelError = nil; endpointError = nil }
    private func fieldError(_ text: String) -> some View { Text(verbatim: text).font(.system(size: 12)).foregroundStyle(Theme.danger).padding(.top, 8).padding(.horizontal, 12) }
    private func fieldLabel(_ text: String) -> some View { Text(verbatim: text).font(.system(size: 15, weight: .bold)) }
    private var providerSheet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "选择服务商").font(.system(size: 20, weight: .bold)).padding(.horizontal, 24).padding(.top, 24)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(AIProvider.all) { item in
                        Button {
                            if item.id != provider.id { provider = item; baseURL = item.url; aiModel = item.model; key = ""; advanced = item.name == "自定义"; message = nil }
                            providers = false
                        } label: {
                            HStack(spacing: 16) { MIcon(name: item.icon).foregroundStyle(item.id == provider.id ? Theme.primary : Theme.muted); VStack(alignment: .leading, spacing: 4) { Text(verbatim: item.name).font(.system(size: 16, weight: .semibold)); Text(verbatim: item.name == "自定义" ? "填写任意 OpenAI 兼容端点" : item.model).font(.system(size: 14)).foregroundStyle(Theme.muted) }; Spacer(); if item.id == provider.id { MIcon(name: "check_circle").foregroundStyle(Theme.primary) } }.foregroundStyle(Theme.ink).padding(.horizontal, 24).padding(.vertical, 12)
                        }.buttonStyle(.plain).accessibilityLabel(item.name)
                    }
                }
            }
        }
    }
    private func verifyAndSave() {
        var config = AISettings(); config.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines); config.model = aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        keyError = !provider.local && key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "请输入 API Key" : nil
        modelError = config.model.isEmpty ? "请输入模型名称" : nil
        endpointError = nil
        do { _ = try ReadingClient.endpoint(config.baseURL, path: "models") }
        catch { advanced = true; endpointError = config.baseURL.isEmpty ? "请输入 Base URL" : "远程地址必须使用 HTTPS；HTTP 仅允许本机服务" }
        guard keyError == nil, modelError == nil, endpointError == nil else { return }
        checking = true; message = nil
        let draft = key
        request = Task { @MainActor in
            defer { checking = false }
            do {
                let secret = provider.local ? "ollama" : draft.isEmpty ? try Keychain.load(for: config.baseURL) : draft.trimmingCharacters(in: .whitespacesAndNewlines)
                try await model.readerClient.verify(settings: config, key: secret); try Task.checkCancellation()
                if !provider.local { try Keychain.save(secret, for: config.baseURL) }
                if model.commit({ $0.ai = config }) { model.keyStored = Keychain.contains(for: config.baseURL); model.keyMask = Keychain.mask(for: config.baseURL); key = ""; navigation.back() }
            } catch is CancellationError {} catch {
                let description = error.localizedDescription
                if description.contains("401") || description.contains("403") { keyError = "鉴权失败，请检查 API Key" }
                else if description.contains("404") { endpointError = "服务地址或模型不存在，请检查配置"; advanced = true }
                else if (error as? URLError)?.code == .timedOut { message = "连接超时，请检查网络或服务地址" }
                else { message = "网络连接失败，请检查网络后重试" }
            }
        }
    }
    private func clear() {
        do {
            try Keychain.clear()
            let config = AISettings()
            if model.commit({ $0.ai = config }) { model.keyStored = false; model.keyMask = ""; baseURL = config.baseURL; aiModel = config.model; key = ""; originalKey = ""; provider = AIProvider.matching(config.baseURL); advanced = false }
        } catch { message = "清空失败，原配置未改变" }
    }
}
private struct ConfigFieldStyle: ViewModifier {
    func body(content: Content) -> some View { content.font(.system(size: 15, design: .monospaced)).padding(16).background(Theme.surface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.divider, lineWidth: 1)) }
}

struct ReplicaSwitch: View {
    let title: String
    @Binding var value: Bool
    let identifier: String
    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { value.toggle() } } label: {
            Capsule().fill(value ? Theme.primary : Theme.color(0xE2E0DB, 0x484238)).frame(width: 51, height: 31)
                .overlay(alignment: value ? .trailing : .leading) { Circle().fill(.white).frame(width: 27, height: 27).shadow(color: .black.opacity(0.15), radius: 1, y: 1).padding(2) }
                .frame(width: 59, height: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityRepresentation { Toggle(title, isOn: $value).accessibilityIdentifier(identifier) }
    }
}
