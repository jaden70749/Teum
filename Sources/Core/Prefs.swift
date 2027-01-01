import AppKit

// MARK: - 저장되는 설정

enum Prefs {
    // 켜고 끄는 설정. 이름이 그대로 저장되고, 앱을 다시 켜도 유지된다.
    enum Flag: String, CaseIterable {
        case hoverToOpen, gestures, haptics, keepAwake      // 일반
        case glow, shadow                                   // 모양
        case music, timer, shelf, mirror, memo              // 기능
        case liveMusic, peek, artwork                       // 음악
        case openWhenDone                                   // 타이머
        case removeAfterDrag                                // 보관함
        case hud, power, replaceHUD, hudPercent             // 밝기와 음량
        case clock24, calendarMonth                         // 시계와 달력
        case mirrorFlip                                     // 거울
        case autoUpdate                                     // 앱
        case clipboard, agendaAlert, earphones, screenshots, keyboard // 클립보드와 알림
        case stayFixed                                      // 디스플레이

        var defaultValue: Bool { ![.hoverToOpen, .keepAwake, .replaceHUD, .clock24, .calendarMonth].contains(self) }
    }

    // 막대로 조절하는 설정
    enum Number: String, CaseIterable {
        case speed, openWidth, closedCorner, openCorner, cardAlpha, glowStrength
        case hoverDelay, leaveDelay, peekSeconds, hudSeconds, memoSize, timerMinutes

        var range: ClosedRange<Double> {
            switch self {
            case .speed: return 0.6...1.8
            case .openWidth: return 620...800
            case .closedCorner: return 6...16
            case .openCorner: return 16...46
            case .cardAlpha: return 0...0.18
            case .glowStrength: return 0.1...0.8
            case .hoverDelay: return 0...1
            case .leaveDelay: return 0...2
            case .peekSeconds: return 1...6
            case .hudSeconds: return 0.6...4
            case .memoSize: return 11...22
            case .timerMinutes: return 1...90
            }
        }
        var start: Double {
            switch self {
            case .speed: return 1
            case .openWidth: return 660
            case .closedCorner: return 14
            case .openCorner: return 34
            case .cardAlpha: return 0.065
            case .glowStrength: return 0.42
            case .hoverDelay: return 0.15
            case .leaveDelay: return 0.15
            case .peekSeconds: return 2.8
            case .hudSeconds: return 1.4
            case .memoSize: return 14
            case .timerMinutes: return 25
            }
        }
        // 설정 창에서 바꿀 수 있는 것. 나머지는 정해 둔 값을 쓴다.
        var isAdjustable: Bool { [.speed, .memoSize, .timerMinutes].contains(self) }

        func text(_ value: Double) -> String {
            switch self {
            case .speed: return String(format: tr("%.1f배", "%.1f×"), value)
            case .timerMinutes: return tr("\(Int(value.rounded()))분", "\(Int(value.rounded())) min")
            default: return "\(Int(value.rounded()))"
            }
        }
    }

    static subscript(number: Number) -> CGFloat {
        get {
            guard number.isAdjustable else { return CGFloat(number.start) }
            return CGFloat(min(max(store.double(forKey: number.rawValue), number.range.lowerBound), number.range.upperBound))
        }
        set { store.set(Double(newValue), forKey: number.rawValue) }
    }

    // 꾸미기. 각각 몇 번째 모양을 골랐는지 저장한다.
    enum Look: String, CaseIterable {
        case barStyle, barTheme, waveStyle, cardStyle, edgeStyle, calendarStyle

        var names: [String] {
            switch self {
            case .barStyle: return [tr("기본", "Default"), tr("그라데이션", "Gradient"), tr("칸", "Blocks"), tr("점", "Dots")]
            case .barTheme: return Theme.all.map { $0.name }
            case .waveStyle: return [tr("막대", "Bars"), tr("점", "Dots"), tr("물결", "Wave")]
            case .cardStyle: return [tr("기본", "Default"), tr("투명", "Clear"), tr("테두리", "Outline"), tr("색 입히기", "Tinted")]
            case .edgeStyle: return [tr("없음", "None"), tr("은은하게", "Subtle"), tr("강조 색", "Accent"), tr("앨범 색", "Album")]
            case .calendarStyle: return [tr("종이 달력", "Paper"), tr("기본 위젯", "Widget")]
            }
        }
    }

    static subscript(look: Look) -> Int {
        get { min(max(store.integer(forKey: look.rawValue), 0), look.names.count - 1) }
        set { store.set(newValue, forKey: look.rawValue) }
    }

    // 터미널로 켜든 앱으로 켜든 같은 설정을 쓴다
    static let store: UserDefaults = {
        if Bundle.main.bundleIdentifier == AppInfo.bundleID { return .standard }
        return UserDefaults(suiteName: AppInfo.bundleID) ?? .standard
    }()

    enum Motion: Int, CaseIterable {
        case calm, standard, bouncy
        var name: String { [tr("차분하게", "Calm"), tr("기본", "Default"), tr("통통 튀게", "Bouncy")][rawValue] }
        // 속도 설정을 곱해도 튀는 정도는 그대로이고 걸리는 시간만 달라진다
        var stiffness: CGFloat { [105, 135, 150][rawValue] * Prefs.speed * Prefs.speed }     // 클수록 빠르게 펼쳐진다
        var damping: CGFloat { [20.5, 17, 14.5][rawValue] * Prefs.speed }                    // 작을수록 더 튄다
    }

    // 노치에 보여 줄 음악 앱
    enum Source: Int, CaseIterable {
        case automatic, spotify, youtubeMusic, appleMusic
        var name: String { [tr("자동 (재생 중인 앱)", "Auto (playing app)"), "Spotify", "YouTube Music", "Apple Music"][rawValue] }

        // 재생 중인 앱이 고른 앱과 같은지 확인한다
        func matches(_ bundle: String?) -> Bool {
            let id = (bundle ?? "").lowercased()
            switch self {
            case .automatic: return true
            case .spotify: return id == "com.spotify.client"
            case .appleMusic: return id == "com.apple.music"
            case .youtubeMusic:
                // 유튜브 뮤직은 브라우저에서 재생되므로 브라우저인지 본다
                let browsers = ["youtube", "chrome", "safari", "webkit", "firefox", "edgemac", "thebrowser", "brave",
                                "whale", "opera", "vivaldi"]
                return browsers.contains { id.contains($0) }
            }
        }
    }

    static let accents: [NSColor] = [.systemOrange, .systemRed, .systemPink, .systemPurple, .systemBlue, .systemTeal, .systemGreen]
    static var accentNames: [String] { [tr("주황", "Orange"), tr("빨강", "Red"), tr("분홍", "Pink"), tr("보라", "Purple"), tr("파랑", "Blue"), tr("청록", "Teal"), tr("초록", "Green")] }

    private static let silence = "없음"         // 저장할 때 쓰는 이름이라 언어가 바뀌어도 그대로다
    static let sounds = ["Glass", "Hero", "Ping", "Submarine", "Funk", silence]
    static var soundNames: [String] { sounds.map { $0 == silence ? tr("없음", "None") : $0 } }

    enum Language: Int, CaseIterable {
        case system, korean, english
        var name: String { [tr("맥과 같게", "Same as Mac"), "한국어", "English"][rawValue] }
    }
    static var language: Language {
        get { Language(rawValue: store.integer(forKey: "language")) ?? .system }
        set {
            store.set(newValue.rawValue, forKey: "language")
            isKorean = usesKorean()
        }
    }
    private(set) static var isKorean = usesKorean()
    static var locale: Locale { Locale(identifier: isKorean ? "ko_KR" : "en_US") }

    private static func usesKorean() -> Bool {
        switch language {
        case .korean: return true
        case .english: return false
        case .system: return Locale.preferredLanguages.first?.hasPrefix("ko") ?? true
        }
    }

    static func prepare() {
        var values: [String: Any] = ["motion": Motion.standard.rawValue, "accent": 0, "source": 0, "sound": "Glass", "hotKey": 1,
                                     "widgets": [WidgetKind.music.rawValue, WidgetKind.calendar.rawValue]]
        for flag in Flag.allCases { values[flag.rawValue] = flag.defaultValue }
        for number in Number.allCases { values[number.rawValue] = number.start }
        store.register(defaults: values)

        // NotchHub라는 이름이었을 때의 설정과 메모를 한 번만 옮겨 온다
        guard !store.bool(forKey: "imported") else { return }
        for (key, value) in UserDefaults.standard.persistentDomain(forName: "com.notchhub.app") ?? [:] { store.set(value, forKey: key) }
        store.set(true, forKey: "imported")
    }

    // 메모와 언어를 뺀 모든 설정을 처음 상태로 되돌린다
    static func reset() {
        let others = ["motion", "accent", "source", "sound", "widgets", "tabOrder", "idleLeft", "idleRight", "batteryStyle", "hotKey",
                      "displayMode", "chosenDisplays"]
            + Look.allCases.map { $0.rawValue }
        let keys = Flag.allCases.map { $0.rawValue } + Number.allCases.map { $0.rawValue } + others
        keys.forEach { store.removeObject(forKey: $0) }
    }

    static subscript(flag: Flag) -> Bool {
        get { Prefs.store.bool(forKey: flag.rawValue) }
        set { Prefs.store.set(newValue, forKey: flag.rawValue) }
    }
    static var motion: Motion {
        get { Motion(rawValue: Prefs.store.integer(forKey: "motion")) ?? .standard }
        set { Prefs.store.set(newValue.rawValue, forKey: "motion") }
    }
    static var source: Source {
        get { Source(rawValue: Prefs.store.integer(forKey: "source")) ?? .automatic }
        set { Prefs.store.set(newValue.rawValue, forKey: "source") }
    }
    static var speed: CGFloat { Prefs[.speed] }

    // 펼친 노치 오른쪽 위의 배터리
    enum BatteryStyle: Int, CaseIterable {
        case both, iconOnly, percentOnly, hidden
        var name: String { [tr("아이콘과 퍼센트", "Icon and percent"), tr("아이콘만", "Icon only"), tr("퍼센트만", "Percent only"), tr("숨기기", "Hidden")][rawValue] }
    }
    static var batteryStyle: BatteryStyle {
        get { BatteryStyle(rawValue: store.integer(forKey: "batteryStyle")) ?? .both }
        set { store.set(newValue.rawValue, forKey: "batteryStyle") }
    }
    enum DisplayMode: Int, CaseIterable {
        case automatic, all, pointer, chosen
        var name: String { [tr("자동 (노치 있는 화면)", "Auto (notched screen)"), tr("모든 화면", "All screens"), tr("마우스가 있는 화면", "Screen with the pointer"), tr("직접 고르기", "Choose")][rawValue] }
    }
    static var displayMode: DisplayMode {
        get { DisplayMode(rawValue: store.integer(forKey: "displayMode")) ?? .automatic }
        set { store.set(newValue.rawValue, forKey: "displayMode") }
    }
    static var chosenDisplays: [String] {
        get { store.stringArray(forKey: "chosenDisplays") ?? [] }
        set { store.set(newValue, forKey: "chosenDisplays") }
    }
    static var hotKey: HotKey.Choice {
        get { HotKey.Choice(rawValue: store.integer(forKey: "hotKey")) ?? .none }
        set { store.set(newValue.rawValue, forKey: "hotKey") }
    }
    static var accentIndex: Int {
        get { min(max(Prefs.store.integer(forKey: "accent"), 0), accents.count - 1) }
        set { Prefs.store.set(newValue, forKey: "accent") }
    }
    static var widgets: [WidgetKind] {
        get {
            var list: [WidgetKind] = []
            for name in Prefs.store.stringArray(forKey: "widgets") ?? [] {
                // 예전 버전에서는 음악 위젯이 크기별로 나뉘어 있었다
                guard let kind = WidgetKind(rawValue: name.hasPrefix("music") ? "music" : name), !list.contains(kind) else { continue }
                if list.reduce(kind.slots, { $0 + $1.slots }) <= WidgetKind.slotCount { list.append(kind) }
            }
            return list
        }
        set { Prefs.store.set(newValue.map { $0.rawValue }, forKey: "widgets") }
    }

    // 홈에 위젯을 넣거나 뺀다. 자리가 모자라면 그대로 두고 false를 돌려준다.
    static func toggleWidget(_ kind: WidgetKind) -> Bool {
        var list = visibleWidgets
        if let index = list.firstIndex(of: kind) {
            list.remove(at: index)
        } else {
            guard list.reduce(kind.slots, { $0 + $1.slots }) <= WidgetKind.slotCount else { return false }
            if kind == .music {
                Prefs[.music] = true
                list.insert(kind, at: 0)
            } else {
                list.append(kind)
            }
        }
        widgets = list
        return true
    }

    // 음악 기능을 꺼 두었으면 음악 위젯은 빼고 보여 준다
    static var visibleWidgets: [WidgetKind] { widgets.filter { Prefs[.music] || $0 != .music } }

    // 음악이나 타이머가 없을 때 접힌 노치 양옆에 보여 줄 것
    enum IdleItem: Int, CaseIterable {
        case none, time, date, battery
        var name: String { [tr("없음", "None"), tr("시간", "Time"), tr("날짜", "Date"), tr("배터리", "Battery")][rawValue] }
    }
    static var idleLeft: IdleItem {
        get { IdleItem(rawValue: Prefs.store.integer(forKey: "idleLeft")) ?? .none }
        set { Prefs.store.set(newValue.rawValue, forKey: "idleLeft") }
    }
    static var idleRight: IdleItem {
        get { IdleItem(rawValue: Prefs.store.integer(forKey: "idleRight")) ?? .none }
        set { Prefs.store.set(newValue.rawValue, forKey: "idleRight") }
    }
    static var sound: String {
        get { Prefs.store.string(forKey: "sound") ?? "Glass" }
        set { Prefs.store.set(newValue, forKey: "sound") }
    }
}

// MARK: - 색 조합

struct Theme {
    private let korean: String
    private let english: String
    var name: String { tr(korean, english) }
    private let fixed: [NSColor]?       // 없으면 그때그때 달라지는 색

    static var albumTint = NSColor.white    // 지금 듣는 노래의 앨범 색

    static let all: [Theme] = [
        Theme(korean: "흰색", english: "White", fixed: [rgb(0xB9BDC7), .white]),
        Theme(korean: "강조 색", english: "Accent", fixed: nil),
        Theme(korean: "앨범 색", english: "Album", fixed: nil),
        Theme(korean: "노을", english: "Sunset", fixed: [rgb(0xFFB347), rgb(0xFF4E88)]),
        Theme(korean: "바다", english: "Ocean", fixed: [rgb(0x43E0D0), rgb(0x2F7BFF)]),
        Theme(korean: "숲", english: "Forest", fixed: [rgb(0xD4F25A), rgb(0x22C27A)]),
        Theme(korean: "라벤더", english: "Lavender", fixed: [rgb(0x8E9BFF), rgb(0xE77BFF)]),
        Theme(korean: "무지개", english: "Rainbow", fixed: [rgb(0xFF5F6D), rgb(0xFFC371), rgb(0x6EE7A0), rgb(0x5AB2FF), rgb(0xC084FC)]),
    ]

    private static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    var colors: [NSColor] {
        if let fixed = fixed { return fixed }
        let base = english == "Album" ? Theme.albumTint : Style.accent
        return [base.blended(withFraction: 0.45, of: .white) ?? base, base]
    }

    static func colors(at index: Int) -> [NSColor] { all[min(max(index, 0), all.count - 1)].colors }

    // 0~1 사이의 위치에 해당하는 색
    static func color(in colors: [NSColor], at place: CGFloat) -> NSColor {
        guard let first = colors.first, colors.count > 1 else { return colors.first ?? .white }
        let spot = min(max(place, 0), 1) * CGFloat(colors.count - 1)
        let index = min(Int(spot), colors.count - 2)
        return colors[index].blended(withFraction: spot - CGFloat(index), of: colors[index + 1]) ?? first
    }
}
