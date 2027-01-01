import AppKit

// MARK: - 환영 화면 부품

// 노치 뒤의 화면 전체를 덮는 창. 바탕화면이 뿌옇게 비친다.
final class WelcomeWindow: NSWindow {
    var onKey: ((UInt16) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    // 메뉴 막대 아래로 밀려 내려가지 않고 화면 전체를 쓴다
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func keyDown(with event: NSEvent) {
        if onKey?(event.keyCode) != true { super.keyDown(with: event) }
    }
}

// 하얀 알약 버튼과 글자만 있는 버튼
final class WelcomeButton: Clickable {
    private let isMain: Bool

    init(title: String, isMain: Bool, action: @escaping () -> Void) {
        self.isMain = isMain
        let label = makeLabel(title, 14, isMain ? .semibold : .medium, isMain ? .black : Style.white(0.75), frame: .zero, align: .center)
        let width = ceil(label.intrinsicContentSize.width) + (isMain ? 56 : 28)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: isMain ? 36 : 30))
        label.frame = NSRect(x: 2, y: (bounds.height - 20) / 2, width: width - 4, height: 20)
        addSubview(label)
        onClick = action
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        if isMain {
            NSColor.white.withAlphaComponent(isHovered ? 0.84 : 1).setFill()
        } else {
            guard isHovered else { return }
            Style.white(0.12).setFill()
        }
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}

// 홈의 네 칸 중 몇 칸을 썼는지
final class SlotMeter: FlippedView {
    var used = 0 { didSet { if used != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        let count = CGFloat(WidgetKind.slotCount)
        let gap: CGFloat = 5
        let width = (bounds.width - gap * (count - 1)) / count
        for index in 0..<WidgetKind.slotCount {
            Style.white(index < used ? 0.95 : 0.22).setFill()
            let box = NSRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: bounds.height)
            NSBezierPath(roundedRect: box, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        }
    }
}
