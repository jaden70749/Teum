#if DEMO
import AppKit

// README 그림을 찍을 때만 들어가는 코드. scripts/build.sh --demo로 만든 앱에서만 쓴다.
// 무엇을 보여 줄지는 TEUM_SCENE 환경 변수로 고른다.
@MainActor
enum Demo {
    static func start(_ app: AppDelegate) {
        let environment = ProcessInfo.processInfo.environment
        let scene = environment["TEUM_SCENE"] ?? ""
        let song = MediaSnapshot(title: "Afterglow", artist: "Teum Ensemble", duration: 214, position: 83, rate: 1, app: "Music", bundle: "com.apple.Music")
        app.music.pretend(song, cover(), NSColor(srgbRed: 1, green: 0.52, blue: 0.5, alpha: 1))
        // 클립보드와 메모, 보관함에도 볼 것을 넣어 둔다
        if environment["TEUM_FILL"] != nil {
            for text in ["#FF6B7D", "https://github.com/jaden70749/Teum", "Meet at 3 PM, second floor"] { app.clips.add(text) }
            app.shelfStore.add(["/System/Applications/Notes.app", "/System/Applications/Photos.app"].map { URL(fileURLWithPath: $0) })
        }
        let parts = scene.split(separator: ":").map(String.init)
        let delay = Double(environment["TEUM_DELAY"] ?? "") ?? 1.5
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            switch parts.first {
            case "notch": app.notches.first?.open()
            case "tour":
                // 탭을 차례로 돌고 나서 접는다
                app.notches.first?.open()
                for tab in [NotchTab.timer, .shelf, .clipboard, .home] {
                    try? await Task.sleep(nanoseconds: 1_900_000_000)
                    app.notches.first?.show(tab)
                }
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                app.closeAll()
            case "timer": app.notches.first?.openTimer()
            case "tab": if let tab = NotchTab(rawValue: Int(parts.last ?? "") ?? 0) { app.notches.first?.show(tab) }
            case "settings": app.settings.show(section: .init(rawValue: Int(parts.last ?? "") ?? 0))
            default: break
            }
        }
    }

    // 견본 앨범 표지
    private static func cover() -> NSImage {
        NSImage(size: NSSize(width: 400, height: 400), flipped: false) { area in
            let sky = [NSColor(srgbRed: 1, green: 0.78, blue: 0.42, alpha: 1), NSColor(srgbRed: 0.98, green: 0.4, blue: 0.5, alpha: 1),
                       NSColor(srgbRed: 0.34, green: 0.24, blue: 0.62, alpha: 1)]
            NSGradient(colors: sky)?.draw(in: area, angle: 90)
            NSColor(srgbRed: 1, green: 0.95, blue: 0.82, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 130, y: 120, width: 140, height: 140)).fill()
            NSColor(srgbRed: 0.2, green: 0.13, blue: 0.38, alpha: 1).setFill()
            NSBezierPath(rect: NSRect(x: 0, y: 0, width: 400, height: 150)).fill()
            return true
        }
    }
}
#endif
