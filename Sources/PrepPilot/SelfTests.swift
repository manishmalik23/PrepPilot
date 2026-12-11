import Foundation

func runSelfTests() throws {
    func check(_ value: @autoclosure () -> Bool, _ description: String) throws {
        if !value() { throw AppFailure(message: description) }
        print("PASS: \(description)")
    }
    let image = Data([0x01, 0x02, 0x03])
    let body = try AIService.body(messages: [ChatMessage(role: "user", text: "Explain", image: image), ChatMessage(role: "assistant", text: "broken", failed: true)], model: "test/model", context: "A developer")
    let json = try JSONSerialization.jsonObject(with: body) as! [String: Any]
    let messages = json["messages"] as! [[String: Any]]
    try check(messages.count == 2, "Failed replies excluded from request history")
    try check((messages[0]["content"] as? String)?.contains("A developer") == true, "User context included in system message")
    let content = messages[1]["content"] as! [[String: Any]]
    try check((content[1]["image_url"] as? [String: String])?["url"] == "data:image/jpeg;base64,AQID", "Screenshot serialized as vision input")
    try check(json["stream"] as? Bool == true, "Streaming enabled")
    let text = try AIService.delta("data: {\"choices\":[{\"delta\":{\"content\":\"Hello 🌍\"}}]}")
    try check(text == "Hello 🌍", "Streaming parser preserves Unicode")
    let done = try AIService.delta("data: [DONE]")
    let comment = try AIService.delta(": keepalive")
    try check(done == nil && comment == nil, "Stream completion and keepalive handled")
    do { _ = try AIService.delta("data: {\"error\":{\"message\":\"No credits\"}}"); throw AppFailure(message: "Provider errors ignored") }
    catch let error as APIRequestFailure { try check(error.message == "No credits", "Streaming provider errors surfaced") }
    let interim = try TranscriptEvent.parse(Data(#"{"type":"Results","is_final":false,"speech_final":false,"channel":{"alternatives":[{"transcript":"How does"}]}}"#.utf8))
    try check(interim?.text == "How does" && interim?.final == false && interim?.end == false, "Deepgram interim transcript parsed")
    let final = try TranscriptEvent.parse(Data(#"{"type":"Results","is_final":true,"speech_final":true,"channel":{"alternatives":[{"transcript":"How does caching work?"}]}}"#.utf8))
    try check(final?.final == true && final?.end == true, "Deepgram silence boundary parsed")
    let end = try TranscriptEvent.parse(Data(#"{"type":"UtteranceEnd","last_word_end":7.2}"#.utf8))
    try check(end?.end == true, "Deepgram utterance end parsed")
    do { _ = try TranscriptEvent.parse(Data(#"{"type":"Error","description":"Bad token"}"#.utf8)); throw AppFailure(message: "Deepgram errors ignored") }
    catch let error as AppFailure { try check(error.message == "Bad token", "Deepgram authentication errors surfaced") }
    var buffer = TranscriptBuffer()
    let first = buffer.consume(TranscriptEvent(text: "How", final: false, end: false))
    try check(first.text == "How" && first.turn == nil, "Interim speech does not trigger automatic send")
    _ = buffer.consume(TranscriptEvent(text: "How does", final: true, end: false))
    let revision = buffer.consume(TranscriptEvent(text: "cashing", final: false, end: false))
    try check(revision.text == "How does cashing" && revision.turn == nil, "Finalized segments and interim text accumulate")
    let complete = buffer.consume(TranscriptEvent(text: "caching work?", final: true, end: true))
    try check(complete.turn == "How does caching work?", "Only final speech at silence boundary becomes a turn")
    let duplicate = buffer.consume(TranscriptEvent(text: "", final: false, end: true))
    try check(duplicate.turn == nil, "Duplicate utterance-end event does not send twice")
    let next = buffer.consume(TranscriptEvent(text: "Next question", final: true, end: true))
    try check(next.turn == "Next question", "New turn has no text from the previous question")

    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PrepPilot-test-" + UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = CredentialFileStore(directory: directory)
    let missing = try store.load()
    try check(missing.isEmpty, "First launch works before a credentials file exists")
    try store.save(["api-key": "test-openrouter", "deepgram-key": "test-deepgram"])
    let reopened = CredentialFileStore(directory: directory)
    let restored = try reopened.load()
    try check(restored["api-key"] == "test-openrouter" && restored["deepgram-key"] == "test-deepgram", "Both provider keys survive reopening the credential store")
    let fileAttributes = try FileManager.default.attributesOfItem(atPath: store.file.path)
    let directoryAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
    try check((fileAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600, "Saved credentials file has owner-only permissions")
    try check((directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700, "Credential directory has owner-only access")
    try reopened.save(["api-key": "replacement", "deepgram-key": ""])
    let changed = try CredentialFileStore(directory: directory).load()
    try check(changed["api-key"] == "replacement" && changed["deepgram-key"] == nil, "Changing and clearing provider keys persists")
    try Data("invalid-json".utf8).write(to: store.file)
    do { _ = try store.load(); throw AppFailure(message: "Corrupt credentials accepted") }
    catch is DecodingError { print("PASS: Invalid credential file surfaces a read error") }
    let catalogFixture = Data(#"{"data":[{"id":"google/gemini-test","name":"Gemini test","pricing":{"prompt":"0.0001","completion":"0.0002"},"architecture":{"input_modalities":["text","image"],"output_modalities":["text"]},"endpoints":["/api/v1/chat/completions"]},{"id":"deepseek/test:free","name":"DeepSeek Free","pricing":{"prompt":"0","completion":"0"},"architecture":{"input_modalities":["text"],"output_modalities":["text"]}},{"id":"other/request-priced","name":"Request priced","pricing":{"prompt":"0","completion":"0","request":"0.1"}},{"id":"other/embedding","name":"Embedding","architecture":{"output_modalities":["embeddings"]}},{"id":"anthropic/test:batch","name":"Batch only","endpoints":["/api/v1/batches"]}]}"#.utf8)
    let models = try ModelCatalog.decode(catalogFixture)
    try check(models.contains(where: { $0.id == "openrouter/free" && $0.isFree }), "Free router remains available in the dropdown")
    try check(!models.contains(where: { $0.id.contains("embedding") || $0.id.contains(":batch") }), "Embedding and batch-only entries are excluded from chat choices")
    try check(models.first(where: { $0.id == "deepseek/test:free" })?.isFree == true, "Zero-cost models are labeled Free")
    try check(models.first(where: { $0.id == "other/request-priced" })?.isFree == false, "Request-priced models are not incorrectly labeled Free")
    try check(models.first(where: { $0.id == "google/gemini-test" })?.supportsImages == true, "Screenshot capability comes from model metadata")
    try check(models.first(where: { $0.id == "deepseek/test:free" })?.supportsImages == false, "Text-only models do not claim screenshot support")
    try check(models.first(where: { $0.id == "google/gemini-test" })?.family == "Gemini", "Models are grouped into their provider families")

    let media = RouterModel(id: "other/audio-generation", name: "Audio", architecture: RouterModel.Architecture(input_modalities: ["text"], output_modalities: ["text", "audio"]))
    try check(!media.isChatModel, "Audio/image-generation models are kept out of interview chat choices")
    let imagePriced = RouterModel(id: "other/image-priced", name: "Image priced", pricing: RouterModel.Pricing(prompt: "0", completion: "0", image: "0.01"))
    try check(!imagePriced.isFree, "Models with screenshot input charges are not labeled Free")

}
