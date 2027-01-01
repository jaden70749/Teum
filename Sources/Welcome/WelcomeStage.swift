import AppKit
import QuartzCore

// MARK: - 환영 화면의 무대
// 화면 가운데에 빛나는 틈이 그어지고, 그 틈이 벌어지며 창이 열린다.
// 끝나면 다시 틈으로 닫혀서 노치 안으로 날아 들어간다.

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

// 아이콘과 같은 색의 빛 한 줄기
final class SlitView: NSView {
    private let gradient = CAGradientLayer()

    init(frame: NSRect, blur: CGFloat = 22) {
        super.init(frame: frame)
        gradient.colors = AppIcon.light.map { $0.cgColor }
        gradient.cornerRadius = frame.width / 2
        wantsLayer = true
        // 은은하게 번지는 빛
        let glow = NSShadow()
        glow.shadowColor = NSColor(srgbRed: 0.95, green: 0.42, blue: 0.62, alpha: 0.9)
        glow.shadowBlurRadius = blur
        shadow = glow
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func makeBackingLayer() -> CALayer { gradient }
}

final class WelcomeStage: NSView {
    static let cardSize = NSSize(width: 640, height: 460)
    private static let slit: CGFloat = 5

    let card = FlippedView(frame: NSRect(origin: .zero, size: cardSize))
    private let shade = NSView()
    private let lights = NSView()
    private let rim = CAGradientLayer()             // 창 둘레의 빛. 접혀 있을 때는 틈 그 자체다.
    private let beam = CAGradientLayer()            // 창에서 노치로 올라가는 빛
    private let rings = [CAShapeLayer(), CAShapeLayer()]
    private let mask = CALayer()
    var notchSize = NSSize(width: 200, height: 32) { didSet { place() } }

    private var isReduced: Bool { Animate.isReduced }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for view in [shade, lights, card] {
            view.wantsLayer = true
            addSubview(view)
        }
        shade.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.5).cgColor
        card.layer?.backgroundColor = NSColor(srgbRed: 0.052, green: 0.052, blue: 0.066, alpha: 1).cgColor
        mask.backgroundColor = NSColor.black.cgColor
        card.layer?.mask = mask

        for layer in [rim, beam] {
            layer.colors = AppIcon.light.map { $0.cgColor }
            layer.shadowColor = NSColor(srgbRed: 0.9, green: 0.4, blue: 0.68, alpha: 1).cgColor
            layer.shadowOffset = .zero
        }
        rim.shadowRadius = 34
        rim.shadowOpacity = 0.55
        beam.shadowRadius = 12
        beam.shadowOpacity = 0.9
        beam.opacity = 0
        for ring in rings {
            ring.fillColor = nil
            ring.strokeColor = NSColor(srgbRed: 1, green: 0.5, blue: 0.56, alpha: 1).cgColor
            ring.lineWidth = 2.5
            ring.opacity = 0
            lights.layer?.addSublayer(ring)
        }
        lights.layer?.addSublayer(beam)
        lights.layer?.addSublayer(rim)
        place()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        place()
    }

    // 펼친 노치에 가리지 않게 그 아래에 놓는다
    private func place() {
        let size = Self.cardSize
        let top = notchSize.height + Style.pageHeight + 52
        let free = max(bounds.height - top - size.height, 0)
        let origin = NSPoint(x: ((bounds.width - size.width) / 2).rounded(), y: (free * 0.58).rounded())
        shade.frame = bounds
        lights.frame = bounds
        card.frame = NSRect(origin: origin, size: size)
        quietly {
            rim.bounds = CGRect(x: 0, y: 0, width: size.width + 3, height: size.height + 3)
            rim.position = CGPoint(x: card.frame.midX, y: card.frame.midY)
            rim.cornerRadius = 29.5
            mask.bounds = CGRect(origin: .zero, size: size)
            mask.position = CGPoint(x: size.width / 2, y: size.height / 2)
            mask.cornerRadius = 28
            let bottom = bounds.height - notchSize.height
            let gap = max(bottom - card.frame.maxY, 0)
            beam.bounds = CGRect(x: 0, y: 0, width: 3, height: gap)
            beam.anchorPoint = CGPoint(x: 0.5, y: 0)
            beam.position = CGPoint(x: bounds.midX, y: card.frame.maxY)
            beam.cornerRadius = 1.5
        }
    }

    private func quietly(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    // MARK: 움직임 만들기

    private func add(_ layer: CALayer?, _ key: String, from: Any, to: Any, after delay: Double, for duration: Double,
                     _ timing: CAMediaTimingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1), stays: Bool = false) {
        guard let layer = layer else { return }
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        run(animation, on: layer, named: key + (stays ? ".out" : ".in"), after: delay, for: duration, timing, stays: stays)
    }

    private func run(_ animation: CAAnimation, on layer: CALayer, named name: String, after delay: Double, for duration: Double,
                     _ timing: CAMediaTimingFunction?, stays: Bool) {
        animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        animation.duration = duration
        animation.timingFunction = timing
        animation.fillMode = stays ? .both : .backwards
        animation.isRemovedOnCompletion = !stays
        layer.add(animation, forKey: name)
    }

    // 살짝 지나쳤다가 돌아오는 벌어짐
    private func open(_ layer: CALayer, _ key: String, from: CGFloat, to: CGFloat, after delay: Double) {
        let spring = CASpringAnimation(keyPath: key)
        spring.fromValue = from
        spring.toValue = to
        spring.stiffness = 130
        spring.damping = 19
        run(spring, on: layer, named: key + ".in", after: delay, for: spring.settlingDuration, nil, stays: false)
    }

    // 틈이 그어지고 벌어진다. 내용이 나타나도 되는 때까지의 초를 돌려준다.
    func openUp() -> Double {
        add(shade.layer, "opacity", from: 0, to: 1, after: 0, for: 0.6)
        guard !isReduced else {
            add(card.layer, "opacity", from: 0, to: 1, after: 0, for: 0.4)
            add(rim, "opacity", from: 0, to: 1, after: 0, for: 0.4)
            return 0.2
        }
        let size = Self.cardSize
        let line = size.height * 0.62
        let split = 0.95                    // 틈이 벌어지기 시작하는 때
        for (layer, extra) in [(rim as CALayer, CGFloat(3)), (mask, CGFloat(0))] {
            // 가운데에서 위아래로 그어진 다음 창 높이까지 늘어난다
            let height = CAKeyframeAnimation(keyPath: "bounds.size.height")
            height.values = [0, line, line, size.height + extra]
            height.keyTimes = [0, 0.38, 0.6, 1]
            height.timingFunctions = [CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1), CAMediaTimingFunction(name: .linear),
                                      CAMediaTimingFunction(controlPoints: 0.3, 0.9, 0.3, 1)]
            run(height, on: layer, named: "height.in", after: 0.15, for: 1.35, nil, stays: false)
            open(layer, "bounds.size.width", from: Self.slit - (extra == 0 ? Self.slit : 0), to: size.width + extra, after: split)
            add(layer, "cornerRadius", from: Self.slit / 2, to: layer.cornerRadius, after: split, for: 0.35)
        }
        add(rim, "opacity", from: 0, to: 1, after: 0.1, for: 0.1)
        add(rim, "shadowOpacity", from: 1, to: rim.shadowOpacity, after: split, for: 1.1)
        return split + 0.3
    }

    // 창이 틈으로 닫히고, 그 빛이 노치로 날아간다. 도착할 때까지의 초를 돌려준다.
    func closeUp() -> Double {
        showWay(false)
        guard !isReduced else {
            for layer in [shade.layer, card.layer, rim] { add(layer, "opacity", from: 1, to: 0, after: 0, for: 0.3, stays: true) }
            return 0.3
        }
        let size = Self.cardSize
        let ease = CAMediaTimingFunction(controlPoints: 0.6, 0, 0.25, 1)
        for (layer, extra) in [(rim as CALayer, CGFloat(3)), (mask, CGFloat(0))] {
            add(layer, "bounds.size.width", from: size.width + extra, to: extra == 0 ? 0 : Self.slit, after: 0.12, for: 0.42, ease, stays: true)
            add(layer, "cornerRadius", from: layer.cornerRadius, to: Self.slit / 2, after: 0.3, for: 0.24, ease, stays: true)
        }
        for (layer, extra) in [(rim as CALayer, CGFloat(3)), (mask, CGFloat(0))] {
            let height = CAKeyframeAnimation(keyPath: "bounds.size.height")
            height.values = [size.height + extra, size.height * 0.55, 170, 130, 60]
            height.keyTimes = [0, 0.4, 0.6, 0.85, 1]
            run(height, on: layer, named: "height.out", after: 0.12, for: 1.12, nil, stays: true)
        }
        add(rim, "shadowOpacity", from: rim.shadowOpacity, to: 1, after: 0.2, for: 0.3, stays: true)
        add(rim, "shadowRadius", from: rim.shadowRadius, to: 20, after: 0.3, for: 0.3, stays: true)
        // 살짝 내려앉았다가 쏘아 올라간다
        let flight = CAKeyframeAnimation(keyPath: "position.y")
        let start = rim.position.y
        flight.values = [start, start - 26, bounds.height - notchSize.height + 30]
        flight.keyTimes = [0, 0.34, 1]
        flight.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(controlPoints: 0.6, 0, 0.85, 0.7)]
        run(flight, on: rim, named: "flight", after: 0.54, for: 0.7, nil, stays: true)
        add(rim, "opacity", from: 1, to: 0, after: 1.24, for: 0.05, stays: true)
        // 빛이 노치에 들어간 뒤에 화면이 밝아진다
        add(shade.layer, "opacity", from: 1, to: 0, after: 1.35, for: 0.6, stays: true)
        return 1.2
    }

    // 빛이 노치에 닿으면 둘레로 한 번 퍼진다
    func splash() {
        guard !isReduced else { return }
        for (index, ring) in rings.enumerated() { ripple(ring, after: Double(index) * 0.12, for: 0.75, reach: 26, repeats: false) }
    }

    // 창에서 노치로 올라가는 빛과 노치 둘레의 물결. 어디를 눌러야 하는지 가리킨다.
    func showWay(_ isOn: Bool) {
        guard isOn else {
            guard beam.opacity > 0 else { return }
            quietly { beam.opacity = 0 }
            add(beam, "opacity", from: 1, to: 0, after: 0, for: 0.25)
            beam.removeAnimation(forKey: "flow")
            rings.forEach { $0.removeAnimation(forKey: "ripple") }
            return
        }
        quietly { beam.opacity = 1 }
        add(beam, "bounds.size.height", from: 0, to: beam.bounds.height, after: 0.15, for: 0.55)
        guard !isReduced else { return }
        let flow = CABasicAnimation(keyPath: "locations")
        flow.fromValue = [-1.0, -0.66, -0.33, 0.0]
        flow.toValue = [1.0, 1.33, 1.66, 2.0]
        flow.duration = 1.5
        flow.repeatCount = .infinity
        flow.autoreverses = true
        beam.add(flow, forKey: "flow")
        for (index, ring) in rings.enumerated() { ripple(ring, after: 0.6 + Double(index) * 0.8, for: 1.6, reach: 20, repeats: true) }
    }

    private func outline(_ grow: CGFloat) -> CGPath {
        let box = CGRect(x: bounds.midX - notchSize.width / 2, y: bounds.height - notchSize.height,
                         width: notchSize.width, height: notchSize.height + 60).insetBy(dx: -grow, dy: -grow)
        let corner = 12 + grow
        return CGPath(roundedRect: box, cornerWidth: corner, cornerHeight: corner, transform: nil)
    }

    private func ripple(_ ring: CAShapeLayer, after delay: Double, for duration: Double, reach: CGFloat, repeats: Bool) {
        let grow = CABasicAnimation(keyPath: "path")
        grow.fromValue = outline(1)
        grow.toValue = outline(reach)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 0]
        fade.keyTimes = [0, 0.18, 1]
        let both = CAAnimationGroup()
        both.animations = [grow, fade]
        both.repeatCount = repeats ? .infinity : 1
        run(both, on: ring, named: "ripple", after: delay, for: duration, CAMediaTimingFunction(name: .easeOut), stays: false)
    }
}
