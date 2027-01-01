import AppKit
import QuartzCore

// MARK: - 노치 창

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }     // 메모를 입력하려면 필요하다
    // 창이 메뉴 막대 아래로 밀려나지 않게 한다
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// 밝기나 음량을 보여 주는 막대. 값이 바뀌면 부드럽게 따라간다.
final class LevelBar: FlippedView {
    var color: NSColor? { didSet { needsDisplay = true } }      // 없으면 설정에서 고른 색 조합
    var style: Int? { didSet { needsDisplay = true } }          // 없으면 설정에서 고른 모양
    var theme: Int?
    var onMove: ((CGFloat) -> Void)?                            // 막대가 움직이는 동안 지금 높이를 알려 준다
    private var target: CGFloat = 0
    private var shown: CGFloat = 0
    private var animation: Timer?
    private var lastTime: TimeInterval = 0

    func set(_ value: CGFloat, animated: Bool) {
        let old = target
        target = min(max(value, 0), 1)
        if !animated { shown = target }
        needsDisplay = true
        onMove?(shown)
        // 끝까지 갔는데 또 누르면 막대가 그쪽으로 톡 밀린다
        if animated, old == target, target <= 0.001 || target >= 0.999 { Animate.nudge(self, dx: target > 0.5 ? 4 : -4) }
        guard animated, shown != target, animation == nil else { return }
        lastTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120.0, target: self, selector: #selector(step), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    @objc private func step() {
        let now = CACurrentMediaTime()
        shown += (target - shown) * (1 - CGFloat(exp(-16 * min(now - lastTime, 0.05))))
        lastTime = now
        if abs(target - shown) < 0.002 {
            shown = target
            animation?.invalidate()
            animation = nil
        }
        needsDisplay = true
        onMove?(shown)
    }

    override func draw(_ dirtyRect: NSRect) {
        let colors = color.map { [$0, $0] } ?? Theme.colors(at: theme ?? Prefs[.barTheme])
        switch style ?? Prefs[.barStyle] {
        case 2:         // 칸: 10칸으로 나눈다
            drawPieces(count: 10, gap: 3, height: 9, radius: 2, colors: colors)
        case 3:         // 점
            let count = max(Int(bounds.width / 9), 4)
            drawPieces(count: count, gap: bounds.width / CGFloat(count) - 5.5, height: 5.5, radius: 2.75, colors: colors)
        case 1:         // 그라데이션
            drawTrack { track in NSGradient(colors: colors)?.draw(in: track, angle: 0) }
        default:        // 한 가지 색. 여러 색 조합이면 높이에 따라 색이 바뀐다.
            drawTrack { track in
                Theme.color(in: colors, at: shown).setFill()
                NSBezierPath(rect: track).fill()
            }
        }
    }

    private func drawTrack(_ paint: (NSRect) -> Void) {
        let track = NSRect(x: 0, y: bounds.midY - 3, width: bounds.width, height: 6)
        let shape = NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3)
        Style.white(0.22).setFill()
        shape.fill()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        // 차오른 쪽 끝도 둥글게 자른다. 아주 조금일 때는 왼쪽 끝에서 밀려 나온다.
        let end = bounds.width * shown
        let width = max(end, 6)
        NSBezierPath(roundedRect: NSRect(x: end - width, y: track.minY, width: width, height: 6), xRadius: 3, yRadius: 3).addClip()
        if end > 0.2 { paint(track) }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawPieces(count: Int, gap: CGFloat, height: CGFloat, radius: CGFloat, colors: [NSColor]) {
        let width = (bounds.width - gap * CGFloat(count - 1)) / CGFloat(count)
        for i in 0..<count {
            // 막 차오르는 칸은 반투명하게 보여서 부드럽게 채워진다
            let fill = min(max(shown * CGFloat(count) - CGFloat(i), 0), 1)
            let piece = NSBezierPath(roundedRect: NSRect(x: CGFloat(i) * (width + gap), y: bounds.midY - height / 2,
                                                         width: width, height: height), xRadius: radius, yRadius: radius)
            Style.white(0.2).setFill()
            piece.fill()
            guard fill > 0.02 else { continue }
            Theme.color(in: colors, at: CGFloat(i) / CGFloat(max(count - 1, 1))).withAlphaComponent(fill).setFill()
            piece.fill()
        }
    }
}

// 밝기·음량 표시 한 벌 (아이콘, 숫자, 막대)
@MainActor
final class LevelDisplay {
    let icon = makeIcon("speaker.wave.2.fill", 13, .white, frame: .zero)
    let text = makeLabel("", 12.5, .semibold, frame: .zero)
    let bar = LevelBar()
    private var symbol = ""
    var views: [NSView] { [icon, text, bar] }

    init() {
        // 숫자도 막대와 함께 올라가고 내려간다
        bar.onMove = { [weak self] value in
            let words = "\(Int((value * 100).rounded()))%"
            if self?.text.stringValue != words { self?.text.stringValue = words }
        }
    }

    func show(_ level: NotchView.Level, animated: Bool) {
        if level.symbol != symbol {
            symbol = level.symbol
            // 이어서 누르면 아이콘이 자꾸 바뀌므로, 크기는 그대로 두고 물결만 겹치며 바꾼다
            if animated { Animate.crossfade(icon, duration: 0.18) }
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        icon.contentTintColor = level.color ?? .white
        bar.color = level.color
        bar.set(level.value, animated: animated)
    }
}

// 글자가 실제로 차지하는 너비. 칸이 알려 주는 너비는 조금 작을 때가 있어서 직접 잰다.
@MainActor
func textWidth(_ label: NSTextField) -> CGFloat {
    ceil(NSAttributedString(string: label.stringValue, attributes: [.font: label.font ?? Style.font(12)]).size().width)
}

// 글자를 세로로 정확히 가운데에 놓는다
@MainActor
func center(_ label: NSTextField, x: CGFloat, width: CGFloat, at middle: CGFloat) {
    let height = label.intrinsicContentSize.height
    label.frame = NSRect(x: x, y: middle - height / 2, width: width, height: height)
}

// MARK: - 노치 모양과 애니메이션

// 보여 주기만 하고, 누르는 것은 뒤로 넘기는 판
final class GhostView: FlippedView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class NotchView: FlippedView {
    var notchSize: NSSize
    var onNotchClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onDragEnter: (() -> Void)?
    var onDragLeave: (() -> Void)?
    var onDragMove: ((NSPoint, _ isOwn: Bool) -> Bool)?         // 여기에 놓을 수 있으면 true
    var onDrop: (([URL], NSPoint) -> Void)?
    var onSettled: (() -> Void)?
    var contextMenu: (() -> NSMenu)?
    var acceptsFiles: (() -> Bool)?
    var onSwipe: ((Swipe) -> Void)?
    enum Swipe { case up, down, left, right }

    // 접힌 노치 아래로 잠깐 보여 줄 글 (곡 제목)
    var peekText: String? {
        didSet {
            // 없앨 때는 글자를 남겨 두고 서서히 사라지게 한다
            guard let text = peekText, text != peekLabel.stringValue else { return }
            if peekFade.value > 0 { Animate.crossfade(peekBox, duration: 0.25) }
            peekLabel.stringValue = text
        }
    }
    // 글 앞에 붙일 아이콘. 없으면 글만 보여 준다.
    var peekSymbol: String? {
        didSet { if let name = peekSymbol { peekIcon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil) } }
    }
    private let peekIcon = makeIcon("headphones", 12.5, .white, frame: .zero)
    private let peekLabel = makeLabel("", 12.5, .medium, Style.white(0.9), frame: .zero, align: .center)

    let content = FlippedView()
    private let clip = FlippedView()        // 펼친 내용이 검은 판 밖으로 삐져나오지 않게 가둔다
    private let wingBox = GhostView()       // 접힌 노치 양옆
    private let levelBox = GhostView()      // 접힌 노치 양옆의 밝기·음량
    private let deviceBox = GhostView()     // 접힌 노치 양옆의 이어폰 이름과 배터리
    private let peekBox = GhostView()       // 접힌 노치 아래의 글

    // 0(안 보임)에서 1(다 보임)까지 시간에 맞춰 오가는 값.
    // 접힌 노치에서는 아무것도 곧바로 숨기지 않고 이 값을 거쳐서 나타나고 사라진다.
    private struct Fade {
        var value: CGFloat = 0
        var target: CGFloat = 0
        var isDone: Bool { value == target }
        var alpha: CGFloat { value * value * (3 - 2 * value) }

        mutating func step(_ elapsed: CGFloat, out: CGFloat) {
            value = target > value ? min(value + elapsed / 0.22, target) : max(value - elapsed / out, target)
        }
    }
    private var wingFade = Fade()
    private var levelFade = Fade()
    private var deviceFade = Fade()
    private var peekFade = Fade()
    private var openLevelFade = Fade()
    private let wingIcon = makeIcon("timer", 13, Style.accent, frame: .zero)
    private let wingArt = ArtView(frame: NSRect(x: 0, y: 0, width: 22, height: 22), radius: 5.5, noteSize: 11)
    private let wingText = makeLabel("", 13, .semibold, Style.accent, frame: .zero, align: .right)
    private let wingLeftText = makeLabel("", 13, .semibold, .white, frame: .zero)
    private let wingWave = WaveView(frame: NSRect(x: 0, y: 0, width: 20, height: 16))

    private(set) var isOpen = false
    private var size: NSSize                 // 지금 그려지는 크기
    private var speed = NSSize(width: 0, height: 0)
    private var target: NSSize
    private var openness: CGFloat = 0
    private var animation: Timer?
    private var lastTime: TimeInterval = 0

    init(notchSize: NSSize) {
        self.notchSize = notchSize
        size = notchSize
        target = notchSize
        super.init(frame: .zero)
        wantsLayer = true
        let wingViews: [NSView] = [wingIcon, wingArt, wingText, wingLeftText, wingWave]
        wingViews.forEach { wingBox.addSubview($0) }
        peekBox.addSubview(peekLabel)
        peekBox.addSubview(peekIcon)
        let deviceViews: [NSView] = [deviceIcon, deviceName, deviceText, deviceRing]
        deviceViews.forEach { deviceBox.addSubview($0) }
        for box in [wingBox, levelBox, deviceBox, peekBox] {
            box.isHidden = true
            addSubview(box)
        }
        clip.wantsLayer = true
        clip.addSubview(content)
        addSubview(clip)
        content.isHidden = true
        content.alphaValue = 0
        wingIcon.imageAlignment = .alignLeft
        closedLevel.icon.imageAlignment = .alignLeft
        buildLevels()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    var extraHeight: CGFloat = 0            // 거울을 볼 때 더 내려온다
    var openSize: NSSize {
        NSSize(width: Style.openWidth, height: notchSize.height + Style.pageHeight + 28 + extraHeight)
    }

    // MARK: 밝기·음량 표시

    struct Level: Equatable {
        var symbol: String
        var value: CGFloat
        var color: NSColor?         // 없으면 꾸미기에서 고른 색
    }

    private let closedLevel = LevelDisplay()        // 접혀 있을 때는 노치 양옆에
    private let openLevel = LevelDisplay()          // 펼쳐져 있을 때는 오른쪽 위에
    private let openLevelBack = BlackView()

    var level: Level? {
        didSet {
            // 사라질 때는 마지막 값을 그대로 둔 채 흐려진다
            if let level = level {
                closedLevel.show(level, animated: levelFade.value > 0)
                openLevel.show(level, animated: openLevelFade.value > 0)
            }
            fadeIfNeeded()
        }
    }

    private func buildLevels() {
        closedLevel.views.forEach { levelBox.addSubview($0) }
        openLevelBack.isHidden = true
        openLevelBack.wantsLayer = true
        content.addSubview(openLevelBack)
        openLevel.views.forEach { openLevelBack.addSubview($0) }
        openLevel.icon.frame = NSRect(x: 0, y: 4, width: 26, height: 18)
        openLevel.bar.frame = NSRect(x: 32, y: 4, width: 94, height: 18)
        openLevel.text.frame = NSRect(x: 134, y: 5, width: 44, height: 16)
    }

    // 내용을 다 넣은 뒤에 불러서 맨 위로 올린다
    func raiseLevel() {
        openLevelBack.removeFromSuperview()
        content.addSubview(openLevelBack)
    }

    // MARK: 이어폰 연결 표시
    // 아래로 늘리지 않고 노치 양옆에만 나온다. 맥의 연결 알림은 메뉴 막대 아래에 떠서 서로 겹치지 않는다.

    struct Device: Equatable {
        var name: String
        var symbol: String
        var battery: Int?           // 연결된 직후에는 아직 모른다
        var text: String?           // 배터리 대신 보여 줄 짧은 글. 한/영 전환이나 재생 표시에 쓴다.
    }

    private let deviceIcon = makeIcon("headphones", 15, .white, frame: .zero)
    private let deviceName = makeLabel("", 12.5, .semibold, .white, frame: .zero)
    private let deviceText = makeLabel("", 12.5, .semibold, .white, frame: .zero, align: .right)
    private let deviceRing = BatteryRing(frame: NSRect(x: 0, y: 0, width: 17, height: 17))
    private var deviceWidth: CGFloat = 0
    private var nameWidth: CGFloat { min(textWidth(deviceName) + 6, 150) }

    var device: Device? {
        didSet {
            if let device = device, device != oldValue {
                deviceIcon.image = NSImage(systemSymbolName: device.symbol, accessibilityDescription: nil)
                deviceName.stringValue = device.name
                deviceText.stringValue = device.battery.map { "\($0)%" } ?? device.text ?? tr("연결됨", "Connected")
                deviceRing.isHidden = device.battery == nil
                if let battery = device.battery {
                    if oldValue != nil { Animate.crossfade(deviceText, duration: 0.25) }
                    Animate.pop(deviceRing)
                    deviceRing.show(battery)
                }
                // 양쪽 너비는 같아야 노치가 가운데에 있다. 왼쪽은 아이콘과 이름, 오른쪽은 배터리.
                deviceWidth = device.name.isEmpty ? 46 : max(14 + 26 + nameWidth + 4, 90)
            }
            fadeIfNeeded()
        }
    }

    // 접힌 상태에서 노치 양옆에 표시할 내용
    struct Wings {
        var symbol = ""                  // 왼쪽 아이콘
        var music: MusicModel?           // 있으면 왼쪽에 앨범 사진을 보여 준다
        var text: String?                // 오른쪽 글자. 음악이 있고 글자가 없으면 막대를 보여 준다
        var leftText: String?            // 왼쪽 글자
        var color = Style.accent
    }

    private var wings: Wings?
    private var shownWings = Wings()        // 사라지는 동안에도 보여 줄 마지막 내용
    private var shownWidth: CGFloat = 40
    var wingWidth: CGFloat {
        if level != nil { return 88 }
        if device != nil { return deviceWidth }
        guard let wings = wings else { return 0 }
        return max(wings.text?.count ?? 0, wings.leftText?.count ?? 0) > 2 ? 60 : 40
    }

    func setWings(_ new: Wings?) {
        wings = new
        if let new = new {
            // 음악에서 타이머로 넘어갈 때처럼 종류가 바뀌면 겹치며 바뀐다
            let old = shownWings
            if wingFade.value > 0, old.symbol != new.symbol || (old.music == nil) != (new.music == nil)
                || (old.text == nil) != (new.text == nil) || (old.leftText == nil) != (new.leftText == nil) {
                Animate.crossfade(wingBox, duration: 0.25)
            }
            shownWings = new
            wingIcon.image = NSImage(systemSymbolName: new.symbol, accessibilityDescription: nil)
            wingIcon.contentTintColor = new.color
            wingText.stringValue = new.text ?? ""
            wingText.textColor = new.color
            wingLeftText.stringValue = new.leftText ?? ""
            wingLeftText.textColor = new.color
            if let music = new.music {
                if wingArt.image !== music.artwork {
                    Animate.crossfade(wingArt, duration: 0.5)
                    wingArt.image = music.artwork
                }
                wingWave.color = music.tint
            }
        }
        fadeIfNeeded()
    }

    func closedSize(hovered: Bool) -> NSSize {
        var width = notchSize.width + wingWidth * 2
        var height = notchSize.height
        if peekText != nil {
            width = max(width, min(textWidth(peekLabel) + (peekSymbol == nil ? 52 : 78), 440))
            height += 32
        }
        return NSSize(width: width + (hovered ? 12 : 0), height: height + (hovered ? 6 : 0))
    }

    // 이 노치를 없애기 전에 움직임을 모두 멈춘다
    func stopEverything() {
        animation?.invalidate()
        animation = nil
        wingWave.isMoving = false
    }

    func animate(to newTarget: NSSize, open: Bool) {
        target = newTarget
        isOpen = open
        if open { content.isHidden = false }
        wake()
    }

    // 움직임 없이 바로 펼친 모습이 된다
    func jump(to newTarget: NSSize) {
        size = newTarget
        speed = NSSize(width: 0, height: 0)
        animate(to: newTarget, open: true)
    }

    private func wake() {
        guard animation == nil else { return }
        lastTime = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 120.0, target: self, selector: #selector(step), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    // 무엇이 보여야 하는지 정한다. 같은 자리를 쓰는 것끼리는 앞의 것이 거의 사라진 뒤에 다음 것이 나온다.
    private func aimFades() {
        let isClosed = !isOpen && openness < 0.15
        func canShow(_ fade: Fade, after others: [Fade]) -> Bool { isClosed && (fade.value > 0 || others.allSatisfy { $0.value < 0.35 }) }
        levelFade.target = level != nil && canShow(levelFade, after: [deviceFade, wingFade]) ? 1 : 0
        deviceFade.target = device != nil && level == nil && canShow(deviceFade, after: [levelFade, wingFade]) ? 1 : 0
        wingFade.target = wings != nil && level == nil && device == nil && canShow(wingFade, after: [levelFade, deviceFade]) ? 1 : 0
        peekFade.target = peekText != nil && isClosed ? 1 : 0
        openLevelFade.target = level != nil && isOpen ? 1 : 0
    }
    private var isFading: Bool {
        // 앞의 것이 사라지기를 기다리는 중이면 아직 끝난 것이 아니다
        let next: Fade? = level != nil ? levelFade : device != nil ? deviceFade : wings != nil ? wingFade : nil
        let isWaiting = !isOpen && next?.target == 0
        return isWaiting || !(levelFade.isDone && deviceFade.isDone && wingFade.isDone && peekFade.isDone && openLevelFade.isDone)
    }
    private func fadeIfNeeded() {
        aimFades()
        if isFading { wake() }
        placeWings()
    }

    // 한 번에 조금씩, 모양은 용수철처럼 목표 크기로 다가가고 내용은 서서히 나타나거나 사라진다
    @objc private func step() {
        let now = CACurrentMediaTime()
        let elapsed = CGFloat(min(now - lastTime, 1.0 / 30.0))
        lastTime = now
        // 접을 때는 덜 튀게 한다. 너비가 높이보다 조금 먼저 움직여서 물방울처럼 퍼진다.
        let motion = Prefs.motion
        let wide = motion.stiffness * (isOpen ? 1.2 : 1.5)
        let tall = motion.stiffness * (isOpen ? 0.9 : 1.9)
        let damping = isOpen ? motion.damping : 2 * tall.squareRoot() * 0.95
        let parts = 4
        let dt = elapsed / CGFloat(parts)
        for _ in 0..<parts {
            speed.width += ((target.width - size.width) * wide - speed.width * damping) * dt
            speed.height += ((target.height - size.height) * tall - speed.height * damping) * dt
            size.width += speed.width * dt
            size.height += speed.height * dt
        }
        let isSettled = abs(target.width - size.width) < 0.3 && abs(target.height - size.height) < 0.3
            && abs(speed.width) < 3 && abs(speed.height) < 3
        if isSettled {
            size = target
            speed = NSSize(width: 0, height: 0)
        }
        // 곡 제목을 보여 주느라 조금 커진 것은 펼친 것으로 치지 않는다
        let distance = Style.pageHeight + 28 - 40
        openness = min(max((size.height - notchSize.height - 40) / distance, 0), 1)
        // 접을 때 내용은 판에 가려지면서 끝까지 천천히 흐려진다
        content.alphaValue = isOpen ? (isSettled ? 1 : max(0, (openness - 0.55) / 0.45)) : min(max((openness - 0.2) / 0.7, 0), 1)

        aimFades()
        let out: CGFloat = isOpen ? 0.12 : 0.3          // 펼칠 때는 새 내용에 자리를 빨리 비켜 준다
        levelFade.step(elapsed, out: out)
        deviceFade.step(elapsed, out: out)
        wingFade.step(elapsed, out: out)
        peekFade.step(elapsed, out: out)
        openLevelFade.step(elapsed, out: 0.25)

        if isSettled && !isFading {
            animation?.invalidate()
            animation = nil
            if !isOpen { content.isHidden = true }
            onSettled?()
        }
        arrange()
        needsDisplay = true
    }

    // 검은 판이 노치 옆으로 넓어진 만큼만 보인다. 그래서 노치 속에서 나왔다가 노치 속으로 들어가는 것처럼 보인다.
    private func room(for width: CGFloat) -> CGFloat {
        let ratio = min(max(((size.width - notchSize.width) / 2 / width - 0.16) / 0.5, 0), 1)
        return ratio * ratio * (3 - 2 * ratio)
    }

    private func setAlpha(_ box: NSView, _ alpha: CGFloat) {
        box.alphaValue = alpha
        box.isHidden = alpha < 0.004
    }

    private func placeWings() {
        for box in [wingBox, levelBox, deviceBox, peekBox] where box.frame.size != bounds.size { box.frame = bounds }
        if wings != nil && level == nil && device == nil { shownWidth = wingWidth }
        setAlpha(wingBox, wingFade.alpha * room(for: shownWidth))
        setAlpha(levelBox, levelFade.alpha * room(for: 88))
        setAlpha(deviceBox, deviceFade.alpha * room(for: max(deviceWidth, 1)))
        let showsArt = shownWings.music != nil
        let showsText = shownWings.text != nil
        wingIcon.isHidden = showsArt || shownWings.symbol.isEmpty
        wingLeftText.isHidden = shownWings.leftText == nil
        wingArt.isHidden = !showsArt
        wingText.isHidden = !showsText
        wingWave.isHidden = showsText || !showsArt
        wingWave.isMoving = !wingBox.isHidden && !wingWave.isHidden && shownWings.music?.isPlaying == true

        // 양쪽 모두 보이는 가장자리에서 같은 거리(edge)에 맞춘다. 커지고 작아지는 동안에도 어긋나지 않는다.
        let edge: CGFloat = 14
        let left = bounds.midX - size.width / 2 + edge
        let right = bounds.midX + size.width / 2 - edge
        let middle = notchSize.height / 2
        wingIcon.frame = NSRect(x: left, y: middle - 9, width: 24, height: 18)
        wingArt.setFrameOrigin(NSPoint(x: left - 2, y: middle - 11))
        wingWave.setFrameOrigin(NSPoint(x: right - 20, y: middle - 8))
        center(wingLeftText, x: left - 2, width: shownWidth - edge + 2, at: middle)
        center(wingText, x: right - shownWidth + edge, width: shownWidth - edge + 2, at: middle)

        deviceIcon.frame = NSRect(x: left - 2, y: middle - 10, width: 24, height: 20)
        center(deviceName, x: left + 25, width: nameWidth, at: middle)
        deviceRing.setFrameOrigin(NSPoint(x: right - 17, y: middle - 8.5))
        center(deviceText, x: right - (deviceRing.isHidden ? 78 : 101), width: 80, at: middle)

        closedLevel.icon.frame = NSRect(x: left, y: middle - 9, width: 24, height: 18)
        closedLevel.text.isHidden = !Prefs[.hudPercent]
        center(closedLevel.text, x: left + 25, width: 44, at: middle)
        closedLevel.bar.frame = NSRect(x: right - 64, y: middle - 9, width: 64, height: 18)
        openLevelBack.frame = NSRect(x: openSize.width - 194, y: max((notchSize.height - 26) / 2, 3), width: 178, height: 26)
        setAlpha(openLevelBack, openLevelFade.alpha)

        setAlpha(peekBox, peekFade.alpha * min(max((size.height - notchSize.height - 8) / 22, 0), 1))
        // 아이콘이 있으면 아이콘과 글을 한 덩어리로 묶어 가운데에 놓는다
        let iconSpace: CGFloat = peekSymbol == nil ? 0 : 25
        let space = max(size.width - 32 - iconSpace, 0)
        let wide = min(textWidth(peekLabel) + 8, space)         // 잘리지 않게 조금 넉넉히
        let start = bounds.midX - (wide + iconSpace) / 2
        peekLabel.frame = NSRect(x: start + iconSpace, y: size.height - 27, width: wide, height: 17)
        peekIcon.frame = NSRect(x: start, y: size.height - 28.5, width: 20, height: 18)
        peekIcon.isHidden = peekSymbol == nil
    }

    // 창 크기가 바뀌면 내용을 다시 가운데에 놓는다
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        arrange()
    }

    func arrange() {
        // 둥근 모서리는 아래쪽만 필요하므로, 위쪽은 화면 밖으로 넉넉히 올려 둔다
        let above: CGFloat = 60
        // 안쪽 상자는 늘 픽셀에 딱 맞춘다. 소수점 크기로 커지면 새로 보이는 부분을 이어 그린 자국이 가는 금으로 남는다.
        let pixels = window?.backingScaleFactor ?? 2
        func snap(_ value: CGFloat) -> CGFloat { (value * pixels).rounded() / pixels }
        func snapDown(_ value: CGFloat) -> CGFloat { floor(value * pixels + 0.01) / pixels }
        let half = snapDown(size.width / 2)
        clip.frame = NSRect(x: snap(bounds.midX) - half, y: -above, width: half * 2, height: snapDown(size.height) + above)
        clip.layer?.cornerRadius = corner
        clip.layer?.masksToBounds = true
        // 펼쳐지는 동안 내용이 위에서 살짝 내려온다
        content.frame = NSRect(x: half - snap(openSize.width / 2), y: above + snap((openness - 1) * 22),
                               width: openSize.width, height: openSize.height)
        placeWings()
    }

    // 지금 크기에 맞는 아래쪽 모서리의 둥글기
    private var corner: CGFloat {
        let closed = Prefs[.closedCorner]
        return min(closed + (Prefs[.openCorner] - closed) * openness, size.height / 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        let flare = 6 + 6 * openness             // 위쪽에서 바깥으로 퍼지는 곡선
        let corner = self.corner
        let left = bounds.midX - size.width / 2
        let right = bounds.midX + size.width / 2
        let bottom = size.height
        let k = 0.45 - 0.09 * openness                    // 작을수록 애플식 부드러운 모서리가 된다

        let path = NSBezierPath()
        path.move(to: NSPoint(x: left - flare, y: 0))
        path.curve(to: NSPoint(x: left, y: flare),
                   controlPoint1: NSPoint(x: left - flare * k, y: 0),
                   controlPoint2: NSPoint(x: left, y: flare * k))
        path.line(to: NSPoint(x: left, y: bottom - corner))
        path.curve(to: NSPoint(x: left + corner, y: bottom),
                   controlPoint1: NSPoint(x: left, y: bottom - corner * k),
                   controlPoint2: NSPoint(x: left + corner * k, y: bottom))
        path.line(to: NSPoint(x: right - corner, y: bottom))
        path.curve(to: NSPoint(x: right, y: bottom - corner),
                   controlPoint1: NSPoint(x: right - corner * k, y: bottom),
                   controlPoint2: NSPoint(x: right, y: bottom - corner * k))
        path.line(to: NSPoint(x: right, y: flare))
        path.curve(to: NSPoint(x: right + flare, y: 0),
                   controlPoint1: NSPoint(x: right, y: flare * k),
                   controlPoint2: NSPoint(x: right + flare * k, y: 0))
        path.close()
        NSGraphicsContext.saveGraphicsState()
        if openness > 0.02 && Prefs[.shadow] {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.45 * openness)
            shadow.shadowBlurRadius = 22 * openness
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.set()
        }
        NSColor.black.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        drawEdge(path)
    }

    // 노치 테두리. 화면 맨 위에 닿는 줄은 그리지 않는다.
    private func drawEdge(_ path: NSBezierPath) {
        let color: NSColor
        switch Prefs[.edgeStyle] {
        case 1: color = Style.white(0.22)
        case 2: color = Style.accent.withAlphaComponent(0.85)
        case 3: color = Theme.albumTint.withAlphaComponent(0.85)
        default: return
        }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: NSRect(x: 0, y: 1.5, width: bounds.width, height: max(bounds.height - 1.5, 0))).addClip()
        path.addClip()
        path.lineWidth = 3          // 안쪽 절반만 보여서 실제 굵기는 1.5
        color.setStroke()
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    // MARK: 마우스

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    // 창에는 그림자와 움직임을 위한 투명한 여백이 있다. 눈에 보이는 노치 위에 있을 때만 올린 것으로 친다.
    private func reportHover(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let shape = NSRect(x: bounds.midX - target.width / 2, y: -20, width: target.width, height: target.height + 20)
        onHover?(shape.insetBy(dx: -3, dy: -3).contains(point))
    }
    override func mouseEntered(with event: NSEvent) { reportHover(event) }
    override func mouseMoved(with event: NSEvent) { reportHover(event) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let isOnNotch = abs(point.x - bounds.midX) < notchSize.width / 2 && point.y < notchSize.height + 5
        if !isOpen || isOnNotch { onNotchClick?() }
    }

    // 두 손가락으로 쓸기. 손가락이 움직인 방향으로 한 번에 한 번만 반응한다.
    private var swipe = NSPoint.zero
    private var hasSwiped = false

    override func scrollWheel(with event: NSEvent) {
        if event.phase.contains(.began) {
            swipe = .zero
            hasSwiped = false
        }
        guard event.phase.contains(.changed) || event.phase.contains(.began), !hasSwiped else { return }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        swipe.x += event.scrollingDeltaX * sign
        swipe.y += event.scrollingDeltaY * sign
        if abs(swipe.x) > 45 && abs(swipe.x) > abs(swipe.y) * 1.5 {
            hasSwiped = true
            onSwipe?(swipe.x < 0 ? .left : .right)
        } else if abs(swipe.y) > 28 && abs(swipe.y) > abs(swipe.x) * 1.5 {
            hasSwiped = true
            onSwipe?(swipe.y > 0 ? .down : .up)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let menu = contextMenu?(), Prefs[.stayFixed] else { return contextMenu?() }
        // 노치가 모든 창보다 위에 있어 메뉴를 가릴 수 있으므로, 노치 바로 아래에 띄운다
        let x = convert(event.locationInWindow, from: nil).x
        menu.popUp(positioning: nil, at: NSPoint(x: x - 20, y: size.height + 6), in: self)
        return nil
    }

    // MARK: 파일 끌어다 놓기

    // 보관함에서 꺼내는 중인 파일은 다시 받지 않는다
    private func isOwnDrag(_ info: NSDraggingInfo) -> Bool { info.draggingSource is ShelfItemView }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if acceptsFiles?() == false { return [] }
        if !isOwnDrag(sender) { onDragEnter?() }
        return draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        acceptsFiles?() != false && onDragMove?(sender.draggingLocation, isOwnDrag(sender)) == true ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onDragLeave?() }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        onDrop?(urls, sender.draggingLocation)
        return !urls.isEmpty
    }
}
