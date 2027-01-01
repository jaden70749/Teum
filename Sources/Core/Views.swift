import AppKit

// MARK: - 공통 부품

class FlippedView: NSView {
    override var isFlipped: Bool { true }   // 왼쪽 위가 (0, 0)이라 배치하기 편하다
}

extension NSView {
    // 안에 든 것까지 모두 다시 그린다
    func redrawAll() {
        needsDisplay = true
        subviews.forEach { $0.redrawAll() }
    }
}

@MainActor
func makeLabel(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
               _ color: NSColor = .white, frame: NSRect, align: NSTextAlignment = .left) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = Style.font(size, weight)
    label.textColor = color
    label.alignment = align
    label.lineBreakMode = .byTruncatingTail
    label.frame = frame
    return label
}

@MainActor
func makeIcon(_ name: String, _ size: CGFloat, _ color: NSColor, frame: NSRect) -> NSImageView {
    let view = NSImageView(frame: frame)
    view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    view.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
    view.contentTintColor = color
    view.imageScaling = .scaleNone
    return view
}

// 누를 수 있는 둥근 상자. 모든 버튼의 바탕이 된다.
class Clickable: FlippedView {
    var onClick: (() -> Void)?
    var radius: CGFloat = 12
    var fillAlpha: CGFloat = 0.10
    var isOn = false { didSet { needsDisplay = true } }
    var onColor: NSColor?
    var bounces = true                       // 누를 때 쏙 들어가는 움직임
    var repeats = false                      // 꾹 누르고 있으면 계속 눌린 것으로 친다
    private var holdTimer: Timer?
    private var holdTicks = 0
    private(set) var isHovered = false { didSet { needsDisplay = true } }
    private var isPressed = false {
        didSet {
            guard isPressed != oldValue else { return }
            needsDisplay = true
            if bounces { Animate.press(self, isDown: isPressed) }
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // 안에 든 글자나 아이콘을 눌러도 이 상자가 눌린 것으로 친다
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    override func mouseDown(with event: NSEvent) {
        isPressed = true
        guard repeats else { return }
        onClick?()
        holdTicks = 0
        let timer = Timer(timeInterval: 0.08, target: self, selector: #selector(hold), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    // 0.4초 뒤부터 반복하고, 오래 누를수록 빨라진다
    @objc private func hold() {
        holdTicks += 1
        guard holdTicks > 5, isPressed else { return }
        for _ in 0..<(holdTicks > 45 ? 5 : holdTicks > 22 ? 2 : 1) { onClick?() }
    }

    // 누른 채 살짝 움직인 것을 뒤에 있는 상자로 넘기지 않는다. 넘기면 그쪽이 끌기로 받아서 클릭이 사라진다.
    override func mouseDragged(with event: NSEvent) {}

    func cancelPress() { isPressed = false }
    override func mouseUp(with event: NSEvent) {
        isPressed = false
        if repeats {
            holdTimer?.invalidate()
            holdTimer = nil
            return
        }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        var alpha = fillAlpha + (isHovered ? 0.07 : 0)
        if isPressed { alpha += 0.08 }
        if isOn, let onColor = onColor {
            onColor.withAlphaComponent(isPressed ? 0.75 : 1).setFill()
        } else {
            Style.white(isOn ? alpha + 0.12 : alpha).setFill()
        }
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
}

// 아이콘만 있거나 글자만 있는 작은 버튼
final class PillButton: Clickable {
    private var icon: NSImageView?
    private var label: NSTextField?
    private var symbolName: String?

    init(frame: NSRect, symbol: String? = nil, title: String? = nil, size: CGFloat = 13,
         fillAlpha: CGFloat = 0.12, help: String, action: @escaping () -> Void) {
        super.init(frame: frame)
        self.fillAlpha = fillAlpha
        radius = min(frame.width, frame.height) / 2
        onClick = action
        toolTip = help
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(help)
        if let symbol = symbol {
            let view = makeIcon(symbol, size, .white, frame: bounds)
            addSubview(view)
            icon = view
            symbolName = symbol
        }
        if let title = title {
            let height = size + 6
            let view = makeLabel(title, size, .medium,
                                 frame: NSRect(x: 4, y: (frame.height - height) / 2, width: frame.width - 8, height: height),
                                 align: .center)
            addSubview(view)
            label = view
        }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    func setSymbol(_ name: String) {
        guard name != symbolName else { return }
        symbolName = name
        icon?.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        if let icon = icon { Animate.pop(icon) }
    }

    func setTint(_ color: NSColor) { icon?.contentTintColor = color }
    func setTitle(_ text: String) {
        label?.stringValue = text
        setAccessibilityLabel(text)
    }
}

// 아래에 있는 것을 가리는 검은 바탕
final class BlackView: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        NSBezierPath(rect: bounds).fill()
    }
}

// 배터리 그림. 옆에 있는 글자나 아이콘과 크기를 맞추려고 직접 그린다.
final class BatteryGlyph: FlippedView {
    static let size = NSSize(width: 27, height: 13)
    var level: CGFloat = 1 { didSet { if level != oldValue { needsDisplay = true } } }
    var isCharging = false { didSet { if isCharging != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        // 테두리와 오른쪽의 작은 꼭지
        let body = NSRect(x: 0.7, y: 0.7, width: 23.1, height: 11.6)
        let outline = NSBezierPath(roundedRect: body, xRadius: 4, yRadius: 4)
        outline.lineWidth = 1.4
        NSColor.white.setStroke()
        outline.stroke()
        NSColor.white.setFill()
        NSBezierPath(roundedRect: NSRect(x: 25.3, y: 4.4, width: 1.7, height: 4.2), xRadius: 0.85, yRadius: 0.85).fill()

        // 실제 잔량만큼 채운다
        let inside = body.insetBy(dx: 2.1, dy: 2.1)
        let filled = NSRect(x: inside.minX, y: inside.minY, width: max(inside.width * level, 2.5), height: inside.height)
        (isCharging ? NSColor.systemGreen : level <= 0.2 ? .systemRed : .white).setFill()
        NSBezierPath(roundedRect: filled, xRadius: 2, yRadius: 2).fill()

        guard isCharging else { return }
        let bolt = NSBezierPath()
        let points: [(CGFloat, CGFloat)] = [(13.6, 1.2), (8.6, 7.2), (11.8, 7.2), (10.9, 11.8), (15.9, 5.8), (12.7, 5.8)]
        bolt.move(to: NSPoint(x: points[0].0, y: points[0].1))
        points.dropFirst().forEach { bolt.line(to: NSPoint(x: $0.0, y: $0.1)) }
        bolt.close()
        bolt.lineWidth = 2
        bolt.lineJoinStyle = .round
        NSColor.black.setStroke()
        bolt.stroke()
        NSColor.white.setFill()
        bolt.fill()
    }
}

// 퍼센트와 배터리 그림. 둘을 붙여서 세로로 가운데를 맞춘다.
final class BatteryBadge: FlippedView {
    private let text = makeLabel("", 12.5, .semibold, frame: .zero, align: .right)
    private let glyph = BatteryGlyph(frame: NSRect(origin: .zero, size: BatteryGlyph.size))

    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(text)
        addSubview(glyph)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    var isAway = false          // 고르는 동안에는 자리를 비켜 준다

    func refresh() {
        guard !isAway else { return }
        let style = Prefs.batteryStyle
        guard style != .hidden, let battery = Battery.read() else {
            isHidden = true
            return
        }
        isHidden = false
        text.isHidden = style == .iconOnly
        glyph.isHidden = style == .percentOnly
        text.stringValue = "\(battery.percent)%"
        glyph.level = CGFloat(battery.percent) / 100
        glyph.isCharging = battery.isPluggedIn
        setAccessibilityElement(true)
        setAccessibilityLabel(tr("배터리 \(battery.percent)%", "Battery \(battery.percent)%"))
        arrange()
    }

    // 오른쪽 끝과 세로 가운데를 정해 주면 거기에 맞춘다
    func place(right: CGFloat, middle: CGFloat) {
        frame = NSRect(x: right - 80, y: middle - 13, width: 80, height: 26)
        arrange()
    }

    private func arrange() {
        let left = glyph.isHidden ? bounds.width : bounds.width - BatteryGlyph.size.width
        glyph.setFrameOrigin(NSPoint(x: bounds.width - BatteryGlyph.size.width, y: bounds.midY - BatteryGlyph.size.height / 2))
        // 글자 칸에는 양옆에 2pt씩 빈틈이 있어서, 보이는 간격은 5pt가 된다
        center(text, x: 0, width: left - (glyph.isHidden ? -2 : 3), at: bounds.midY)
    }
}

// 고른 탭 뒤에서 미끄러지는 알약
final class CapsuleView: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        Style.white(0.15).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}
