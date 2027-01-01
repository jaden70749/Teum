import AppKit
import Carbon.HIToolbox
import EventKit

// MARK: - 스크린샷 자동 담기
// 맥은 스크린샷 파일에 표시를 남긴다. Spotlight에게 그 표시가 있는 새 파일이 생기면 알려 달라고 한다.

@MainActor
final class ScreenshotWatcher: NSObject {
    var onShot: ((URL) -> Void)?
    private let query = NSMetadataQuery()
    private var seen: Set<String> = []

    func setRunning(_ run: Bool) {
        guard run != query.isStarted else { return }
        guard run else { return query.stop() }
        query.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
        query.searchScopes = [NSMetadataQueryUserHomeScope]
        NotificationCenter.default.removeObserver(self)
        NotificationCenter.default.addObserver(self, selector: #selector(updated(_:)), name: .NSMetadataQueryDidUpdate, object: query)
        query.start()
    }

    @objc private func updated(_ note: Notification) {
        let added = note.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []
        for item in added {
            guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String, !seen.contains(path) else { continue }
            seen.insert(path)
            // 다른 폴더에서 옮겨 온 예전 스크린샷은 건너뛴다
            let made = item.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date ?? Date()
            if Date().timeIntervalSince(made) < 60 { onShot?(URL(fileURLWithPath: path)) }
        }
    }
}

// MARK: - 단축키

@MainActor
final class HotKey {
    enum Choice: Int, CaseIterable {
        case none, controlOptionN, optionSpace, shiftCommandSpace

        var name: String { [tr("없음", "None"), "⌃⌥ N", "⌥ Space", "⇧⌘ Space"][rawValue] }
        var key: Int { self == .controlOptionN ? kVK_ANSI_N : kVK_Space }
        var modifiers: Int {
            switch self {
            case .none: return 0
            case .controlOptionN: return controlKey | optionKey
            case .optionSpace: return optionKey
            case .shiftCommandSpace: return shiftKey | cmdKey
            }
        }
    }

    static var onPress: (() -> Void)?
    private var reference: EventHotKeyRef?
    private var isListening = false
    private var current = Choice.none

    func use(_ choice: Choice) {
        guard choice != current else { return }
        current = choice
        if let old = reference { UnregisterEventHotKey(old) }
        reference = nil
        guard choice != .none else { return }
        listen()
        let id = EventHotKeyID(signature: 0x4E484B59, id: 1)
        RegisterEventHotKey(UInt32(choice.key), UInt32(choice.modifiers), id, GetApplicationEventTarget(), 0, &reference)
    }

    private func listen() {
        guard !isListening else { return }
        isListening = true
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKey.onPress?() }
            return 0
        }, 1, &kind, nil, nil)
    }
}

// MARK: - 다음 일정 (맥 캘린더)

@MainActor
final class Agenda {
    struct Item: Equatable, Sendable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        var link: URL?          // 화상 회의 주소
        // 시작 10분 전부터 끝날 때까지 바로 들어갈 수 있다
        var joinLink: URL? { start.timeIntervalSinceNow <= 600 && end > Date() ? link : nil }
    }

    private let store = EKEventStore()
    private(set) var items: [Item] = []
    var onChange: (() -> Void)?
    var onSoon: ((Item) -> Void)?
    private var lastLoad = Date.distantPast
    private var announced: Set<String> = []

    // 3은 "모든 일정 보기 허용"이다. 이름은 macOS 버전마다 다르지만 값은 같다.
    var isAllowed: Bool { EKEventStore.authorizationStatus(for: .event).rawValue == 3 }
    var next: Item? { items.first }

    // 사용자가 연결을 눌렀을 때만 권한을 물어본다
    func connect() {
        guard EKEventStore.authorizationStatus(for: .event) == .notDetermined else {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"), !isAllowed {
                NSWorkspace.shared.open(url)
            }
            return load()
        }
        let done: @Sendable (Bool, Error?) -> Void = { _, _ in
            DispatchQueue.main.async { [weak self] in self?.load() }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: done)
        } else {
            store.requestAccess(to: .event, completion: done)
        }
    }

    func loadIfNeeded() {
        if Date().timeIntervalSince(lastLoad) > 20 { load() }
    }

    // 지금부터 이틀 안의 일정. 하루 종일 이어지는 일정은 뺀다.
    func load() {
        lastLoad = Date()
        guard isAllowed else {
            items = []
            onChange?()
            return
        }
        let now = Date()
        let search = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(48 * 3600), calendars: nil)
        items = store.events(matching: search)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(6)
            .map { Item(id: "\($0.eventIdentifier ?? "")-\($0.startDate.timeIntervalSince1970)", title: $0.title ?? tr("제목 없는 일정", "Untitled event"),
                        start: $0.startDate, end: $0.endDate, link: Meeting.link(in: [$0.url?.absoluteString, $0.location, $0.notes])) }
        onChange?()

        // 10분 안에 시작하는 일정은 한 번만 알린다
        if let soon = items.first(where: { $0.start > now && $0.start.timeIntervalSince(now) <= 600 && !announced.contains($0.id) }) {
            announced.insert(soon.id)
            if Prefs[.agendaAlert] { onSoon?(soon) }
        }
    }

    // "10분 뒤", "오후 3:00", "내일 9:00"처럼 읽기 쉽게 바꾼다
    static func phrase(secondsLeft: Double, daysLater: Int, clock: String) -> String {
        if secondsLeft <= 0 { return tr("진행 중", "Now") }
        let minutes = Int((secondsLeft / 60).rounded(.up))
        if minutes < 60 { return tr("\(minutes)분 뒤", "In \(minutes) min") }
        if daysLater <= 0 { return clock }
        return (daysLater == 1 ? tr("내일 ", "Tomorrow ") : tr("모레 ", "In 2 days ")) + clock
    }

    private static let clockFormat = DateFormatter()

    static func clock(_ date: Date) -> String {
        clockFormat.locale = Prefs.locale
        clockFormat.dateFormat = Prefs[.clock24] ? "H:mm" : Prefs.isKorean ? "a h:mm" : "h:mm a"
        return clockFormat.string(from: date)
    }

    static func when(_ item: Item) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: item.start)).day ?? 0
        return phrase(secondsLeft: item.start.timeIntervalSinceNow, daysLater: days, clock: clock(item.start))
    }
}

// MARK: - 클립보드 기록
// 복사한 글을 최근 순서로 기억한다. 디스크에 저장하지 않아서 앱을 끄면 사라진다.

@MainActor
final class ClipStore {
    struct Clip: Equatable {
        let id: Int
        let text: String
    }

    private(set) var clips: [Clip] = []
    var onChange: (() -> Void)?
    private var stamp = NSPasteboard.general.changeCount
    private var count = 0

    // 암호 관리 앱이 "기록하지 말라"고 표시한 것은 건너뛴다
    static func isSecret(_ types: [String]) -> Bool {
        types.contains { ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                          "com.agilebits.onepassword"].contains($0) }
    }

    func check() {
        let board = NSPasteboard.general
        guard board.changeCount != stamp else { return }
        stamp = board.changeCount
        guard !Self.isSecret((board.types ?? []).map { $0.rawValue }), let text = board.string(forType: .string) else { return }
        add(text)
    }

    func add(_ text: String) {
        guard text.contains(where: { !$0.isWhitespace }), text.count <= 20_000 else { return }
        clips.removeAll { $0.text == text }         // 같은 글은 맨 앞으로 옮긴다
        count += 1
        clips.insert(Clip(id: count, text: text), at: 0)
        clips = Array(clips.prefix(20))
        onChange?()
    }

    // 고른 글을 다시 복사해 둔다
    func use(_ clip: Clip) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(clip.text, forType: .string)
        stamp = board.changeCount
        add(clip.text)
    }

    func clear() {
        clips = []
        onChange?()
    }

    func remove(_ ids: [Int]) {
        clips.removeAll { ids.contains($0.id) }
        onChange?()
    }

    // 지금 쓰던 앱에 ⌘V를 눌러 준다. 손쉬운 사용 권한이 있을 때만 된다.
    static func pressPaste() {
        for isDown in [true, false] {
            let key = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: isDown)
            key?.flags = .maskCommand
            key?.post(tap: .cghidEventTap)
        }
    }
}
