import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct JournalWorkspace: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    @Binding var day: Day
    @ViewState private var list = false
    @ViewState private var newestFirst = true
    @ViewState private var query = ""
    @ViewState private var composing: JournalEntry?
    @ViewState private var sharing: JournalEntry?
    @ViewState private var deleteDay: Day?
    @ViewState private var grid = false

    var body: some View {
        VStack(alignment: .leading, spacing: layout.verticalGap) {
            if let entry = composing {
                JournalEditor(entry: entry) { composing = nil }
            } else {
                HStack(spacing: 8) {
                    Text("하루기록").font(.eong(30, .semibold))
                    Spacer()
                    ActionButton(title: list ? "달력 보기" : "일기 목록", icon: list ? "calendar" : "list.bullet") { list.toggle() }
                    ActionButton(title: store.draft(on: day) == nil ? "기록하기" : "임시저장 이어쓰기", icon: "pencil", tone: .primary) {
                        openEditor(day)
                    }.keyboardShortcut("n", modifiers: .command)
                }.frame(minHeight: 48)
                Columns(leadingWidth: layout.leftWidth) {
                    Group {
                        if list { entriesCard }
                        else { CalendarCard(day: $day, journal: true) }
                    }
                } trailing: { detail }
            }
        }
        .sheet(item: $sharing) { ShareJournal(entry: $0) }
        .alert("정말 기록을 삭제하시겠어요?", isPresented: Binding(get: { deleteDay != nil }, set: { if !$0 { deleteDay = nil } })) {
            Button("네, 삭제할게요", role: .destructive) {
                if let day = deleteDay { store.removeEntry(on: day) }
                deleteDay = nil
            }
            Button("아니요", role: .cancel) { deleteDay = nil }
        } message: { Text("삭제한 기록은 되돌릴 수 없어요.") }
    }

    func openEditor(_ date: Day) {
        composing = store.draft(on: date) ?? store.entry(on: date) ?? JournalEntry(day: date)
    }
    var entriesCard: some View {
        let results = store.book.entries.filter { item in
            query.cleaned.isEmpty || item.text.localizedCaseInsensitiveContains(query.cleaned) ||
                item.day.fullLabel.localizedCaseInsensitiveContains(query.cleaned) ||
                (item.mood?.label.localizedCaseInsensitiveContains(query.cleaned) ?? false)
        }.sorted { newestFirst ? $0.day > $1.day : $0.day < $1.day }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                CardHeadline(title: "일기 목록") {
                    Menu(newestFirst ? "최신 순" : "오래된 순") {
                        Button("최신 순") { newestFirst = true }
                        Button("오래된 순") { newestFirst = false }
                    }.fixedSize()
                }
                SoftField(title: "일기 검색", text: $query)
                if results.isEmpty { EmptyLine(text: query.cleaned.isEmpty ? "아직 작성한 하루기록이 없어요." : "검색 결과가 없어요.") }
                ForEach(results) { entry in
                    Button { day = entry.day } label: {
                        HStack(alignment: .top, spacing: 9) {
                            Art(name: entry.mood?.calendarMark ?? "calendar-empty", fallback: "tortoise").playful(.turtle)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.day.shortLabel).font(.eong(16, .semibold)).foregroundStyle(p.text)
                                Text(entry.text.cleaned.isEmpty ? (entry.mood?.label ?? "하루기록") : entry.text)
                                    .font(.eong(15)).foregroundStyle(p.muted).lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.padding(.horizontal, 11).padding(.vertical, 7).background(day == entry.day ? p.blue : p.control, in: .rect(cornerRadius: 6))
                    }.buttonStyle(PlayButtonStyle())
                }
            }
        }
    }

    var detail: some View {
        Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 0) {
                    Text(day.fullLabel).font(.eong(22, .semibold)).lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
                    Spacer(minLength: 3)
                    if let entry = store.entry(on: day) {
                        detailButton("square.and.arrow.up", "공유") { sharing = entry }
                        detailButton("pencil", "수정") { openEditor(day) }
                        detailButton("trash", "삭제") { deleteDay = day }
                    }
                }
                if let entry = store.entry(on: day) {
                    if entry.mood != nil || entry.weather != nil { JournalMeta(entry: entry) }
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 19) {
                            entryText(entry).frame(minWidth: 150)
                            if let photo = entry.photo { PhotoTile(data: photo, size: 145) }
                        }
                        VStack(alignment: .leading, spacing: 11) {
                            entryText(entry)
                            if let photo = entry.photo { PhotoTile(data: photo, size: 145) }
                        }
                    }
                    if !entry.text.cleaned.isEmpty {
                        Rectangle().fill(p.line).frame(height: 1)
                        HStack {
                            FieldLabel(text: "본문 보기")
                            Spacer()
                            ActionButton(title: "줄글", tone: grid ? .normal : .selected) { grid = false }
                            ActionButton(title: "격자", tone: grid ? .selected : .normal) { grid = true }
                        }
                    }
                } else {
                    let drafted = store.draft(on: day) != nil
                    Button { openEditor(day) } label: {
                        Text(drafted ? "작성하던 하루기록이 있어요." : "아직 작성한 하루기록이 없어요.")
                            .font(.eong(17)).foregroundStyle(p.muted)
                            .frame(maxWidth: .infinity, minHeight: 170)
                            .background(p.control, in: .rect(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(drafted ? "눌러서 이어 쓰기" : "눌러서 기록하기")
                    .accessibilityHint(drafted ? "이어서 쓸 수 있어요." : "기록을 쓸 수 있어요.")
                }
            }
        }
    }
    @ViewBuilder func entryText(_ entry: JournalEntry) -> some View {
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 24), spacing: 0)], spacing: 0) {
                ForEach(Array(entry.text.replacingOccurrences(of: "\n", with: " ").enumerated()), id: \.offset) { _, letter in
                    Text(String(letter)).font(.eong(16)).frame(maxWidth: .infinity, minHeight: 26)
                        .border(p.line, width: 0.5)
                }
            }
        } else {
            Text(entry.text).font(.eong(18)).lineSpacing(7)
                .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }
    }
    func detailButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }
            .buttonStyle(IconStyle(danger: icon == "trash"))
            .help(label).accessibilityLabel(label)
    }
}

struct JournalMeta: View {
    @Environment(\.palette) var p
    let entry: JournalEntry
    var body: some View {
        HStack(spacing: 10) {
            if let mood = entry.mood {
                Art(name: mood.mark, fallback: "face.smiling", width: 48, height: 36, color: p.green)
                    .playful(.turtle, tappable: true)
                    .accessibilityHidden(false).accessibilityLabel("감정: \(mood.label)")
            }
            if let weather = entry.weather {
                Art(name: weather.artwork(active: true), fallback: weather.symbol, width: 24, height: 24,
                    color: weather == .sunny ? p.star : p.blueText)
                FieldLabel(text: weather.label)
            }
            Spacer()
        }.frame(minHeight: 42)
    }
}
struct JournalEditor: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    @ViewState var entry: JournalEntry
    let close: () -> Void
    @ViewState private var moodPicker = false
    @ViewState private var cancelPrompt = false
    @ViewState private var closed = false
    var body: some View {
        VStack(alignment: .leading, spacing: layout.verticalGap) {
            HStack(spacing: 8) {
                Text("하루기록").font(.eong(30, .semibold))
                Spacer()
                FieldLabel(text: entry.day.shortLabel)
                ActionButton(title: "취소") { cancelPrompt = true }.keyboardShortcut(.cancelAction)
                ActionButton(title: "저장", tone: .primary) {
                    if entry.hasContent && store.saveEntry(entry) { closed = true; close() }
                }.keyboardShortcut("s", modifiers: .command).disabled(!entry.hasContent)
            }.frame(minHeight: 48)
            Columns(trailingWidth: min(360, layout.leftWidth)) {
                Card(padding: layout.compact ? 20 : 28) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(entry.day.fullLabel).font(.eong(22, .semibold))
                        ZStack(alignment: .topLeading) {
                            RuledTextEditor(text: $entry.text, textColor: p.text, ruleColor: p.paperRule, caretColor: p.green)
                                .frame(height: RuledTextEditor.row * 9 + 1)
                            if entry.text.isEmpty {
                                Text("오늘의 하루를 기록해 보세요.").font(.eong(18)).foregroundStyle(p.muted)
                                    .padding(.leading, 5).frame(height: RuledTextEditor.row).allowsHitTesting(false)
                            }
                        }
                    }
                }
            } trailing: {
                VStack(spacing: 18) {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            CardHeadline(title: "감정") {
                                ActionButton(title: "감정 변경") { moodPicker = true }
                            }
                            MoodGrid(mood: $entry.mood)
                            Rectangle().fill(p.line).frame(height: 1)
                            Text("날씨").font(.eong(22, .semibold))
                            HStack(spacing: 12) {
                                ForEach(Weather.allCases) { weather in
                                    Button { entry.weather = entry.weather == weather ? nil : weather } label: {
                                        Art(name: weather.artwork(active: entry.weather == weather),
                                            fallback: weather.symbol, width: 24, height: 24)
                                            .frame(width: 40, height: 44)
                                            .contentShape(Rectangle())
                                    }.buttonStyle(.plain).help(weather.label).accessibilityLabel(weather.label)
                                        .accessibilityAddTraits(entry.weather == weather ? .isSelected : [])
                                }
                            }
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            CardHeadline(title: "사진") {
                                ActionButton(title: entry.photo == nil ? "사진 선택" : "사진 변경", icon: "camera", action: choosePhoto)
                            }
                            if let data = entry.photo {
                                HStack(spacing: 16) {
                                    PhotoTile(data: data, size: 96)
                                    FieldLabel(text: "1 / 1장")
                                    Spacer(minLength: 3)
                                    Button("제거") { entry.photo = nil }.buttonStyle(.plain).foregroundStyle(p.redText)
                                }
                            } else { EmptyLine(text: "하루를 담은 사진을 한 장 넣을 수 있어요.") }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $moodPicker) {
            SheetBody(title: "감정 선택", width: 424) {
                FieldLabel(text: "오늘의 감정 거북이를 선택해 주세요.")
                MoodGrid(mood: $entry.mood) { moodPicker = false }
            } footer: { ActionButton(title: "닫기") { moodPicker = false } }
        }
        .confirmationDialog("작성 중인 기록을 어떻게 할까요?", isPresented: $cancelPrompt) {
            Button("임시저장하고 나가기") { store.saveDraft(entry); closed = true; close() }
            Button("변경 사항 버리기", role: .destructive) { store.removeDraft(on: entry.day); closed = true; close() }
            Button("계속 작성", role: .cancel) {}
        }
        .task(id: entry) {
            try? await Task.sleep(for: .milliseconds(550))
            if !Task.isCancelled && !closed { store.saveDraft(entry) }
        }
        .onDisappear { if !closed { store.saveDraft(entry) } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            if !closed { store.saveDraft(entry) }
        }
    }
    func choosePhoto() {
        do { if let photo = try Media.selectPhoto() { entry.photo = photo } }
        catch { store.message = error.localizedDescription }
    }
}

// Notebook paper: the rules are drawn by the text view so they scroll together with the text.
struct RuledTextEditor: NSViewRepresentable {
    static let row: CGFloat = 37
    @Binding var text: String
    let textColor: Color
    let ruleColor: Color
    let caretColor: Color

    final class PaperView: NSTextView {
        var ruleColor = NSColor.separatorColor { didSet { needsDisplay = true } }
        private var focused = false
        override func drawBackground(in rect: NSRect) {
            super.drawBackground(in: rect)
            ruleColor.setFill()
            let row = RuledTextEditor.row
            var y = max(1, floor(rect.minY / row)) * row
            while y <= rect.maxY {
                NSRect(x: rect.minX, y: y - 1, width: rect.width, height: 1).fill()
                y += row
            }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard !focused, window != nil else { return }
            focused = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text.wrappedValue = view.string
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = PaperView(usingTextLayoutManager: false)
        let font = NSFont(name: "Pretendard-Regular", size: 18 - Font.eongReduction) ?? .systemFont(ofSize: 18 - Font.eongReduction)
        let line = ceil(NSLayoutManager().defaultLineHeight(for: font))
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = line
        paragraph.maximumLineHeight = line
        paragraph.lineSpacing = Self.row - line
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = font
        view.defaultParagraphStyle = paragraph
        view.typingAttributes = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor(textColor)]
        view.textContainerInset = NSSize(width: 0, height: floor((Self.row - line) / 2))
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.setAccessibilityLabel("일기 본문")
        view.string = text
        view.textStorage?.setAttributes(view.typingAttributes, range: NSRange(location: 0, length: (text as NSString).length))
        view.delegate = context.coordinator

        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = view
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? PaperView else { return }
        context.coordinator.text = $text
        // Never replace text while Korean input is still being composed.
        if view.string != text && !view.hasMarkedText() { view.string = text }
        view.textColor = NSColor(textColor)
        view.insertionPointColor = NSColor(caretColor)
        view.ruleColor = NSColor(ruleColor)
    }
}

struct MoodGrid: View {
    @Environment(\.palette) var p
    @Binding var mood: Mood?
    var didSelect: (() -> Void)? = nil
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 8) {
            ForEach(Mood.allCases) { value in
                Button {
                    mood = mood == value ? nil : value
                    didSelect?()
                } label: {
                    // Without a tile or a label, the unselected turtles fade to show the choice.
                    Art(name: value.mark, fallback: "face.smiling", width: 56, height: 41)
                        .playful(.turtle)
                        .opacity(mood == nil || mood == value ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.25), value: mood)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .contentShape(Rectangle())
                }.buttonStyle(PlayButtonStyle()).help(value.label).accessibilityLabel(value.label)
                    .accessibilityAddTraits(mood == value ? .isSelected : [])
            }
        }
    }
}
struct ShareJournal: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    let entry: JournalEntry
    var body: some View {
        SheetBody(title: "기록 공유", width: 548) {
            ScrollView { shareCard }.frame(maxHeight: 420)
        } footer: {
            ActionButton(title: "닫기") { dismiss() }.keyboardShortcut(.cancelAction)
            ShareLink(item: entry.day.fullLabel + "\n\n" + entry.text) { Text("텍스트 공유") }
                .buttonStyle(ActionStyle())
            ActionButton(title: "이미지 저장", icon: "square.and.arrow.down", tone: .primary, action: export)
        }
    }
    var shareCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(entry.day.fullLabel).font(.eong(22, .semibold))
            JournalMeta(entry: entry)
            if let photo = entry.photo { PhotoTile(data: photo, size: 180) }
            Text(entry.text).font(.eong(17)).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
            Label("엉금엉금", systemImage: "tortoise").font(.eong(15, .semibold)).foregroundStyle(p.greenText)
        }
        .foregroundStyle(p.text).padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(p.page, in: .rect(cornerRadius: 8))
    }
    func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "엉금엉금-\(entry.day.id).png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let renderer = ImageRenderer(content: shareCard.frame(width: 490).environment(\.palette, p))
        renderer.scale = 2
        guard let cg = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
            store.message = "이미지를 만들 수 없어요."; return
        }
        do { try png.write(to: url, options: .atomic); dismiss() }
        catch { store.message = error.localizedDescription }
    }
}
