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
        if environment["TEUM_SILENT"] == nil { app.music.pretend(song, cover(), NSColor(srgbRed: 1, green: 0.52, blue: 0.5, alpha: 1)) }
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
            case "drag":
                app.shelfStore.onChange = { [weak app] in
                    FileHandle.standardError.write(Data("shelf \(app?.shelfStore.files.map { $0.lastPathComponent } ?? [])\n".utf8))
                    app?.refresh()
                }
            case "click":
                // 누를 때마다 무엇이 바뀌었는지 적는다
                if let picture = environment["TEUM_PICTURE"] { app.shelfStore.add([URL(fileURLWithPath: picture)]) }
                if let tab = NotchTab(rawValue: Int(parts.last ?? "") ?? 0) { app.notches.first?.show(tab) }
                var last = ""
                while true {
                    let state = "state files \(app.shelfStore.files.count) clips \(app.clips.clips.count) chosen \(app.notches.first?.demoChoice ?? -1) copied \(NSPasteboard.general.string(forType: .string)?.prefix(12) ?? "")"
                    if state != last { FileHandle.standardError.write(Data((state + "\n").utf8)) }
                    last = state
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
            case "replace":
                // 업데이트한 뒤에도 권한이 남는지 볼 때
                FileHandle.standardError.write(Data("trusted \(AXIsProcessTrusted())\n".utf8))
                if let archive = environment["TEUM_ARCHIVE"] { FileHandle.standardError.write(Data("replaced \(Updater.demoReplace(with: URL(fileURLWithPath: archive)))\n".utf8)) }
            case "gems":
                // 새로 생긴 작은 기능들을 차례로 보여 준다
                func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
                app.clips.add("12,500 * 3 + 800")
                app.notches.first?.flash("globe", "한")
                await wait(2)
                app.notches.first?.flash("capslock.fill", tr("켬", "On"))
                await wait(2)
                app.notches.first?.control(.next)
                await wait(2)
                if let shot = environment["TEUM_PICTURE"] { app.shelfStore.add([URL(fileURLWithPath: shot)]) }
                app.notches.first?.show(.clipboard)
                await wait(2.5)
                app.notches.first?.show(.shelf)
                await wait(2.5)
                app.timer.toggle()
                app.notches.first?.show(.timer)
                await wait(2.5)
                app.closeAll()
                app.settings.show(section: .tips)
            case "earbuds":
                var device = NotchView.Device(name: tr("민지의 AirPods Pro", "Mina's AirPods Pro"), symbol: "airpodspro", battery: nil)
                app.notches.first?.show(device, seconds: 4.5)
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                device.battery = 87
                app.notches.first?.show(device, seconds: 3.2)
            case "pick":
                if let tab = NotchTab(rawValue: Int(parts.last ?? "") ?? 0) { app.notches.first?.show(tab) }
                app.notches.first?.demoPick()
            case "timer": app.notches.first?.openTimer()
            case "tab": if let tab = NotchTab(rawValue: Int(parts.last ?? "") ?? 0) { app.notches.first?.show(tab) }
            case "settings": app.settings.show(section: .init(rawValue: Int(parts.last ?? "") ?? 0))
            default: break
            }
        }
    }

    // 처음 안내의 버튼을 차례로 누르며 보여 준다. 누른 시각과 자리를 적어 둔다.
    private static func tour(_ app: AppDelegate) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        func log(_ name: String, _ box: NSRect) {
            let numbers = [box.minX, box.minY, box.width, box.height].map { String(Int($0.rounded())) }.joined(separator: " ")
            FileHandle.standardError.write(Data("\(Date().timeIntervalSince1970) \(numbers) \(name)\n".utf8))
        }
        func press(_ name: String, _ seconds: Double) async {
            log(name, app.welcome?.place(of: name) ?? .zero)
            _ = app.welcome?.press(name)
            await wait(seconds)
        }
        log("start", .zero)
        app.showWelcome()
        await wait(6)
        let next = tr("다음", "Continue")
        await press(tr("시작하기", "Get Started"), 3.4)
        await press(WidgetKind.timer.name, 2.8)
        await press(next, 3)
        await press(Prefs.accentNames[4], 2.8)
        await press(Prefs.Look.calendarStyle.names[1], 2.8)
        await press(next, 3)
        await press(tr("완료", "Done"), 6)
    }

    private static var environmentIsSilent: Bool { ProcessInfo.processInfo.environment["TEUM_SILENT"] != nil }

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
        func press(_ name: String, at part: CGFloat = 0.5) async {
            if app.welcome?.press(name, at: part) != true { expect("finds \(name)", false) }
            await wait(0.9)
        }
        let isOpen = { app.guideNotch?.isOpen == true }
        let next = { tr("다음", "Continue") }
        let report = """
        {"SPBluetoothDataType": [{"device_connected": [
          {"Mina’s AirPods Pro": {"device_batteryLevelCase": "53%", "device_batteryLevelLeft": "100%", "device_batteryLevelRight": "87%"}},
          {"Speaker": {"device_batteryLevelMain": "64%"}}, {"Mouse": {"device_minorType": "Mouse"}}]}]}
        """
        let data = Data(report.utf8)
        expect("reads the lower earbud", Earbuds.battery(of: "Mina's AirPods Pro", in: data) == 87)
        expect("reads a single battery", Earbuds.battery(of: "Speaker", in: data) == 64)
        func answer(_ text: String) -> String? { if case .sum(let value) = ClipKind(text) { return value } else { return nil } }
        func color(_ text: String) -> String? { if case .color(_, let other) = ClipKind(text) { return other } else { return nil } }
        expect("does sums", answer("12,500 * 3 + 800") == "38,300" && answer("(1+2)×3") == "9" && answer("10 / 4") == "2.5" && answer("-3+5") == "2")
        expect("leaves dates, phones and nonsense alone", ["2027-01-01", "010-1234-5678", "1/2/2027", "1 / 0", "3 +", "((2)", "+821012345678", "1..2+3", "42", "C++"].allSatisfy { answer($0) == nil })
        expect("converts colors", color("#FF6B7D") == "rgb(255, 107, 125)" && color("#fff") == "rgb(255, 255, 255)" && color("rgb(255, 107, 125)") == "#FF6B7D" && color("#12") == nil && color("rgb(1,2,300)") == nil)
        if case .link(_, let name) = ClipKind("https://www.example.com/a") { expect("knows links", name == "example.com") } else { expect("knows links", false) }
        expect("finds meetings", Meeting.link(in: [nil, "Room 2", "Join: https://us02web.zoom.us/j/123?pwd=ab now"])?.absoluteString == "https://us02web.zoom.us/j/123?pwd=ab"
            && Meeting.link(in: ["<a href=\"https://meet.google.com/abc-defg-hij\">"]) != nil && Meeting.link(in: ["https://example.com"]) == nil)
        expect("warns about the battery once", AppDelegate.isWorthTelling(from: 21, to: 20, isPluggedIn: false) && !AppDelegate.isWorthTelling(from: 20, to: 19, isPluggedIn: false)
            && AppDelegate.isWorthTelling(from: 99, to: 100, isPluggedIn: true) && !AppDelegate.isWorthTelling(from: 100, to: 100, isPluggedIn: true))
        expect("names input languages", KeyboardWatcher.name(for: "ko") == "한" && KeyboardWatcher.name(for: "en-US") == "A" && KeyboardWatcher.name(for: "fr") == "FR")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("teum-text.png")
        let sheet = NSImage(size: NSSize(width: 900, height: 260), flipped: false) { area in
            NSColor.white.setFill()
            NSBezierPath(rect: area).fill()
            ("Hello Teum 2027\n안녕하세요 노치" as NSString).draw(in: area.insetBy(dx: 30, dy: 30), withAttributes: [.font: NSFont.systemFont(ofSize: 64), .foregroundColor: NSColor.black])
            return true
        }
        if let data = sheet.tiffRepresentation.flatMap({ NSBitmapImageRep(data: $0) })?.representation(using: .png, properties: [:]) { try? data.write(to: file) }
        let words = await PictureText.read(file) ?? ""
        expect("reads English in pictures", words.contains("Hello Teum 2027"))
        expect("reads Korean in pictures: \(words.replacingOccurrences(of: "\n", with: " / "))", words.contains("안녕하세요"))
        expect("plays only the chosen app", MusicApps.choice(source: .spotify, last: "com.apple.Music", hasSpotify: true) == .spotify
            && MusicApps.choice(source: .automatic, last: "com.spotify.client", hasSpotify: true) == .spotify
            && MusicApps.choice(source: .automatic, last: "com.google.Chrome", hasSpotify: true) == .youtubeMusic)
        func isRunning(_ bundle: String) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty }
        if environmentIsSilent {
            Prefs.source = .youtubeMusic
            app.music.send(.next)
            MusicApps.start()
            await wait(8)
            expect("YouTube Music opens the browser", isRunning("com.apple.Safari"))
            expect("and Apple Music stays closed", !isRunning("com.apple.Music"))
            Prefs.source = .appleMusic
            MusicApps.start()
            await wait(8)
            expect("Apple Music opens when chosen", isRunning("com.apple.Music"))
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").forEach { $0.forceTerminate() }
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").forEach { $0.forceTerminate() }
            Prefs.source = .automatic
            await wait(1)
        }
        let picks = app.notches.first?.demoPick()
        let volume = SystemVolume.read()
        SystemVolume.set(0.06)
        _ = app.demoKey(.soundDown)
        expect("the last press down is silent", SystemVolume.isMuted && (SystemVolume.read() ?? 1) < 0.001)
        _ = app.demoKey(.mute)
        expect("stays silent at zero", SystemVolume.isMuted)
        _ = app.demoKey(.soundUp)
        expect("sound comes back with the next press up", !SystemVolume.isMuted && (SystemVolume.read() ?? 0) > 0.03)
        if let volume = volume { SystemVolume.set(volume) }
        app.notches.first?.cancelChoice()
        expect("cancelling clears the choice", app.notches.first?.demoChoice == 0)
        expect("sends only the chosen file", picks?.files == ["Photos.app"])
        expect("joins the chosen clips in order", picks?.text == "#FF6B7D\nMeet at 3 PM, second floor")
        expect("knows when there is none", Earbuds.battery(of: "Mouse", in: data) == nil && Earbuds.battery(of: "Nobody", in: data) == nil)
        // 밝기·음량 키를 계속 가로채는지. 설정을 이것저것 건드린 뒤에도 그래야 한다.
        func hears(_ name: String) async {
            let before = app.demoKeys.received
            MediaKeys.pressMute()
            await wait(0.5)
            expect("keys after \(name): running \(app.demoKeys.isRunning), listening \(app.demoKeys.isListening)", app.demoKeys.received == before + 1)
        }
        func change(_ work: () -> Void) async {
            work()
            app.settings.onChange?()
            await wait(0.4)
        }
        FileHandle.standardError.write(Data("trusted: \(MediaKeys.askPermission(prompt: false))\n".utf8))
        if MediaKeys.askPermission(prompt: false) {
            await change { Prefs[.replaceHUD] = true }
            await hears("turning it on")
            await change { Prefs[.barStyle] = 2 }
            app.settings.onLevelPreview?()
            await hears("changing the bar style")
            await change { Prefs[.hudPercent].toggle() }
            await hears("toggling the percentage")
            await change { Prefs[.replaceHUD] = false }
            await change { Prefs[.replaceHUD] = true }
            await hears("turning it off and on")
            await change { Prefs[.hud] = false }
            await change { Prefs[.hud] = true }
            await hears("hiding and showing levels")
            for _ in 0..<5 { await change { Prefs[.replaceHUD].toggle() } }
            await change { Prefs[.replaceHUD] = true }
            await hears("toggling many times")
            app.demoKeys.breakTap()
            await wait(1)
            await hears("the system turned it off")
            app.changeLanguage()
            await wait(1)
            await hears("changing the language")
            await change { Prefs[.replaceHUD] = false }
            await change { Prefs[.barStyle] = 0 }
        }
        // 화면 안의 내용이 정말 가운데에 있는지
        func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? { view as? T ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first }
        func middle(of page: NSView, _ pieces: [NSView]) -> NSPoint {
            let box = pieces.filter { !$0.isHidden }.map { $0.convert($0.bounds, to: page) }.reduce(NSRect.null) { $0.union($1) }
            return NSPoint(x: box.midX - page.bounds.midX, y: box.midY - page.bounds.midY)
        }
        app.guideNotch?.show(.mirror)
        await wait(1.5)
        if let content = app.guideNotch?.notch.content, let mirror = find(MirrorPage.self, in: content), let timer = find(TimerPage.self, in: content) {
            let pieces = mirror.subviews.filter { !($0 is MirrorView) }
            let gap = middle(of: mirror, pieces)
            expect("mirror message is centered", abs(gap.x) < 1 && abs(gap.y) < 1 && pieces.allSatisfy { abs($0.frame.midX - mirror.bounds.midX) < 1 })
            expect("timer is centered", abs(middle(of: timer, timer.subviews.first?.subviews ?? []).x) < 1)
        } else { expect("finds the pages", false) }
        app.closeAll()
        await wait(1)
        app.showWelcome()
        await wait(4.5)
        expect("the notch grows and says hello", app.welcome?.step == .hello && isOpen() && (app.guideNotch?.notch.openSize.height ?? 0) > 280)
        await press("English")
        expect("switches to English, notch stays open", !Prefs.isKorean && isOpen())
        await press("한국어")
        if !Prefs.isKorean || !isOpen() { await wait(1.5) }        // 찍는 맥이 가끔 늦다
        expect("switches back to Korean: \(Prefs.isKorean), open \(isOpen())", Prefs.isKorean && isOpen())
        expect("settings window stays hidden", app.settings.window?.isVisible != true)
        await press(tr("시작하기", "Get Started"))
        await wait(1.5)
        expect("grows and shows the widgets", app.welcome?.step == .widgets && isOpen() && (app.guideNotch?.notch.openSize.height ?? 0) > 380)
        await press(WidgetKind.timer.name)
        expect("adds the timer", Prefs.visibleWidgets.contains(.timer) && isOpen())
        await press(WidgetKind.awake.name)
        expect("refuses a fifth slot", !Prefs.visibleWidgets.contains(.awake))
        await press(WidgetKind.calendar.name)
        expect("removes the calendar", !Prefs.visibleWidgets.contains(.calendar))
        await press(WidgetKind.awake.name)
        expect("adds Keep Awake", Prefs.visibleWidgets.contains(.awake))
        await press(next())
        expect("goes to look", app.welcome?.step == .look && isOpen())
        await press(Prefs.accentNames[4])
        expect("picks blue", Prefs.accentIndex == 4 && isOpen())
        await press(Prefs.Look.calendarStyle.names[1])
        expect("picks the plain calendar", Prefs[.calendarStyle] == 1)
        await press(tr("펼치는 느낌", "Motion"), at: 0.85)
        await wait(1)
        expect("picks bouncy and replays", Prefs.motion == .bouncy && isOpen())
        await press(tr("이전", "Back"))
        expect("goes back", app.welcome?.step == .widgets)
        await press(next())
        await press(next())
        expect("goes to extras", app.welcome?.step == .extras && isOpen())
        let levels = tr("맥의 밝기·음량 표시 대신하기", "Replace the brightness and volume display")
        await press(levels)
        expect("remembers a choice that needs permission", app.welcome?.wantsLevels == true && !Prefs[.replaceHUD])
        await press(levels)
        await press(tr("완료", "Done"))
        await wait(2.5)
        expect("finishes and closes the notch", app.welcome == nil && !isOpen() && Prefs.store.bool(forKey: "welcomed"))
        app.guideNotch?.open()
        await wait(1)
        expect("opens at normal size afterwards", (app.guideNotch?.notch.openSize.height ?? 999) < 260)
        app.closeAll()
        await wait(1)
        app.showWelcome()
        await wait(4.5)
        await press(tr("건너뛰기", "Skip"))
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
