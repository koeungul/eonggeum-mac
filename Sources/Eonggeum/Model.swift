import Foundation
import SwiftUI

struct Day: Hashable, Codable, Comparable, Identifiable {
    var year: Int
    var month: Int
    var day: Int

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.firstWeekday = 2
        return calendar
    }
    static var today: Day { Day(Date()) }
    init(_ date: Date) {
        let components = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = components.year ?? 2026
        month = components.month ?? 1
        day = components.day ?? 1
    }
    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }
    var id: String { String(format: "%04d-%02d-%02d", year, month, day) }
    var date: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }
    var valid: Bool { (1900...2200).contains(year) && Self(date) == self }
    var firstOfMonth: Day { Day(year: year, month: month, day: 1) }
    var weekday: Int { (Self.calendar.component(.weekday, from: date) + 5) % 7 }
    var weekStart: Day { shifted(days: -weekday) }
    var monthEnd: Day { firstOfMonth.shifted(months: 1).shifted(days: -1) }
    var monthCells: [Day?] {
        let first = firstOfMonth
        let total = ((first.weekday + monthEnd.day + 6) / 7) * 7
        return (0..<total).map { index in
            let offset = index - first.weekday
            return (0..<monthEnd.day).contains(offset) ? first.shifted(days: offset) : nil
        }
    }
    var weekdayName: String { ["월", "화", "수", "목", "금", "토", "일"][weekday] }
    var shortLabel: String { "\(month)월 \(day)일 \(weekdayName)요일" }
    var fullLabel: String { "\(year)년 \(shortLabel)" }
    var monthLabel: String { "\(year)년 \(month)월" }
    static func < (lhs: Day, rhs: Day) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
    func shifted(days: Int = 0, months: Int = 0) -> Day {
        let components = DateComponents(month: months, day: days)
        return Day(Self.calendar.date(byAdding: components, to: date) ?? date)
    }
}

enum GoalPeriod: String, Codable, CaseIterable, Identifiable {
    case week = "이번 주", month = "이번 달", custom = "직접 입력"
    var id: Self { self }
    func range(for day: Day) -> ClosedRange<Day> {
        switch self {
        case .week: day.weekStart...day.weekStart.shifted(days: 6)
        case .month: day.firstOfMonth...day.monthEnd
        case .custom: day...day
        }
    }
}
struct Goal: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var period: GoalPeriod
    var start: Day
    var end: Day
    var done = false
    var label: String {
        period == .custom ? "\(start.month)/\(start.day) – \(end.month)/\(end.day)" : period.rawValue
    }
    func includes(_ day: Day) -> Bool { start <= day && day <= end }
}
struct Plan: Codable, Identifiable, Equatable {
    var id = UUID()
    var day: Day
    var text: String
    var done = false
    var important = false
}
enum Mood: String, Codable, CaseIterable, Identifiable {
    case smile, joy, sad, tired, anger, passion
    var id: Self { self }
    var label: String {
        switch self {
        case .smile: "미소"; case .joy: "기쁨"; case .sad: "슬픔"
        case .tired: "좌절"; case .anger: "분노"; case .passion: "열정"
        }
    }
    var mark: String { "mood-" + rawValue }
    var calendarMark: String { "calendar-" + rawValue }
}
enum Weather: String, Codable, CaseIterable, Identifiable {
    case sunny, cloudy, rainy, snowy, windy
    var id: Self { self }
    var label: String {
        switch self {
        case .sunny: "맑음"; case .cloudy: "흐림"; case .rainy: "비"
        case .snowy: "눈"; case .windy: "바람"
        }
    }
    var symbol: String {
        switch self {
        case .sunny: "sun.max"; case .cloudy: "cloud"; case .rainy: "cloud.rain"
        case .snowy: "snowflake"; case .windy: "wind"
        }
    }
    func artwork(active: Bool) -> String {
        "weather-" + rawValue + (active ? "-active" : "")
    }
}
struct JournalEntry: Codable, Identifiable, Equatable {
    var day: Day
    var text = ""
    var mood: Mood?
    var weather: Weather?
    var photo: Data?
    var id: Day { day }
    var hasContent: Bool { !text.cleaned.isEmpty || mood != nil || weather != nil || photo != nil }
}
enum Appearance: String, CaseIterable, Codable, Identifiable {
    case dark = "다크", light = "라이트", system = "시스템"
    var id: Self { self }
    var scheme: ColorScheme? { self == .system ? nil : (self == .dark ? .dark : .light) }
}
enum Season: String, CaseIterable, Codable, Identifiable {
    case basic = "기본", spring = "봄", summer = "여름", autumn = "가을", winter = "겨울"
    var id: Self { self }
}
struct Preferences: Codable, Equatable {
    var name = "사용자"
    var birthday: Day?
    var profileImage: Data?
    var appearance: Appearance = .dark
    // Missing in notebooks saved before seasons existed; nil means no seasonal effect.
    var season: Season?
    // The light theme's page color as 0xRRGGBB; nil means the standard one.
    var lightPage: UInt32?
    // The color of petals not yet filled in as 0xRRGGBB; nil means the original pale blue.
    var petal: UInt32?
    var reminders = false
    var planReminder = true
    var journalReminder = true
    var reminderHour = 21
    var reminderMinute = 0
    var autoBackup = true
}
struct Notebook: Codable, Equatable {
    var version = 1
    var goals: [Goal] = []
    var plans: [Plan] = []
    // Older notebooks have no manual ordering and keep the important-first order.
    var planOrder: [String: [UUID]]?
    var memos: [String: String] = [:]
    var entries: [JournalEntry] = []
    var drafts: [JournalEntry] = []
    var settings = Preferences()
    // Missing in notebooks saved before the pet turtle arrived.
    var pet: Pet?

    mutating func reward(_ key: String, affection: Int, snacks: Int) {
        var next = pet ?? Pet()
        next.reward(key, affection: affection, snacks: snacks)
        pet = next
    }
}

enum NotebookError: LocalizedError {
    case invalidBackup, goalLimit, unreadable, invalidPhoto, largeBackup
    var errorDescription: String? {
        switch self {
        case .invalidBackup: "엉금엉금에서 만든 백업 파일을 선택해 주세요."
        case .goalLimit: "같은 날짜에 진행 중인 목표는 최대 3개까지 추가할 수 있어요."
        case .unreadable: "기존 기록을 읽지 못했어요. 백업을 가져오거나 저장 폴더를 확인해 주세요."
        case .invalidPhoto: "이 사진을 열 수 없어요. 다른 이미지 파일을 선택해 주세요."
        case .largeBackup: "파일이 너무 커요. 최대 150MB의 백업을 가져올 수 있어요."
        }
    }
}

@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var book = Notebook()
    @Published var message: String?
    private var canWrite = true
    let directory: URL
    var file: URL { directory.appendingPathComponent("Notebook.json") }
    var automaticBackup: URL { directory.appendingPathComponent("AutomaticBackup.json") }

    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Eonggeum", isDirectory: true)
        if FileManager.default.fileExists(atPath: file.path) {
            do { book = try Self.decode(Data(contentsOf: file)) }
            catch { canWrite = false; message = NotebookError.unreadable.localizedDescription }
        }
    }
    private static func encode(_ book: Notebook) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(book)
    }
    private static func decode(_ bytes: Data) throws -> Notebook {
        guard bytes.count <= 150 * 1_024 * 1_024 else { throw NotebookError.largeBackup }
        guard let value = try? JSONDecoder().decode(Notebook.self, from: bytes), value.version == 1,
              value.goals.allSatisfy({ $0.start.valid && $0.end.valid && $0.start <= $0.end }),
              value.plans.allSatisfy({ $0.day.valid }),
              value.entries.allSatisfy({ $0.day.valid }),
              value.drafts.allSatisfy({ $0.day.valid }),
              Set(value.goals.map(\.id)).count == value.goals.count,
              Set(value.plans.map(\.id)).count == value.plans.count,
              Set(value.entries.map(\.id)).count == value.entries.count,
              Set(value.drafts.map(\.id)).count == value.drafts.count,
              (0..<24).contains(value.settings.reminderHour),
              (0..<60).contains(value.settings.reminderMinute)
        else { throw NotebookError.invalidBackup }
        return value
    }
    @discardableResult
    private func commit(_ update: (inout Notebook) throws -> Void) -> Bool {
        do {
            guard canWrite else { throw NotebookError.unreadable }
            var next = book
            try update(&next)
            guard next != book else { return true }
            try persist(next)
            return true
        } catch { message = error.localizedDescription; return false }
    }
    private func persist(_ next: Notebook) throws {
        let bytes = try Self.encode(next)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try bytes.write(to: file, options: .atomic)
        book = next
        if next.settings.autoBackup {
            do { try bytes.write(to: automaticBackup, options: .atomic) }
            catch { message = "기록은 저장했지만 자동 백업을 갱신하지 못했어요. \(error.localizedDescription)" }
        }
    }
    func goals(on day: Day) -> [Goal] { book.goals.filter { $0.includes(day) } }
    /// Finished plans sink to the bottom; each part keeps the person's own order.
    func plans(on day: Day) -> [Plan] {
        let all = sortedPlans(on: day)
        return all.filter { !$0.done } + all.filter(\.done)
    }
    // Ignores what is finished, so undoing a finished plan returns it to its old place.
    private func sortedPlans(on day: Day) -> [Plan] {
        let sameDay = book.plans.filter { $0.day == day }
        let defaultOrder = sameDay.filter(\.important) + sameDay.filter { !$0.important }
        guard let order = book.planOrder?[day.id] else { return defaultOrder }
        var pending = Dictionary(uniqueKeysWithValues: defaultOrder.map { ($0.id, $0) })
        let ordered = order.compactMap { pending.removeValue(forKey: $0) }
        return ordered + defaultOrder.filter { pending[$0.id] != nil }
    }
    /// Unfinished plans from earlier days, the most recent day first.
    func overduePlans(before today: Day = .today) -> [Plan] {
        Set(book.plans.filter { $0.day < today && !$0.done }.map(\.day)).sorted(by: >)
            .flatMap { plans(on: $0).filter { !$0.done } }
    }
    /// Brings unfinished plans to today in one step, important ones first.
    @discardableResult
    func bringToToday(_ plans: [Plan], today: Day = .today) -> Bool {
        let ids = Set(plans.map(\.id))
        return commit { next in
            for index in next.plans.indices where ids.contains(next.plans[index].id) {
                next.planOrder?[next.plans[index].day.id]?.removeAll { $0 == next.plans[index].id }
                next.plans[index].day = today
            }
            let important = plans.filter(\.important).map(\.id)
            next.planOrder?[today.id]?.insert(contentsOf: important, at: 0)
        }
    }
    func flower(on day: Day) -> Int {
        let list = plans(on: day)
        guard !list.isEmpty else { return 0 }
        let complete = list.filter(\.done).count
        if complete == list.count { return 6 }
        return complete == 0 ? 0 : min(5, max(1, Int((Double(complete) / Double(list.count) * 6).rounded(.down))))
    }
    func entry(on day: Day) -> JournalEntry? { book.entries.first { $0.day == day } }
    func draft(on day: Day) -> JournalEntry? { book.drafts.first { $0.day == day } }
    func setGoal(_ goal: Goal) -> Bool {
        commit { next in
            let others = next.goals.filter { $0.id != goal.id }
            let points = [goal.start] + others.map(\.start).filter(goal.includes)
            guard points.allSatisfy({ day in others.filter { $0.includes(day) }.count < 3 }) else {
                throw NotebookError.goalLimit
            }
            if let index = next.goals.firstIndex(where: { $0.id == goal.id }) { next.goals[index] = goal }
            else { next.goals.append(goal) }
            if goal.done { next.reward("goal:\(goal.id)", affection: 5, snacks: 1) }
        }
    }
    func removeGoal(_ goal: Goal) { commit { $0.goals.removeAll { $0.id == goal.id } } }
    @discardableResult
    func setPlan(_ plan: Plan) -> Bool {
        commit { next in
            if let index = next.plans.firstIndex(where: { $0.id == plan.id }) {
                let previous = next.plans[index]
                next.plans[index] = plan
                if previous.day != plan.day {
                    next.planOrder?[previous.day.id]?.removeAll { $0 == plan.id }
                }
                if plan.important && (!previous.important || previous.day != plan.day) {
                    next.planOrder?[plan.day.id]?.removeAll { $0 == plan.id }
                    next.planOrder?[plan.day.id]?.insert(plan.id, at: 0)
                }
            } else {
                next.plans.append(plan)
                if plan.important { next.planOrder?[plan.day.id]?.insert(plan.id, at: 0) }
            }
            if plan.done { next.reward("plan:\(plan.id)", affection: 3, snacks: 1) }
        }
    }
    func reorder(_ plan: Plan, by offset: Int) {
        let order = plans(on: plan.day)
        guard let index = order.firstIndex(where: { $0.id == plan.id }),
              order.indices.contains(index + offset) else { return }
        movePlan(plan.id, relativeTo: order[index + offset].id, after: offset > 0, on: plan.day)
    }
    @discardableResult
    func movePlan(_ id: UUID, relativeTo anchor: UUID, after: Bool, on day: Day) -> Bool {
        let all = sortedPlans(on: day)
        var order = all.map(\.id)
        guard id != anchor, let moving = all.first(where: { $0.id == id }), let target = all.first(where: { $0.id == anchor }),
              moving.done == target.done else { return false }
        order.removeAll { $0 == id }
        guard let index = order.firstIndex(of: anchor) else { return false }
        order.insert(id, at: index + (after ? 1 : 0))
        return commit { next in
            var days = next.planOrder ?? [:]
            days[day.id] = order
            next.planOrder = days
        }
    }
    func removePlan(_ plan: Plan) {
        commit { next in
            next.plans.removeAll { $0.id == plan.id }
            next.planOrder?[plan.day.id]?.removeAll { $0 == plan.id }
            if next.planOrder?[plan.day.id]?.isEmpty == true { next.planOrder?.removeValue(forKey: plan.day.id) }
        }
    }
    @discardableResult
    func setMemo(_ text: String, on day: Day) -> Bool {
        commit { next in
            if text.cleaned.isEmpty { next.memos.removeValue(forKey: day.id) }
            else { next.memos[day.id] = text.cleaned }
        }
    }
    func saveEntry(_ entry: JournalEntry) -> Bool {
        commit { next in
            next.entries.removeAll { $0.day == entry.day }
            next.entries.append(entry)
            next.drafts.removeAll { $0.day == entry.day }
            if entry.hasContent { next.reward("entry:\(entry.day.id)", affection: 8, snacks: 2) }
        }
    }
    func saveDraft(_ draft: JournalEntry) {
        commit { next in
            next.drafts.removeAll { $0.day == draft.day }
            if draft.hasContent && !next.entries.contains(draft) { next.drafts.append(draft) }
        }
    }
    func removeDraft(on day: Day) { commit { $0.drafts.removeAll { $0.day == day } } }
    func removeEntry(on day: Day) {
        commit { next in
            next.entries.removeAll { $0.day == day }
            next.drafts.removeAll { $0.day == day }
        }
    }
    @discardableResult
    func settings(_ change: (inout Preferences) -> Void) -> Bool {
        commit { change(&$0.settings) }
    }
    // The same turtle until the first save, so its hunger clock does not restart on every read.
    private let newPet = Pet()
    var pet: Pet { book.pet ?? newPet }
    func pet(_ change: (inout Pet) -> Void) {
        commit { next in
            var pet = next.pet ?? newPet
            change(&pet)
            next.pet = pet
        }
    }
    func backup(to url: URL) throws { try Self.encode(book).write(to: url, options: .atomic) }
    func previewBackup(at url: URL) throws -> Notebook {
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 150 * 1_024 * 1_024 {
            throw NotebookError.largeBackup
        }
        return try Self.decode(Data(contentsOf: url))
    }
    func restore(_ data: Notebook) throws {
        if FileManager.default.fileExists(atPath: file.path) {
            let snapshot = directory.appendingPathComponent("BeforeRestore-\(UUID().uuidString).json")
            try FileManager.default.copyItem(at: file, to: snapshot)
        }
        try persist(data)
        canWrite = true
    }
}

extension String {
    var cleaned: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
