import AppKit
import QuartzCore

// MARK: - 환영 화면 부품

// 하얀 알약 버튼과 글자만 있는 버튼
final class WelcomeButton: Clickable {
    private let isMain: Bool
    private let label: NSTextField

    init(title: String, isMain: Bool, action: @escaping () -> Void) {
        self.isMain = isMain
        label = makeLabel(title, 14, .semibold, isMain ? .black : Style.white(0.62), frame: .zero, align: .center)
        let width = ceil(label.intrinsicContentSize.width) + (isMain ? 48 : 28)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 38))
        label.frame = NSRect(x: 2, y: 9, width: width - 4, height: 20)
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
            NSColor.white.withAlphaComponent(isHovered ? 0.86 : 1).setFill()
        } else {
            guard isHovered else { return }
            Style.white(0.08).setFill()
        }
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }
}

// 몇 번째 단계인지 보여 주는 가는 틈들. 지금 단계만 길고 빛난다.
final class WelcomeProgress: FlippedView {
    private var marks: [SlitView] = []
    private var plain: [CapsuleMark] = []

    init(count: Int) {
        super.init(frame: NSRect(x: 0, y: 0, width: CGFloat(count) * 12, height: 26))
        for index in 0..<count {
            let place = NSRect(x: CGFloat(index) * 12, y: 7, width: 3, height: 12)
            let mark = CapsuleMark(frame: place)
            let light = SlitView(frame: place.insetBy(dx: 0, dy: -6), blur: 6)
            light.alphaValue = 0
            plain.append(mark)
            marks.append(light)
            addSubview(mark)
            addSubview(light)
        }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func show(_ step: Int) {
        setAccessibilityLabel(tr("\(marks.count)단계 중 \(step + 1)단계", "Step \(step + 1) of \(marks.count)"))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            for (index, light) in marks.enumerated() {
                light.animator().alphaValue = index == step ? 1 : 0
                plain[index].animator().alphaValue = index < step ? 0.55 : index == step ? 0 : 0.2
            }
        }
    }
}

final class CapsuleMark: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.width / 2, yRadius: bounds.width / 2).fill()
    }
}

// 아이콘과 설명이 있는 한 줄. 해 보면 오른쪽에 체크가 생긴다.
final class WelcomeWay: FlippedView {
    private let check = makeIcon("checkmark.circle.fill", 17, .systemGreen, frame: .zero)

    init(frame: NSRect, symbol: String, title: String, detail: String) {
        super.init(frame: frame)
        addSubview(makeIcon(symbol, 18, Style.white(0.9), frame: NSRect(x: 16, y: 0, width: 32, height: frame.height)))
        addSubview(makeLabel(title, 14, .semibold, frame: NSRect(x: 62, y: 11, width: frame.width - 110, height: 19)))
        addSubview(makeLabel(detail, 12, .regular, Style.white(0.52), frame: NSRect(x: 62, y: 31, width: frame.width - 110, height: 17)))
        check.frame = NSRect(x: frame.width - 42, y: 0, width: 26, height: frame.height)
        check.isHidden = true
        addSubview(check)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func setDone() {
        guard check.isHidden else { return }
        check.isHidden = false
        Animate.pop(check, from: 0.3)
    }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(0.06).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill()
    }
}

// 마지막 화면의 도움말 한 칸
final class WelcomeTip: FlippedView {
    init(frame: NSRect, symbol: String, text: String) {
        super.init(frame: frame)
        let icon = makeIcon(symbol, 21, .white, frame: NSRect(x: 16, y: 16, width: 30, height: 28))
        icon.imageAlignment = .alignLeft
        addSubview(icon)
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = Style.font(13, .medium)
        label.textColor = Style.white(0.82)
        label.isSelectable = false
        label.frame = NSRect(x: 14, y: 54, width: frame.width - 26, height: frame.height - 64)
        addSubview(label)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(0.06).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 16, yRadius: 16).fill()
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
            (index < used ? NSColor.controlAccentColor : Style.white(0.13)).setFill()
            let box = NSRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: bounds.height)
            NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        }
    }
}
