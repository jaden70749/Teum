import AppKit

// MARK: - 설정 창 부품

// 스위치나 버튼이 눌렸을 때 실행할 일을 담아 두는 상자
@MainActor
final class ActionBox: NSObject {
    private let run: @MainActor () -> Void
    init(_ run: @escaping @MainActor () -> Void) { self.run = run }
    @objc func fire() { run() }
}

// 색이 있는 둥근 네모 안의 하얀 아이콘
final class IconChip: FlippedView {
    private let color: NSColor

    init(frame: NSRect, symbol: String, color: NSColor) {
        self.color = color
        super.init(frame: frame)
        addSubview(makeIcon(symbol, frame.width * 0.52, .white, frame: bounds))
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        let corner = bounds.width * 0.26
        NSBezierPath(roundedRect: bounds, xRadius: corner, yRadius: corner).fill()
    }
}

// 왼쪽 목록의 한 줄
final class SidebarItem: Clickable {
    private let label: NSTextField

    init(frame: NSRect, symbol: String, color: NSColor, title: String, action: @escaping () -> Void) {
        label = makeLabel(title, 13, .regular, .labelColor, frame: NSRect(x: 36, y: 6, width: frame.width - 44, height: 18))
        super.init(frame: frame)
        bounces = false
        onClick = action
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        addSubview(IconChip(frame: NSRect(x: 8, y: 5, width: 20, height: 20), symbol: symbol, color: color))
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    func setSelected(_ selected: Bool) {
        isOn = selected
        label.textColor = selected ? .white : .labelColor
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isOn || isHovered else { return }
        (isOn ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.06)).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
    }
}

// 강조 색을 고르는 동그라미
final class ColorDot: Clickable {
    var color = NSColor.systemOrange

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4)).fill()
        guard isOn else { return }
        let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
        ring.lineWidth = 2
        color.setStroke()
        ring.stroke()
    }
}

// 설정 여러 줄을 묶는 둥근 상자
final class SettingsGroup: FlippedView {
    struct Row {
        let title: String
        var note: String?
        let control: NSView
        var height: CGFloat { note == nil ? 42 : 56 }
    }

    private var lines: [CGFloat] = []

    init(x: CGFloat, y: CGFloat, width: CGFloat, rows: [Row]) {
        super.init(frame: NSRect(x: x, y: y, width: width, height: rows.reduce(0) { $0 + $1.height }))
        var top: CGFloat = 0
        for (index, row) in rows.enumerated() {
            if index > 0 { lines.append(top) }
            let control = row.control
            control.setFrameOrigin(NSPoint(x: width - control.frame.width - 14,
                                           y: top + (row.height - control.frame.height) / 2))
            let textWidth = control.frame.minX - 24
            addSubview(makeLabel(row.title, 13, .regular, .labelColor,
                                 frame: NSRect(x: 12, y: top + (row.note == nil ? 12 : 10), width: textWidth, height: 18)))
            if let note = row.note {
                addSubview(makeLabel(note, 11, .regular, .secondaryLabelColor,
                                     frame: NSRect(x: 12, y: top + 29, width: textWidth, height: 16)))
            }
            addSubview(control)
            top += row.height
        }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        NSColor.labelColor.withAlphaComponent(0.04).setFill()
        box.fill()
        NSColor.separatorColor.setStroke()
        box.lineWidth = 1
        box.stroke()
        NSColor.separatorColor.setFill()
        for y in lines { NSBezierPath(rect: NSRect(x: 12, y: y, width: bounds.width - 24, height: 1)).fill() }
    }
}

// MARK: - 꾸미기 부품

// 모양을 고르는 칸. 진짜 모습을 보여 주고, 고르면 파란 테두리가 생긴다.
final class LookCell: Clickable {
    private let ring = RingBorder()
    private let pictureHeight: CGFloat
    private let refreshPicture: () -> Void

    init(frame: NSRect, title: String, pictureHeight: CGFloat, picture: NSView, refresh: @escaping () -> Void = {},
         action: @escaping () -> Void) {
        self.pictureHeight = pictureHeight
        refreshPicture = refresh
        super.init(frame: frame)
        bounces = false
        onClick = action
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        ring.frame = NSRect(x: 0, y: 0, width: frame.width, height: pictureHeight)
        let label = makeLabel(title, 11, .medium, .labelColor,
                              frame: NSRect(x: -4, y: pictureHeight + 4, width: frame.width + 8, height: 15), align: .center)
        let views: [NSView] = [picture, ring, label]
        views.forEach { addSubview($0) }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    func refresh(isChosen: Bool) {
        isOn = isChosen
        refreshPicture()
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: bounds.width, height: pictureHeight), xRadius: 12, yRadius: 12).fill()
        ring.color = isOn ? .controlAccentColor : isHovered ? Style.white(0.35) : nil
    }
}

// 색 조합 하나를 보여 주는 동그라미
final class ThemeDot: Clickable {
    var theme = 0

    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSRect(x: bounds.midX - 14, y: 4, width: 28, height: 28)
        NSGradient(colors: Theme.colors(at: theme))?.draw(in: NSBezierPath(ovalIn: circle), angle: 45)
        NSColor.black.withAlphaComponent(0.12).setStroke()
        NSBezierPath(ovalIn: circle.insetBy(dx: 0.5, dy: 0.5)).stroke()
        guard isOn else { return }
        let ring = NSBezierPath(ovalIn: circle.insetBy(dx: -3, dy: -3))
        ring.lineWidth = 2.5
        NSColor.controlAccentColor.setStroke()
        ring.stroke()
    }
}

// 위젯 배경과 노치 테두리의 작은 견본
final class SampleView: FlippedView {
    enum Kind { case card(Int), edge(Int) }
    private let kind: Kind

    init(frame: NSRect, kind: Kind) {
        self.kind = kind
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        switch kind {
        case .card(let style):
            WidgetView.drawCard(in: bounds, radius: 9, style: style)
        case .edge(let style):
            let colors: [NSColor?] = [nil, Style.white(0.3), Style.accent, Theme.albumTint]
            let line = NSBezierPath()
            line.move(to: NSPoint(x: 0, y: 0))
            line.line(to: NSPoint(x: 0, y: bounds.height - 11))
            line.curve(to: NSPoint(x: 11, y: bounds.height), controlPoint1: NSPoint(x: 0, y: bounds.height - 5),
                       controlPoint2: NSPoint(x: 5, y: bounds.height))
            line.line(to: NSPoint(x: bounds.width - 11, y: bounds.height))
            line.curve(to: NSPoint(x: bounds.width, y: bounds.height - 11), controlPoint1: NSPoint(x: bounds.width - 5, y: bounds.height),
                       controlPoint2: NSPoint(x: bounds.width, y: bounds.height - 5))
            line.line(to: NSPoint(x: bounds.width, y: 0))
            Style.white(0.10).setFill()
            line.fill()
            line.lineWidth = 2
            if let color = colors[style] {
                color.setStroke()
                line.stroke()
            }
        }
    }
}

// 꾸미기 화면 맨 위의 커다란 HUD 미리보기
final class LevelPreview: FlippedView {
    private let display = LevelDisplay()

    override init(frame: NSRect) {
        super.init(frame: frame)
        display.views.forEach { addSubview($0) }
        display.icon.imageAlignment = .alignLeft
        display.icon.frame = NSRect(x: 24, y: bounds.midY - 10, width: 28, height: 20)
        display.show(NotchView.Level(symbol: "speaker.wave.2.fill", value: 0.7), animated: false)
        center(display.text, x: 54, width: 50, at: bounds.midY)
        display.bar.frame = NSRect(x: bounds.width - 254, y: bounds.midY - 10, width: 230, height: 20)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func refresh() {
        display.text.isHidden = !Prefs[.hudPercent]
        display.bar.needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 20, yRadius: 20).fill()
    }
}
