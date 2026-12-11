import Foundation

/// Matches whole turns, never deletes words from a meaningful question.
enum SpeechIgnore {
    static let defaults = [
        "hmm", "mhmm", "mm", "um", "uh", "ah", "er", "erm",
        "acha", "achha", "accha", "haan", "han", "haan ji", "ji",
        "ok", "okay", "okey", "yeah", "yep", "yup", "yes",
        "right", "alright", "all right", "sure", "fine", "cool",
        "got it", "gotcha", "i see", "understood", "noted", "makes sense",
        "sounds good", "fair enough", "correct", "exactly", "absolutely",
        "thanks", "thank you", "no problem"
    ]
    static func phrases(from text: String) -> [String] {
        var seen = Set<String>()
        return text.components(separatedBy: .newlines).compactMap { line in
            let phrase = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = tokens(phrase).joined(separator: " ")
            return !key.isEmpty && seen.insert(key).inserted ? phrase : nil
        }
    }
    private static func tokens(_ text: String) -> [String] {
        // Symbols/numbers stay intact so expressions such as “okay + 2” are not lost.
        let separators = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        return text.lowercased().components(separatedBy: separators).filter { !$0.isEmpty }.map { word in
            if word.range(of: "^(h+m+|m+h+m+|m{2,})$", options: .regularExpression) != nil { return "hmm" }
            if word.range(of: "^u+m+$", options: .regularExpression) != nil { return "um" }
            if word.range(of: "^u+h+$", options: .regularExpression) != nil { return "uh" }
            if word.range(of: "^a+h+$", options: .regularExpression) != nil { return "ah" }
            if word.range(of: "^o+k+(a+y+|e+y+)?$", options: .regularExpression) != nil { return "okay" }
            if word.range(of: "^a+(c+h+|c+ch+)a+$", options: .regularExpression) != nil { return "acha" }
            return word
        }
    }
    static func matches(_ text: String, phrases: [String]) -> Bool {
        let words = tokens(text)
        guard !words.isEmpty else { return true }
        let entries = phrases.map(tokens).filter { !$0.isEmpty }
        // Word segmentation lets “hmm, okay, got it” match several saved phrases.
        var reachable = Set([0])
        for start in words.indices where reachable.contains(start) {
            for phrase in entries where start + phrase.count <= words.count {
                let end = start + phrase.count
                if words[start..<end].elementsEqual(phrase) { reachable.insert(end) }
            }
        }
        return reachable.contains(words.count)
    }
}

struct SpeechIgnoreSettings {
    let store: UserDefaults
    var enabled: Bool { store.object(forKey: "speechIgnoreEnabled") as? Bool ?? true }
    var phrases: [String] { store.stringArray(forKey: "speechIgnorePhrases") ?? SpeechIgnore.defaults }
    func save(enabled: Bool, phrases: [String]) {
        store.set(enabled, forKey: "speechIgnoreEnabled")
        store.set(phrases, forKey: "speechIgnorePhrases")
    }
}
