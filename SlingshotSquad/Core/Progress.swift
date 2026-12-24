import Foundation
import Observation

/// Remembers which levels you have finished and how well. Finishing one opens the next.
@MainActor @Observable
final class Progress {
    enum Game: String { case wick, siege }
    struct Best: Codable, Equatable { var marks: Int, seconds: Int? } // marks are embers or stars, up to 3
    static let shared = Progress(.standard)
    private var table: [String: Best]
    @ObservationIgnored private let store: UserDefaults?
    private static let key = "levelResults"

    /// Pass nil to keep nothing after the app closes, as the tests do.
    init(_ store: UserDefaults?) { self.store = store; table = store?.data(forKey: Progress.key).flatMap { try? JSONDecoder().decode([String: Best].self, from: $0) } ?? [:] }

    func best(_ g: Game, _ level: Int) -> Best? { table["\(g.rawValue)\(level)"] }
    func isOpen(_ g: Game, _ level: Int) -> Bool { level == 0 || best(g, level - 1) != nil || best(g, level) != nil }
    func marks(_ g: Game, of count: Int) -> Int { (0..<count).reduce(0) { $0 + (best(g, $1)?.marks ?? 0) } }
    /// The level to offer first: the earliest one not finished yet.
    func upNext(_ g: Game, of count: Int) -> Int { (0..<count).first { best(g, $0) == nil } ?? count - 1 }

    func finished(_ g: Game, _ level: Int, marks: Int, seconds: Int? = nil) {
        let old = best(g, level); let quickest = [old?.seconds, seconds].compactMap { $0 }.min()
        table["\(g.rawValue)\(level)"] = Best(marks: max(old?.marks ?? 0, marks), seconds: quickest); store?.set(try? JSONEncoder().encode(table), forKey: Progress.key)
    }
}
