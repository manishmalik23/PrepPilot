import Foundation
import SwiftUI

struct RouterModel: Codable, Identifiable {
    struct Pricing: Codable { var prompt: String?; var completion: String?; var request: String?; var image: String? }
    struct Architecture: Codable {
        var input_modalities: [String]?
        var output_modalities: [String]?
    }
    var id: String
    var name: String
    var pricing: Pricing?
    var architecture: Architecture?
    var endpoints: [String]?
    var isFree: Bool {
        if id == "openrouter/free" { return true }
        guard let promptText = pricing?.prompt, let completionText = pricing?.completion,
              let prompt = Double(promptText), let completion = Double(completionText), prompt == 0, completion == 0 else { return false }
        for extra in [pricing?.request, pricing?.image].compactMap({ $0 }) {
            guard Double(extra) == 0 else { return false }
        }
        return true
    }
    var supportsImages: Bool { id == "openrouter/free" || architecture?.input_modalities?.contains("image") == true }
    var isChatModel: Bool {
        if let output = architecture?.output_modalities {
            guard output.contains("text"), output.allSatisfy({ $0 == "text" }) else { return false }
        }
        if let endpoints, !endpoints.contains("/api/v1/chat/completions") { return false }
        return !id.contains(":batch") && !id.contains("embed")
    }
    var family: String {
        if id.hasPrefix("google/gemini") { return "Gemini" }
        if id.hasPrefix("anthropic/claude") { return "Claude" }
        if id.hasPrefix("deepseek/") { return "DeepSeek" }
        if id.hasPrefix("openai/") { return "OpenAI" }
        return "Other providers"
    }
    var menuLabel: String { "\(name) · \(isFree ? "Free" : "Paid / credits")\(supportsImages ? " · Vision" : "")" }
    static let freeRouter = RouterModel(id: "openrouter/free", name: "Free models — automatic selection", pricing: Pricing(prompt: "0", completion: "0"))
}

@MainActor
final class ModelCatalog: ObservableObject {
    struct Response: Codable { let data: [RouterModel] }
    @Published private(set) var models: [RouterModel] = [.freeRouter]
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var updated: Date?
    private let cache: URL
    init() {
        cache = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("local.preppilot.desktop/models-cache.json")
        if let data = try? Data(contentsOf: cache), let saved = try? Self.decode(data) { models = saved }
    }
    nonisolated static func decode(_ data: Data) throws -> [RouterModel] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let chat = response.data.filter(\.isChatModel)
        guard !chat.isEmpty else { throw AppFailure(message: "OpenRouter returned no chat models.") }
        var unique: [String: RouterModel] = [:]
        for model in chat where model.id != "openrouter/free" { unique[model.id] = model }
        unique[RouterModel.freeRouter.id] = .freeRouter
        return unique.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    func model(_ id: String) -> RouterModel? { models.first { $0.id == id } }
    func refresh(force: Bool = false) async {
        guard !loading else { return }
        if !force, let updated, Date().timeIntervalSince(updated) < 3600 { return }
        loading = true; error = nil
        defer { loading = false }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            var request = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/models")!)
            request.timeoutInterval = 25
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw AppFailure(message: "Could not refresh OpenRouter's model list.") }
            let fetched = try Self.decode(data)
            models = fetched; updated = Date()
            // Cache only public model metadata. This request never uses API keys.
            try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try? data.write(to: cache, options: .atomic)
        } catch is CancellationError {
        } catch { self.error = "Model list could not refresh. Showing saved choices and the free router. \(error.localizedDescription)" }
    }
}

private typealias SelectorState<Value> = SwiftUI.State<Value>

struct ModelSelector: View {
    @ObservedObject var catalog: ModelCatalog
    @Binding var selection: String
    var compact = false
    @SelectorState private var search = ""
    private let families = ["Gemini", "Claude", "DeepSeek", "OpenAI", "Other providers"]
    private var filtered: [RouterModel] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return catalog.models.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !compact { TextField("Search Gemini, Claude, DeepSeek, or a model name", text: $search).textFieldStyle(.roundedBorder) }
            HStack {
                Menu {
                    if catalog.model(selection) == nil, !selection.isEmpty {
                        Button { } label: { Label("\(selection) · Saved / custom", systemImage: "checkmark") }
                        Divider()
                    }
                    Menu("Free tier") {
                        ForEach(filtered.filter(\.isFree)) { choice($0) }
                        if filtered.allSatisfy({ !$0.isFree }) { Text("No free models match this search") }
                    }
                    ForEach(families, id: \.self) { family in
                        let choices = filtered.filter { $0.family == family }
                        if !choices.isEmpty {
                            Menu(family) { ForEach(choices) { choice($0) } }
                        }
                    }
                    if filtered.isEmpty { Text("No matching models") }
                } label: {
                    HStack {
                        Image(systemName: "cpu")
                        Text(catalog.model(selection)?.menuLabel ?? (selection.isEmpty ? "Select model" : selection + " · Saved / custom"))
                            .lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                    }.font(.system(size: compact ? 11 : 12))
                }.menuStyle(.borderedButton).accessibilityLabel("AI model")
                Button { Task { await catalog.refresh(force: true) } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(catalog.loading).help("Refresh available models")
                if catalog.loading { ProgressView().controlSize(.mini) }
            }
            if !compact {
                if let current = catalog.model(selection) {
                    Text(current.isFree ? "Free tier: no model token charge. An OpenRouter key is still required; usage limits and availability apply. Deepgram is billed separately." : "Paid / credits: OpenRouter charges for this model. Prices depend on the selected model and provider.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(current.supportsImages ? "Supports screenshot input." : "Text only — choose a Vision model for screenshot conversations.").font(.caption).foregroundStyle(.secondary)
                }
                if let error = catalog.error { Text(error).font(.caption).foregroundStyle(.orange) }
                DisclosureGroup("Custom model ID") { TextField("provider/model-id", text: $selection).textFieldStyle(.roundedBorder) }
                    .font(.caption)
            }
        }.task { await catalog.refresh() }
    }
    private func choice(_ model: RouterModel) -> some View {
        Button { selection = model.id } label: {
            if model.id == selection { Label(model.menuLabel, systemImage: "checkmark") }
            else { Text(model.menuLabel) }
        }
    }
}
