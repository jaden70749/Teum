import AppKit

// MARK: - 노치 위쪽의 탭

enum NotchTab: Int, CaseIterable {
    case home, timer, shelf, mirror, memo, clipboard

    var key: String { ["home", "timer", "shelf", "mirror", "memo", "clipboard"][rawValue] }
    var title: String { [tr("홈", "Home"), tr("타이머", "Timer"), tr("보관함", "Shelf"), tr("거울", "Mirror"), tr("메모", "Notes"), tr("클립보드", "Clipboard")][rawValue] }
    var symbol: String {
        ["house.fill", "timer", "tray.full.fill", "camera.fill", "note.text", "doc.on.clipboard.fill"][rawValue]
    }
    var flag: Prefs.Flag? { [nil, .timer, .shelf, .mirror, .memo, .clipboard][rawValue] }
    var isEnabled: Bool { flag.map { Prefs[$0] } ?? true }

    // 사용자가 정한 순서. 홈은 언제나 맨 앞이다.
    static var ordered: [NotchTab] {
        get {
            let saved = (Prefs.store.stringArray(forKey: "tabOrder") ?? []).compactMap { key in allCases.first { $0.key == key } }
            let known = saved.filter { $0 != .home }
            return [.home] + known + allCases.filter { $0 != .home && !known.contains($0) }
        }
        set { Prefs.store.set(newValue.map { $0.key }, forKey: "tabOrder") }
    }
}

// MARK: - 홈 화면 위젯

// 홈은 네 칸이다. 위젯이 적으면 남는 자리까지 커져서 화면을 꽉 채운다.
enum WidgetKind: String, CaseIterable {
    case music
    case calendar = "clock"         // 예전에 저장한 순서를 그대로 읽으려고 옛 이름을 쓴다
    case timer, awake, mirror, agenda, clipboard

    static let gap: CGFloat = 12
    static let slotCount = 4

    var name: String {
        switch self {
        case .music: return tr("음악", "Music")
        case .calendar: return tr("달력", "Calendar")
        case .timer: return tr("타이머", "Timer")
        case .awake: return tr("잠들지 않기", "Keep Awake")
        case .mirror: return tr("거울", "Mirror")
        case .agenda: return tr("다음 일정", "Next Event")
        case .clipboard: return tr("클립보드", "Clipboard")
        }
    }
    var symbol: String {
        switch self {
        case .music: return "music.note"
        case .calendar: return "calendar"
        case .timer: return "timer"
        case .awake: return "cup.and.saucer.fill"
        case .mirror: return "camera.fill"
        case .agenda: return "calendar.badge.clock"
        case .clipboard: return "doc.on.clipboard.fill"
        }
    }
    var slots: Int { self == .music ? 2 : 1 }     // 가장 작을 때 차지하는 칸 수. 자리가 남으면 더 커진다.

    // 위젯이 적으면 남는 자리까지 넓혀서 화면을 꽉 채운다.
    // 음악이나 거울이 있으면 그 위젯이 남는 자리를 갖고, 없으면 똑같이 나눈다.
    static func places(for kinds: [WidgetKind], width: CGFloat, gap: CGFloat) -> [(x: CGFloat, width: CGFloat)] {
        guard !kinds.isEmpty else { return [] }
        let slot = (width - gap * CGFloat(slotCount - 1)) / CGFloat(slotCount)
        func least(_ kind: WidgetKind) -> CGFloat { CGFloat(kind.slots) * slot + CGFloat(kind.slots - 1) * gap }
        let used = kinds.reduce(0) { $0 + least($1) } + gap * CGFloat(kinds.count - 1)
        let spare = max(width - used, 0)
        let greedy = kinds.firstIndex(of: .music) ?? kinds.firstIndex(of: .mirror)
        var x: CGFloat = 0
        return kinds.enumerated().map { index, kind in
            let extra = greedy == nil ? spare / CGFloat(kinds.count) : index == greedy ? spare : 0
            let size = least(kind) + extra
            defer { x += size + gap }
            return (x, size)
        }
    }
}

// 위젯들이 함께 쓰는 정보
@MainActor
final class WidgetContext {
    let music: MusicModel
    let timer: TimerModel
    let mirror: Mirror
    let agenda: Agenda
    let clips: ClipStore
    var mirrorChanged: () -> Void = {}
    var openTab: (WidgetKind) -> Void = { _ in }
    var prefsChanged: () -> Void = {}
    var editWidgets: () -> Void = {}

    init(music: MusicModel, timer: TimerModel, mirror: Mirror, agenda: Agenda, clips: ClipStore) {
        self.agenda = agenda
        self.clips = clips
        self.music = music
        self.timer = timer
        self.mirror = mirror
    }
}

class WidgetView: FlippedView {
    let kind: WidgetKind
    let context: WidgetContext
    var onTap: (() -> Void)?

    init(kind: WidgetKind, context: WidgetContext) {
        self.kind = kind
        self.context = context
        super.init(frame: NSRect(x: 0, y: 0, width: 137, height: Style.pageHeight))
        setAccessibilityLabel(kind.name)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func refresh() {}

    // 크기가 바뀔 때마다 안의 것들을 다시 놓는다
    func arrangeContents() {}
    private var isReady = false

    // 위젯을 다 만든 뒤에 부른다
    func ready() {
        isReady = true
        arrangeContents()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if isReady {
            arrangeContents()
            needsDisplay = true
        }
    }

    var isWide: Bool { bounds.width > 240 }

    static let edge: CGFloat = 17        // 카드 안쪽 여백. 모든 위젯이 똑같이 쓴다.

    // 왼쪽 위에 작은 아이콘을 붙인다
    func addHeader() {
        let icon = makeIcon(kind.symbol, 14, Style.white(0.55), frame: NSRect(x: Self.edge, y: 17, width: 26, height: 18))
        icon.imageAlignment = .alignLeft
        addSubview(icon)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // 글자나 그림을 눌러도 위젯을 누른 것으로 친다
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSTextField || hit is NSImageView ? self : hit
    }

    override func mouseDown(with event: NSEvent) { if onTap != nil { Animate.press(self, isDown: true) } }
    override func mouseUp(with event: NSEvent) {
        guard let onTap = onTap else { return }
        Animate.press(self, isDown: false)
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onTap() }
    }

    override func draw(_ dirtyRect: NSRect) {
        WidgetView.drawCard(in: bounds, radius: 22, style: Prefs[.cardStyle])
    }

    // 카드 배경. 설정 창의 미리보기도 이것으로 그린다.
    static func drawCard(in rect: NSRect, radius: CGFloat, style: Int) {
        let card = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        switch style {
        case 1: return
        case 2:
            Style.white(0.16).setStroke()
            let line = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: radius - 0.75, yRadius: radius - 0.75)
            line.lineWidth = 1.5
            line.stroke()
        case 3:
            NSGradient(starting: Style.accent.withAlphaComponent(0.34), ending: Style.accent.withAlphaComponent(0.08))?
                .draw(in: card, angle: 90)
        default:
            Style.white(Prefs[.cardAlpha]).setFill()
            card.fill()
        }
    }

    func change(_ label: NSTextField, to text: String) {
        guard label.stringValue != text else { return }
        Animate.crossfade(label)
        label.stringValue = text
    }

    static func make(_ kind: WidgetKind, context: WidgetContext) -> WidgetView {
        switch kind {
        case .music: return MusicWidget(kind: kind, context: context)
        case .calendar: return CalendarWidget(kind: kind, context: context)
        case .timer: return TimerWidget(kind: kind, context: context)
        case .awake: return AwakeWidget(kind: kind, context: context)
        case .mirror: return MirrorWidget(kind: kind, context: context)
        case .agenda: return AgendaWidget(kind: kind, context: context)
        case .clipboard: return ClipWidget(kind: kind, context: context)
        }
    }
}

// MARK: 음악 위젯

final class MusicWidget: WidgetView {
    private var isLarge = false
    private var artFrame = NSRect.zero
    private let art = ArtView(frame: NSRect(x: 12, y: 12, width: 58, height: 58), radius: 10, noteSize: 24)
    private let badge = NSImageView(frame: .zero)
    private let title = makeLabel("", 14, .semibold, frame: .zero)
    private let artist = makeLabel("", 12, .regular, Style.white(0.6), frame: .zero)
    private let wave = WaveView(frame: NSRect(x: 0, y: 0, width: 20, height: 16))
    private let player = FlippedView()
    private let progress = Scrubber(frame: .zero)
    private let elapsed = makeLabel("", 10.5, .medium, Style.white(0.45), frame: NSRect(x: -2, y: 18, width: 80, height: 14))
    private let remaining = makeLabel("", 10.5, .medium, Style.white(0.45), frame: .zero, align: .right)
    private var backButton: PillButton!
    private var playButton: PillButton!
    private var nextButton: PillButton!
    private var isArtSmall = false
    private var badgeBundle: String?

    override init(kind: WidgetKind, context: WidgetContext) {
        super.init(kind: kind, context: context)
        let music = context.music
        progress.onRelease = { value in
            if music.duration > 0 { music.seek(to: Double(value) * music.duration) }
        }
        backButton = PillButton(frame: NSRect(x: 0, y: 0, width: 36, height: 36), symbol: "backward.fill",
                                size: 15, fillAlpha: 0, help: tr("이전 곡", "Previous")) { music.send(.previous) }
        playButton = PillButton(frame: NSRect(x: 0, y: 0, width: 40, height: 40), symbol: "play.fill",
                                size: 23, fillAlpha: 0, help: tr("재생 또는 일시 정지", "Play or pause")) {
            if music.track == nil { MusicApps.start() } else { music.send(.toggle) }
        }
        nextButton = PillButton(frame: NSRect(x: 0, y: 0, width: 36, height: 36), symbol: "forward.fill",
                                size: 15, fillAlpha: 0, help: tr("다음 곡", "Next")) { music.send(.next) }
        let controls: [NSView] = [progress, elapsed, remaining, backButton, playButton, nextButton]
        controls.forEach { player.addSubview($0) }

        badge.imageScaling = .scaleProportionallyUpOrDown
        art.onClick = { if let url = music.appURL { NSWorkspace.shared.open(url) } }
        let views: [NSView] = [art, badge, title, artist, wave, player]
        views.forEach { addSubview($0) }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 넓으면 큰 앨범 사진과 재생 시간까지, 좁으면 꼭 필요한 것만 보여 준다
    override func arrangeContents() {
        let width = bounds.width
        let large = width >= 400
        isLarge = large
        let edge: CGFloat = large ? 20 : Self.edge
        let side: CGFloat = large ? 110 : 46
        artFrame = NSRect(x: edge, y: edge, width: side, height: side)
        art.radius = large ? 14 : 10
        art.frame = isArtSmall ? smallArtFrame : artFrame
        let mark: CGFloat = large ? 26 : 18
        badge.frame = NSRect(x: artFrame.maxX - mark * 0.72, y: artFrame.maxY - mark * 0.72, width: mark, height: mark)

        let textX = artFrame.maxX + (large ? 22 : 15)
        let textWidth = width - textX - edge - 34
        title.font = Style.font(large ? 15 : 13, .semibold)
        artist.font = Style.font(large ? 12.5 : 11.5)
        title.frame = NSRect(x: textX, y: large ? 23 : 21, width: textWidth, height: large ? 20 : 17)
        artist.frame = NSRect(x: textX, y: large ? 45 : 40, width: textWidth, height: large ? 17 : 15)
        wave.setFrameOrigin(NSPoint(x: width - edge - 20, y: large ? 27 : 30))

        // 재생 막대: 넓으면 양 끝에 시간을 나란히 둔다
        let left = large ? textX : edge
        player.frame = NSRect(x: left, y: large ? 68 : 74, width: width - left - edge, height: 68)
        let area = player.frame.width
        let clock: CGFloat = large ? 42 : 0
        elapsed.isHidden = !large
        remaining.isHidden = !large
        elapsed.frame = NSRect(x: -2, y: 3, width: clock, height: 14)
        remaining.frame = NSRect(x: area - clock + 2, y: 3, width: clock, height: 14)
        progress.frame = NSRect(x: clock, y: 1, width: area - clock * 2, height: 18)

        let spread: CGFloat = area > 340 ? 66 : 54       // 넓을수록 버튼 사이를 벌린다
        playButton.setFrameOrigin(NSPoint(x: area / 2 - 20, y: 26))
        backButton.setFrameOrigin(NSPoint(x: area / 2 - 18 - spread, y: 28))
        nextButton.setFrameOrigin(NSPoint(x: area / 2 - 18 + spread, y: 28))
    }

    // MARK: 앨범 색 번짐 (이 카드 안에만 칠한다)

    private var glow = NSColor.black.withAlphaComponent(0)
    private var glowStart = NSColor.black.withAlphaComponent(0)
    private var glowTarget: NSColor?
    private var glowProgress: CGFloat = 1
    private var glowTimer: Timer?

    private func setGlow(_ color: NSColor?) {
        guard color != glowTarget else { return }
        glowTarget = color
        glowStart = glow
        glowProgress = 0
        guard glowTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(stepGlow), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        glowTimer = timer
    }

    @objc private func stepGlow() {
        glowProgress = min(glowProgress + 0.05, 1)
        let end = glowTarget ?? glowStart.withAlphaComponent(0)
        glow = glowStart.blended(withFraction: glowProgress, of: end) ?? end
        if glowProgress >= 1 {
            glowTimer?.invalidate()
            glowTimer = nil
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard glow.alphaComponent > 0.01 else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: bounds, xRadius: 22, yRadius: 22).addClip()
        let center = NSPoint(x: artFrame.midX, y: artFrame.midY)
        NSGradient(starting: glow.withAlphaComponent(Prefs[.glowStrength] * glow.alphaComponent), ending: glow.withAlphaComponent(0))?
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: max(bounds.width * 0.8, 240), options: [])
    }

    private var smallArtFrame: NSRect { artFrame.insetBy(dx: artFrame.width * 0.06, dy: artFrame.width * 0.06) }

    private static func format(_ seconds: Double) -> String {
        let whole = Int(max(seconds, 0))
        return whole >= 3600
            ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60)
            : String(format: "%d:%02d", whole / 60, whole % 60)
    }

    override func refresh() {
        let music = context.music
        let hasTrack = music.track != nil
        Animate.show(badge, hasTrack && music.appURL != nil, scale: 0.6)
        change(title, to: music.track?.title ?? tr("재생 중인 음악 없음", "Nothing playing"))
        change(artist, to: hasTrack ? (music.track?.artist ?? music.track?.app ?? "") : Prefs.source == .automatic ? tr("음악", "Music") : Prefs.source.name)
        if art.image !== music.artwork {
            Animate.crossfade(art, duration: 0.5)
            art.image = music.artwork
        }
        let app = music.track?.app ?? tr("음악 앱", "music app")
        art.toolTip = hasTrack ? tr("\(app) 열기", "Open \(app)") : nil
        wave.color = music.tint
        wave.isMoving = music.isPlaying && hasTrack
        resizeArt(small: hasTrack && !music.isPlaying)
        setGlow(Prefs[.glow] && music.isPlaying && music.artwork != nil ? music.tint : nil)
        guard hasTrack else {
            // 음악이 없어도 모양은 그대로 둔다
            playButton.setSymbol("play.fill")
            progress.value = 0
            elapsed.stringValue = "0:00"
            remaining.stringValue = "-0:00"
            return
        }

        if badgeBundle != music.track?.bundle, let url = music.appURL {
            badgeBundle = music.track?.bundle
            badge.image = NSWorkspace.shared.icon(forFile: url.path)
        }
        playButton.setSymbol(music.isPlaying ? "pause.fill" : "play.fill")
        let total = music.duration
        if !progress.isDragging { progress.value = total > 0 ? CGFloat(music.position / total) : 0 }
        let shown = progress.isDragging ? Double(progress.value) * total : music.position
        elapsed.stringValue = Self.format(shown)
        remaining.stringValue = total > 0 ? "-" + Self.format(total - shown) : ""
    }

    // Apple Music처럼 멈추면 앨범 사진이 살짝 작아진다
    private func resizeArt(small: Bool) {
        guard small != isArtSmall else { return }
        isArtSmall = small
        Animate.move(art, to: small ? smallArtFrame : artFrame, duration: 0.45)
    }
}

// MARK: 한 칸짜리 위젯들

// 달력. 한 칸이면 하루 달력이고, 누르면 한 달 달력이 된다. 넓으면 둘을 나란히 보여 준다.
// 종이 달력과, 다른 위젯처럼 검은 카드인 기본 위젯 중에서 고를 수 있다.
final class CalendarWidget: WidgetView {
    private let sheet = CalendarSheet()
    private let turning = CalendarSheet()       // 넘어가고 있는 종이
    private var turnCount = 0
    var fixedStyle: Int?                        // 설정 창의 견본은 고른 것과 상관없이 제 모양을 지킨다

    private static let ringTop: CGFloat = 5     // 고리가 종이 위로 나온 만큼
    private static let bandBottom: CGFloat = 34
    private static let stack: CGFloat = 6       // 아래로 겹쳐 보이는 종이들

    override init(kind: WidgetKind, context: WidgetContext) {
        super.init(kind: kind, context: context)
        turning.isHidden = true
        addSubview(sheet)
        addSubview(turning)
        onTap = { [weak self] in
            guard let self = self, !self.isWide else { return }
            Prefs[.calendarMonth].toggle()
            self.refresh()
        }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    private var isPaper: Bool { (fixedStyle ?? Prefs[.calendarStyle]) == 0 }

    override func arrangeContents() {
        let paper = NSRect(x: 0, y: Self.bandBottom, width: bounds.width,
                           height: max(bounds.height - Self.bandBottom - Self.stack, 0))
        let frame = isPaper ? paper : bounds
        sheet.frame = frame
        turning.frame = frame
        turning.isHidden = true
        sheet.page = CalendarSheet.Page(day: CalendarDay(Date()), mode: mode, isPaper: isPaper)
        needsDisplay = true
        toolTip = isWide ? nil : tr("하루/한 달 전환", "Click to switch between day and month")
    }

    private var mode: CalendarSheet.Mode { isWide ? .both : Prefs[.calendarMonth] ? .month : .day }

    override func refresh() {
        let next = CalendarSheet.Page(day: CalendarDay(Date()), mode: mode, isPaper: isPaper)
        guard let old = sheet.page, old != next else { return }
        guard old.isPaper == next.isPaper else { return arrangeContents() }
        guard next.isPaper else {
            Animate.crossfade(sheet, duration: 0.25)
            sheet.page = next
            return
        }
        // 날짜가 바뀐 날 처음 펼치면, 노치가 다 펼쳐진 뒤에 어제 종이를 넘긴다
        turn(old, to: next, delay: old.day == next.day ? 0.02 : 0.7)
    }

    private func turn(_ old: CalendarSheet.Page, to next: CalendarSheet.Page, delay: Double) {
        turning.page = old
        turning.isHidden = false
        sheet.page = next
        needsDisplay = true
        turnCount += 1
        let count = turnCount
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self = self, self.turnCount == count else { return }
            let seconds = Animate.turnPage(self.turning)
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard self.turnCount == count else { return }
            self.turning.isHidden = true
            self.turning.layer?.removeAllAnimations()
        }
    }

    // 뒤에 겹친 종이, 빨간 머리띠, 고리는 움직이지 않는다
    override func draw(_ dirtyRect: NSRect) {
        guard isPaper else { return super.draw(dirtyRect) }
        guard bounds.height > Self.bandBottom else { return }
        for layer in [0, 1] {
            let bottom = bounds.height - CGFloat(layer) * Self.stack / 2
            Paper.under[layer].setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: Self.bandBottom - 12, width: bounds.width, height: bottom - Self.bandBottom + 12),
                         xRadius: 9, yRadius: 9).fill()
        }
        let band = NSRect(x: 0, y: Self.ringTop, width: bounds.width, height: Self.bandBottom - Self.ringTop)
        Paper.red.setFill()
        NSBezierPath(roundedRect: band, xRadius: 9, yRadius: 9).fill()
        NSRect(x: 0, y: band.midY, width: band.width, height: band.height / 2).fill()

        let day = sheet.page?.day ?? CalendarDay(Date())
        Paper.write(day.title(isShort: !isWide), Style.font(12, .bold), .white, at: NSPoint(x: band.midX, y: band.midY + 1.5))

        for place in isWide ? [0.1, 0.25, 0.75, 0.9] : [0.13, 0.87] {
            let x = bounds.width * CGFloat(place)
            NSColor.black.withAlphaComponent(0.38).setFill()
            NSBezierPath(ovalIn: NSRect(x: x - 4, y: 11, width: 8, height: 8)).fill()
            Paper.ring.setFill()
            NSBezierPath(roundedRect: NSRect(x: x - 2, y: 0, width: 4, height: 16), xRadius: 2, yRadius: 2).fill()
        }
    }
}

// 달력에 적을 날짜 하나
struct CalendarDay: Equatable {
    let year, month, day: Int
    let weekday: Int            // 0이 일요일
    let length: Int             // 이번 달이 며칠까지 있는지

    init(_ date: Date) {
        let calendar = Calendar(identifier: .gregorian)
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
        day = calendar.component(.day, from: date)
        weekday = calendar.component(.weekday, from: date) - 1
        length = calendar.range(of: .day, in: .month, for: date)?.count ?? 31
    }

    // 1일이 무슨 요일인지
    var first: Int { (weekday - (day - 1) % 7 + 7) % 7 }

    // 한 달 달력 맨 위에 적는 요일
    static var letters: [String] {
        Prefs.isKorean ? ["일", "월", "화", "수", "목", "금", "토"] : ["S", "M", "T", "W", "T", "F", "S"]
    }
    var weekdayName: String {
        Prefs.isKorean ? Self.letters[weekday] + "요일"
            : ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][weekday]
    }
    var monthName: String {
        Prefs.isKorean ? "\(month)월"
            : ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
               "December"][month - 1]
    }
    // 연도까지 적은 것. 자리가 좁으면 영어 달 이름을 세 글자로 줄인다.
    func title(isShort: Bool) -> String {
        Prefs.isKorean ? "\(year)년 \(month)월" : "\(isShort ? String(monthName.prefix(3)) : monthName) \(year)"
    }
}

// 종이와 잉크의 색, 글자 쓰는 법
@MainActor
enum Paper {
    static let sheet = NSColor(srgbRed: 0.973, green: 0.953, blue: 0.914, alpha: 1)
    static let fold = NSColor(srgbRed: 0.93, green: 0.90, blue: 0.845, alpha: 1)
    static let under = [NSColor(srgbRed: 0.62, green: 0.585, blue: 0.53, alpha: 1),
                        NSColor(srgbRed: 0.755, green: 0.715, blue: 0.65, alpha: 1)]
    static let ring = NSColor(srgbRed: 0.83, green: 0.84, blue: 0.86, alpha: 1)
    static let ink = NSColor(srgbRed: 0.17, green: 0.155, blue: 0.14, alpha: 1)
    static let red = NSColor(srgbRed: 0.80, green: 0.215, blue: 0.19, alpha: 1)
    static let blue = NSColor(srgbRed: 0.17, green: 0.37, blue: 0.69, alpha: 1)

    // 일요일은 빨강, 토요일은 파랑
    static func ink(weekday: Int) -> NSColor { weekday == 0 ? red : weekday == 6 ? blue : ink }

    static func serif(_ size: CGFloat) -> NSFont {
        let plain = Style.font(size, .bold)
        guard let design = plain.fontDescriptor.withDesign(.serif) else { return plain }
        return NSFont(descriptor: design, size: size) ?? plain
    }

    // 숫자의 한가운데가 주어진 점에 오게 쓴다
    static func write(_ text: String, _ font: NSFont, _ color: NSColor, at center: NSPoint) {
        let width = NSAttributedString(string: text, attributes: [.font: font]).size().width
        write(text, font, color, left: center.x - width / 2, middle: center.y)
    }

    static func write(_ text: String, _ font: NSFont, _ color: NSColor, left: CGFloat, middle: CGFloat) {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            .draw(at: NSPoint(x: left, y: middle - font.ascender + font.capHeight / 2))
    }
}

// 달력의 내용. 종이 달력에서는 넘길 수 있는 종이 한 장이다.
final class CalendarSheet: FlippedView {
    enum Mode { case day, month, both }
    struct Page: Equatable {
        var day: CalendarDay
        var mode: Mode
        var isPaper = true
    }
    var page: Page? { didSet { if page != oldValue { needsDisplay = true } } }

    // 누르는 것은 위젯이 받는다
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let page = page, bounds.height > 20 else { return }
        guard page.isPaper else { return drawCard(page) }
        drawPaper()
        switch page.mode {
        case .day: drawDay(page.day, in: bounds)
        case .month: drawMonth(page.day, in: bounds.insetBy(dx: 9, dy: 7), size: 9)
        case .both:
            let split = min(bounds.width * 0.42, 190)
            drawDay(page.day, in: NSRect(x: 0, y: 0, width: split, height: bounds.height))
            Paper.ink.withAlphaComponent(0.13).setFill()
            NSRect(x: split, y: 14, width: 1, height: bounds.height - 28).fill()
            let left = split + 14
            drawMonth(page.day, in: NSRect(x: left, y: 7, width: bounds.width - left - 18, height: bounds.height - 14), size: 10)
        }
    }

    // 오른쪽 아래가 살짝 접힌 종이
    private func drawPaper() {
        let width = bounds.width, height = bounds.height
        let corner: CGFloat = 9, fold: CGFloat = 15
        let paper = NSBezierPath()
        paper.move(to: .zero)
        paper.line(to: NSPoint(x: width, y: 0))
        paper.line(to: NSPoint(x: width, y: height - fold))
        paper.line(to: NSPoint(x: width - fold, y: height))
        paper.line(to: NSPoint(x: corner, y: height))
        paper.curve(to: NSPoint(x: 0, y: height - corner), controlPoint1: NSPoint(x: corner * 0.45, y: height),
                    controlPoint2: NSPoint(x: 0, y: height - corner * 0.55))
        paper.close()
        Paper.sheet.setFill()
        paper.fill()

        let flap = NSBezierPath()
        flap.move(to: NSPoint(x: width, y: height - fold))
        flap.line(to: NSPoint(x: width - fold + 3, y: height - fold))
        flap.curve(to: NSPoint(x: width - fold, y: height - fold + 3), controlPoint1: NSPoint(x: width - fold + 1, y: height - fold),
                   controlPoint2: NSPoint(x: width - fold, y: height - fold + 1))
        flap.line(to: NSPoint(x: width - fold, y: height))
        flap.close()
        Paper.fold.setFill()
        flap.fill()
        // 접힌 종이가 살짝 들려 생긴 그늘
        let crease = NSBezierPath()
        crease.move(to: NSPoint(x: width - 0.5, y: height - fold))
        crease.line(to: NSPoint(x: width - fold + 3, y: height - fold))
        crease.curve(to: NSPoint(x: width - fold, y: height - fold + 3), controlPoint1: NSPoint(x: width - fold + 1, y: height - fold),
                     controlPoint2: NSPoint(x: width - fold, y: height - fold + 1))
        crease.line(to: NSPoint(x: width - fold, y: height - 0.5))
        crease.lineWidth = 0.8
        Paper.ink.withAlphaComponent(0.2).setStroke()
        crease.stroke()

        // 머리띠가 종이에 드리운 그림자
        NSGradient(starting: NSColor.black.withAlphaComponent(0.16), ending: NSColor.black.withAlphaComponent(0))?
            .draw(in: NSBezierPath(rect: NSRect(x: 0, y: 0, width: width, height: 5)), angle: 90)
    }

    private func drawDay(_ day: CalendarDay, in area: NSRect) {
        let color = Paper.ink(weekday: day.weekday)
        Paper.write("\(day.day)", Paper.serif(66), color, at: NSPoint(x: area.midX, y: area.minY + area.height * 0.41))
        Paper.write(day.weekdayName, Style.font(12.5, .semibold), color.withAlphaComponent(0.85),
                    at: NSPoint(x: area.midX, y: area.minY + area.height * 0.83))
    }

    // 다른 위젯과 어울리는 검은 카드 모양
    private func drawCard(_ page: Page) {
        let day = page.day
        let edge: CGFloat = page.mode == .both ? 24 : WidgetView.edge
        if page.mode == .month {
            Paper.write(day.monthName, Style.font(12.5, .semibold), .systemRed, left: edge, middle: 22)
            drawMonth(day, in: NSRect(x: 11, y: 34, width: bounds.width - 22, height: bounds.height - 45), size: 9.5, isPaper: false)
            return
        }
        Paper.write(day.weekdayName, Style.font(12.5, .semibold), .systemRed, left: edge, middle: 24)
        Paper.write("\(day.day)", Style.font(58, .semibold), .white, left: edge - 3, middle: bounds.height * 0.49)
        Paper.write(day.title(isShort: false), Style.font(11, .medium), Style.white(0.5), left: edge, middle: bounds.height - 25)
        guard page.mode == .both else { return }
        let left = min(bounds.width * 0.44, 200)
        drawMonth(day, in: NSRect(x: left, y: 15, width: bounds.width - left - 16, height: bounds.height - 28), size: 10.5, isPaper: false)
    }

    private func drawMonth(_ day: CalendarDay, in area: NSRect, size: CGFloat, isPaper: Bool = true) {
        // 종이에서는 토·일요일을 파랑과 빨강으로, 카드에서는 흐리게 쓴다
        func ink(_ weekday: Int) -> NSColor {
            isPaper ? Paper.ink(weekday: weekday) : Style.white(weekday == 0 || weekday == 6 ? 0.42 : 0.88)
        }
        let column = area.width / 7
        let rows = (day.first + day.length + 6) / 7
        let head: CGFloat = 13
        let row = (area.height - head) / CGFloat(rows)
        for (index, name) in CalendarDay.letters.enumerated() {
            Paper.write(name, Style.font(size - 1.5, .semibold), isPaper ? ink(index).withAlphaComponent(0.5) : Style.white(0.32),
                        at: NSPoint(x: area.minX + (CGFloat(index) + 0.5) * column, y: area.minY + head / 2 - 1))
        }
        for number in 1...day.length {
            let place = day.first + number - 1
            let center = NSPoint(x: area.minX + (CGFloat(place % 7) + 0.5) * column,
                                 y: area.minY + head + (CGFloat(place / 7) + 0.5) * row)
            let isToday = number == day.day
            if isToday && !isPaper {
                let radius = min(row / 2 + 0.5, size * 0.88)
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)).fill()
            }
            Paper.write("\(number)", Style.font(size, isToday ? .bold : .medium), isToday && !isPaper ? .white : ink(place % 7), at: center)
            if isToday && isPaper { drawMark(around: center, width: size * 1.9, height: min(row + 2, size * 1.7)) }
        }
    }

    // 빨간 펜으로 동그라미 친 오늘
    private func drawMark(around center: NSPoint, width: CGFloat, height: CGFloat) {
        let w = width / 2, h = height / 2
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: center.x + x * w, y: center.y + y * h) }
        let pen = NSBezierPath()
        pen.move(to: at(0.35, -1.08))
        pen.curve(to: at(-1, 0.05), controlPoint1: at(-0.45, -1.12), controlPoint2: at(-1.02, -0.62))
        pen.curve(to: at(0.1, 1), controlPoint1: at(-0.98, 0.7), controlPoint2: at(-0.5, 1.02))
        pen.curve(to: at(1.04, -0.08), controlPoint1: at(0.7, 0.98), controlPoint2: at(1.06, 0.55))
        pen.curve(to: at(-0.12, -0.92), controlPoint1: at(1.02, -0.66), controlPoint2: at(0.5, -0.94))
        pen.lineWidth = 1.3
        pen.lineCapStyle = .round
        Paper.red.setStroke()
        pen.stroke()
    }
}

final class TimerWidget: WidgetView {
    private let dial: TimeDial
    private var buttons: [PillButton] = []      // 줄이기, 시작, 늘리기

    override init(kind: WidgetKind, context: WidgetContext) {
        dial = TimeDial(timer: context.timer, thickness: 5)
        super.init(kind: kind, context: context)
        let actions: [(symbol: String, help: String, run: () -> Void)] = [
            ("minus", tr("줄이기 (길게 누르면 빠르게)", "Decrease (hold to speed up)"), { context.timer.adjust(-1) }),
            ("play.fill", tr("시작 또는 일시 정지", "Start or pause"), { context.timer.toggle() }),
            ("plus", tr("늘리기 (길게 누르면 빠르게)", "Increase (hold to speed up)"), { context.timer.adjust(1) }),
        ]
        for (index, action) in actions.enumerated() {
            let size: CGFloat = index == 1 ? 34 : 28
            let button = PillButton(frame: NSRect(x: 0, y: 0, width: size, height: size), symbol: action.symbol,
                                    size: index == 1 ? 13 : 11, fillAlpha: index == 1 ? 0.16 : 0.09, help: action.help) { [weak self] in
                action.run()
                self?.refresh()
            }
            button.repeats = index != 1
            buttons.append(button)
            addSubview(button)
        }
        addSubview(dial)
        onTap = { context.openTab(.timer) }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func arrangeContents() {
        let middle = bounds.width / 2
        // 버튼 가운데의 위치와 버튼 사이의 거리
        let center = isWide ? NSPoint(x: middle + 62, y: 75) : NSPoint(x: middle, y: 118)
        let spread: CGFloat = isWide ? 42 : 38
        dial.setFont(isWide ? 22 : 16)
        dial.frame = isWide ? NSRect(x: middle - 120, y: 23, width: 104, height: 104) : NSRect(x: middle - 39, y: 14, width: 78, height: 78)
        for (index, button) in buttons.enumerated() {
            let size = button.frame.width
            button.setFrameOrigin(NSPoint(x: center.x + CGFloat(index - 1) * spread - size / 2, y: center.y - size / 2))
        }
    }

    override func refresh() {
        dial.refresh()
        buttons[1].setSymbol(context.timer.isRunning ? "pause.fill" : "play.fill")
    }
}

final class AwakeWidget: WidgetView {
    private let icon = makeIcon("cup.and.saucer.fill", 15, .white, frame: NSRect(x: WidgetView.edge, y: WidgetView.edge, width: 36, height: 36))
    private let title = makeLabel(tr("잠들지 않기", "Keep Awake"), 12.5, .semibold, frame: NSRect(x: WidgetView.edge - 2, y: 93, width: 112, height: 17))
    private let state = makeLabel("", 10.5, .medium, Style.white(0.45), frame: NSRect(x: WidgetView.edge - 1, y: 113, width: 110, height: 14))
    private var isOn = false

    override init(kind: WidgetKind, context: WidgetContext) {
        super.init(kind: kind, context: context)
        let views: [NSView] = [icon, title, state]
        views.forEach { addSubview($0) }
        onTap = { [weak self] in
            Prefs[.keepAwake].toggle()
            context.prefsChanged()
            if let icon = self?.icon { Animate.pop(icon, from: 0.7) }
        }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func refresh() {
        guard isOn != Prefs[.keepAwake] || state.stringValue.isEmpty else { return }
        if !state.stringValue.isEmpty { Animate.crossfade(self, duration: 0.22) }
        isOn = Prefs[.keepAwake]
        icon.contentTintColor = isOn ? .black : .white
        state.stringValue = isOn ? tr("켜짐", "On") : tr("꺼짐", "Off")
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        (isOn ? NSColor.systemYellow : Style.white(0.12)).setFill()
        NSBezierPath(ovalIn: icon.frame).fill()
    }
}

final class AgendaWidget: WidgetView {
    private let when = makeLabel("", 17, .semibold, frame: .zero)
    private let title = makeLabel("", 11.5, .medium, Style.white(0.6), frame: .zero)
    private var rows: [(time: NSTextField, title: NSTextField)] = []

    override init(kind: WidgetKind, context: WidgetContext) {
        super.init(kind: kind, context: context)
        addHeader()
        addSubview(when)
        addSubview(title)
        for _ in 0..<3 {
            let row = (time: makeLabel("", 11, .medium, Style.white(0.45), frame: .zero), title: makeLabel("", 12, .medium, frame: .zero))
            rows.append(row)
            addSubview(row.time)
            addSubview(row.title)
        }
        onTap = {
            if let link = context.agenda.next?.joinLink {
                NSWorkspace.shared.open(link)
            } else if context.agenda.isAllowed, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                NSWorkspace.shared.open(url)
            } else {
                context.agenda.connect()
            }
        }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 넓으면 오른쪽에 그다음 일정들도 늘어놓는다
    override func arrangeContents() {
        let half = isWide ? bounds.width * 0.42 : bounds.width
        when.font = Style.font(isWide ? 21 : 17, .semibold)
        when.frame = NSRect(x: Self.edge - 2, y: isWide ? 72 : 78, width: half - Self.edge - 6, height: isWide ? 27 : 22)
        title.frame = NSRect(x: Self.edge - 2, y: 106, width: half - Self.edge - 6, height: 16)
        for (index, row) in rows.enumerated() {
            let y = 30 + CGFloat(index) * 34
            row.time.frame = NSRect(x: half + 6, y: y, width: 78, height: 15)
            row.title.frame = NSRect(x: half + 84, y: y - 1, width: max(bounds.width - half - 84 - Self.edge, 0), height: 17)
        }
        refresh()
    }

    override func refresh() {
        let agenda = context.agenda
        let later = isWide ? Array(agenda.items.dropFirst().prefix(3)) : []
        for (index, row) in rows.enumerated() {
            let item = index < later.count ? later[index] : nil
            row.time.isHidden = item == nil
            row.title.isHidden = item == nil
            change(row.time, to: item.map(Agenda.when) ?? "")
            change(row.title, to: item?.title ?? "")
        }
        if !agenda.isAllowed {
            change(when, to: tr("일정 보기", "See events"))
            change(title, to: tr("눌러서 연결하기", "Click to connect"))
        } else if let next = agenda.next {
            change(when, to: Agenda.when(next))
            let canJoin = next.joinLink != nil
            change(title, to: canJoin ? tr("참여 · ", "Join · ") + next.title : next.title)
            title.textColor = canJoin ? .systemGreen : Style.white(0.6)
        } else {
            change(when, to: tr("일정 없음", "No events"))
            change(title, to: tr("이틀 동안 비어 있음", "Enjoy your day"))
        }
    }
}

final class ClipWidget: WidgetView {
    private let text = NSTextField(wrappingLabelWithString: "")

    override init(kind: WidgetKind, context: WidgetContext) {
        super.init(kind: kind, context: context)
        addHeader()
        text.font = Style.font(11.5)
        text.isSelectable = false
        text.maximumNumberOfLines = 5
        text.cell?.truncatesLastVisibleLine = true
        addSubview(text)
        onTap = { context.openTab(.clipboard) }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func arrangeContents() { text.frame = NSRect(x: Self.edge - 2, y: 52, width: bounds.width - Self.edge * 2 + 4, height: 80) }

    override func refresh() {
        let last = context.clips.clips.first?.text
        let words = last.map { String($0.prefix(200)) } ?? tr("복사한 항목 없음", "Copied text shows here")
        guard words != text.stringValue else { return }
        change(text, to: words)
        text.textColor = last == nil ? Style.white(0.4) : Style.white(0.9)
    }
}

// 누르면 켜지는 작은 거울. 노치를 접으면 저절로 꺼진다.
final class MirrorWidget: WidgetView {
    private let picture: MirrorView
    private let icon = makeIcon("camera.fill", 18, Style.white(0.55), frame: .zero)
    private let label = makeLabel("", 10.5, .medium, Style.white(0.45), frame: .zero, align: .center)
    var isOn = false

    override init(kind: WidgetKind, context: WidgetContext) {
        picture = MirrorView(frame: .zero, mirror: context.mirror, radius: 22)
        super.init(kind: kind, context: context)
        let views: [NSView] = [icon, label, picture]
        views.forEach { addSubview($0) }
        onTap = { [weak self] in
            self?.isOn.toggle()
            context.mirrorChanged()
        }
        ready()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func arrangeContents() {
        picture.frame = bounds
        icon.frame = NSRect(x: 0, y: 47, width: bounds.width, height: 28)
        label.frame = NSRect(x: 4, y: 85, width: bounds.width - 8, height: 14)
    }

    override func refresh() {
        picture.refresh(isShown: isOn)
        label.stringValue = isOn ? context.mirror.message : tr("눌러서 켜기", "Click to start")
    }
}

// MARK: - 홈 화면

final class HomePage: FlippedView {
    private let context: WidgetContext
    private var widgets: [WidgetView] = []
    private var emptyButton: PillButton!

    init(frame: NSRect, context: WidgetContext) {
        self.context = context
        super.init(frame: frame)
        emptyButton = PillButton(frame: NSRect(x: 222, y: 56, width: 140, height: 38), title: tr("위젯 넣기", "Add widgets"),
                                 help: tr("설정에서 위젯 고르기", "Choose widgets in Settings")) { context.editWidgets() }
        addSubview(emptyButton)
        reload()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func update() { widgets.forEach { $0.refresh() } }

    // 저장된 목록대로 위젯을 놓는다. 이미 있는 위젯은 그대로 쓴다.
    func reload() {
        let wanted = Prefs.visibleWidgets
        emptyButton.isHidden = !wanted.isEmpty
        if wanted != widgets.map({ $0.kind }) {
            let old = widgets
            old.filter { !wanted.contains($0.kind) }.forEach { $0.removeFromSuperview() }
            widgets = wanted.map { kind in
                if let same = old.first(where: { $0.kind == kind }) { return same }
                let widget = WidgetView.make(kind, context: context)
                addSubview(widget)
                return widget
            }
        }
        place()
        widgets.forEach {
            $0.refresh()
            $0.needsDisplay = true
        }
    }

    private func place() {
        let places = WidgetKind.places(for: widgets.map { $0.kind }, width: bounds.width, gap: WidgetKind.gap)
        for (widget, place) in zip(widgets, places) {
            widget.frame = NSRect(x: place.x, y: 0, width: place.width, height: Style.pageHeight)
        }
        emptyButton.setFrameOrigin(NSPoint(x: bounds.midX - 70, y: 56))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if emptyButton != nil { place() }
    }

    // 홈 화면의 거울 위젯
    var isMirrorOn: Bool { widgets.contains { ($0 as? MirrorWidget)?.isOn == true } }
    func turnMirrorOff() { widgets.forEach { ($0 as? MirrorWidget)?.isOn = false } }
}

@MainActor
enum MusicApps {
    private static let spotify = "com.spotify.client"
    private static let appleMusic = "com.apple.Music"
    private static var startedAt = Date.distantPast

    // 재생 버튼을 눌렀을 때 틀 곳 하나. 설정에서 골랐으면 그것, 아니면 마지막에 듣던 것.
    static func choice(source: Prefs.Source, last: String?, hasSpotify: Bool) -> Prefs.Source {
        if source != .automatic { return source }
        if let last = last, let used = [Prefs.Source.spotify, .appleMusic, .youtubeMusic].first(where: { $0.matches(last) }) { return used }
        return hasSpotify ? .spotify : .appleMusic
    }

    // 아무것도 재생하고 있지 않을 때 재생 버튼을 누르면 그 앱 하나만 켜서 튼다.
    // 맥 전체에 보내는 재생 신호는 쓰지 않는다. 그러면 고르지 않은 Apple Music까지 켜진다.
    static func start() {
        guard Date().timeIntervalSince(startedAt) > 4 else { return }       // 여러 번 눌러도 한 번만
        startedAt = Date()
        let hasSpotify = NSWorkspace.shared.urlForApplication(withBundleIdentifier: spotify) != nil
        switch choice(source: Prefs.source, last: Prefs.store.string(forKey: "lastPlayer"), hasSpotify: hasSpotify) {
        case .spotify where hasSpotify: play("Spotify", spotify)
        case .spotify: open("https://open.spotify.com")
        case .youtubeMusic: open("https://music.youtube.com")
        default: play("Music", appleMusic)
        }
    }

    private static func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    private static func play(_ name: String, _ bundle: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        NSWorkspace.shared.open(url)
        // 막 켜진 앱은 준비될 때까지 재생을 못 알아들을 수 있어서 몇 번 다시 부탁한다
        let script = """
        tell application "\(name)"
            repeat 12 times
                try
                    play
                    if player state is playing then exit repeat
                end try
                delay 0.7
            end repeat
        end tell
        """
        DispatchQueue.global().async { NowPlayingReader.runScript(["-e", script], limit: 60) }      // 처음에는 권한을 묻는 동안 기다린다
    }
}
