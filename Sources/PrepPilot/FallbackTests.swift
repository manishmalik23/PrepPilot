import Foundation

@MainActor
func runFallbackTests() async throws {
    func check(_ value: @autoclosure () -> Bool, _ description: String) throws {
        guard value() else { throw AppFailure(message: description) }
        print("PASS: \(description)")
    }
    let original = "test/paid"
    let credit = APIRequestFailure(status: 402, message: "Insufficient credits")
    var attempts: [String] = []
    var output = ""
    var notices = 0
    let used = try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in notices += 1; output = "" }, onDelta: { output += $0 }, attempt: { model, receive in
        attempts.append(model)
        if model == original { receive("Partial paid answer"); throw credit }
        receive("Fresh free answer")
    })
    try check(attempts == [original, "openrouter/free"] && used == "openrouter/free", "Credit exhaustion retries exactly once using only the free router")
    try check(output == "Fresh free answer" && notices == 1, "Fallback clears partial paid output before streaming its replacement")

    attempts = []
    _ = try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in notices += 1 }, onDelta: { _ in }, attempt: { model, receive in attempts.append(model); receive("Success") })
    try check(attempts == [original] && notices == 1, "Successful requests do not trigger fallback")

    attempts = []
    do {
        _ = try await FreeFallback.stream(primary: original, enabled: false, onFallback: { _ in }, onDelta: { _ in }, attempt: { model, _ in attempts.append(model); throw credit })
        throw AppFailure(message: "Disabled fallback unexpectedly succeeded")
    } catch is APIRequestFailure { }
    try check(attempts == [original], "Disabled fallback never retries")

    let eligibleCodes = [402, 404, 408, 429, 500, 502, 503, 504]
    try check(eligibleCodes.allSatisfy { FreeFallback.eligible(APIRequestFailure(status: $0, message: "test"), model: original, enabled: true) }, "Credit, missing-model, timeout, rate-limit, and provider errors allow fallback")
    try check([400, 401, 403, 422].allSatisfy { !FreeFallback.eligible(APIRequestFailure(status: $0, message: "test"), model: original, enabled: true) }, "Invalid requests, authentication failures, and permission errors are not retried")
    try check(!FreeFallback.eligible(APIRequestFailure(status: 502, message: "Policy refusal", blocked: true), model: original, enabled: true), "Content-policy failures never trigger a model fallback")
    try check(!FreeFallback.eligible(credit, model: "openrouter/free", enabled: true), "An already-selected free router is not retried recursively")
    try check(FreeFallback.eligible(URLError(.timedOut), model: original, enabled: true) && !FreeFallback.eligible(URLError(.notConnectedToInternet), model: original, enabled: true), "Transport timeouts may retry; offline errors stop")

    attempts = []
    do {
        _ = try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in }, onDelta: { _ in }, attempt: { model, _ in
            attempts.append(model)
            if model == original { throw credit }
            throw APIRequestFailure(status: 429, message: "Free quota exhausted")
        })
        throw AppFailure(message: "Fallback failure unexpectedly succeeded")
    } catch let error as FreeFallbackFailure {
        try check(error.localizedDescription.contains("Free quota exhausted"), "A failed free retry surfaces an understandable error")
    }
    try check(attempts == [original, "openrouter/free"], "Free-tier failure stops after two attempts without looping")

    attempts = []
    do {
        _ = try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in }, onDelta: { _ in }, attempt: { model, _ in attempts.append(model); throw CancellationError() })
        throw AppFailure(message: "Cancellation unexpectedly succeeded")
    } catch is CancellationError { }
    try check(attempts == [original], "Canceling the primary attempt prevents fallback")

    attempts = []
    let running = Task { @MainActor in
        try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in }, onDelta: { _ in }, attempt: { model, _ in
            attempts.append(model)
            if model == original { throw credit }
            try await Task.sleep(for: .seconds(30))
        })
    }
    while attempts.count < 2 { await Task.yield() }
    running.cancel()
    do { _ = try await running.value; throw AppFailure(message: "Active fallback ignored cancellation") }
    catch is CancellationError { }
    try check(attempts == [original, "openrouter/free"], "Stop cancels an active free retry without another attempt")

    let history = [ChatMessage(role: "user", text: "Explain this", image: Data([1, 2, 3]))]
    var payloads: [[String: Any]] = []
    _ = try await FreeFallback.stream(primary: original, enabled: true, onFallback: { _ in }, onDelta: { _ in }, attempt: { model, receive in
        let body = try AIService.body(messages: history, model: model, context: "Candidate context", mode: "Coding", style: "Coaching feedback")
        payloads.append(try JSONSerialization.jsonObject(with: body) as! [String: Any])
        if model == original { throw credit }
        receive("Result")
    })
    let first = payloads[0]["messages"] as! NSArray
    let second = payloads[1]["messages"] as! NSArray
    try check(first == second && payloads.count == 2, "Fallback preserves the same history, screenshot, background, mode, and style")
    let denied = APIRequestFailure.decode(["error": ["code": "403", "message": "Denied"]], status: 0)
    try check(denied.status == 403 && !FreeFallback.eligible(denied, model: original, enabled: true), "String-valued streaming error codes retain authentication/permission semantics")
    // Exercise the real view-model task and queue using fake credentials and a
    // mock transport. No provider requests, saved-key reads, or preference writes.
    var requests: [ChatRequest] = []
    let queued = AppModel(readAPIKey: { "fake-test-key" }, streamAttempt: { request, receive in
        requests.append(request)
        if request.model == original { receive("Discard this partial"); throw credit }
        receive("Free response")
    })
    queued.model = original
    queued.autoFreeFallback = true
    queued.autoSend = true
    queued.context = "Test background"
    queued.draft = "First question"
    queued.queuedTurns = ["Second question"]
    queued.send()
    for _ in 0..<10_000 { if !queued.busy { break }; await Task.yield() }
    try check(!queued.busy && queued.queuedTurns.isEmpty && requests.map(\.model) == [original, "openrouter/free", "openrouter/free"], "Queued meeting questions continue on free tier after credit exhaustion")
    try check(queued.messages.filter { $0.role == "user" }.count == 2 && queued.messages.filter { $0.role == "assistant" }.count == 2, "Retry creates no duplicate user or assistant messages")
    try check(queued.messages.filter { $0.role == "assistant" }.allSatisfy { $0.text == "Free response" } && queued.messages.contains { $0.usedFreeFallback }, "Real chat state replaces partial text and labels the fallback answer")

    let failedQueue = AppModel(readAPIKey: { "fake-test-key" }, streamAttempt: { request, _ in
        throw APIRequestFailure(status: request.model == original ? 402 : 429, message: "Mock failure")
    })
    failedQueue.model = original
    failedQueue.autoFreeFallback = true
    failedQueue.autoSend = true
    failedQueue.draft = "Active question"
    failedQueue.queuedTurns = ["Keep one", "Keep two"]
    failedQueue.send()
    for _ in 0..<10_000 { if !failedQueue.busy { break }; await Task.yield() }
    try check(!failedQueue.busy && failedQueue.queuedTurns == ["Keep one", "Keep two"] && !failedQueue.autoSend && failedQueue.error != nil, "Failed free retry pauses automatic sending without dropping queued questions")

    var cancelAttempts = 0
    let cancelledQueue = AppModel(readAPIKey: { "fake-test-key" }, streamAttempt: { _, _ in
        cancelAttempts += 1
        try await Task.sleep(for: .seconds(30))
    })
    cancelledQueue.model = original
    cancelledQueue.autoFreeFallback = true
    cancelledQueue.autoSend = true
    cancelledQueue.draft = "Cancel this"
    cancelledQueue.queuedTurns = ["Retain later"]
    cancelledQueue.send()
    for _ in 0..<10_000 { if cancelAttempts > 0 { break }; await Task.yield() }
    cancelledQueue.cancel()
    for _ in 0..<10_000 { if !cancelledQueue.busy { break }; await Task.yield() }
    try check(!cancelledQueue.busy && cancelAttempts == 1 && cancelledQueue.queuedTurns == ["Retain later"] && !cancelledQueue.autoSend, "Stopping a chat task cancels the request and preserves its pending queue")

    var mixedRequests: [ChatRequest] = []
    let mixed = AppModel(readAPIKey: { "fake-test-key" }, streamAttempt: { request, receive in
        mixedRequests.append(request)
        await Task.yield()
        receive("Test response")
    })
    mixed.model = "openrouter/free"
    mixed.autoSend = false
    mixed.draft = "My typed question"
    mixed.listener.onText?("Someone is still speaking")
    try check(mixed.draft == "My typed question" && mixed.liveTranscript == "Someone is still speaking", "Live meeting transcription never overwrites a typed draft")
    mixed.listener.onTurn?("Finished spoken question")
    try check(mixed.draft == "My typed question" && mixed.capturedSpeech == "Finished spoken question" && mixed.liveTranscript.isEmpty, "With auto-send off, completed speech is captured separately")
    mixed.send()
    for _ in 0..<10_000 { if !mixed.busy { break }; await Task.yield() }
    try check(mixedRequests.count == 1 && mixedRequests[0].messages.last?.text == "My typed question" && mixed.capturedSpeech == "Finished spoken question", "Manual sending does not send or discard the separate meeting transcript")
    mixed.draft = "Another typed draft"
    mixed.autoSend = true
    mixed.listener.onTurn?("Automatically sent speech")
    for _ in 0..<10_000 { if !mixed.busy { break }; await Task.yield() }
    try check(mixedRequests.count == 2 && mixedRequests[1].messages.last?.text == "Automatically sent speech" && mixed.draft == "Another typed draft", "Auto-sent speech preserves an in-progress typed draft")
    mixed.addSpeechToDraft()
    try check(mixed.draft == "Another typed draft\nFinished spoken question" && mixed.capturedSpeech.isEmpty, "Captured speech can be added explicitly without stopping listening")

}
