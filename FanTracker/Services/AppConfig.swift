import Foundation

enum AppConfig {
    /// Optional override: set `GEMINI_MODEL_ID` in Info.plist (e.g. `gemini-2.5-flash`) if Google changes defaults.
    static var geminiModelIdPlistOverride: String? {
        let v = Bundle.main.object(forInfoDictionaryKey: "GEMINI_MODEL_ID") as? String
        let t = v?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t?.isEmpty == false) ? t : nil
    }

    /// Models to try in order for `generateContent`. Older Flash IDs often return 404 for **new** API keys (see Google’s deprecation notices).
    /// Docs: https://ai.google.dev/gemini-api/docs/models/gemini
    static let geminiModelFallbackChain: [String] = [
        "gemini-2.5-flash",
        "gemini-flash-latest",
        "gemini-2.5-flash-lite"
    ]

    static var geminiModelCandidates: [String] {
        if let o = geminiModelIdPlistOverride { return [o] }
        return geminiModelFallbackChain
    }

    /// Optional Google AI (Gemini) key from Info.plist for schedule/news fallback.
    static var googleAIKey: String? {
        let v = Bundle.main.object(forInfoDictionaryKey: "GOOGLE_AI_API_KEY") as? String
        let t = v?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t?.isEmpty == false) ? t : nil
    }

    /// If set, schedule requests go here first (e.g. local backend). Must return ESPN-shaped `events` JSON.
    static var customScheduleBaseURL: String? {
        let s = Bundle.main.object(forInfoDictionaryKey: "FANTRACKER_SCHEDULE_BASE_URL") as? String
        let t = s?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t?.isEmpty == false) ? t : nil
    }
}
