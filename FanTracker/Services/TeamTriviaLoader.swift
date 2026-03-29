import Foundation
import OSLog

/// Unified console logs for trivia. In Xcode: **View → Debug Area → Activate Console**, filter by `TeamTrivia`.
private let triviaLog = Logger(subsystem: "FanTracker", category: "TeamTrivia")

/// Builds a multiple-choice quiz: **Google AI (Gemini) first** when `GOOGLE_AI_API_KEY` is set and the call succeeds;
/// **only otherwise** uses ESPN-backed offline questions.
enum TeamTriviaLoader {
    static func buildQuiz(team: FollowedTeam, questionCount: Int) async throws -> [TriviaQuestion] {
        guard questionCount == 5 || questionCount == 10 else {
            preconditionFailure("questionCount must be 5 or 10")
        }

        triviaLog.info("buildQuiz start team=\(team.name, privacy: .public) abbr=\(team.abbreviation, privacy: .public) league=\(team.league.rawValue, privacy: .public) count=\(questionCount, privacy: .public)")

        if let key = AppConfig.googleAIKey {
            triviaLog.info("GOOGLE_AI_API_KEY is present (length=\(key.count, privacy: .public) chars) — attempting Gemini request")
            do {
                let fromGoogle = try await GeminiTriviaGenerator.generate(team: team, count: questionCount, apiKey: key)
                if fromGoogle.count >= questionCount {
                    triviaLog.info("Gemini OK — using \(fromGoogle.count, privacy: .public) parsed questions (need \(questionCount, privacy: .public)); quiz source=Google")
                    return Array(fromGoogle.prefix(questionCount)).map { $0.withShuffledChoices() }
                }
                triviaLog.notice("Gemini returned only \(fromGoogle.count, privacy: .public) valid questions (need \(questionCount, privacy: .public)) — falling back to ESPN offline quiz")
            } catch {
                triviaLog.error("Gemini request failed: \(String(describing: error), privacy: .public) — falling back to ESPN offline quiz")
            }
        } else {
            triviaLog.notice("No GOOGLE_AI_API_KEY in bundled Info.plist (missing or empty after trim) — using ESPN offline quiz only")
        }

        triviaLog.info("Building offline (ESPN) quiz for \(team.name, privacy: .public)")
        let profile = try await ESPNClient.shared.fetchTeamProfile(league: team.league, teamId: team.espnTeamId)
        let leagueTeams = try await ESPNClient.shared.fetchTeams(league: team.league)
        let built = OfflineTeamTrivia.build(team: team, profile: profile, leagueTeams: leagueTeams, count: questionCount)
        triviaLog.info("Offline quiz ready: \(built.count, privacy: .public) questions; quiz source=ESPN/offline")
        return built.map { $0.withShuffledChoices() }
    }
}

// MARK: - Gemini

private enum GeminiTriviaGenerator {
    static func generate(team: FollowedTeam, count: Int, apiKey: String) async throws -> [TriviaQuestion] {
        triviaLog.info("Gemini: model candidates=\(AppConfig.geminiModelCandidates.joined(separator: ", "), privacy: .public) (key not logged)")

        // Prompt is intentionally explicit so every item is about THIS franchise, not generic league trivia.
        let prompt = """
        You are writing a fan trivia quiz about ONE professional sports team only.

        TEAM IDENTITY (use this exact franchise for every question — do not mix in other clubs):
        - Full name: \(team.name)
        - Abbreviation: \(team.abbreviation)
        - League: \(team.league.displayName)
        - Internal reference id (for your grounding only, do not echo in questions): ESPN team id \(team.espnTeamId)

        TASK: Write exactly \(count) multiple-choice questions. EVERY question must be specifically about \(team.name) — \
        their history, relocation/name changes, championships/finals appearances, retired numbers, famous players or coaches who played for THIS team, \
        home arena(s), franchise records, notable trades/drafts, rivalries involving \(team.name), or other facts a dedicated fan of \(team.abbreviation) would know.

        HARD RULES:
        - Do NOT ask generic \(team.league.displayName) rules (e.g. “how many quarters,” “how many games in a season,” trophy names) unless the fact is directly about \(team.name) (e.g. the year THEY won it).
        - Each question text should name \(team.name) or \(team.abbreviation) OR clearly refer to an event/person/place unique to this franchise so a reader knows it is about them.
        - Wrong answers must be plausible but clearly incorrect for \(team.name).
        - Vary topics across questions; do not repeat the same fact.

        OUTPUT: Return ONLY valid JSON (no markdown, no commentary). Schema:
        {"questions":[{"question":"string","choices":["A","B","C","D"],"correctIndex":0}]}
        Each question must have exactly 4 string choices. correctIndex must be 0, 1, 2, or 3 (index of the correct choice).
        """

        let body: [String: Any] = [
            "contents": [["parts": [["text": prompt]]]],
            "generationConfig": [
                "responseMimeType": "application/json"
            ]
        ]

        let data = try await GeminiHTTP.postGenerateContent(apiKey: apiKey, jsonBody: body, timeout: 60)
        triviaLog.info("Gemini: responseBytes=\(data.count, privacy: .public)")

        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let candidates = root?["candidates"] as? [[String: Any]]
        triviaLog.info("Gemini: candidates.count=\(candidates?.count ?? 0, privacy: .public)")

        if let promptFeedback = root?["promptFeedback"] {
            triviaLog.notice("Gemini: promptFeedback present=\(String(describing: promptFeedback), privacy: .public)")
        }

        let content = candidates?.first?["content"] as? [String: Any]
        let parts = content?["parts"] as? [[String: Any]]
        let text = parts?.first?["text"] as? String ?? ""
        triviaLog.info("Gemini: model text length=\(text.count, privacy: .public)")

        guard let tData = text.data(using: .utf8), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let snippet = String(data: data.prefix(800), encoding: .utf8) ?? ""
            triviaLog.error("Gemini: empty model text; raw response snippet=\(snippet, privacy: .public)")
            throw URLError(.badServerResponse)
        }

        let parsed = try JSONDecoder().decode(GeminiTriviaEnvelope.self, from: tData)
        let valid = parsed.questions.compactMap { row -> TriviaQuestion? in
            guard row.choices.count == 4 else { return nil }
            guard row.correctIndex >= 0, row.correctIndex < 4 else { return nil }
            let promptText = row.question.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !promptText.isEmpty else { return nil }
            return TriviaQuestion(prompt: promptText, choices: row.choices, correctIndex: row.correctIndex)
        }
        triviaLog.info("Gemini: decoded \(parsed.questions.count, privacy: .public) rows → \(valid.count, privacy: .public) valid MC questions")
        return valid
    }
}

private struct GeminiTriviaEnvelope: Decodable {
    let questions: [GeminiTriviaRow]
}

private struct GeminiTriviaRow: Decodable {
    let question: String
    let choices: [String]
    let correctIndex: Int
}

// MARK: - Offline (ESPN-grounded)

private enum OfflineTeamTrivia {
    static func build(
        team: FollowedTeam,
        profile: TeamProfileSnapshot,
        leagueTeams: [TeamSummary],
        count: Int
    ) -> [TriviaQuestion] {
        let others = leagueTeams.filter { $0.id != team.espnTeamId }
        var pool: [TriviaQuestion] = []

        if let q = abbreviationQuestion(profile: profile, others: others) { pool.append(q) }
        if let q = leagueQuestion(team: team) { pool.append(q) }
        if let q = nicknameQuestion(profile: profile, others: others) { pool.append(q) }
        if let q = locationQuestion(profile: profile, others: others) { pool.append(q) }
        if let q = standingQuestion(profile: profile) { pool.append(q) }
        if let q = recordQuestion(profile: profile) { pool.append(q) }
        pool.append(seasonGamesQuestion(league: team.league))
        pool.append(trophyQuestion(league: team.league))
        pool.append(periodsQuestion(league: team.league))
        pool.append(conferenceQuestion(league: team.league))

        let extra = genericLeagueQuestions(league: team.league)
        pool.append(contentsOf: extra)

        pool.shuffle()
        if pool.count >= count {
            return Array(pool.prefix(count))
        }

        while pool.count < count {
            pool.append(trophyQuestion(league: team.league))
            pool.shuffle()
        }
        return Array(pool.prefix(count))
    }

    private static func abbreviationQuestion(profile: TeamProfileSnapshot, others: [TeamSummary]) -> TriviaQuestion? {
        let decoys = others.map(\.abbreviation).filter { $0 != profile.abbreviation }.shuffled()
        guard decoys.count >= 3 else { return nil }
        let choices = ([profile.abbreviation] + Array(decoys.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(of: profile.abbreviation) else { return nil }
        return TriviaQuestion(
            prompt: "What is ESPN’s three-letter abbreviation for \(profile.displayName)?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func leagueQuestion(team: FollowedTeam) -> TriviaQuestion? {
        let all = League.allCases.map(\.displayName)
        let correct = team.league.displayName
        let decoys = all.filter { $0 != correct }.shuffled()
        guard decoys.count >= 3 else { return nil }
        let choices = ([correct] + Array(decoys.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(of: correct) else { return nil }
        return TriviaQuestion(
            prompt: "In which league does \(team.name) compete?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func nicknameQuestion(profile: TeamProfileSnapshot, others: [TeamSummary]) -> TriviaQuestion? {
        guard let nick = profile.shortDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), nick.count >= 2 else { return nil }
        let decoys = others.compactMap(\.nickname).filter { $0.caseInsensitiveCompare(nick) != .orderedSame }.shuffled()
        guard decoys.count >= 3 else { return nil }
        let choices = ([nick] + Array(decoys.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(where: { $0.caseInsensitiveCompare(nick) == .orderedSame }) else { return nil }
        return TriviaQuestion(
            prompt: "What short franchise name does ESPN use for \(profile.displayName)?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func locationQuestion(profile: TeamProfileSnapshot, others: [TeamSummary]) -> TriviaQuestion? {
        guard let loc = profile.location?.trimmingCharacters(in: .whitespacesAndNewlines), loc.count >= 2 else { return nil }
        let decoys = others.compactMap(\.location).filter { $0.caseInsensitiveCompare(loc) != .orderedSame }.shuffled()
        guard decoys.count >= 3 else { return nil }
        let choices = ([loc] + Array(decoys.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(where: { $0.caseInsensitiveCompare(loc) == .orderedSame }) else { return nil }
        return TriviaQuestion(
            prompt: "Which city or region is part of \(profile.displayName)’s ESPN franchise location label?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func standingQuestion(profile: TeamProfileSnapshot) -> TriviaQuestion? {
        guard let standing = profile.standingSummary?.trimmingCharacters(in: .whitespacesAndNewlines), standing.count > 3 else { return nil }
        let fake = [
            "1st in the Pacific Division",
            "Clinched #1 playoff seed",
            "Eliminated from playoff contention",
            "Tied for last place in the conference"
        ].filter { $0.caseInsensitiveCompare(standing) != .orderedSame }.shuffled()
        guard fake.count >= 3 else { return nil }
        let choices = ([standing] + Array(fake.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(of: standing) else { return nil }
        return TriviaQuestion(
            prompt: "Which line matches ESPN’s current standing summary for \(profile.displayName)?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func recordQuestion(profile: TeamProfileSnapshot) -> TriviaQuestion? {
        guard let rec = profile.overallRecordSummary?.trimmingCharacters(in: .whitespacesAndNewlines), rec.contains("-") else { return nil }
        let decoys = ["0-0", "10-72", "41-41", "72-10"].filter { $0 != rec }.shuffled()
        let choices = ([rec] + Array(decoys.prefix(3))).shuffled()
        guard let idx = choices.firstIndex(of: rec) else { return nil }
        return TriviaQuestion(
            prompt: "What is ESPN’s listed overall record (wins-losses) for \(profile.displayName) right now?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func seasonGamesQuestion(league: League) -> TriviaQuestion {
        let (correct, wrong) = seasonGamesFact(league)
        let decoys = wrong.shuffled()
        let choices = ([correct] + Array(decoys.prefix(3))).shuffled()
        let idx = choices.firstIndex(of: correct) ?? 0
        return TriviaQuestion(
            prompt: "About the \(league.displayName) regular season: which statement is most accurate?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func seasonGamesFact(_ league: League) -> (String, [String]) {
        switch league {
        case .nba:
            ("Teams typically play an 82-game regular season.", ["Teams play a 16-game regular season.", "Teams play a 162-game regular season.", "There is no fixed schedule length."])
        case .nfl:
            ("Teams typically play a 17-game regular season.", ["Teams play an 82-game regular season.", "Teams play a 162-game regular season.", "The regular season is 7 games long."])
        case .mlb:
            ("Teams typically play a 162-game regular season.", ["Teams play an 82-game regular season.", "Teams play a 17-game regular season.", "The regular season is 41 games long."])
        case .nhl:
            ("Teams typically play an 82-game regular season.", ["Teams play a 162-game regular season.", "Teams play a 17-game regular season.", "The regular season is 16 games long."])
        }
    }

    private static func trophyQuestion(league: League) -> TriviaQuestion {
        let (correct, wrong) = trophyFact(league)
        let decoys = wrong.shuffled()
        let choices = ([correct] + Array(decoys.prefix(3))).shuffled()
        let idx = choices.firstIndex(of: correct) ?? 0
        return TriviaQuestion(
            prompt: "Which trophy is most associated with winning the \(league.displayName) championship?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func trophyFact(_ league: League) -> (String, [String]) {
        switch league {
        case .nfl:
            ("Vince Lombardi Trophy", ["Larry O’Brien Trophy", "Stanley Cup", "Commissioner’s Trophy"])
        case .nba:
            ("Larry O’Brien Trophy", ["Vince Lombardi Trophy", "Stanley Cup", "Commissioner’s Trophy"])
        case .mlb:
            ("Commissioner’s Trophy", ["Vince Lombardi Trophy", "Larry O’Brien Trophy", "Stanley Cup"])
        case .nhl:
            ("Stanley Cup", ["Vince Lombardi Trophy", "Larry O’Brien Trophy", "Commissioner’s Trophy"])
        }
    }

    private static func periodsQuestion(league: League) -> TriviaQuestion {
        let (correct, wrong) = periodsFact(league)
        let decoys = wrong.shuffled()
        let choices = ([correct] + Array(decoys.prefix(3))).shuffled()
        let idx = choices.firstIndex(of: correct) ?? 0
        return TriviaQuestion(
            prompt: "Regulation gameplay structure: which description fits \(league.displayName) best?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func periodsFact(_ league: League) -> (String, [String]) {
        switch league {
        case .nba:
            ("Four 12-minute quarters", ["Three 20-minute periods", "Nine innings", "Two 30-minute halves"])
        case .nfl:
            ("Four 15-minute quarters", ["Three 20-minute periods", "Nine innings", "Three periods plus overtime"])
        case .mlb:
            ("Nine innings (extra innings if tied)", ["Four 12-minute quarters", "Three 20-minute periods", "Best-of-seven only"])
        case .nhl:
            ("Three 20-minute periods", ["Four 12-minute quarters", "Nine innings", "Two 45-minute halves"])
        }
    }

    private static func conferenceQuestion(league: League) -> TriviaQuestion {
        let (correct, wrong) = conferenceFact(league)
        let decoys = wrong.shuffled()
        let choices = ([correct] + Array(decoys.prefix(3))).shuffled()
        let idx = choices.firstIndex(of: correct) ?? 0
        return TriviaQuestion(
            prompt: "How is the \(league.displayName) commonly organized for standings and playoffs?",
            choices: choices,
            correctIndex: idx
        )
    }

    private static func conferenceFact(_ league: League) -> (String, [String]) {
        switch league {
        case .nba, .nhl:
            ("Eastern and Western Conferences", ["American and National Leagues only", "AFC and NFC only", "Single table, no conferences"])
        case .nfl:
            ("AFC and NFC conferences", ["Eastern and Western Conferences", "American and National Leagues", "AL and NL divisions"])
        case .mlb:
            ("American League and National League", ["AFC and NFC conferences", "Eastern and Western Conferences", "Eastern Conference only"])
        }
    }

    private static func genericLeagueQuestions(league: League) -> [TriviaQuestion] {
        [
            trophyQuestion(league: league),
            seasonGamesQuestion(league: league),
            periodsQuestion(league: league)
        ]
    }
}
