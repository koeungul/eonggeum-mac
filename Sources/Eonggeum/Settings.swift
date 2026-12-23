import AppKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

@MainActor
enum DeviceLock {
    static func authenticate(_ reason: String) async throws -> Bool {
        let context = LAContext()
        var failure: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &failure) else {
            throw failure ?? LAError(.authenticationFailed)
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }
}

enum Reminders {
    static let id = "net.eonggeum.mac.daily"
    enum Permission { case allowed, undecided, denied }
    static func permission() async -> Permission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional: .allowed
        case .notDetermined: .undecided
        default: .denied
        }
    }
    // Returns only after the person answers the macOS permission banner.
    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
    static func apply(_ config: Preferences) async throws {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard config.reminders, config.planReminder || config.journalReminder,
              await permission() == .allowed else { return }
        let content = UNMutableNotificationContent()
        content.title = "엉금엉금"
        if config.planReminder && config.journalReminder {
            content.body = "오늘의 계획을 확인하고 하루를 기록해 보세요."
        } else if config.planReminder { content.body = "오늘의 하루 계획을 확인해 보세요." }
        else { content.body = "오늘의 하루를 기록해 보세요." }
        content.sound = .default
        let date = DateComponents(hour: config.reminderHour, minute: config.reminderMinute)
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: true)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

private enum SettingsSheet: Identifiable {
    case profile, reminder, backup
    var id: String { String(describing: self) }
}
struct SettingsView: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.palette) var p
    @Environment(\.pageLayout) var layout
    @Binding var lockEnabled: Bool
    var lockNow: () -> Void
    @ViewState private var sheet: SettingsSheet?
    @ViewState private var stagedBackup: Notebook?
    @ViewState private var backupAlert = false
    @ViewState private var working = false
    @ViewState private var result: String?
    @ViewState private var permission = Reminders.Permission.allowed
    @ViewState private var asking = false
    var config: Preferences { store.book.settings }
    var body: some View {
        VStack(alignment: .leading, spacing: layout.verticalGap) {
            HStack {
                Text("설정").font(.eong(26, .semibold))
                Spacer()
                if let result {
                    Label(result, systemImage: "checkmark").font(.eong(15, .medium)).foregroundStyle(p.greenText)
                        .padding(10).background(p.leaf, in: .rect(cornerRadius: 6))
                }
            }.frame(minHeight: 48)
            Columns(leadingWidth: min(384, layout.leftWidth)) {
                profile
            } trailing: {
                VStack(spacing: 18) { notifications; data; appearance; companion }
            }
        }
        .onAppear { if config.reminders { refreshReminders() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if config.reminders { refreshReminders() }
        }
        .sheet(item: $sheet) { state in
            switch state {
            case .profile: ProfileSheet(config: config)
            case .reminder: ReminderSheet(config: config) { refreshReminders() }
            case .backup:
                SheetBody(title: "데이터 백업", width: 470) {
                    FieldLabel(text: "목표, 하루 계획, 메모, 일기와 첨부 사진을 한 파일로 보관해요.")
                    ActionButton(title: "백업 파일 내보내기", icon: "square.and.arrow.up", action: exportBackup)
                } footer: {
                    ActionButton(title: "닫기") { sheet = nil }
                }
            }
        }
        .alert("백업 파일의 기록을 불러올까요?", isPresented: $backupAlert) {
            Button("취소", role: .cancel) { stagedBackup = nil }
            Button("불러오기", role: .destructive) {
                guard let backup = stagedBackup else { return }
                defer { stagedBackup = nil }
                do {
                    try store.restore(backup)
                    result = "백업 파일을 불러왔어요"
                    refreshReminders()
                } catch { store.message = error.localizedDescription }
            }
        } message: { Text("지금 기록이 백업 파일의 내용으로 바뀌어요. 바뀌기 전 기록은 저장 폴더에 따로 보관돼요.") }
    }
    var profile: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                CardHeadline(title: "프로필") {
                    ActionButton(title: "수정", icon: "pencil") { sheet = .profile }
                }
                HStack(spacing: 16) {
                    if let photo = config.profileImage { PhotoTile(data: photo, size: 50).clipShape(Circle()) }
                    else { Art(name: "avatar", fallback: "person.crop.circle.fill", width: 50, height: 50).playful(.turtle, tappable: true) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(config.name).font(.eong(18, .semibold))
                        if let birthday = config.birthday { FieldLabel(text: birthday.id.replacingOccurrences(of: "-", with: ".")) }
                    }
                }
            }
        }
    }
    var notifications: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                CardHeadline(title: "알림") { EmptyView() }
                rowToggle("알림", value: config.reminders) { value in
                    store.settings { $0.reminders = value }; refreshReminders()
                }
                if config.reminders && permission != .allowed { permissionHint }
                divider
                rowButton("알림 시간", subtitle: reminderLabel) { sheet = .reminder }
                divider
                rowToggle("다이어리 알림", value: config.planReminder) { value in
                    store.settings { $0.planReminder = value }; refreshReminders()
                }.disabled(!config.reminders)
                divider
                rowToggle("하루기록 알림", value: config.journalReminder) { value in
                    store.settings { $0.journalReminder = value }; refreshReminders()
                }.disabled(!config.reminders)
            }
        }
    }
    var data: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                CardHeadline(title: "데이터") { EmptyView() }
                rowButton("데이터 백업") { sheet = .backup }
                divider
                rowButton("백업 파일 불러오기", action: selectBackup)
                divider
                rowToggle("자동 백업", value: config.autoBackup) { value in store.settings { $0.autoBackup = value } }
                divider
                rowToggle("앱 잠금", value: lockEnabled, disabled: working, action: toggleLock)
                divider
                if lockEnabled {
                    rowButton("지금 잠그기", subtitle: "Mac 인증", action: lockNow)
                    divider
                }
                rowButton("저장 폴더 열기") {
                    do {
                        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
                        NSWorkspace.shared.activateFileViewerSelecting([store.directory])
                    } catch { store.message = error.localizedDescription }
                }
            }
        }
    }
    var appearance: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                CardHeadline(title: "화면 테마") { EmptyView() }
                rowPicker("밝기", options: Appearance.allCases, value: config.appearance, label: \.rawValue) { value in
                    store.settings { $0.appearance = value }
                }
                divider
                ColorRow(title: "배경색", presets: PageColor.presets, current: config.lightPage ?? PageColor.standard,
                         fit: PageColor.readable, fitNote: "글자가 잘 보이도록 고른 색을 더 밝게 적용했어요.",
                         note: p.dark ? "배경색은 밝은 테마일 때 보여요." : nil) { hex in
                    store.settings { $0.lightPage = hex == PageColor.standard ? nil : hex }
                }
                divider
                ColorRow(title: "꽃 색", presets: FlowerColor.presets, current: config.flower ?? FlowerColor.standard,
                         flowers: true, fit: FlowerColor.visible, fitNote: "꽃이 잘 보이도록 고른 색을 조금 조절했어요.") { hex in
                    store.settings { $0.flower = hex == FlowerColor.standard ? nil : hex }
                }
                divider
                rowPicker("계절", options: Season.allCases, value: config.season ?? .basic, label: \.rawValue) { value in
                    store.settings { $0.season = value }
                }
            }
        }
    }
    func rowPicker<Option: Hashable & Identifiable>(_ title: String, options: [Option], value: Option,
                                                    label: KeyPath<Option, String>, action: @escaping (Option) -> Void) -> some View {
        HStack {
            Text(title).font(.eong(18, .medium)).accessibilityHidden(true)
            Spacer(minLength: 16)
            Picker(title, selection: Binding(get: { value }, set: action)) {
                ForEach(options) { Text($0[keyPath: label]).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).fixedSize()
        }.frame(minHeight: 64)
    }
    var companion: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                CardHeadline(title: "반려거북이") { EmptyView() }
                rowToggle("화면에서 함께 지내기", value: !store.pet.hidden) { value in store.pet { $0.hidden = !value } }
            }
        }
    }
    var divider: some View { Rectangle().fill(p.line).frame(height: 1) }
    var reminderLabel: String {
        var components = DateComponents()
        components.hour = config.reminderHour; components.minute = config.reminderMinute
        let time = Calendar.current.date(from: components) ?? Date()
        return time.formatted(.dateTime.hour().minute().locale(Locale(identifier: "ko_KR")))
    }
    func rowButton(_ title: String, subtitle: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.eong(18, .medium))
                Spacer()
                if let subtitle { FieldLabel(text: subtitle) }
                Image(systemName: "chevron.right").foregroundStyle(p.icon)
            }.frame(minHeight: 64).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    func rowToggle(_ title: String, value: Bool, disabled: Bool = false, action: @escaping (Bool) -> Void) -> some View {
        HStack {
            Text(title).font(.eong(18, .medium)).accessibilityHidden(true)
            Spacer(minLength: 16)
            Toggle(title, isOn: Binding(get: { value }, set: action))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.regular)
                .tint(p.green)
                .fixedSize()
                .accessibilityLabel(title)
        }
        .frame(minHeight: 64)
        .disabled(disabled)
    }
    var permissionHint: some View {
        HStack(spacing: 12) {
            Text(permission == .undecided
                 ? "화면 오른쪽 위에 뜬 알림에서 ‘허용’을 눌러 주세요. 안 보이면 시스템 설정에서 켤 수 있어요."
                 : "Mac에서 엉금엉금 알림이 꺼져 있어요. 시스템 설정에서 허용하면 알림이 와요.")
                .font(.eong(15)).foregroundStyle(p.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ActionButton(title: "설정 열기") {
                let id = Bundle.main.bundleIdentifier ?? ""
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
                    NSWorkspace.shared.open(url)
                }
            }
        }.padding(.bottom, 12)
    }
    func refreshReminders() {
        Task { @MainActor in
            do {
                permission = await Reminders.permission()
                try await Reminders.apply(config)
                guard config.reminders, permission == .undecided, !asking else { return }
                asking = true
                await Reminders.requestPermission()
                asking = false
                // Settings may have changed while the banner was open, so use the current ones.
                permission = await Reminders.permission()
                try await Reminders.apply(config)
            } catch { store.message = error.localizedDescription }
        }
    }
    func toggleLock(_ value: Bool) {
        working = true
        Task { @MainActor in
            defer { working = false }
            do {
                if try await DeviceLock.authenticate(value ? "엉금엉금 앱 잠금을 설정합니다." : "엉금엉금 앱 잠금을 해제합니다.") {
                    lockEnabled = value
                }
            } catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) {
                return
            } catch { store.message = error.localizedDescription }
        }
    }
    func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "엉금엉금-백업-\(Day.today.id).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try store.backup(to: url); sheet = nil; result = "백업 파일을 저장했어요" }
        catch { store.message = error.localizedDescription }
    }
    func selectBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            stagedBackup = try store.previewBackup(at: url)
            backupAlert = true
        } catch { store.message = error.localizedDescription }
    }
}

/// Ready-made colors plus the Mac's own color picker.
private struct ColorRow: View {
    @Environment(\.palette) private var p
    @ViewState private var picked: Color?
    @ViewState private var saving: Task<Void, Never>?
    let title: String
    let presets: [(name: String, hex: UInt32)]
    let current: UInt32
    var flowers = false
    let fit: (UInt32) -> UInt32
    let fitNote: String
    var note: String? = nil
    let save: (UInt32) -> Void

    var body: some View {
        let custom = !presets.contains { $0.hex == current }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Text(title).font(.eong(18, .medium)).accessibilityHidden(true)
                Spacer(minLength: 16)
                ForEach(presets, id: \.hex) { preset in
                    Button { choose(preset.hex) } label: {
                        swatch(preset.hex)
                            .frame(width: 22, height: 22)
                            .padding(3)
                            .overlay { if preset.hex == current { Circle().strokeBorder(p.green, lineWidth: 2) } }
                            .frame(width: 32, height: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(preset.name)
                    .accessibilityLabel("\(title) \(preset.name)")
                    .accessibilityAddTraits(preset.hex == current ? .isSelected : [])
                }
                ColorPicker("\(title) 직접 고르기", selection: Binding(get: { picked ?? Color(hex: current) }, set: pick),
                            supportsOpacity: false)
                    .labelsHidden().fixedSize().help("직접 고르기")
                    .padding(3)
                    .overlay { if custom { RoundedRectangle(cornerRadius: 8).strokeBorder(p.green, lineWidth: 2) } }
                    .padding(.leading, 6).padding(.trailing, -3)
            }.frame(minHeight: 64)
            if let text = note ?? (adjusted ? fitNote : nil) {
                Text(text).font(.eong(15)).foregroundStyle(p.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
            }
        }
    }
    @ViewBuilder private func swatch(_ hex: UInt32) -> some View {
        if flowers, let image = Media.image("flower6") {
            Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(Color(hex: hex)).padding(1)
        } else {
            Circle().fill(Color(hex: hex)).overlay { Circle().strokeBorder(Color.black.opacity(0.14), lineWidth: 1) }
        }
    }
    private var adjusted: Bool {
        guard let picked, let hex = PageColor.hex(picked) else { return false }
        return fit(hex) != hex
    }
    private func choose(_ hex: UInt32) {
        saving?.cancel()
        picked = nil
        save(hex)
    }
    /// The color panel reports every step of a drag, so save once it rests.
    private func pick(_ color: Color) {
        picked = color
        saving?.cancel()
        saving = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let hex = PageColor.hex(color) else { return }
            save(fit(hex))
        }
    }
}
struct ProfileSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    @ViewState private var name: String
    @ViewState private var birthday: Date
    @ViewState private var birthdayEnabled: Bool
    @ViewState private var photo: Data?
    init(config: Preferences) {
        _name = ViewState(wrappedValue: config.name)
        _birthday = ViewState(wrappedValue: config.birthday?.date ?? Date())
        _birthdayEnabled = ViewState(wrappedValue: config.birthday != nil)
        _photo = ViewState(wrappedValue: config.profileImage)
    }
    var body: some View {
        SheetBody(title: "프로필 수정") {
            HStack(spacing: 14) {
                if let photo { PhotoTile(data: photo, size: 58).clipShape(Circle()) }
                else { Art(name: "avatar", fallback: "person.crop.circle.fill", width: 58, height: 58) }
                ActionButton(title: "사진 변경", icon: "camera") {
                    do { if let image = try Media.selectPhoto() { photo = image } }
                    catch { store.message = error.localizedDescription }
                }
                if photo != nil { ActionButton(title: "기본 사진") { photo = nil } }
            }
            SoftField(title: "이름", text: $name)
            Toggle("생일 표시", isOn: $birthdayEnabled)
            if birthdayEnabled { DatePicker("생일", selection: $birthday, in: ...Date(), displayedComponents: .date) }
        } footer: {
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "저장", tone: .primary) {
                if store.settings({ config in
                    config.name = String(name.cleaned.prefix(30))
                    config.birthday = birthdayEnabled ? Day(birthday) : nil
                    config.profileImage = photo
                }) { dismiss() }
            }.keyboardShortcut(.defaultAction).disabled(name.cleaned.isEmpty)
        }
    }
}
struct ReminderSheet: View {
    @EnvironmentObject var store: NotebookStore
    @Environment(\.dismiss) var dismiss
    @ViewState private var date: Date
    let update: () -> Void
    init(config: Preferences, update: @escaping () -> Void) {
        self.update = update
        _date = ViewState(wrappedValue: Calendar.current.date(bySettingHour: config.reminderHour, minute: config.reminderMinute, second: 0, of: Date()) ?? Date())
    }
    var body: some View {
        SheetBody(title: "알림 시간", width: 428) {
            DatePicker("매일 알림", selection: $date, displayedComponents: .hourAndMinute)
        } footer: {
            ActionButton(title: "취소") { dismiss() }.keyboardShortcut(.cancelAction)
            ActionButton(title: "확인", tone: .primary) {
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                if store.settings({ config in
                    config.reminderHour = components.hour ?? 21
                    config.reminderMinute = components.minute ?? 0
                }) { update(); dismiss() }
            }.keyboardShortcut(.defaultAction)
        }
    }
}
