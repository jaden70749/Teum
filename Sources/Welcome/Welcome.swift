import AppKit

// MARK: - 환영 화면
// 처음 켰을 때 노치를 직접 눌러 보고, 위젯과 색을 고르고, 권한을 켠다.
// 고르는 것은 화면 위의 진짜 노치에 바로 나타난다.

@MainActor
final class WelcomeController: NSObject {
    enum Step: Int, CaseIterable { case hello, notch, widgets, look, extras, done }

    private(set) var step = Step.hello
    // 고르는 동안 노치가 접히지 않게 잡아 둔다
    var holdsNotch: Bool { isRunning && [.notch, .widgets, .look].contains(step) }
    private(set) var isRunning = false

    private unowned let app: AppDelegate
    private let window: WelcomeWindow
    private let stage: WelcomeStage
    private var page = FlippedView()
    private let progress = WelcomeProgress(count: Step.allCases.count)
    private let footer = FlippedView()
    private var refreshers: [() -> Void] = []       // 바뀐 값을 화면에 다시 보여 주는 일들
    private var actions: [ActionBox] = []
    private var watcher: Timer?
    private var sawOpen = false
    private var onSeen: (() -> Void)?

    private static let edge: CGFloat = 44
    private var width: CGFloat { WelcomeStage.cardSize.width }
    private var notch: ScreenNotch? { app.guideNotch }

    init(app: AppDelegate) {
        self.app = app
        let place = (app.guideNotch?.info.screen ?? NSScreen.main)?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        window = WelcomeWindow(contentRect: place, styleMask: .borderless, backing: .buffered, defer: false)
        stage = WelcomeStage(frame: NSRect(origin: .zero, size: place.size))
        super.init()
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "Teum"
        window.contentView = stage
        window.onKey = { [weak self] key in
            guard let self = self, self.isRunning else { return false }
            if key == 36 || key == 76 { self.next() } else if key == 123 { self.back() } else { return false }
            return true
        }
        if let notch = notch { stage.notchSize = notch.info.size }
        footer.frame = NSRect(x: Self.edge, y: WelcomeStage.cardSize.height - 74, width: width - Self.edge * 2, height: 38)
    }

    // MARK: 시작과 끝

    func start() {
        isRunning = true
        app.closeAll()
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        let delay = stage.openUp()
        stage.card.addSubview(footer)
        footer.addSubview(progress)
        progress.setFrameOrigin(NSPoint(x: 0, y: 6))
        let skip = PillButton(frame: NSRect(x: width - 46, y: 18, width: 28, height: 28), symbol: "xmark", size: 11, fillAlpha: 0.06,
                              help: tr("건너뛰기", "Skip")) { [weak self] in self?.finish() }
        stage.card.addSubview(skip)
        Animate.appear(skip, delay: delay + 0.4)
        go(to: .hello, delay: delay)
        let timer = Timer(timeInterval: 0.1, target: self, selector: #selector(watch), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        watcher = timer
    }

    func finish() {
        guard isRunning else { return }
        isRunning = false
        Prefs.store.set(true, forKey: "welcomed")
        watcher?.invalidate()
        watcher = nil
        app.closeAll()
        for view in stage.card.subviews { Animate.leave(view, scale: 0.98, duration: 0.16) { view.isHidden = true } }
        let arrival = stage.closeUp()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(arrival * 1_000_000_000))
            self.stage.splash()
            self.app.greet()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            self.window.orderOut(nil)
            self.app.welcomeEnded(self)
        }
    }

    // 모니터를 꽂거나 뺐을 때
    func fitScreen() {
        guard let notch = notch else { return }
        window.setFrame(notch.info.screen.frame, display: true)
        stage.notchSize = notch.info.size
    }

    func next() {
        guard let after = Step(rawValue: step.rawValue + 1) else { return finish() }
        go(to: after)
    }

    private func back() {
        if let before = Step(rawValue: step.rawValue - 1) { go(to: before) }
    }

    // MARK: 단계 넘기기

    private func go(to new: Step, delay: Double = 0) {
        let isForward = new.rawValue >= step.rawValue
        let old = page
        step = new
        refreshers = []
        actions = []
        onSeen = nil
        sawOpen = false
        if old.superview != nil {
            Animate.leave(old, dx: isForward ? -46 : 46, scale: 1, duration: 0.15) { old.removeFromSuperview() }
        }
        page = FlippedView(frame: NSRect(origin: .zero, size: NSSize(width: width, height: footer.frame.minY - 8)))
        page.wantsLayer = true
        switch new {
        case .hello: hello(delay: delay)
        case .notch: tryNotch()
        case .widgets: pickWidgets()
        case .look: pickLook()
        case .extras: extras()
        case .done: done()
        }
        // 다 만든 다음에 붙인다. 떠 있는 창에 하나씩 붙이면 가끔 글자가 안 그려진다.
        stage.card.addSubview(page, positioned: .below, relativeTo: footer)
        page.redrawAll()
        Animate.reveal(page, delay: delay + (delay > 0 ? 0 : 0.12), dx: delay > 0 ? 0 : isForward ? 46 : -46)
        buildFooter(delay: delay)
        progress.show(new.rawValue)
        refreshers.forEach { $0() }

        stage.showWay(new == .notch && notch?.isOpen != true)
        if new == .widgets || new == .look {
            notch?.show(.home)
        } else if new != .notch {
            app.closeAll()
        }
    }

    private func buildFooter(delay: Double) {
        footer.subviews.filter { $0 !== progress }.forEach { $0.removeFromSuperview() }
        let titles: [Step: String] = [.hello: tr("시작하기", "Get Started"), .done: tr("Teum 쓰기", "Start Using Teum")]
        let main = WelcomeButton(title: titles[step] ?? tr("다음", "Continue"), isMain: true) { [weak self] in self?.next() }
        main.setFrameOrigin(NSPoint(x: footer.bounds.width - main.frame.width, y: 0))
        footer.addSubview(main)
        let side: WelcomeButton
        if step == .hello {
            // 지금 쓰는 언어가 아닌 쪽으로 바꾼다
            side = WelcomeButton(title: Prefs.isKorean ? "English" : "한국어", isMain: false) { [weak self] in self?.switchLanguage() }
        } else {
            side = WelcomeButton(title: tr("이전", "Back"), isMain: false) { [weak self] in self?.back() }
        }
        side.setFrameOrigin(NSPoint(x: main.frame.minX - side.frame.width - 6, y: 0))
        footer.addSubview(side)
        if delay > 0 { footer.subviews.forEach { Animate.appear($0, delay: delay + 0.35) } }
    }

    private func switchLanguage() {
        Prefs.language = Prefs.isKorean ? .english : .korean
        app.changeLanguage()
        go(to: .hello)
    }

    // 노치가 열렸는지, 권한이 켜졌는지 지켜본다
    @objc private func watch() {
        if step == .notch, !sawOpen, notch?.isOpen == true {
            sawOpen = true
            stage.showWay(false)
            onSeen?()
        }
        if step == .extras { refreshers.forEach { $0() } }
        if step == .widgets { refreshers.forEach { $0() } }
    }

    private func save() { app.settings.onChange?() }

    // MARK: 글

    @discardableResult
    private func heading(_ title: String, _ detail: String) -> (title: NSTextField, detail: NSTextField) {
        let first = makeLabel(title, 27, .bold, frame: NSRect(x: Self.edge - 2, y: 38, width: width - Self.edge * 2, height: 35))
        let second = makeLabel(detail, 14, .regular, Style.white(0.6), frame: NSRect(x: Self.edge - 2, y: 75, width: width - Self.edge * 2, height: 20))
        page.addSubview(first)
        page.addSubview(second)
        return (first, second)
    }

    // MARK: 1. 인사

    private func hello(delay: Double) {
        let slit = SlitView(frame: NSRect(x: width / 2 - 3, y: 74, width: 6, height: 96))
        page.addSubview(slit)
        page.addSubview(makeLabel("Teum", 52, .bold, frame: NSRect(x: 40, y: 194, width: width - 80, height: 64), align: .center))
        page.addSubview(makeLabel(tr("맥에 남는 틈을 위젯으로.", "Widgets for the gap in your Mac."), 17, .medium, Style.white(0.66),
                                  frame: NSRect(x: 40, y: 262, width: width - 80, height: 24), align: .center))
    }

    // MARK: 2. 노치 눌러 보기

    private func tryNotch() {
        let text = heading(tr("노치를 눌러 보세요", "Click the notch"),
                           tr("화면 맨 위, 빛이 가리키는 검은 부분이에요.", "It's the black area at the top, where the light points."))
        let wide = width - Self.edge * 2
        let click = WelcomeWay(frame: NSRect(x: Self.edge, y: 122, width: wide, height: 60), symbol: "cursorarrow.click.2",
                               title: tr("누르면 펼쳐져요", "Click to open"), detail: tr("다시 누르거나 다른 곳을 누르면 접혀요.", "Click again, or anywhere else, to close."))
        let swipe = WelcomeWay(frame: NSRect(x: Self.edge, y: 192, width: wide, height: 60), symbol: "hand.draw.fill",
                               title: tr("두 손가락으로 아래로 쓸어도 돼요", "Or swipe down with two fingers"),
                               detail: tr("펼친 다음 옆으로 쓸면 탭이 바뀌어요.", "Once it's open, swipe sideways to change tabs."))
        let keys = WelcomeWay(frame: NSRect(x: Self.edge, y: 262, width: wide, height: 60), symbol: "keyboard.fill",
                              title: Prefs.hotKey == .none ? tr("단축키로도 열 수 있어요", "Or use a shortcut")
                                  : tr("단축키는 \(Prefs.hotKey.name)", "Shortcut: \(Prefs.hotKey.name)"),
                              detail: Prefs.hotKey == .none ? tr("설정의 일반에서 정하면 돼요.", "Choose one in Settings › General.")
                                  : tr("어떤 앱을 쓰고 있어도 열려요.", "Opens it from any app."))
        [click, swipe, keys].forEach { page.addSubview($0) }
        onSeen = {
            click.setDone()
            text.title.stringValue = tr("좋아요, 이렇게 펼쳐져요", "That's it")
            text.detail.stringValue = tr("이제 여기에 무엇을 놓을지 골라 볼게요.", "Next, choose what goes in it.")
            Animate.crossfade(text.title)
            Animate.crossfade(text.detail)
        }
    }

    // MARK: 3. 위젯 고르기

    private func pickWidgets() {
        heading(tr("홈에 놓을 위젯을 고르세요", "Pick your widgets"),
                tr("누르면 위의 노치에 바로 나타나요.", "They show up in the notch above as you click."))
        let scale: CGFloat = 0.66
        let gap: CGFloat = 12
        let tall = Style.pageHeight * scale + 20
        var x = Self.edge
        var y: CGFloat = 114
        var cells: [(kind: WidgetKind, view: GalleryCell)] = []
        for (index, kind) in WidgetKind.allCases.enumerated() {
            if index == 3 {
                x = Self.edge
                y += tall + 8
            }
            let wide = ((CGFloat(kind.slots) * 137 + CGFloat(kind.slots - 1) * WidgetKind.gap) * scale).rounded()
            let cell = GalleryCell(frame: NSRect(x: x, y: y, width: wide, height: tall), kind: kind, context: app.settings.context, scale: scale) { [weak self] in
                guard Prefs.toggleWidget(kind) else { return NSSound.beep() }
                self?.save()
                self?.refreshers.forEach { $0() }
            }
            cells.append((kind, cell))
            page.addSubview(cell)
            x += wide + gap
        }

        let side = FlippedView(frame: NSRect(x: 490, y: 114, width: width - 490 - Self.edge, height: 120))
        let count = makeLabel("", 13, .semibold, frame: NSRect(x: -2, y: 0, width: 112, height: 18))
        let meter = SlotMeter(frame: NSRect(x: 0, y: 26, width: 104, height: 12))
        let note = NSTextField(wrappingLabelWithString: tr("음악은 두 칸을 써요.", "Music takes two spaces."))
        note.font = Style.font(12)
        note.textColor = Style.white(0.52)
        note.isSelectable = false
        note.frame = NSRect(x: -2, y: 48, width: 112, height: 50)
        let parts: [NSView] = [count, meter, note]
        parts.forEach { side.addSubview($0) }
        page.addSubview(side)

        refreshers.append {
            let chosen = Prefs.visibleWidgets
            let used = chosen.reduce(0) { $0 + $1.slots }
            meter.used = used
            count.stringValue = tr("\(WidgetKind.slotCount)칸 중 \(used)칸", "\(used) of \(WidgetKind.slotCount) spaces")
            for cell in cells {
                cell.view.refresh()
                cell.view.show(isUsed: chosen.contains(cell.kind), fits: used + cell.kind.slots <= WidgetKind.slotCount)
            }
        }
    }

    // MARK: 4. 꾸미기

    private func pickLook() {
        heading(tr("내 마음대로 꾸며 보세요", "Make it yours"),
                tr("테두리와 배경 같은 것도 나중에 설정에서 바꿀 수 있어요.", "There's more in Settings, like borders and backgrounds."))
        let column: CGFloat = 176
        func name(_ text: String, _ y: CGFloat) {
            page.addSubview(makeLabel(text, 14, .medium, Style.white(0.72), frame: NSRect(x: Self.edge - 2, y: y, width: 124, height: 19)))
        }

        name(tr("강조 색", "Accent color"), 125)
        let palette = FlippedView(frame: NSRect(x: column - 4, y: 118, width: 300, height: 34))
        for (index, title) in Prefs.accentNames.enumerated() {
            let dot = ColorDot(frame: NSRect(x: CGFloat(index) * 42, y: 0, width: 34, height: 34))
            dot.color = Prefs.accents[index]
            dot.toolTip = title
            dot.setAccessibilityElement(true)
            dot.setAccessibilityRole(.button)
            dot.setAccessibilityLabel(title)
            dot.onClick = { [weak self] in
                Prefs.accentIndex = index
                self?.save()
                self?.refreshers.forEach { $0() }
                // 강조 색이 가장 잘 보이는 화면을 보여 준다
                if Prefs[.timer] { self?.notch?.show(.timer) }
            }
            refreshers.append { dot.isOn = Prefs.accentIndex == index }
            palette.addSubview(dot)
        }
        page.addSubview(palette)

        name(tr("달력", "Calendar"), 212)
        for (index, title) in Prefs.Look.calendarStyle.names.enumerated() {
            let widget = CalendarWidget(kind: .calendar, context: app.settings.context)
            widget.fixedStyle = index
            let preview = WidgetPreview(widget: widget, scale: 0.6)
            preview.frame = NSRect(x: 12, y: 11, width: 178, height: 86)
            let cell = LookCell(frame: NSRect(x: column + CGFloat(index) * 216, y: 168, width: 202, height: 128), title: title,
                                pictureHeight: 108, picture: preview, refresh: { preview.refresh() }) { [weak self] in
                Prefs[.calendarStyle] = index
                self?.save()
                self?.refreshers.forEach { $0() }
                self?.notch?.show(.home)
            }
            refreshers.append { cell.refresh(isChosen: Prefs[.calendarStyle] == index) }
            page.addSubview(cell)
        }

        name(tr("펼치는 느낌", "Motion"), 323)
        let motion = NSSegmentedControl(labels: Prefs.Motion.allCases.map { $0.name }, trackingMode: .selectOne, target: nil, action: nil)
        motion.controlSize = .large
        motion.sizeToFit()
        motion.setFrameOrigin(NSPoint(x: column, y: 316))
        connect(motion) { [weak self, weak motion] in
            guard let index = motion?.selectedSegment, let choice = Prefs.Motion(rawValue: index) else { return }
            Prefs.motion = choice
            self?.save()
            self?.notch?.replay()
        }
        refreshers.append { motion.selectedSegment = Prefs.motion.rawValue }
        page.addSubview(motion)
    }

    private func connect(_ control: NSControl, _ action: @escaping @MainActor () -> Void) {
        let box = ActionBox(action)
        actions.append(box)
        control.target = box
        control.action = #selector(ActionBox.fire)
    }

    // MARK: 5. 더 편하게

    private func extras() {
        heading(tr("조금 더 편하게", "A few extras"), tr("모두 선택이에요. 나중에 설정에서도 켤 수 있어요.", "All optional. You can change these in Settings anytime."))

        let login = makeSwitch({ Installer.opensAtLogin }) { Installer.opensAtLogin = $0 }
        let levels = makeSwitch({ Prefs[.replaceHUD] }) { [weak self] in
            Prefs[.replaceHUD] = $0
            if $0 { Prefs[.hud] = true }
            self?.save()                // 켜면 손쉬운 사용 권한을 물어본다
        }
        let clips = makeSwitch({ Prefs[.clipboard] }) { [weak self] in
            Prefs[.clipboard] = $0
            self?.save()
        }
        let calendar = NSButton(title: tr("연결…", "Connect…"), target: nil, action: nil)
        calendar.bezelStyle = .rounded
        calendar.frame = NSRect(x: 0, y: 0, width: 96, height: 28)
        let agenda = app.agenda
        connect(calendar) { agenda.connect() }
        refreshers.append {
            calendar.title = agenda.isAllowed ? tr("연결됨", "Connected") : tr("연결…", "Connect…")
            calendar.isEnabled = !agenda.isAllowed
        }

        page.addSubview(SettingsGroup(x: Self.edge, y: 118, width: width - Self.edge * 2, rows: [
            .init(title: tr("로그인할 때 자동으로 켜기", "Open at login"), note: nil, control: login),
            .init(title: tr("밝기와 음량을 노치에서만 보기", "Show brightness and volume only in the notch"),
                  note: tr("맥의 기본 표시를 대신해요. 손쉬운 사용 권한이 필요해요.", "Replaces the Mac's own display. Needs Accessibility access."), control: levels),
            .init(title: tr("다음 일정 보기", "Show your next event"),
                  note: tr("캘린더를 읽기만 하고, 바꾸거나 보내지 않아요.", "Only reads your calendar. Nothing is changed or sent."), control: calendar),
            .init(title: tr("클립보드 기록하기", "Keep clipboard history"),
                  note: tr("앱을 끄면 지워져요. 암호 앱에서 복사한 것은 남기지 않아요.", "Cleared when you quit. Password apps are skipped."), control: clips),
        ]))
    }

    private func makeSwitch(_ value: @escaping () -> Bool, _ change: @escaping @MainActor (Bool) -> Void) -> NSSwitch {
        let control = NSSwitch(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        connect(control) { [weak control] in
            change(control?.state == .on)
            control?.state = value() ? .on : .off
        }
        refreshers.append {
            let state: NSControl.StateValue = value() ? .on : .off
            if control.state != state { control.state = state }
        }
        return control
    }

    // MARK: 6. 끝

    private func done() {
        heading(tr("다 됐어요", "You're all set"), tr("설정은 펼친 노치의 톱니바퀴를 누르면 나와요.", "For Settings, click the gear in the open notch."))
        let tips = [
            ("tray.and.arrow.down.fill", tr("파일을 노치로 끌어다 놓으면 보관함에 담겨요.", "Drag files onto the notch to keep them on the shelf.")),
            ("timer", tr("타이머를 켜 두면 접힌 노치에도 남은 시간이 보여요.", "Start a timer and the time left stays beside the notch.")),
            ("music.note", tr("음악을 틀면 앨범과 재생 버튼이 나타나요.", "Play music and the cover and controls appear.")),
        ]
        let gap: CGFloat = 12
        let wide = (width - Self.edge * 2 - gap * 2) / 3
        for (index, tip) in tips.enumerated() {
            page.addSubview(WelcomeTip(frame: NSRect(x: Self.edge + CGFloat(index) * (wide + gap), y: 124, width: wide, height: 168),
                                       symbol: tip.0, text: tip.1))
        }
    }

    #if DEMO
    func refresh() { refreshers.forEach { $0() } }

    // 진짜 마우스로 누른 것처럼 창의 한 곳을 누른다
    func press(_ x: CGFloat, _ y: CGFloat) { Demo.press(window, at: stage.card.convert(NSPoint(x: x, y: y), to: nil)) }
    #endif
}
