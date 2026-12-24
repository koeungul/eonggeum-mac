import SwiftUI
import UniformTypeIdentifiers

struct CalendarCard: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    @Binding var day: Day
    var journal = false
    @ViewState private var weekly = false
    @ViewState private var jump = false
    private var columns: [GridItem] { Array(repeating: GridItem(.flexible(minimum: 24), spacing: layout.compact ? 3 : 6), count: 7) }
    private var days: [Day?] {
        if weekly { return (0..<7).map { day.weekStart.shifted(days: $0) } }
        return day.monthCells
    }
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 0) {
                    arrow(false).padding(.leading, -12)
                    Button { jump = true } label: { 
                        Text(day.monthLabel).font(.eong(layout.compact ? 18 : 22, .semibold))
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                        .buttonStyle(.plain)
                        .help("표시할 월 선택")
                        .lineLimit(1).minimumScaleFactor(0.72)
                    arrow(true)
                    Spacer(minLength: 6)
                    calendarChip(weekly ? "주" : "월") { weekly.toggle() }
                        .help(weekly ? "월간 보기로 전환" : "주간 보기로 전환")
                        .accessibilityLabel(weekly ? "주간 보기, 월간 보기로 전환" : "월간 보기, 주간 보기로 전환")
                    calendarChip("오늘") { day = .today }.padding(.leading, 6)
                }.frame(minHeight: 44)
                LazyVGrid(columns: columns, spacing: 2) {
                    ForEach(Array(["월", "화", "수", "목", "금", "토", "일"].enumerated()), id: \.offset) { index, label in
                        Text(label).font(.eong(16, .medium)).foregroundStyle(weekdayColor(index))
                            .frame(height: 28)
                    }
                    ForEach(Array(days.enumerated()), id: \.offset) { _, value in
                        if let value {
                            Button { day = value } label: {
                                VStack(spacing: 2) {
                                    if journal {
                                        Art(name: store.entry(on: value)?.mood?.calendarMark ?? "calendar-empty",
                                            fallback: "tortoise.fill", width: 28, height: 28, color: p.idle).playful(.turtle)
                                    } else { Flower(level: store.flower(on: value), size: 30).playful(.flower) }
                                    Text(String(value.day)).font(.eong(16, day == value ? .semibold : .medium))
                                        .foregroundStyle(day == value ? .white : weekdayColor(value.weekday))
                                        .frame(width: 27, height: 27)
                                        .background(day == value ? p.green : .clear, in: Circle())
                                }
                                .frame(maxWidth: .infinity, minHeight: 60)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PlayButtonStyle())
                            .accessibilityLabel(value.fullLabel)
                            .accessibilityAddTraits(day == value ? .isSelected : [])
                        } else { Color.clear.frame(height: 60) }
                    }
                }
            }
        }
        .sheet(isPresented: $jump) { MonthPicker(day: $day) }
    }
    func weekdayColor(_ index: Int) -> Color { index == 5 ? p.blueText : index == 6 ? p.redText : p.muted }
    func calendarChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.eong(16, .medium)).foregroundStyle(p.muted).lineLimit(1).fixedSize()
                .padding(.horizontal, layout.compact ? 11 : 14).frame(minWidth: 34, minHeight: 34)
                .background(p.card, in: Capsule())
                .overlay(Capsule().strokeBorder(p.line))
        }.buttonStyle(.plain)
    }
    func arrow(_ next: Bool) -> some View {
        Button {
            let step = next ? 1 : -1
            day = weekly ? day.shifted(days: step * 7) : day.firstOfMonth.shifted(months: step)
        } label: {
            Image(systemName: next ? "chevron.right" : "chevron.left").font(.system(size: 17, weight: .medium))
                .foregroundStyle(p.icon).frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(next ? "다음" : "이전")
    }
}
struct MonthPicker: View {
    @Environment(\.dismiss) var dismiss
    @Binding var day: Day
    @ViewState private var year: Int
    init(day: Binding<Day>) { _day = day; _year = ViewState(wrappedValue: day.wrappedValue.year) }
    var body: some View {
        SheetBody(title: "월 선택", width: 448) {
            HStack {
                Button { year -= 1 } label: { Image(systemName: "chevron.left") }.buttonStyle(IconStyle()).disabled(year <= 1900)
                Spacer()
                Text("\(String(year))년").font(.eong(18, .semibold))
                Spacer()
                Button { year += 1 } label: { Image(systemName: "chevron.right") }.buttonStyle(IconStyle()).disabled(year >= 2200)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(1...12, id: \.self) { month in
                    Button { day = Day(year: year, month: month, day: 1); dismiss() } label: {
                        Text("\(month)월").frame(maxWidth: .infinity)
                    }.buttonStyle(ActionStyle(tone: year == day.year && month == day.month ? .selected : .normal))
                }
            }
        } footer: { ActionButton(title: "닫기") { dismiss() } }
    }
}

private enum PlannerSheet: Identifiable {
    case goal(Goal?), plan(Plan?), move(Plan), overdue, memo
    var id: String {
        switch self {
        case .goal: "goal"; case .plan: "plan"; case .move: "move"; case .overdue: "overdue"; case .memo: "memo"
        }
    }
}
struct PlannerView: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var day: Day
    @ViewState private var sheet: PlannerSheet?
    @ViewState private var deletePlan: Plan?
    @ViewState private var deleteGoal: Goal?
    @ViewState private var openPlanMenu: UUID?
    @ViewState private var draggedPlan: UUID?
    @ViewState private var dropMarker: PlanDropMarker?
    var body: some View {
        Columns(leadingWidth: layout.leftWidth) {
            CalendarCard(day: $day)
        } trailing: {
            VStack(spacing: 18) { goalCard; planCard; memoCard }
        }
        .sheet(item: $sheet) { state in
            switch state {
            case .goal(let goal): GoalSheet(day: day, existing: goal)
            case .plan(let plan): PlanSheet(day: day, existing: plan)
            case .move(let plan): MoveSheet(plan: plan) { day = $0 }
            case .overdue: OverdueSheet()
            case .memo: MemoSheet(day: day, text: store.book.memos[day.id] ?? "")
            }
        }
        .alert("계획을 삭제할까요?", isPresented: Binding(get: { deletePlan != nil }, set: { if !$0 { deletePlan = nil } })) {
            Button("삭제", role: .destructive) { if let plan = deletePlan { store.removePlan(plan) }; deletePlan = nil }
            Button("취소", role: .cancel) { deletePlan = nil }
        }
        .alert("목표를 삭제할까요?", isPresented: Binding(get: { deleteGoal != nil }, set: { if !$0 { deleteGoal = nil } })) {
            Button("삭제", role: .destructive) { if let goal = deleteGoal { store.removeGoal(goal) }; deleteGoal = nil }
            Button("취소", role: .cancel) { deleteGoal = nil }
        }
        .onChange(of: day) { _, _ in
            openPlanMenu = nil
            draggedPlan = nil
            dropMarker = nil
        }
    }
    var goalCard: some View {
        let goals = store.goals(on: day)
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                CardHeadline(title: "목표") {
                    PlusButton(title: "목표 추가") { sheet = .goal(nil) }
                }
                if goals.isEmpty { EmptyLine(text: "이날의 목표를 추가해 보세요.") }
                ForEach(goals) { goal in
                    HStack(spacing: 10) {
                        Button {
                            var copy = goal; copy.done.toggle(); _ = store.setGoal(copy)
                        } label: {
                            HStack(spacing: 14) {
                                Text(goal.label).font(.eong(14, .medium)).lineLimit(1).fixedSize().foregroundStyle(p.muted)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(p.control, in: Capsule())
                                Text(goal.text).font(.eong(18, .medium)).strikethrough(goal.done)
                                    .foregroundStyle(goal.done ? p.muted : p.text)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).help(goal.done ? "미완료로 표시" : "목표 완료")
                        Menu {
                            Button("수정하기") { sheet = .goal(goal) }
                            Button("삭제하기", role: .destructive) { deleteGoal = goal }
                        } label: {
                            Image(systemName: "ellipsis").foregroundStyle(p.icon)
                                .frame(width: PlusButton.ring, height: 28).contentShape(Rectangle().inset(by: -6))
                        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityLabel("목표 더보기")
                    }.frame(minHeight: 32)
                }
            }
        }
    }
    var planCard: some View {
        let plans = store.plans(on: day)
        let overdue = day == .today ? store.overduePlans().count : 0
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                CardHeadline(title: "하루 계획") {
                    PlusButton(title: "계획 추가") { sheet = .plan(nil) }
                }
                if plans.isEmpty { EmptyLine(text: "이날의 하루 계획이 없어요.") }
                else { VStack(spacing: 2) { ForEach(plans) { plan in planRow(plan) } } }
                if overdue > 0 { overdueRow(overdue) }
            }
        }
    }
    /// A quiet line under today's plans, only while earlier plans are left undone.
    func overdueRow(_ count: Int) -> some View {
        VStack(spacing: 4) {
            Rectangle().fill(p.menuDivider).frame(height: 1)
            Button { sheet = .overdue } label: {
                HStack(spacing: 0) {
                    Text("못한 지난 계획 \(count)개").font(.eong(16)).foregroundStyle(p.muted)
                    Spacer(minLength: 12)
                    Text("오늘로 옮기기").font(.eong(16, .medium)).foregroundStyle(p.text)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .medium)).foregroundStyle(p.icon)
                        .frame(width: PlusButton.ring).padding(.leading, 4)
                }
                .frame(minHeight: 36).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
    func planRow(_ plan: Plan) -> some View {
        let rowHeight: CGFloat = 44
        let menuPresented = Binding(
            get: { openPlanMenu == plan.id },
            set: { shown in
                if shown { openPlanMenu = plan.id }
                else if openPlanMenu == plan.id { openPlanMenu = nil }
            }
        )
        let target = PlanRowDrop(
            plan: plan.id, height: rowHeight, dragged: $draggedPlan, marker: $dropMarker,
            allows: { id in store.plans(on: plan.day).first { $0.id == id }?.done == plan.done }
        ) { id, after in
            store.movePlan(id, relativeTo: plan.id, after: after, on: plan.day)
        }
        return HStack(spacing: 0) {
            Button {
                var edited = plan
                edited.done.toggle()
                // The flower answers first, then the row slides to its new place.
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35).delay(0.3)) { _ = store.setPlan(edited) }
            } label: {
                Flower(level: plan.done ? 6 : 0, important: plan.important)
                    .transaction { $0.animation = nil } // Turns green at once, before the row slides.
                    .geometryGroup()
                    .playful(.flower)
                    .padding(.leading, -2) // The petals start where the card's title starts.
                    .frame(width: 34, height: rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }.buttonStyle(PlayButtonStyle())
                .accessibilityLabel("\(plan.text) \(plan.done ? "완료 해제" : "완료")")
                .help(plan.done ? "미완료로 표시" : "계획 완료")

            Button { openPlanMenu = plan.id } label: {
                HStack(spacing: 14) {
                    Text(plan.text)
                        .font(.eong(18, plan.important ? .semibold : .medium))
                        .foregroundStyle(p.text)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                    Image(systemName: "ellipsis").foregroundStyle(p.icon)
                        .frame(width: PlusButton.ring) // Centered below the plus.
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(plan.text) 더보기")
            .accessibilityHint("드래그해 순서를 바꿀 수 있어요.")
            .accessibilityAction(named: Text("위로 이동")) { store.reorder(plan, by: -1) }
            .accessibilityAction(named: Text("아래로 이동")) { store.reorder(plan, by: 1) }
            .help("클릭하여 더보기 · 드래그하여 순서 변경")
            .onDrag {
                openPlanMenu = nil
                dropMarker = nil
                draggedPlan = plan.id
                return PlanRowDrop.provider(for: plan.id)
            }
            .popover(isPresented: menuPresented, attachmentAnchor: .point(.bottomTrailing), arrowEdge: .top) {
                PlanMorePanel(plan: plan) { action in
                    openPlanMenu = nil
                    switch action {
                    case .edit: sheet = .plan(plan)
                    case .important:
                        var edited = plan
                        edited.important.toggle()
                        store.setPlan(edited)
                    case .move: sheet = .move(plan)
                    case .today: store.bringToToday([plan])
                    case .delete: deletePlan = plan
                    case .up: store.reorder(plan, by: -1)
                    case .down: store.reorder(plan, by: 1)
                    }
                } close: { openPlanMenu = nil }
            }
        }
        .background {
            // Reaches past the content, so the flower and the dots stay in line with the card.
            RoundedRectangle(cornerRadius: 6)
                .fill(plan.important ? p.pink : openPlanMenu == plan.id ? p.control : .clear)
                .padding(.horizontal, -10)
        }
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if dropMarker == PlanDropMarker(plan: plan.id, after: false) {
                Capsule().fill(p.green).frame(height: 2).padding(.horizontal, 8)
                    .offset(y: -2).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if dropMarker == PlanDropMarker(plan: plan.id, after: true) {
                Capsule().fill(p.green).frame(height: 2).padding(.horizontal, 8)
                    .offset(y: 2).allowsHitTesting(false)
            }
        }
        .onDrop(of: [PlanRowDrop.type], delegate: target)
    }
    var memoCard: some View {
        let text = store.book.memos[day.id]
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                CardHeadline(title: "메모") {
                    PlusButton(title: text == nil ? "메모 추가" : "메모 수정", editing: text != nil) { sheet = .memo }
                }
                Button { sheet = .memo } label: {
                    Text(text ?? "기억하고 싶은 내용을 남겨 보세요.")
                        .font(.eong(text == nil ? 16 : 18)).foregroundStyle(text == nil ? p.muted : p.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 48)
                        .background(p.control, in: .rect(cornerRadius: 6))
                }.buttonStyle(.plain)
            }
        }
    }
}

private struct PlanDropMarker: Equatable {
    let plan: UUID
    let after: Bool
}

private struct PlanRowDrop: DropDelegate {
    static let type = UTType(exportedAs: "net.eonggeum.mac.plan-row")
    let plan: UUID
    let height: CGFloat
    @Binding var dragged: UUID?
    @Binding var marker: PlanDropMarker?
    let allows: (UUID) -> Bool
    let move: (UUID, Bool) -> Bool

    static func provider(for id: UUID) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: type.identifier, visibility: .ownProcess) { completion in
            completion(Data(id.uuidString.utf8), nil)
            return nil
        }
        return provider
    }
    func validateDrop(info: DropInfo) -> Bool {
        dragged != nil && info.hasItemsConforming(to: [Self.type])
    }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard let dragged, dragged != plan, allows(dragged) else {
            if marker?.plan == plan { marker = nil }
            return DropProposal(operation: .cancel)
        }
        marker = PlanDropMarker(plan: plan, after: info.location.y >= height / 2)
        return DropProposal(operation: .move)
    }
    func dropExited(info: DropInfo) {
        if marker?.plan == plan { marker = nil }
    }
    func performDrop(info: DropInfo) -> Bool {
        defer { dragged = nil; marker = nil }
        guard let dragged, dragged != plan else { return false }
        return move(dragged, info.location.y >= height / 2)
    }
}

private enum PlanMoreAction { case edit, important, today, move, delete, up, down }

private struct PlanMorePanel: View {
    @Environment(\.palette) var p
    let plan: Plan
    let select: (PlanMoreAction) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel(text: "하루 계획")
                    Text(plan.text).font(.eong(18, .semibold)).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(action: close) {
                    Art(name: "plan-close", fallback: "xmark", width: 20, height: 20)
                        .frame(width: 32, height: 32)
                }.buttonStyle(.plain).accessibilityLabel("닫기").keyboardShortcut(.cancelAction)
            }.padding(.bottom, 8)
            option("수정하기", "plan-edit", "pencil", p.icon, .edit)
            rule
            option(plan.important ? "중요계획 해제" : "중요계획", "plan-star", "star", p.star, .important)
            rule
            if plan.day < .today && !plan.done {
                option("오늘로 옮기기", "", "arrow.uturn.right", p.icon, .today)
                rule
            }
            option("날짜 옮기기", "plan-date", "calendar", p.redText, .move)
            rule
            option("삭제하기", "plan-delete", "xmark.circle", p.redText, .delete)
            rule
            HStack(spacing: 0) {
                ActionButton(title: "위로 이동", icon: "arrow.up", tone: .quiet) { select(.up) }
                ActionButton(title: "아래로 이동", icon: "arrow.down", tone: .quiet) { select(.down) }
            }.padding(.top, 4)
        }
        .padding(16)
        .frame(width: 312)
        .foregroundStyle(p.text)
        .background(p.card)
    }

    private var rule: some View { Rectangle().fill(p.menuDivider).frame(height: 1) }

    private func option(_ title: String, _ artwork: String, _ icon: String, _ color: Color, _ action: PlanMoreAction) -> some View {
        Button { select(action) } label: {
            HStack(spacing: 12) {
                Art(name: artwork, fallback: icon, width: 22, height: 22, color: color)
                Text(title).font(.eong(16))
                Spacer()
            }
            .padding(.horizontal, 5)
            .frame(minHeight: 35)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct GoalSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.palette) var p
    let day: Day
    let existing: Goal?
    @ViewState private var text: String
    @ViewState private var period: GoalPeriod
    @ViewState private var start: Day
    @ViewState private var end: Day
    @ViewState private var fieldError: String?
    @FocusState private var focus: Bool
    init(day: Day, existing: Goal?) {
        self.day = day; self.existing = existing
        _text = ViewState(wrappedValue: existing?.text ?? "")
        _period = ViewState(wrappedValue: existing?.period ?? .week)
        _start = ViewState(wrappedValue: existing?.start ?? day)
        _end = ViewState(wrappedValue: existing?.end ?? day)
    }
    var body: some View {
        SheetBody(title: existing == nil ? "목표 추가" : "목표 수정") {
            VStack(alignment: .leading, spacing: 7) {
                HStack { FieldLabel(text: "목표"); Spacer(); FieldLabel(text: "\(text.count) / 50") }
                SoftField(title: "목표를 입력하세요", text: $text).focused($focus)
                    .onChange(of: text) { _, new in if new.count > 50 { text = String(new.prefix(50)) } }
            }
            Picker("목표 기간", selection: $period) {
                ForEach(GoalPeriod.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.radioGroup)
            if period == .custom {
                CalendarDateField(label: "시작 날짜", date: $start)
                CalendarDateField(label: "종료 날짜", date: $end, earliest: start)
                    .onChange(of: start) { _, value in if end < value { end = value } }
            }
            if let fieldError {
                Text(fieldError).font(.eong(14)).foregroundStyle(p.redText)
            }
        } footer: {
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "확인", tone: .primary, action: save)
                .keyboardShortcut(.defaultAction).disabled(text.cleaned.isEmpty)
        }
        .onAppear { focus = true }
    }
    func save() {
        guard !text.cleaned.isEmpty else { return }
        var goal = existing ?? Goal(text: text.cleaned, period: period, start: day, end: day)
        let range = period.range(for: day)
        goal.text = text.cleaned
        goal.period = period
        goal.start = period == .custom ? start : range.lowerBound
        goal.end = period == .custom ? end : range.upperBound
        if store.setGoal(goal) { dismiss() }
        else { fieldError = store.message; store.message = nil }
    }
}
struct PlanSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    let day: Day
    let existing: Plan?
    @ViewState private var text: String
    @ViewState private var important: Bool
    @FocusState private var focus: Bool
    init(day: Day, existing: Plan?) {
        self.day = day; self.existing = existing
        _text = ViewState(wrappedValue: existing?.text ?? "")
        _important = ViewState(wrappedValue: existing?.important ?? false)
    }
    var body: some View {
        SheetBody(title: existing == nil ? "하루 계획 추가" : "하루 계획 수정") {
            FieldLabel(text: day.fullLabel)
            SoftField(title: "하루 계획을 입력하세요", text: $text).focused($focus)
            Toggle("중요계획으로 표시", isOn: $important)
        } footer: {
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "저장", tone: .primary) {
                var plan = existing ?? Plan(day: day, text: "")
                plan.text = text.cleaned; plan.important = important
                if !plan.text.isEmpty && store.setPlan(plan) { dismiss() }
            }.keyboardShortcut(.defaultAction).disabled(text.cleaned.isEmpty)
        }.onAppear { focus = true }
    }
}
struct MoveSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    let plan: Plan
    var onMove: (Day) -> Void
    @ViewState private var date: Day
    init(plan: Plan, onMove: @escaping (Day) -> Void) {
        self.plan = plan; self.onMove = onMove; _date = ViewState(wrappedValue: plan.day)
    }
    var body: some View {
        SheetBody(title: "날짜 옮기기", width: 462) {
            FieldLabel(text: plan.text)
            DateSelectionCalendar(selection: $date)
        } footer: {
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "옮기기", tone: .primary) {
                var copy = plan; copy.day = date
                if store.setPlan(copy) { onMove(copy.day); dismiss() }
            }.keyboardShortcut(.defaultAction).disabled(date == plan.day)
        }
    }
}

/// Unfinished plans from earlier days, to bring to today one at a time or all at once.
struct OverdueSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.palette) var p
    var body: some View {
        let plans = store.overduePlans()
        SheetBody(title: "못한 지난 계획", width: 462) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plans) { plan in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(plan.text).font(.eong(18, plan.important ? .semibold : .medium)).lineLimit(2)
                                Text(plan.day.year == Day.today.year ? plan.day.shortLabel : plan.day.fullLabel)
                                    .font(.eong(15)).foregroundStyle(p.muted)
                            }
                            Spacer(minLength: 0)
                            ActionButton(title: "오늘로") { bring([plan]) }
                                .accessibilityLabel("\(plan.text) 오늘로 옮기기")
                        }
                        .padding(.vertical, 8)
                        if plan.id != plans.last?.id { Rectangle().fill(p.menuDivider).frame(height: 1) }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(320, CGFloat(plans.count) * 61))
        } footer: {
            ActionButton(title: "닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "모두 오늘로", tone: .primary) { bring(plans) }.keyboardShortcut(.defaultAction)
        }
    }
    private func bring(_ plans: [Plan]) {
        if store.bringToToday(plans), store.overduePlans().isEmpty { dismiss() }
    }
}

private struct CalendarDateField: View {
    @Environment(\.palette) var p
    let label: String
    @Binding var date: Day
    var earliest: Day? = nil
    @ViewState private var presented = false

    var body: some View {
        Button { presented = true } label: {
            HStack(spacing: 10) {
                Text(label).foregroundStyle(p.muted)
                Spacer()
                Text(date.fullLabel)
                Image(systemName: "calendar").foregroundStyle(p.icon)
            }
            .font(.eong(16, .medium))
            .padding(.horizontal, 12)
            .frame(minHeight: 43)
            .background(p.control, in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $presented, arrowEdge: .top) {
            DateSelectionCalendar(selection: $date, earliest: earliest) { presented = false }
                .padding(18)
                .frame(width: 400)
                .background(p.card)
        }
    }
}

private struct DateSelectionCalendar: View {
    @Environment(\.palette) var p
    @Binding var selection: Day
    var earliest: Day?
    var didPick: (() -> Void)?
    @ViewState private var month: Day

    init(selection: Binding<Day>, earliest: Day? = nil, didPick: (() -> Void)? = nil) {
        _selection = selection
        _month = ViewState(wrappedValue: selection.wrappedValue.firstOfMonth)
        self.earliest = earliest
        self.didPick = didPick
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                monthArrow(-1).padding(.leading, -12)
                Text(month.monthLabel).font(.eong(18, .semibold))
                monthArrow(1)
                Spacer()
                ActionButton(title: "오늘") { month = Day.today.firstOfMonth; pick(.today) }
                    .disabled(.today < (earliest ?? Day(year: 1900, month: 1, day: 1)))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(["월", "화", "수", "목", "금", "토", "일"].enumerated()), id: \.offset) { index, label in
                    Text(label).font(.eong(15, .medium)).foregroundStyle(dayColor(index)).frame(height: 25)
                }
                ForEach(Array(month.monthCells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        Button { pick(day) } label: {
                            Text(String(day.day)).font(.eong(17, selection == day ? .semibold : .regular))
                                .foregroundStyle(selection == day ? .white : dayColor(day.weekday))
                                .frame(width: 33, height: 33)
                                .background(selection == day ? p.green : .clear, in: Circle())
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(earliest.map { day < $0 } ?? false)
                        .opacity(earliest.map { day < $0 } == true ? 0.38 : 1)
                        .accessibilityLabel(day.fullLabel)
                        .accessibilityAddTraits(selection == day ? .isSelected : [])
                    } else { Color.clear.frame(height: 40) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("날짜 선택 달력")
    }

    func pick(_ day: Day) {
        selection = day
        didPick?()
    }

    func monthArrow(_ step: Int) -> some View {
        let target = month.shifted(months: step)
        let allowed = target.valid && (earliest.map { target.monthEnd >= $0 } ?? true)
        let label = step < 0 ? "이전 달" : "다음 달"
        return Button { month = target } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(p.icon).frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityLabel(label)
    }

    func dayColor(_ index: Int) -> Color { index == 5 ? p.blueText : index == 6 ? p.redText : p.text }
}
struct MemoSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let day: Day
    @ViewState var text: String
    @FocusState private var focus: Bool
    var body: some View {
        SheetBody(title: "메모") {
            FieldLabel(text: day.fullLabel)
            TextEditor(text: $text).font(.eong(18)).scrollContentBackground(.hidden)
                .padding(8).frame(height: 160).background(p.control, in: .rect(cornerRadius: 6)).focused($focus)
        } footer: {
            if store.book.memos[day.id] != nil {
                ActionButton(title: "삭제", tone: .danger) { if store.setMemo("", on: day) { dismiss() } }
            }
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "저장", tone: .primary) { if store.setMemo(text, on: day) { dismiss() } }
        }.onAppear { focus = true }
    }
}
