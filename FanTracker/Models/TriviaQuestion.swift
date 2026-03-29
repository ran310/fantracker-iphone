import Foundation

struct TriviaQuestion: Identifiable, Hashable {
    let id: UUID
    let prompt: String
    let choices: [String]
    let correctIndex: Int

    init(id: UUID = UUID(), prompt: String, choices: [String], correctIndex: Int) {
        self.id = id
        self.prompt = prompt
        self.choices = choices
        self.correctIndex = correctIndex
    }

    /// Randomizes option order so the correct answer is not always first (models often emit `correctIndex: 0`).
    func withShuffledChoices() -> TriviaQuestion {
        let n = choices.count
        guard n >= 2 else { return self }
        let order = Array(0..<n).shuffled()
        let newChoices = order.map { choices[$0] }
        guard let newCorrectIndex = order.firstIndex(of: correctIndex) else { return self }
        return TriviaQuestion(id: id, prompt: prompt, choices: newChoices, correctIndex: newCorrectIndex)
    }
}
