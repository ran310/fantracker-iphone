import SwiftUI

struct TeamTriviaSection: View {
    let team: FollowedTeam

    @State private var phase: Phase = .pickLength
    @State private var questionLength = 5
    @State private var questions: [TriviaQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedChoice: Int?
    @State private var correctSoFar = 0
    @State private var errorMessage: String?

    private enum Phase {
        case pickLength
        case loading
        case playing
        case finished
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch phase {
            case .pickLength:
                Text("Test your knowledge of \(team.name) with a short multiple-choice quiz.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Picker("Length", selection: $questionLength) {
                    Text("5 questions").tag(5)
                    Text("10 questions").tag(10)
                }
                .pickerStyle(.segmented)
                Button("Start quiz") {
                    Task { await startQuiz() }
                }
                .buttonStyle(.borderedProminent)

            case .loading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading questions…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

            case .playing:
                if currentIndex < questions.count {
                    let q = questions[currentIndex]
                    Text("Question \(currentIndex + 1) of \(questions.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(q.prompt)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 8) {
                        ForEach(Array(q.choices.enumerated()), id: \.offset) { idx, choice in
                            Button {
                                selectAnswer(for: q, choiceIndex: idx)
                            } label: {
                                HStack {
                                    Text(choice)
                                        .multilineTextAlignment(.leading)
                                        .foregroundStyle(.primary)
                                    Spacer(minLength: 0)
                                    if let selectedChoice {
                                        if idx == q.correctIndex {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(.green)
                                        } else if idx == selectedChoice {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.red)
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(optionBackground(q: q, index: idx))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(selectedChoice != nil)
                        }
                    }

                    if selectedChoice != nil {
                        Button(currentIndex + 1 < questions.count ? "Next question" : "See score") {
                            advance()
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 4)
                    }
                }

            case .finished:
                VStack(alignment: .leading, spacing: 8) {
                    Text("You scored \(correctSoFar) out of \(questions.count).")
                        .font(.title3.weight(.bold))
                    Text(scoreSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Play again") {
                        reset()
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 4)
                }
            }
        }
        .padding(.vertical, 4)
        .alert("Quiz couldn’t load", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onChange(of: team.id) { _, _ in
            reset()
        }
    }

    private var scoreSubtitle: String {
        guard !questions.isEmpty else { return "" }
        let p = Double(correctSoFar) / Double(questions.count)
        switch p {
        case 1.0: return "Perfect — nice work."
        case 0.8..<1.0: return "Strong fan energy."
        case 0.5..<0.8: return "Solid effort — keep following the team."
        default: return "Room to grow — that’s what replays are for."
        }
    }

    @ViewBuilder
    private func optionBackground(q: TriviaQuestion, index: Int) -> some View {
        if let selectedChoice {
            if index == q.correctIndex {
                Color.green.opacity(0.18)
            } else if index == selectedChoice {
                Color.red.opacity(0.12)
            } else {
                Color.secondary.opacity(0.08)
            }
        } else {
            Color.secondary.opacity(0.08)
        }
    }

    private func startQuiz() async {
        phase = .loading
        errorMessage = nil
        do {
            let built = try await TeamTriviaLoader.buildQuiz(team: team, questionCount: questionLength)
            questions = built
            currentIndex = 0
            selectedChoice = nil
            correctSoFar = 0
            phase = .playing
        } catch {
            errorMessage = error.localizedDescription
            phase = .pickLength
        }
    }

    private func selectAnswer(for q: TriviaQuestion, choiceIndex: Int) {
        guard selectedChoice == nil else { return }
        selectedChoice = choiceIndex
        if choiceIndex == q.correctIndex {
            correctSoFar += 1
        }
    }

    private func advance() {
        selectedChoice = nil
        if currentIndex + 1 < questions.count {
            currentIndex += 1
        } else {
            phase = .finished
        }
    }

    private func reset() {
        phase = .pickLength
        questions = []
        currentIndex = 0
        selectedChoice = nil
        correctSoFar = 0
    }
}
