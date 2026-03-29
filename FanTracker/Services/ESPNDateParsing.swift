import Foundation

/// ESPN often uses ISO-8601 instants without seconds (e.g. `2026-03-24T02:00Z`). `ISO8601DateFormatter`'s
/// `.withInternetDateTime` expects `HH:mm:ss` and returns `nil` for those strings, which dropped every game.
enum ESPNDateParsing {
    static func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: trimmed) { return d }

        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: trimmed) { return d }

        let posix = DateFormatter()
        posix.locale = Locale(identifier: "en_US_POSIX")
        posix.timeZone = TimeZone(secondsFromGMT: 0)

        let patterns = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm'Z'"
        ]
        for pattern in patterns {
            posix.dateFormat = pattern
            if let d = posix.date(from: trimmed) { return d }
        }

        return nil
    }
}
