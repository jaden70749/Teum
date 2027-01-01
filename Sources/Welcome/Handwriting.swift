import AppKit
import QuartzCore

// MARK: - 손글씨 인사
// 한 번에 이어 쓰는 필기체 hello. 선이 그어지는 만큼 글씨가 나타난다.

final class HandwritingView: NSView {
    static let size = NSSize(width: 500, height: 176)
    private let line = CAShapeLayer()
    private let ink = CAGradientLayer()

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        line.fillColor = nil
        line.strokeColor = NSColor.white.cgColor
        line.lineWidth = 10
        line.lineCap = .round
        line.lineJoin = .round
        line.frame = bounds
        // 잉크는 왼쪽에서 오른쪽으로 색이 바뀐다. 아이콘의 빛과 같은 색이다.
        ink.colors = [NSColor(srgbRed: 0.42, green: 0.78, blue: 1, alpha: 1), NSColor(srgbRed: 0.68, green: 0.58, blue: 1, alpha: 1),
                      NSColor(srgbRed: 1, green: 0.52, blue: 0.66, alpha: 1), NSColor(srgbRed: 1, green: 0.76, blue: 0.42, alpha: 1)].map { $0.cgColor }
        ink.startPoint = CGPoint(x: 0.06, y: 0.5)
        ink.endPoint = CGPoint(x: 0.94, y: 0.5)
        ink.frame = bounds
        ink.mask = line
        layer?.addSublayer(ink)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // delay초 뒤부터 써 내려간다. 없으면 다 쓴 모습을 바로 보여 준다.
    func write(after delay: Double?) {
        let box = Self.path.boundingBoxOfPath
        // 아래로 갈수록 커지는 좌표를 뒤집고, 살짝 기울여서 가운데에 놓는다
        let scale: CGFloat = 0.76
        var place = CGAffineTransform(a: scale, b: 0, c: scale * -0.12, d: -scale, tx: 0, ty: 0)
        let tilted = box.applying(place)
        place.tx = bounds.midX - tilted.midX
        place.ty = bounds.midY - tilted.midY
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        line.path = Self.path.copy(using: &place)
        line.opacity = 1
        line.removeAllAnimations()
        CATransaction.commit()
        guard let delay = delay, !Animate.isReduced else { return }
        let seconds = 2.8
        let draw = CABasicAnimation(keyPath: "strokeEnd")
        draw.fromValue = 0
        draw.toValue = 1
        // 처음에는 선 끝의 둥근 점도 보이지 않게 둔다
        let show = CABasicAnimation(keyPath: "opacity")
        show.fromValue = 0
        show.toValue = 1
        for (animation, duration) in [(draw, seconds), (show, 0.12)] {
            animation.beginTime = line.convertTime(CACurrentMediaTime(), from: nil) + delay
            animation.duration = duration
            animation.fillMode = .backwards
            animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.42, 0, 0.35, 1)
            line.add(animation, forKey: animation.keyPath)
        }
    }

    // 첫 점, 그다음부터는 곡선 하나에 숫자 여섯 개(조절점 둘과 끝점). 펜을 한 번도 떼지 않는다.
    private static let hello: [CGFloat] = [
        0, 186,
        44, 172, 98, 104, 112, 42,
        119, 10, 103, -6, 87, 12,
        66, 36, 56, 118, 48, 200,
        56, 152, 82, 112, 110, 112,
        136, 112, 128, 148, 124, 168,
        120, 188, 130, 200, 148, 200,
        182, 200, 226, 172, 226, 138,
        226, 118, 212, 108, 196, 112,
        174, 118, 164, 142, 168, 164,
        172, 188, 192, 200, 214, 200,
        262, 200, 306, 108, 316, 44,
        321, 10, 306, -6, 290, 10,
        268, 32, 258, 110, 262, 156,
        265, 186, 280, 200, 298, 200,
        346, 200, 392, 108, 402, 44,
        407, 10, 392, -6, 376, 10,
        354, 32, 344, 110, 348, 156,
        351, 186, 366, 200, 384, 200,
        420, 200, 444, 112, 490, 110,
        460, 108, 438, 134, 438, 160,
        438, 186, 456, 200, 478, 200,
        506, 200, 526, 178, 526, 150,
        526, 126, 510, 110, 490, 110,
        494, 146, 542, 150, 594, 112
    ]

    private static let path: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: hello[0], y: hello[1]))
        for index in stride(from: 2, to: hello.count - 5, by: 6) {
            path.addCurve(to: CGPoint(x: hello[index + 4], y: hello[index + 5]), control1: CGPoint(x: hello[index], y: hello[index + 1]),
                          control2: CGPoint(x: hello[index + 2], y: hello[index + 3]))
        }
        return path
    }()
}
