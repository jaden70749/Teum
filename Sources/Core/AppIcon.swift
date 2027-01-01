import AppKit

// 앱 아이콘. 빌드할 때 icns로 만들고, 설정 창에서도 그린다.
@MainActor
enum AppIcon {
    // 틈에서 새어 나오는 빛의 색
    static let light = [NSColor(srgbRed: 1, green: 0.77, blue: 0.36, alpha: 1), NSColor(srgbRed: 1, green: 0.42, blue: 0.49, alpha: 1),
                        NSColor(srgbRed: 0.55, green: 0.42, blue: 1, alpha: 1), NSColor(srgbRed: 0.24, green: 0.66, blue: 1, alpha: 1)]

    static func png(pixels: Int) -> Data? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let scale = NSAffineTransform()
        scale.scaleX(by: CGFloat(pixels) / 1024, yBy: CGFloat(pixels) / 1024)
        scale.concat()
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])
    }

    // 1024 x 1024 크기를 기준으로 그린다. 왼쪽 아래가 (0, 0)이다.
    // 어두운 두 판 사이의 틈으로 빛이 새어 나오는 모양.
    static func draw() {
        func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
        }
        let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
        NSGraphicsContext.saveGraphicsState()
        plate.addClip()
        // 틈 뒤의 빛
        NSGradient(colors: light)?.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: -90)
        // 두 판. 위는 좁고 아래는 넓어서 문이 살짝 열린 것처럼 보인다.
        func panel(_ points: [NSPoint], _ start: NSColor, _ end: NSColor, angle: CGFloat) {
            let shape = NSBezierPath()
            shape.move(to: points[0])
            points.dropFirst().forEach { shape.line(to: $0) }
            shape.close()
            NSGradient(starting: start, ending: end)?.draw(in: shape, angle: angle)
        }
        panel([NSPoint(x: 90, y: 934), NSPoint(x: 520, y: 934), NSPoint(x: 424, y: 90), NSPoint(x: 90, y: 90)],
              color(0.17, 0.18, 0.24), color(0.07, 0.07, 0.11), angle: -60)
        panel([NSPoint(x: 600, y: 934), NSPoint(x: 934, y: 934), NSPoint(x: 934, y: 90), NSPoint(x: 504, y: 90)],
              color(0.07, 0.07, 0.11), color(0.17, 0.18, 0.24), angle: -60)
        NSGraphicsContext.restoreGraphicsState()
        // 가장자리의 얇은 빛
        let edge = NSBezierPath(roundedRect: NSRect(x: 103, y: 103, width: 818, height: 818), xRadius: 183, yRadius: 183)
        edge.lineWidth = 6
        color(1, 1, 1, 0.14).setStroke()
        edge.stroke()
    }
}
