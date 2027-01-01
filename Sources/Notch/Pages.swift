import AppKit
import QuickLookThumbnailing

// MARK: - 타이머 화면

final class RingView: FlippedView {
    var progress: CGFloat = 1 { didSet { if progress != oldValue { needsDisplay = true } } }
    var color: NSColor? { didSet { needsDisplay = true } }      // 없으면 강조 색
    var thickness: CGFloat = 9

    override func draw(_ dirtyRect: NSRect) {
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - thickness / 2 - 1
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = thickness
        Style.white(0.12).setStroke()
        track.stroke()
        guard progress > 0.001 else { return }
        let arc = NSBezierPath()
        // 뒤집힌 좌표에서는 각도가 커지는 쪽이 시계 방향이다
        arc.appendArc(withCenter: center, radius: radius, startAngle: -90, endAngle: -90 + 360 * min(progress, 0.9999))
        arc.lineWidth = thickness
        arc.lineCapStyle = .round
        (color ?? Style.accent).setStroke()
        arc.stroke()
    }
}

// 원 안에 분과 초를 보여 준다. 분이나 초를 눌러 고르고, 위에서 두 손가락으로 쓸어서도 바꿀 수 있다.
final class TimeDial: FlippedView {
    private let timer: TimerModel
    private let ring = RingView(frame: .zero)
    private let digits = DigitsView(frame: .zero)
    private var scrolled: CGFloat = 0
    var onChange: (() -> Void)?

    init(timer: TimerModel, thickness: CGFloat) {
        self.timer = timer
        super.init(frame: .zero)
        ring.thickness = thickness
        let views: [NSView] = [ring, digits]
        views.forEach { addSubview($0) }
        toolTip = tr("분이나 초를 고르고 −, +로 조절", "Click minutes or seconds, then use − and +")
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func setFont(_ size: CGFloat) {
        digits.font = Style.font(size, .semibold)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        ring.frame = bounds
        digits.frame = bounds
    }

    func refresh() {
        ring.progress = timer.progress
        ring.color = timer.phase == .rest ? .systemGreen : nil      // 쉬는 시간은 초록색
        digits.show(minute: timer.minuteText, second: timer.secondText,
                    // 시간이 가는 동안에는 고른 표시를 숨겨서 깔끔하게 둔다
                    chosen: timer.isRunning ? nil : timer.unit)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        timer.unit = x < digits.colonX ? .minute : .second
        refresh()
        onChange?()
    }
    override func mouseUp(with event: NSEvent) {}

    // 손가락을 위로 쓸면 늘고, 아래로 쓸면 준다
    override func scrollWheel(with event: NSEvent) {
        if event.phase.contains(.began) { scrolled = 0 }
        scrolled += event.scrollingDeltaY * (event.isDirectionInvertedFromDevice ? -1 : 1)
        let steps = Int(scrolled / 12)
        guard steps != 0 else { return }
        scrolled -= CGFloat(steps) * 12
        timer.adjust(steps)
        if Prefs[.haptics] { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        refresh()
        onChange?()
    }
}

// 분:초를 직접 그린다. 글자 크기를 재서 그리므로 잘리지 않는다.
final class DigitsView: FlippedView {
    var font = Style.font(16, .semibold) { didSet { needsDisplay = true } }
    private var minute = ""
    private var second = ""
    private var chosen: TimerModel.Unit?

    func show(minute: String, second: String, chosen: TimerModel.Unit?) {
        guard minute != self.minute || second != self.second || chosen != self.chosen else { return }
        self.minute = minute
        self.second = second
        self.chosen = chosen
        needsDisplay = true
    }

    private var gap: CGFloat { font.pointSize * 0.17 }      // 숫자와 콜론 사이

    private func piece(_ text: String, _ color: NSColor = .white) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
    }

    // 분, 콜론, 초가 놓일 자리. 셋을 합친 것이 가운데에 오게 한다.
    private func places() -> [NSRect] {
        let sizes = [piece(minute), piece(":"), piece(second)].map { $0.size() }
        var x = bounds.midX - (sizes.reduce(0) { $0 + $1.width } + gap * 2) / 2
        return sizes.map { size in
            defer { x += size.width + gap }
            return NSRect(x: x, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
        }
    }

    var colonX: CGFloat { places()[1].midX }

    override func draw(_ dirtyRect: NSRect) {
        let places = self.places()
        if let chosen = chosen {
            Style.white(0.18).setFill()
            let box = places[chosen == .minute ? 0 : 2].insetBy(dx: -gap * 0.8, dy: 0)
            NSBezierPath(roundedRect: box, xRadius: 5, yRadius: 5).fill()
        }
        piece(minute).draw(at: places[0].origin)
        piece(":", Style.white(0.6)).draw(at: places[1].origin)
        piece(second).draw(at: places[2].origin)
    }
}

final class TimerPage: FlippedView {
    private let timer: TimerModel
    private let dial: TimeDial
    private let hint = makeLabel("", 12, .medium, Style.white(0.55), frame: NSRect(x: 236, y: 11, width: 236, height: 17))
    private var pomodoroButton: PillButton!
    private var presets: [(minutes: Int, button: PillButton)] = []
    private var playButton: PillButton!
    var onChange: (() -> Void)?

    // 노치가 넓어져도 내용은 가운데에 모아 둔다. 안의 내용은 40부터 560까지라서 너비를 600으로 본다.
    private let box = FlippedView(frame: NSRect(x: 0, y: 0, width: 600, height: 150))

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        centerBox()
    }

    private func centerBox() { box.setFrameOrigin(NSPoint(x: ((bounds.width - 600) / 2).rounded(), y: 0)) }

    init(frame: NSRect, timer: TimerModel) {
        self.timer = timer
        dial = TimeDial(timer: timer, thickness: 9)
        super.init(frame: frame)
        addSubview(box)
        centerBox()
        dial.frame = NSRect(x: 40, y: 3, width: 144, height: 144)
        dial.setFont(30)
        dial.onChange = { [weak self] in self?.onChange?() }
        box.addSubview(dial)
        box.addSubview(hint)
        pomodoroButton = PillButton(frame: NSRect(x: 478, y: 4, width: 82, height: 27), title: tr("뽀모도로", "Pomodoro"), size: 12,
                                    help: tr("집중과 휴식을 자동으로 번갈아 하기", "Switch between focus and breaks automatically")) { [weak self] in
            guard let timer = self?.timer else { return }
            timer.setPomodoro(!timer.isPomodoro, focusMinutes: Int(Prefs[.timerMinutes].rounded()))
            self?.onChange?()
        }
        box.addSubview(pomodoroButton)
        for (index, minutes) in [1, 5, 10, 25, 50].enumerated() {
            let button = PillButton(frame: NSRect(x: 234 + CGFloat(index) * 66, y: 38, width: 60, height: 32),
                                    title: tr("\(minutes)분", "\(minutes) min"), help: tr("\(minutes)분 타이머", "\(minutes) min timer")) { [weak self] in
                self?.timer.set(minutes: minutes)
                self?.onChange?()
            }
            presets.append((minutes, button))
            box.addSubview(button)
        }
        playButton = PillButton(frame: NSRect(x: 234, y: 88, width: 126, height: 46), symbol: "play.fill", size: 18,
                                help: tr("시작 또는 일시 정지", "Start or pause")) { [weak self] in
            self?.timer.toggle()
            self?.onChange?()
        }
        playButton.onColor = Style.accent
        playButton.isOn = true
        box.addSubview(playButton)
        box.addSubview(PillButton(frame: NSRect(x: 370, y: 88, width: 46, height: 46), symbol: "arrow.counterclockwise",
                              size: 16, help: tr("처음으로", "Reset")) { [weak self] in
            self?.timer.reset()
            self?.onChange?()
        })
        for (index, step) in [-1, 1].enumerated() {
            let button = PillButton(frame: NSRect(x: 430 + CGFloat(index) * 54, y: 88, width: 46, height: 46),
                                    symbol: step < 0 ? "minus" : "plus", size: 16,
                                    help: step < 0 ? tr("줄이기 (길게 누르면 빠르게)", "Decrease (hold to speed up)") : tr("늘리기 (길게 누르면 빠르게)", "Increase (hold to speed up)")) { [weak self] in
                self?.timer.adjust(step)
                self?.onChange?()
            }
            button.repeats = true
            box.addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func update() {
        dial.refresh()
        pomodoroButton.isOn = timer.isPomodoro
        pomodoroButton.onColor = timer.phase == .rest ? .systemGreen : Style.accent
        hint.stringValue = !timer.isPomodoro ? ""
            : (timer.phase == .rest ? tr("쉬는 시간", "Break") : tr("집중 시간", "Focus")) + tr(" · 오늘 \(timer.roundsToday)번 완료", " · \(timer.roundsToday) done today")
        if timer.isRunning && !timer.isPomodoro {
            let clock = Agenda.clock(Date().addingTimeInterval(timer.remaining))
            hint.stringValue = tr("\(clock) 종료", "Ends at \(clock)")
        }
        playButton.onColor = Style.accent
        playButton.needsDisplay = true
        playButton.setSymbol(timer.isRunning ? "pause.fill" : "play.fill")
        for preset in presets { preset.button.isOn = !timer.isPomodoro && Double(preset.minutes * 60) == timer.duration }
    }
}

// MARK: - 파일 보관함

final class ShelfItemView: Clickable, NSDraggingSource {
    let url: URL
    private let onRemove: () -> Void
    var onDrag: ((_ isDragging: Bool) -> Void)?
    var dragged: (() -> [ShelfItemView])?           // 함께 끌려 나갈 것들. 고른 것이 있으면 여러 개다.
    private let picture: NSImageView
    private let removeButton: PillButton
    private var isDragging = false
    private var leaving: [ShelfItemView] = []
    var isChosen = false {
        didSet {
            guard isChosen != oldValue else { return }
            mark.isPicked = isChosen
            setAccessibilitySelected(isChosen)
            needsDisplay = true
        }
    }
    var isChoosing = false { didSet { if isChoosing != oldValue { Animate.show(mark, isChoosing, scale: 0.6) } } }
    private let mark = PickMark(x: 59, y: 55) {}

    init(url: URL, onRemove: @escaping () -> Void) {
        self.url = url
        self.onRemove = onRemove
        picture = NSImageView(frame: NSRect(x: 16, y: 12, width: 60, height: 60))
        removeButton = PillButton(frame: NSRect(x: 70, y: 4, width: 18, height: 18), symbol: "xmark", size: 8,
                                  fillAlpha: 0.3, help: tr("보관함에서 빼기", "Remove from shelf"), action: onRemove)
        super.init(frame: NSRect(x: 0, y: 0, width: 92, height: 112))
        radius = 14
        toolTip = url.lastPathComponent
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(url.lastPathComponent)
        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.image = NSWorkspace.shared.icon(forFile: url.path)
        addSubview(picture)
        addSubview(makeLabel(url.lastPathComponent, 10.5, .medium, Style.white(0.85), frame: NSRect(x: 6, y: 84, width: 80, height: 16), align: .center))
        addSubview(removeButton)
        addReadButton()
        mark.isHidden = true
        addSubview(mark)
        showTools(false)
        loadThumbnail()
    }

    // 작은 버튼은 마우스를 올렸을 때만 보여 준다
    private func showTools(_ show: Bool) {
        removeButton.isHidden = !show
        readButton?.isHidden = !show
    }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); showTools(true) }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); showTools(false) }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(isChosen ? 0.16 : isHovered ? 0.08 : 0).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }

    private var draggingItem: NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(picture.frame, contents: picture.image)
        return item
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 사진이면 속에 있는 글자를 읽어서 복사하는 버튼을 붙인다
    private var readButton: PillButton?

    private func addReadButton() {
        guard PictureText.canRead(url) else { return }
        let button = PillButton(frame: NSRect(x: 4, y: 60, width: 22, height: 22), symbol: "text.viewfinder", size: 10.5, fillAlpha: 0.3,
                                help: tr("사진 속 글자 복사", "Copy text from picture")) { [weak self] in self?.copyText() }
        button.onColor = NSColor(white: 0.3, alpha: 1)
        button.isOn = true
        readButton = button
        addSubview(button)
    }

    private func copyText() {
        readButton?.setSymbol("ellipsis")
        let url = self.url
        Task { @MainActor [weak self] in
            let text = await PictureText.read(url)
            if let text = text {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            self?.readButton?.setSymbol(text == nil ? "questionmark" : "checkmark")
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.readButton?.setSymbol("text.viewfinder")
        }
    }

    private func loadThumbnail() {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 64, height: 64), scale: 2,
                                                   representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] result, _ in
            guard let image = result?.nsImage else { return }
            DispatchQueue.main.async { self?.picture.image = image }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !removeButton.isHidden, removeButton.frame.contains(local) { return removeButton }
        if let read = readButton, !read.isHidden, read.frame.contains(local) { return read }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        isDragging = false
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        if event.clickCount == 2 { NSWorkspace.shared.open(url) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging else { return }
        isDragging = true
        leaving = dragged?() ?? [self]
        let items = leaving.map { view -> NSDraggingItem in
            let item = view.draggingItem
            item.draggingFrame = convert(item.draggingFrame, from: view)
            return item
        }
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.draggingFormation = .stack
        onDrag?(true)
    }

    // 원본은 그대로 두고 복사만 한다
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDragging = false
        cancelPress()
        onDrag?(false)
        // 노치 안의 AirDrop 칸에 놓은 것은 꺼낸 것이 아니다
        let stayed = window?.frame.contains(screenPoint) == true
        if operation != [] && !stayed && Prefs[.removeAfterDrag] { leaving.forEach { $0.onRemove() } }
        leaving = []
    }
}

// 누르면 고른 파일을(없으면 모두), 여기에 파일을 끌어다 놓으면 그 파일만 AirDrop으로 보낸다
final class AirDropTile: Clickable {
    private let icon = makeIcon("dot.radiowaves.up.forward", 19, .white, frame: NSRect(x: 24, y: 17, width: 44, height: 44))
    var isTargeted = false {
        didSet {
            guard isTargeted != oldValue else { return }
            needsDisplay = true
            Animate.pop(icon, from: 0.8)
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        radius = 18
        toolTip = tr("AirDrop으로 보내기", "Send with AirDrop")
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tr("AirDrop으로 보내기", "Send with AirDrop"))
        addSubview(icon)
        addSubview(makeLabel("AirDrop", 12, .semibold, frame: NSRect(x: 0, y: 70, width: 92, height: 17), align: .center))
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isTargeted {
            NSColor.systemBlue.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        } else {
            super.draw(dirtyRect)
        }
        (isTargeted ? Style.white(0.25) : NSColor.systemBlue).setFill()
        NSBezierPath(ovalIn: NSRect(x: 24, y: 17, width: 44, height: 44)).fill()
    }
}

// 담아 둔 파일 목록. 모든 화면의 노치가 함께 쓴다.
@MainActor
final class ShelfStore {
    private(set) var files: [URL] = [] { didSet { onChange?() } }
    var onChange: (() -> Void)?

    func add(_ urls: [URL]) { files += urls.filter { !files.contains($0) } }
    func remove(_ url: URL) { files.removeAll { $0 == url } }
    func clear() { files = [] }
}

final class ShelfPage: FlippedView {
    private let store: ShelfStore
    private var shown: [URL]?
    private var items: [(url: URL, view: ShelfItemView)] = []
    private var files: [URL] { store.files }
    var isTargeted = false { didSet { needsDisplay = true } }

    private let scroll = NSScrollView(frame: NSRect(x: 8, y: 10, width: 492, height: 130))
    private let strip = FlippedView(frame: NSRect(x: 0, y: 0, width: 492, height: 130))
    private let emptyIcon = makeIcon("tray.and.arrow.down.fill", 26, Style.white(0.45),
                                     frame: NSRect(x: 204, y: 36, width: 100, height: 40))
    private let emptyText = makeLabel(tr("여기로 파일 드래그", "Drop files here"), 13, .medium, Style.white(0.55),
                                      frame: NSRect(x: 104, y: 84, width: 300, height: 20), align: .center)

    init(frame: NSRect, store: ShelfStore) {
        self.store = store
        super.init(frame: frame)
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        scroll.documentView = strip
        let views: [NSView] = [emptyIcon, emptyText, scroll]
        views.forEach { addSubview($0) }
        clearButton = PillButton(frame: NSRect(x: 0, y: 0, width: 92, height: 38), symbol: "trash.fill", size: 14,
                                 help: tr("보관함 비우기 (원본 유지)", "Empty the shelf (originals stay)")) { [weak self] in
            guard let self = self else { return }
            let picked = self.files.filter { self.chosen.contains($0) }
            if picked.isEmpty { self.store.clear() } else { picked.forEach { self.store.remove($0) } }
        }
        airDropTile.onClick = { [weak self] in
            guard let self = self, !self.files.isEmpty else { return NSSound.beep() }
            let picked = self.sendable
            self.chosen = []
            self.onSend?(picked)
        }
        addSubview(airDropTile)
        addSubview(clearButton)
        arrange()
        update()
    }

    private let airDropTile = AirDropTile(frame: NSRect(x: 0, y: 0, width: 92, height: 104))
    private var clearButton: PillButton!
    // 눌러서 고른 파일. 고른 것이 있으면 보내기, 꺼내기, 비우기가 그것에만 통한다.
    private var chosen: Set<URL> = [] {
        didSet {
            guard chosen != oldValue else { return }
            showChoice()
            onChoose?()
            clearButton.toolTip = chosen.isEmpty ? tr("보관함 비우기 (원본 유지)", "Empty the shelf (originals stay)") : tr("고른 파일 빼기 (원본 유지)", "Remove selected (originals stay)")
        }
    }
    var sendable: [URL] { chosen.isEmpty ? files : files.filter { chosen.contains($0) } }
    func toggle(_ url: URL) { chosen.formSymmetricDifference([url]) }

    private func showChoice() {
        for item in items {
            item.view.isChoosing = !chosen.isEmpty
            item.view.isChosen = chosen.contains(item.url)
        }
    }

    var onChoose: (() -> Void)?
    var choice: (count: Int, total: Int) { (chosen.count, files.count) }
    func chooseAll() { chosen = Set(files) }
    func cancelChoice() { chosen = [] }

    // 빈 곳을 누르면 고른 것을 푼다
    override func mouseDown(with event: NSEvent) {
        if chosen.isEmpty { super.mouseDown(with: event) } else { cancelChoice() }
    }
    var onSend: (([URL]) -> Void)?
    var onDrag: ((_ isDragging: Bool) -> Void)?         // 보관함에서 파일을 꺼내는 중인지
    private var trayWidth: CGFloat { bounds.width - 104 }

    // 파일을 끌고 AirDrop 칸 위에 왔는지
    var isSending: Bool {
        get { airDropTile.isTargeted }
        set { airDropTile.isTargeted = newValue }
    }
    func isOverAirDrop(_ windowPoint: NSPoint) -> Bool { airDropTile.frame.insetBy(dx: -6, dy: -2).contains(convert(windowPoint, from: nil)) }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        arrange()
    }

    private func arrange() {
        airDropTile.setFrameOrigin(NSPoint(x: bounds.width - 92, y: 1))
        clearButton?.setFrameOrigin(NSPoint(x: bounds.width - 92, y: 111))
        scroll.frame = NSRect(x: 8, y: 10, width: trayWidth - 16, height: 130)
        strip.setFrameSize(NSSize(width: max(trayWidth - 16, CGFloat(files.count) * 100), height: 130))
        emptyIcon.frame = NSRect(x: trayWidth / 2 - 50, y: 36, width: 100, height: 40)
        emptyText.frame = NSRect(x: trayWidth / 2 - 150, y: 84, width: 300, height: 20)
        needsDisplay = true
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 다른 화면에서 파일을 넣거나 빼도 똑같이 보여 준다
    func update() {
        if shown != files { rebuild() }
    }

    private func rebuild() {
        shown = files
        // 빠진 파일은 작아지며 사라지고, 남은 파일은 그 자리로 미끄러지고, 새 파일은 톡 나타난다
        if !files.isEmpty { scroll.isHidden = false }
        let gone = items.filter { !files.contains($0.url) }
        items = files.enumerated().map { index, url in
            let place = NSPoint(x: CGFloat(index) * 100, y: 9)
            if let same = items.first(where: { $0.url == url }) {
                if same.view.frame.origin != place {
                    Animate.move(same.view, to: NSRect(origin: place, size: same.view.frame.size))
                }
                return same
            }
            let view = ShelfItemView(url: url) { [weak self] in self?.store.remove(url) }
            view.onDrag = { [weak self] isDragging in self?.onDrag?(isDragging) }
            view.onClick = { [weak self] in self?.toggle(url) }
            view.dragged = { [weak self, unowned view] in
                guard let self = self, self.chosen.contains(url) else { return [view] }
                return self.items.filter { self.chosen.contains($0.url) }.map { $0.view }
            }
            view.setFrameOrigin(place)
            strip.addSubview(view)
            Animate.appear(view, delay: 0, scale: 0.7)
            return (url, view)
        }
        if !chosen.isSubset(of: files) { chosen.formIntersection(files) }
        showChoice()
        onChoose?()
        for item in gone {
            Animate.leave(item.view, scale: 0.7) { [weak self] in
                item.view.removeFromSuperview()
                if let self = self { self.scroll.isHidden = self.files.isEmpty }
            }
        }
        if gone.isEmpty { scroll.isHidden = files.isEmpty }
        arrange()
        Animate.show(emptyIcon, files.isEmpty)
        Animate.show(emptyText, files.isEmpty)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let area = NSRect(x: 1, y: 1, width: trayWidth - 2, height: 148)
        let box = NSBezierPath(roundedRect: area, xRadius: 18, yRadius: 18)
        Style.white(isTargeted ? 0.14 : 0.05).setFill()
        box.fill()
        if files.isEmpty || isTargeted {
            box.lineWidth = 1.5
            box.setLineDash([6, 5], count: 2, phase: 0)
            (isTargeted ? NSColor.systemTeal : Style.white(0.22)).setStroke()
            box.stroke()
        }
    }
}

// MARK: - 메모

final class MemoPage: FlippedView, NSTextViewDelegate {
    private let textView: NSTextView
    private let placeholder = makeLabel(tr("메모 입력", "Write anything down. It saves automatically."), 14, .regular, Style.white(0.35),
                                        frame: NSRect(x: 19, y: 13, width: 480, height: 20))

    override init(frame: NSRect) {
        let area = NSRect(x: 8, y: 6, width: frame.width - 16, height: frame.height - 12)
        let scroll = NSScrollView(frame: area)
        textView = NSTextView(frame: NSRect(origin: .zero, size: area.size))
        super.init(frame: frame)

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = textView
        scroll.autoresizingMask = [.width, .height]
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.minSize = NSSize(width: 0, height: area.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = Style.font(14)
        textView.textColor = .white
        textView.insertionPointColor = Style.accent
        textView.textContainerInset = NSSize(width: 6, height: 7)
        textView.string = Prefs.store.string(forKey: "memo") ?? ""
        textView.delegate = self
        addSubview(placeholder)
        addSubview(scroll)
        placeholder.isHidden = !textView.string.isEmpty
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 다른 화면의 노치에서 고친 내용을 가져온다
    func reload() {
        let saved = Prefs.store.string(forKey: "memo") ?? ""
        guard saved != textView.string else { return }
        textView.string = saved
        placeholder.isHidden = !saved.isEmpty
    }

    func applyFont() { textView.font = Style.font(Prefs[.memoSize]) }

    func focus() { window?.makeFirstResponder(textView) }

    func textDidChange(_ notification: Notification) {
        placeholder.isHidden = !textView.string.isEmpty
        Prefs.store.set(textView.string, forKey: "memo")
    }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(0.07).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18).fill()
    }
}

// MARK: - 클립보드 화면

// 복사한 색을 칠한 칸
final class SwatchView: FlippedView {
    private let color: NSColor

    init(frame: NSRect, color: NSColor) {
        self.color = color
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        color.setFill()
        shape.fill()
        Style.white(0.15).setStroke()
        shape.stroke()
    }
}

// 복사했던 글 하나. 누르면 다시 쓸 수 있다.
// 사진 앱에서 여러 장을 고를 때 같은 동그란 표시
final class PickMark: Clickable {
    private let check = makeIcon("checkmark", 10.5, .white, frame: NSRect(x: 0, y: 0, width: 22, height: 22))
    var isPicked = false {
        didSet {
            guard isPicked != oldValue else { return }
            check.isHidden = !isPicked
            if isPicked { Animate.pop(check, from: 0.5) }
            needsDisplay = true
        }
    }

    init(x: CGFloat, y: CGFloat, action: @escaping () -> Void) {
        super.init(frame: NSRect(x: x, y: y, width: 22, height: 22))
        onClick = action
        toolTip = tr("여러 개 고르기", "Select several")
        check.isHidden = true
        addSubview(check)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
        (isPicked ? Style.accent : NSColor.black.withAlphaComponent(0.28)).setFill()
        circle.fill()
        circle.lineWidth = 1.5
        Style.white(isPicked ? 1 : 0.8).setStroke()
        circle.stroke()
    }
}

final class ClipCard: Clickable {
    private var mark: PickMark!
    var isChoosing = false { didSet { showMark() } }        // 하나라도 골랐으면 카드 전체가 고르기 버튼이 된다
    var isChosen = false {
        didSet {
            guard isChosen != oldValue else { return }
            mark.isPicked = isChosen
            isOn = isChosen
            setAccessibilitySelected(isChosen)
            showMark()
        }
    }

    private func showMark() { mark.isHidden = !(isHovered || isChoosing) }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); showMark() }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); showMark() }

    init(clip: ClipStore.Clip, choose: @escaping () -> Void, action: @escaping () -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: 152, height: 130))
        radius = 16
        fillAlpha = 0.09
        onClick = action
        toolTip = String(clip.text.prefix(300))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tr("다시 붙여넣기: ", "Paste again: ") + String(clip.text.prefix(60)))
        let text = NSTextField(wrappingLabelWithString: String(clip.text.prefix(240)))
        text.font = Style.font(12)
        text.textColor = Style.white(0.9)
        text.isSelectable = false
        text.maximumNumberOfLines = 6
        text.cell?.truncatesLastVisibleLine = true
        text.frame = NSRect(x: 13, y: 13, width: 126, height: 104)
        addSubview(text)
        dress(ClipKind(clip.text), text)
        mark = PickMark(x: 122, y: 8, action: choose)
        mark.isHidden = true
        addSubview(mark)
    }

    private var extra: PillButton?

    // 색이면 그 색을, 링크면 여는 버튼을, 계산식이면 답을 함께 보여 준다
    private func dress(_ kind: ClipKind, _ text: NSTextField) {
        func copy(_ words: String) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(words, forType: .string)
        }
        func add(_ symbol: String, _ help: String, _ action: @escaping () -> Void) {
            let button = PillButton(frame: NSRect(x: 114, y: 92, width: 28, height: 28), symbol: symbol, size: 12, help: help, action: action)
            extra = button
            addSubview(button)
        }
        switch kind {
        case .plain: return
        case .color(let color, let other):
            addSubview(SwatchView(frame: NSRect(x: 10, y: 10, width: 132, height: 70), color: color))
            text.frame = NSRect(x: 13, y: 98, width: 96, height: 18)
            text.maximumNumberOfLines = 1
            add("arrow.left.arrow.right", tr("\(other)로 복사", "Copy as \(other)")) { copy(other) }
        case .link(let url, let name):
            addSubview(makeLabel(name, 13, .semibold, frame: NSRect(x: 12, y: 12, width: 128, height: 18)))
            text.textColor = Style.white(0.5)
            text.maximumNumberOfLines = 3
            text.frame = NSRect(x: 13, y: 34, width: 126, height: 50)
            add("arrow.up.right", tr("링크 열기", "Open link")) { NSWorkspace.shared.open(url) }
        case .sum(let answer):
            text.textColor = Style.white(0.5)
            text.maximumNumberOfLines = 2
            text.frame = NSRect(x: 13, y: 13, width: 126, height: 34)
            addSubview(makeLabel("= " + answer, answer.count > 9 ? 14 : 20, .semibold, Style.accent, frame: NSRect(x: 12, y: 54, width: 130, height: 28)))
            add("doc.on.doc", tr("답 복사", "Copy answer")) { copy(answer.filter { $0 != "," }) }
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !mark.isHidden, mark.frame.contains(local) { return mark }
        if let extra = extra, extra.frame.contains(local) { return extra }
        return super.hitTest(point)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }
}

final class ClipPage: FlippedView {
    private let store: ClipStore
    private let onUse: (ClipStore.Clip) -> Void
    private let scroll = NSScrollView(frame: .zero)
    private let strip = FlippedView(frame: .zero)
    private let emptyIcon = makeIcon("doc.on.clipboard", 24, Style.white(0.4), frame: .zero)
    private let emptyText = makeLabel(tr("복사한 항목 없음", "Text you copy with ⌘C collects here"), 13, .medium, Style.white(0.55), frame: .zero, align: .center)
    private var clearButton: PillButton!
    private var pasteButton: PillButton!
    // 고른 차례대로 줄을 바꿔 이어 붙인다
    private var chosen: [Int] = [] {
        didSet {
            guard chosen != oldValue else { return }
            showChoice()
            if chosen.isEmpty != oldValue.isEmpty { showActions() }
            onChoose?()
            clearButton.toolTip = chosen.isEmpty ? tr("기록 모두 지우기", "Clear history") : tr("고른 항목 지우기", "Delete selected")
        }
    }
    var joined: String { chosen.compactMap { id in shown.first { $0.id == id }?.text }.joined(separator: "\n") }
    func toggle(_ clip: ClipStore.Clip) { if chosen.contains(clip.id) { chosen.removeAll { $0 == clip.id } } else { chosen.append(clip.id) } }
    private func showChoice() {
        for card in cards {
            card.view.isChoosing = !chosen.isEmpty
            card.view.isChosen = chosen.contains(card.clip.id)
        }
    }

    // 고르는 동안에는 할 수 있는 일이 이름과 함께 나온다
    private func showActions() {
        let isChoosing = !chosen.isEmpty
        Animate.move(clearButton, to: NSRect(x: bounds.width - 44, y: isChoosing ? 81 : 53, width: 44, height: 44))
        for view in [pasteButton, pasteName, clearName] as [NSView] { Animate.show(view, isChoosing, scale: 0.7) }
    }

    private let pasteName = makeLabel(tr("붙여넣기", "Paste"), 10.5, .medium, Style.white(0.8), frame: .zero, align: .center)
    private let clearName = makeLabel(tr("삭제", "Delete"), 10.5, .medium, Style.white(0.8), frame: .zero, align: .center)
    var onChoose: (() -> Void)?
    var choice: (count: Int, total: Int) { (chosen.count, shown.count) }
    func chooseAll() { chosen += shown.map { $0.id }.filter { !chosen.contains($0) } }
    func cancelChoice() { chosen = [] }

    override func mouseDown(with event: NSEvent) {
        if chosen.isEmpty { super.mouseDown(with: event) } else { cancelChoice() }
    }

    private var shown: [ClipStore.Clip] = []
    private var cards: [(clip: ClipStore.Clip, view: ClipCard)] = []

    init(frame: NSRect, store: ClipStore, onUse: @escaping (ClipStore.Clip) -> Void) {
        self.store = store
        self.onUse = onUse
        super.init(frame: frame)
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.hasVerticalScroller = false
        scroll.documentView = strip
        clearButton = PillButton(frame: NSRect(x: 0, y: 0, width: 44, height: 44), symbol: "trash.fill", size: 15,
                                 help: tr("기록 모두 지우기", "Clear history")) { [weak self] in
            guard let self = self, !self.chosen.isEmpty else { return store.clear() }
            store.remove(self.chosen)
        }
        pasteButton = PillButton(frame: NSRect(x: 0, y: 0, width: 44, height: 44), symbol: "doc.on.clipboard.fill", size: 15,
                                 help: tr("고른 항목 한꺼번에 붙여넣기", "Paste selected together")) { [weak self] in
            guard let self = self, !self.chosen.isEmpty else { return }
            let text = self.joined
            self.chosen = []
            self.onUse(ClipStore.Clip(id: -1, text: text))
        }
        pasteButton.onColor = Style.accent
        pasteButton.isOn = true
        let views: [NSView] = [emptyIcon, emptyText, scroll, clearButton, pasteButton, pasteName, clearName]
        views.forEach { addSubview($0) }
        [pasteButton, pasteName, clearName].forEach { $0.isHidden = true }
        arrange()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if pasteButton != nil { arrange() }
    }

    private func arrange() {
        let width = bounds.width - 60
        scroll.frame = NSRect(x: 0, y: 10, width: width, height: 130)
        strip.setFrameSize(NSSize(width: max(width, CGFloat(shown.count) * 162 - 10), height: 130))
        pasteButton.setFrameOrigin(NSPoint(x: bounds.width - 44, y: 10))
        pasteName.frame = NSRect(x: bounds.width - 54, y: 56, width: 64, height: 15)
        clearButton.setFrameOrigin(NSPoint(x: bounds.width - 44, y: chosen.isEmpty ? 53 : 81))
        clearName.frame = NSRect(x: bounds.width - 54, y: 127, width: 64, height: 15)
        emptyIcon.frame = NSRect(x: bounds.midX - 50, y: 40, width: 100, height: 36)
        emptyText.frame = NSRect(x: bounds.midX - 180, y: 86, width: 360, height: 20)
    }

    func update() {
        guard shown != store.clips else { return }
        shown = store.clips
        if !shown.isEmpty { scroll.isHidden = false }
        let gone = cards.filter { !shown.contains($0.clip) }
        cards = shown.enumerated().map { index, clip in
            let place = NSPoint(x: CGFloat(index) * 162, y: 0)
            if let same = cards.first(where: { $0.clip == clip }) {
                if same.view.frame.origin != place {
                    Animate.move(same.view, to: NSRect(origin: place, size: same.view.frame.size))
                }
                return same
            }
            let view = ClipCard(clip: clip, choose: { [weak self] in self?.toggle(clip) }) { [weak self] in
                guard let self = self else { return }
                if self.chosen.isEmpty { self.onUse(clip) } else { self.toggle(clip) }
            }
            view.setFrameOrigin(place)
            strip.addSubview(view)
            Animate.appear(view, delay: 0, scale: 0.8)
            return (clip, view)
        }
        chosen = chosen.filter { id in shown.contains { $0.id == id } }
        showChoice()
        onChoose?()
        for card in gone {
            Animate.leave(card.view, scale: 0.8) { [weak self] in
                card.view.removeFromSuperview()
                if let self = self { self.scroll.isHidden = self.shown.isEmpty }
            }
        }
        if gone.isEmpty { scroll.isHidden = shown.isEmpty }
        Animate.show(emptyIcon, shown.isEmpty)
        Animate.show(emptyText, shown.isEmpty)
        Animate.show(clearButton, !shown.isEmpty)
        arrange()
    }
}
