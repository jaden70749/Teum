import AppKit

// README 그림의 배경을 만들어 바탕화면으로 쓴다: wallpaper <파일>
MainActor.assumeIsolated {
    let size = NSSize(width: 1920, height: 1200)
    let image = NSImage(size: size, flipped: false) { area in
        let sky = [NSColor(srgbRed: 0.36, green: 0.44, blue: 0.86, alpha: 1), NSColor(srgbRed: 0.66, green: 0.5, blue: 0.84, alpha: 1),
                   NSColor(srgbRed: 0.98, green: 0.68, blue: 0.62, alpha: 1)]
        NSGradient(colors: sky)?.draw(in: area, angle: -72)
        for (x, y, radius, alpha) in [(360.0, 260.0, 520.0, 0.16), (1500.0, 980.0, 620.0, 0.14), (1180.0, 140.0, 380.0, 0.12)] {
            let glow = NSGradient(starting: NSColor.white.withAlphaComponent(alpha * 2), ending: NSColor.white.withAlphaComponent(0))
            glow?.draw(in: NSBezierPath(ovalIn: NSRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), relativeCenterPosition: .zero)
        }
        return true
    }
    let file = URL(fileURLWithPath: CommandLine.arguments[1])
    let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
    try! bitmap.representation(using: .png, properties: [:])!.write(to: file)
    for screen in NSScreen.screens { try! NSWorkspace.shared.setDesktopImageURL(file, for: screen) }
    RunLoop.main.run(until: Date().addingTimeInterval(2))
}
