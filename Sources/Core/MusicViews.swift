import AppKit

// MARK: - 음악 화면 부품

// 얇은 막대. 마우스를 올리면 도톰해지고 끌어서 조절할 수 있다.
final class Scrubber: FlippedView {
    var value: CGFloat = 0 { didSet { if value != oldValue { needsDisplay = true } } }
    var color = Style.white(0.9) { didSet { needsDisplay = true } }
    var onDrag: ((CGFloat) -> Void)?
    var onRelease: ((CGFloat) -> Void)?
    private(set) var isDragging = false { didSet { swell() } }
    private var isHovered = false { didSet { swell() } }
    private var thickness: CGFloat = 5
    private var animation: Timer?

    // 굵기가 부드럽게 바뀐다
    private func swell() {
        guard animation == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(step), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    @objc private func step() {
        let target: CGFloat = isDragging ? 11 : isHovered ? 8 : 5
        thickness += (target - thickness) * 0.28
        if abs(target - thickness) < 0.05 {
            thickness = target
            animation?.invalidate()
            animation = nil
        }
        needsDisplay = true
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func mouseDown(with event: NSEvent) {
        isDragging = true
        follow(event)
    }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func mouseUp(with event: NSEvent) {
        follow(event)
        isDragging = false
        onRelease?(value)
    }

    private func follow(_ event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        value = min(max(x / max(bounds.width, 1), 0), 1)
        onDrag?(value)
    }

    override func draw(_ dirtyRect: NSRect) {
        let height = thickness
        let track = NSRect(x: 0, y: (bounds.height - height) / 2, width: bounds.width, height: height)
        let shape = NSBezierPath(roundedRect: track, xRadius: height / 2, yRadius: height / 2)
        Style.white(0.18).setFill()
        shape.fill()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: track.minY, width: bounds.width * value, height: height)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

// 음악에 맞춰 움직이는 것처럼 보이는 막대들
final class WaveView: FlippedView {
    var color: NSColor = .white { didSet { needsDisplay = true } }
    var isMoving = false { didSet { if isMoving != oldValue { updateTimer() } } }
    var style: Int?                 // 없으면 설정에서 고른 모양
    private var levels: [CGFloat] = [0.2, 0.2, 0.2, 0.2, 0.2]
    private var clock: CGFloat = 0
    private var animation: Timer?

    private func updateTimer() {
        guard animation == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, target: self, selector: #selector(step), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        animation = timer
    }

    @objc private func step() {
        // 화면에 보이지 않으면 쉰다. 다시 보일 때 새로 고치면서 켜진다.
        if let window = window, !window.isVisible || isHiddenOrHasHiddenAncestor {
            isMoving = false
            animation?.invalidate()
            animation = nil
            return
        }
        clock += 1.0 / 30.0
        for i in levels.indices {
            let n = CGFloat(i)
            let first: CGFloat = clock * (7.1 + n * 1.3) + n * 2.1
            let second: CGFloat = clock * (11.3 - n * 0.9) + n
            let wave: CGFloat = (sin(first) + sin(second)) * 0.5
            let target = isMoving ? 0.58 + wave * 0.42 : 0.18
            levels[i] += (target - levels[i]) * 0.35
        }
        if !isHiddenOrHasHiddenAncestor { needsDisplay = true }
        if !isMoving && levels.allSatisfy({ abs($0 - 0.18) < 0.01 }) {
            animation?.invalidate()
            animation = nil
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let gap: CGFloat = 2
        let width = (bounds.width - gap * CGFloat(levels.count - 1)) / CGFloat(levels.count)
        color.setFill()
        switch style ?? Prefs[.waveStyle] {
        case 1:         // 위아래로 통통 튀는 점
            for (i, level) in levels.enumerated() {
                let y = (bounds.height - width) * (1 - min(level * 1.1, 1))
                NSBezierPath(ovalIn: NSRect(x: CGFloat(i) * (width + gap), y: y, width: width, height: width)).fill()
            }
        case 2:         // 부드럽게 이어진 물결
            let step = bounds.width / CGFloat(levels.count - 1)
            func point(_ i: Int) -> NSPoint {
                let swing = (levels[i] - 0.18) * (i % 2 == 0 ? 1 : -1) * 0.55
                return NSPoint(x: CGFloat(i) * step, y: bounds.midY + swing * bounds.height)
            }
            let line = NSBezierPath()
            line.move(to: point(0))
            for i in 1..<levels.count {
                let from = point(i - 1)
                let to = point(i)
                line.curve(to: to, controlPoint1: NSPoint(x: from.x + step / 2, y: from.y),
                           controlPoint2: NSPoint(x: to.x - step / 2, y: to.y))
            }
            line.lineWidth = 2.2
            line.lineCapStyle = .round
            color.setStroke()
            line.stroke()
        default:        // 막대
            for (i, level) in levels.enumerated() {
                let height = max(bounds.height * level, width)
                let bar = NSRect(x: CGFloat(i) * (width + gap), y: (bounds.height - height) / 2, width: width, height: height)
                NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
            }
        }
    }
}

// 앨범 사진
final class ArtView: Clickable {
    var image: NSImage? {
        didSet {
            note.isHidden = image != nil
            needsDisplay = true
        }
    }
    private let note: NSImageView

    init(frame: NSRect, radius corner: CGFloat, noteSize: CGFloat) {
        note = makeIcon("music.note", noteSize, Style.white(0.35), frame: NSRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        radius = corner
        note.autoresizingMask = [.width, .height]
        addSubview(note)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        if let image = image {
            image.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        } else {
            Style.white(0.10).setFill()
            shape.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}
