import Foundation

/// The pet turtle. It grows closer as plans are finished and journals are written,
/// and it never gets sick or leaves: an empty stomach only makes it sleepy.
struct Pet: Codable, Equatable {
    var name = "엉금이"
    var hidden = false
    var affection = 0
    var snacks = 3
    // Fullness as of `fedAt`; it goes down slowly from there.
    var storedFullness = 60.0
    var fedAt = Date()
    var strokeDay: Day?
    var strokes = 0
    // Each plan, goal and journal day counts once, however often it is toggled or saved.
    var rewarded: [String] = []

    static let levels: [(title: String, start: Int)] = [
        ("처음 만난 사이", 0), ("인사하는 사이", 30), ("친한 사이", 120), ("단짝", 300), ("가족", 700)
    ]
    static let strokesPerDay = 3

    var level: Int { (Self.levels.lastIndex { affection >= $0.start } ?? 0) + 1 }
    var title: String { Self.levels[level - 1].title }
    /// Where the current level begins and the next one starts; nil at the last level.
    var nextLevel: Int? { level < Self.levels.count ? Self.levels[level].start : nil }
    var progress: Double {
        guard let nextLevel else { return 1 }
        let start = Self.levels[level - 1].start
        return Double(affection - start) / Double(nextLevel - start)
    }
    func fullness(at date: Date = Date()) -> Double {
        let hours = max(0, date.timeIntervalSince(fedAt)) / 3600
        return min(100, max(0, storedFullness - hours * 2))
    }
    func hungry(at date: Date = Date()) -> Bool { fullness(at: date) < 20 }
    func full(at date: Date = Date()) -> Bool { fullness(at: date) > 90 }
    func strokesLeft(on day: Day = .today) -> Int {
        strokeDay == day ? max(0, Self.strokesPerDay - strokes) : Self.strokesPerDay
    }

    mutating func reward(_ key: String, affection points: Int, snacks count: Int) {
        guard !rewarded.contains(key) else { return }
        rewarded.append(key)
        affection += points
        snacks += count
    }
    mutating func feed(at date: Date = Date()) {
        guard snacks > 0, !full(at: date) else { return }
        storedFullness = min(100, fullness(at: date) + 25)
        fedAt = date
        snacks -= 1
        affection += 2
    }
    mutating func stroke(on day: Day = .today) {
        guard strokesLeft(on: day) > 0 else { return }
        strokes = strokeDay == day ? strokes + 1 : 1
        strokeDay = day
        affection += 1
    }
}
