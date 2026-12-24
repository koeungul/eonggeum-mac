import AppKit
import LocalAuthentication
import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

@main
@MainActor
struct EonggeumApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store: NotebookStore

    init() {
        if CommandLine.arguments.contains("--verify") {
            do { try Verification.run(); exit(EXIT_SUCCESS) }
            catch { print("Verification failed: \(error)"); exit(EXIT_FAILURE) }
        }
        #if EONGGEUM_UI_SMOKE
        let isolated = NotebookStore(directory: FileManager.default.temporaryDirectory
            .appendingPathComponent("EonggeumUI-\(UUID())", isDirectory: true))
        isolated.setPlan(Plan(day: .today, text: "디자인 정리하기"))
        isolated.setPlan(Plan(day: .today, text: "다음 주 미팅 준비"))
        isolated.setPlan(Plan(day: .today, text: "공모전 주제 정하기", important: true))
        _store = StateObject(wrappedValue: isolated)
        #else
        _store = StateObject(wrappedValue: NotebookStore())
        #endif
    }

    var body: some Scene {
        Window("엉금엉금", id: "notebook") {
            RootView().environmentObject(store)
                .preferredColorScheme(store.book.settings.appearance.scheme)
                .environment(\.locale, Locale(identifier: "ko_KR"))
                .frame(minWidth: 480, minHeight: 540)
        }
        .defaultSize(width: 1360, height: 860)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

enum Destination: String, CaseIterable, Identifiable {
    case planner = "다이어리", journal = "하루기록", settings = "설정"
    var id: Self { self }
    var media: String {
        switch self { case .planner: "book"; case .journal: "record"; case .settings: "profile" }
    }
    var symbol: String {
        switch self { case .planner: "book"; case .journal: "pencil.line"; case .settings: "gearshape" }
    }
}

struct RootView: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.colorScheme) var scheme
    @AppStorage("eonggeumMacLock") private var lockEnabled = false
    @ViewState private var unlocked = false
    @ViewState private var unlocking = false
    @ViewState private var destination: Destination = .planner
    @ViewState private var day = Day.today

    var p: Palette { Palette(dark: scheme == .dark, lightPage: store.book.settings.lightPage,
                                  petal: store.book.settings.petal) }
    var season: Season { store.book.settings.season ?? .basic }
    var body: some View {
        GeometryReader { geo in
            if lockEnabled && !unlocked {
                locked
            } else {
                let layout = PageLayout(width: geo.size.width)
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: layout.verticalGap) {
                            switch destination {
                            case .planner:
                                HStack {
                                    Text("다이어리").font(.eong(26, .semibold))
                                    Spacer()
                                    FieldLabel(text: day.shortLabel)
                                }.frame(minHeight: 48)
                                PlannerView(day: $day)
                            case .journal:
                                JournalWorkspace(day: $day)
                            case .settings:
                                SettingsView(lockEnabled: Binding(
                                    get: { lockEnabled },
                                    set: { value in unlocked = true; lockEnabled = value }
                                ), lockNow: { unlocked = false })
                            }
                        }
                        .frame(maxWidth: layout.bodyWidth, alignment: .leading)
                        .padding(.horizontal, layout.margin).padding(.top, layout.stacked ? 12 : 28)
                        // Leaves room to scroll the last card clear of the turtle.
                        .padding(.bottom, store.pet.hidden ? 20 : 84)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .bottom) { if !store.pet.hidden { PetStage() } }
                    bottomNavigation
                }
                .environment(\.pageLayout, layout)
            }
        }
        .background { ZStack { p.page; SeasonBackdrop(season: season, dark: p.dark) } }.foregroundStyle(p.text)
        .font(.eong(16)).tint(p.green)
        .environment(\.palette, p).environment(\.season, season)
        .alert("엉금엉금", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button("확인") { store.message = nil }
        } message: { Text(store.message ?? "") }
    }

    var locked: some View {
        VStack(spacing: 15) {
            Art(name: "brand", fallback: "tortoise", width: 64, height: 64).playful(.turtle, tappable: true)
            Text("엉금엉금이 잠겨 있어요").font(.eong(22, .semibold))
            FieldLabel(text: "Mac 인증으로 내 기록을 열 수 있어요.")
            ActionButton(title: "잠금 해제", icon: "lock.open", tone: .primary, action: authenticate)
                .disabled(unlocking).keyboardShortcut(.defaultAction)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func authenticate() {
        unlocking = true
        Task { @MainActor in
            defer { unlocking = false }
            do { unlocked = try await DeviceLock.authenticate("엉금엉금의 기록을 열기 위해 인증합니다.") }
            catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) { return }
            catch { store.message = error.localizedDescription }
        }
    }
    var bottomNavigation: some View {
        HStack(spacing: 32) {
            ForEach(Array(Destination.allCases.enumerated()), id: \.element) { index, item in
                Button { destination = item } label: {
                    Art(name: item.media + (destination == item ? "-active" : ""), fallback: item.symbol,
                        width: 28, height: 28, color: destination == item ? p.greenText : p.icon)
                        .frame(width: 76, height: 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.rawValue)
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(destination == item ? .isSelected : [])
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 66)
        .background(p.rail)
        .overlay(alignment: .top) {
            Rectangle().fill(p.line).frame(height: 1).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("하단 탐색")
    }
}

enum Verification {
    @MainActor
    static func run() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("EonggeumVerification-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = NotebookStore(directory: folder)
        let day = Day(year: 2024, month: 2, day: 29)
        try require(day.valid && day.monthEnd.day == 29 && day.shifted(days: 1).month == 3, "calendar")
        try require(day.monthCells.count == 35 && day.monthCells[3]?.day == 1 &&
                    day.monthCells.compactMap { $0 }.last == day, "Monday-first date picker")
        var goal = Goal(text: "테스트 목표", period: .week, start: day.weekStart, end: day.weekStart.shifted(days: 6))
        for _ in 0..<3 { goal.id = UUID(); try require(store.setGoal(goal), "goal save") }
        goal.id = UUID()
        try require(!store.setGoal(goal), "goal limit")
        goal.start = day.shifted(days: 8); goal.end = goal.start
        try require(store.setGoal(goal), "non-overlapping goal")
        var plan = Plan(day: day, text: "테스트 계획", important: true)
        try require(store.setPlan(plan), "new plan")
        let second = Plan(day: day, text: "두 번째 계획")
        let third = Plan(day: day, text: "세 번째 계획")
        try require(store.setPlan(second) && store.setPlan(third), "plans to sort")
        try require(store.movePlan(third.id, relativeTo: plan.id, after: false, on: day), "drag before an important plan")
        try require(store.movePlan(plan.id, relativeTo: second.id, after: true, on: day), "drag after another plan")
        let order = [third.id, second.id, plan.id]
        try require(NotebookStore(directory: folder).plans(on: day).map(\.id) == order, "manual order persists on reopen")
        let other = Plan(day: day.shifted(days: 2), text: "다른 날짜")
        try require(store.setPlan(other) && !store.movePlan(other.id, relativeTo: plan.id, after: false, on: day), "reject cross-date reorder")
        let saved = store.book
        var finished = second
        finished.done = true
        try require(store.setPlan(finished) && store.plans(on: day).map(\.id) == [third.id, plan.id, second.id], "finished plans sink")
        try require(!store.movePlan(second.id, relativeTo: third.id, after: false, on: day), "finished plans stay below")
        try require(store.setPlan(second) && store.plans(on: day).map(\.id) == order, "undone plan returns to its place")
        try require(store.overduePlans(before: day).isEmpty, "nothing overdue yet")
        let later = day.shifted(days: 5)
        try require(store.overduePlans(before: later).map(\.id) == [other.id] + order, "overdue plans, newest day first")
        try require(store.bringToToday([third], today: later) && store.plans(on: later).map(\.id) == [third.id] &&
                    store.overduePlans(before: later).count == 3, "bring one plan")
        try require(store.bringToToday(store.overduePlans(before: later), today: later) &&
                    store.overduePlans(before: later).isEmpty && store.plans(on: later).count == 4 &&
                    store.plans(on: later).first?.id == plan.id && store.plans(on: day).isEmpty, "bring every plan")
        try store.restore(saved)
        store.removePlan(second); store.removePlan(third)
        plan.done = true
        try require(store.setPlan(plan) && store.flower(on: day) == 6, "completed plan")
        plan.day = day.shifted(days: 1)
        try require(store.setPlan(plan) && store.plans(on: day).isEmpty, "move plan")
        try require(store.setMemo("테스트 메모", on: day), "memo")
        let entry = JournalEntry(day: day, text: "테스트 일기", mood: .joy, weather: .rainy)
        store.saveDraft(entry)
        try require(NotebookStore(directory: folder).draft(on: day) == entry, "draft re-open")
        try require(store.saveEntry(entry) && store.draft(on: day) == nil, "save journal")
        let reloaded = NotebookStore(directory: folder)
        try require(reloaded.entry(on: day) == entry && reloaded.book.memos[day.id] == "테스트 메모", "disk reload")
        try require(store.settings { $0.appearance = .light } &&
                    NotebookStore(directory: folder).book.settings.appearance == .light, "light appearance persists")
        try require(store.settings { $0.season = .autumn } &&
                    NotebookStore(directory: folder).book.settings.season == .autumn, "season persists")
        var older = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as? [String: Any] ?? [:]
        older["season"] = nil
        let upgraded = try JSONDecoder().decode(Preferences.self, from: JSONSerialization.data(withJSONObject: older))
        try require(upgraded.season == nil, "settings saved before seasons existed")
        try require(store.settings { $0.lightPage = 0xFAE8ED } &&
                    NotebookStore(directory: folder).book.settings.lightPage == 0xFAE8ED, "page color persists")
        try require(store.settings { $0.petal = 0xFFD9E4 } &&
                    NotebookStore(directory: folder).book.settings.petal == 0xFFD9E4, "flower color persists")
        try require(FlowerColor.presets.allSatisfy { FlowerColor.visible($0.hex) == $0.hex } &&
                    [0x000000, 0xFFFFFF, 0x0000FF, 0xFFFF00, FlowerColor.filled].allSatisfy { (0.08...0.9).contains(PageColor.luminance(FlowerColor.visible($0))) },
                    "flower colors stay visible")
        try require(FlowerColor.visible(FlowerColor.filled) != FlowerColor.filled && (0...5).allSatisfy { FlowerColor.image(level: $0, hex: 0xFFD9E4) != nil }, "recolored flowers")
        try require(PageColor.presets.allSatisfy { PageColor.readable($0.hex) == $0.hex } &&
                    [0x000000, 0xFF0000, 0x0000FF, 0x102030].allSatisfy { PageColor.luminance(PageColor.readable($0)) >= 0.77 },
                    "page colors stay readable")
        try require(store.pet.affection == 11 && store.pet.snacks == 6, "plan and journal rewards")
        plan.done = false; _ = store.setPlan(plan); plan.done = true; _ = store.setPlan(plan); _ = store.saveEntry(entry)
        try require(store.pet.affection == 11 && store.pet.snacks == 6, "each reward counts once")
        store.pet { $0.feed() }
        for _ in 0..<5 { store.pet { $0.stroke() } }
        let pet = NotebookStore(directory: folder).pet
        try require(pet == store.pet && pet.affection == 16 && pet.snacks == 5 && pet.strokesLeft() == 0, "care persists")
        try require(pet.fullness() > 84 && pet.fullness(at: Date().addingTimeInterval(100 * 3600)) == 0, "fullness goes down")
        let backup = folder.appendingPathComponent("Manual.json")
        try store.backup(to: backup)
        let snapshot = try store.previewBackup(at: backup)
        store.removeEntry(on: day)
        try store.restore(snapshot)
        try require(store.entry(on: day) == entry && FileManager.default.fileExists(atPath: store.automaticBackup.path), "backup and restore")
        try require(["brand", "mood-joy", "flower0", "flower6", "flower-important", "plan-edit", "plan-star", "add",
                     "plan-date", "plan-delete", "plan-close"].allSatisfy { Media.image($0) != nil }, "bundled artwork")
        try require(Weather.allCases.allSatisfy {
            Media.image($0.artwork(active: false)) != nil && Media.image($0.artwork(active: true)) != nil
        }, "bundled original weather artwork")
        print("PASS: calendar, goals, plan completion, date moves and persistent drag ordering, light appearance, season, drafts, backup/restore, and bundled artwork.")
    }
    private static func require(_ condition: @autoclosure () -> Bool, _ name: String) throws {
        if !condition() { throw NSError(domain: "EonggeumVerification", code: 1, userInfo: [NSLocalizedDescriptionKey: name]) }
    }
}
