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
            case "welcome": await tour(app)
            case "check": await check(app)
            case "timer": app.notches.first?.openTimer()
            case "tab": if let tab = NotchTab(rawValue: Int(parts.last ?? "") ?? 0) { app.notches.first?.show(tab) }
            case "settings": app.settings.show(section: .init(rawValue: Int(parts.last ?? "") ?? 0))
            default: break
            }
        }
    }

    // 처음 안내를 저절로 넘기며 보여 준다
    private static func tour(_ app: AppDelegate) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        // 나중에 영상에서 그 순간을 찾을 수 있게 시각을 남긴다
        func mark(_ name: String) { FileHandle.standardError.write(Data("\(name) \(Date().timeIntervalSince1970)\n".utf8)) }
        func pick(_ kind: WidgetKind) {
            _ = Prefs.toggleWidget(kind)
            app.settings.onChange?()
        }
        mark("hello")
        app.showWelcome()
        guard let guide = app.welcome else { return }
        await wait(5)
        mark("notch")
        guide.next()
        await wait(4)
        mark("open")
        app.guideNotch?.open()
        await wait(3)
        mark("widgets")
        guide.next()
        await wait(3)
        mark("timer")
        pick(.timer)
        await wait(3)
        mark("look")
        guide.next()
        await wait(3)
        mark("blue")
        Prefs.accentIndex = 4
        app.settings.onChange?()
        app.guideNotch?.show(.timer)
        guide.refresh()
        await wait(3)
        mark("calendar")
        Prefs[.calendarStyle] = 1
        app.settings.onChange?()
        app.guideNotch?.show(.home)
        guide.refresh()
        await wait(3)
        mark("extras")
        guide.next()
        await wait(3)
        mark("done")
        guide.next()
        await wait(3)
        mark("end")
        guide.next()
    }

    static func press(_ window: NSWindow, at point: NSPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                              windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                NSApplication.shared.postEvent(event, atStart: false)
            }
        }
    }

    // 처음 안내의 버튼을 하나씩 눌러 보고, 기대한 대로 바뀌었는지 적는다
    private static func check(_ app: AppDelegate) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        func expect(_ name: String, _ isRight: Bool) { FileHandle.standardError.write(Data("\(isRight ? "PASS" : "FAIL") \(name)\n".utf8)) }
        func press(_ x: CGFloat, _ y: CGFloat) async {
            app.welcome?.press(x, y)
            await wait(0.9)
        }
        let isOpen = { app.guideNotch?.isOpen == true }
        let next: (CGFloat, CGFloat) = (560, 405)
        app.showWelcome()
        await wait(2.5)
        expect("starts at hello", app.welcome?.step == .hello)
        await press(app.welcome.map { _ in Prefs.isKorean ? 465 : 455 } ?? 0, 405)
        expect("switches to English", !Prefs.isKorean)
        await press(440, 405)
        expect("switches back to Korean", Prefs.isKorean)
        expect("settings window stays hidden", app.settings.window?.isVisible != true)
        await press(next.0, next.1)
        expect("goes to notch", app.welcome?.step == .notch)
        if let panel = app.guideNotch?.panel { Self.press(panel, at: NSPoint(x: panel.frame.width / 2, y: panel.frame.height - 12)) }
        await wait(1.2)
        expect("clicking the notch opens it", isOpen())
        await press(next.0, next.1)
        expect("goes to widgets, notch stays open", app.welcome?.step == .widgets && isOpen())
        await press(392, 160)
        expect("adds the timer", Prefs.visibleWidgets.contains(.timer) && isOpen())
        await press(80, 290)
        expect("refuses a fifth slot", !Prefs.visibleWidgets.contains(.awake))
        await press(290, 160)
        expect("removes the calendar", !Prefs.visibleWidgets.contains(.calendar))
        await press(80, 290)
        expect("adds Keep Awake", Prefs.visibleWidgets.contains(.awake))
        await press(next.0, next.1)
        expect("goes to look", app.welcome?.step == .look && isOpen())
        await press(357, 135)
        expect("picks blue", Prefs.accentIndex == 4 && isOpen())
        await press(490, 220)
        expect("picks the plain calendar", Prefs[.calendarStyle] == 1)
        await press(330, 332)
        await wait(1)
        expect("picks bouncy and replays", Prefs.motion != .standard || isOpen())
        await press(465, 405)
        expect("goes back", app.welcome?.step == .widgets)
        await press(next.0, next.1)
        await press(next.0, next.1)
        expect("goes to extras, notch closes", app.welcome?.step == .extras && !isOpen())
        await press(563, 300)
        expect("turns off clipboard history", !Prefs[.clipboard])
        await press(next.0, next.1)
        expect("goes to done", app.welcome?.step == .done)
        await press(530, 405)
        await wait(2.5)
        expect("finishes", app.welcome == nil && Prefs.store.bool(forKey: "welcomed"))
        app.showWelcome()
        await wait(2.5)
        await press(608, 32)
        await wait(2)
        expect("can be shown again and skipped", app.welcome == nil)
        NSApplication.shared.terminate(nil)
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
