import AppKit

// MARK: - 화면 하나에 뜨는 노치
// 모니터가 여러 대면 화면마다 하나씩 만든다. 음악, 타이머, 파일 같은 내용은 앱 본체의 것을 함께 쓴다.

@MainActor
final class ScreenNotch: NSObject {
    private typealias Tab = NotchTab

    private unowned let app: AppDelegate
    private(set) var info: NotchInfo
    private(set) var panel: NotchPanel!
    private(set) var notch: NotchView!

    private var pages: [NSView] = []
    private var tabs: [PillButton] = []
    private let tabHighlight = CapsuleView()
    private var home: HomePage!
    private var timerPage: TimerPage!
    private var shelf: ShelfPage!
    private var mirrorPage: MirrorPage!
    private var memo: MemoPage!
    private var clipPage: ClipPage!
    private let batteryBadge = BatteryBadge()
    private var gearButton: PillButton!

    private var selected = Tab.home
    private var isHovered = false
    private var openedByDrag = false
    private var peekCount = 0
    private var levelCount = 0
    private var lastPlaying = Date.distantPast

    var isOpen: Bool { notch.isOpen }
    // 이 화면에서 지금 거울을 보고 있는지
    var wantsMirror: Bool { notch.isOpen && (selected == .mirror || (selected == .home && home.isMirrorOn)) }
    var hasPointer: Bool { info.screen.frame.contains(NSEvent.mouseLocation) }

    init(info: NotchInfo, app: AppDelegate) {
        self.info = info
        self.app = app
        super.init()
        makePanel()
        buildContent()
        notch.raiseLevel()
        connect()
        applyPrefs()
        panel.setFrame(closedFrame(), display: true)
        panel.alphaValue = 0
        bringForward()
        fadePanel(to: 1)
    }

    private func fadePanel(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            panel.animator().alphaValue = alpha
        }
    }

    // 화면이 빠졌거나 설정에서 껐을 때. 서서히 사라진 다음에 창을 치운다.
    func remove() {
        close()
        pointerTimer?.invalidate()
        fadePanel(to: 0)
        let panel = self.panel, notch = self.notch
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)
            notch?.stopEverything()
            panel?.orderOut(nil)
        }
    }

    // 해상도가 바뀌었거나 다른 화면으로 옮길 때
    func move(to new: NotchInfo) {
        info = new
        notch.notchSize = new.size
        layoutStrip()
        for page in pages { page.setFrameOrigin(NSPoint(x: Style.margin, y: new.size.height + 10)) }
        notch.arrange()
        panel.setFrame(notch.isOpen ? openFrame() : closedFrame(), display: true)
        notch.animate(to: notch.isOpen ? notch.openSize : notch.closedSize(hovered: false), open: notch.isOpen)
        bringForward()
    }

    private func bringForward() {
        panel.orderFrontRegardless()
        if Prefs[.stayFixed] { FixedSpace.shared.add(panel) }
    }

    // MARK: 창 만들기

    private func makePanel() {
        notch = NotchView(notchSize: info.size)
        panel = NotchPanel(contentRect: closedFrame(), styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = notch
    }

    private func frame(for size: NSSize, padding: CGFloat) -> NSRect {
        let screen = info.screen.frame
        let width = size.width + padding * 2
        let height = size.height + padding
        return NSRect(x: screen.midX - width / 2, y: screen.maxY - height, width: width, height: height)
    }

    private func closedFrame() -> NSRect { frame(for: notch.closedSize(hovered: true), padding: 14) }

    // 펼칠 때 살짝 더 커졌다 돌아오므로 여유 공간을 둔다
    private func openFrame() -> NSRect { frame(for: notch.openSize, padding: 48) }

    // MARK: 내용 만들기

    private func buildContent() {
        let top = info.size.height
        let area = NSRect(x: Style.margin, y: top + 10,
                          width: Style.openWidth - Style.margin * 2, height: Style.pageHeight)
        let context = app.makeContext()
        context.mirrorChanged = { [weak self] in self?.app.updateMirror() }
        context.openTab = { [weak self] kind in
            let tab: Tab = kind == .timer ? .timer : .clipboard
            if tab.isEnabled { self?.select(tab) }
        }
        home = HomePage(frame: area, context: context)
        timerPage = TimerPage(frame: area, timer: app.timer)
        shelf = ShelfPage(frame: area, store: app.shelfStore)
        mirrorPage = MirrorPage(frame: area, mirror: app.mirror)
        memo = MemoPage(frame: area)
        clipPage = ClipPage(frame: area, store: app.clips) { [weak self] clip in self?.paste(clip) }
        pages = [home, timerPage, shelf, mirrorPage, memo, clipPage]
        for (index, page) in pages.enumerated() {
            page.isHidden = index != 0
            notch.content.addSubview(page)
        }

        notch.content.addSubview(tabHighlight)
        for tab in Tab.allCases {
            let button = PillButton(frame: NSRect(x: 0, y: 0, width: 38, height: 26), symbol: tab.symbol, size: 13,
                                    fillAlpha: 0, help: tab.title) { [weak self] in self?.select(tab) }
            tabs.append(button)
            notch.content.addSubview(button)
        }

        notch.content.addSubview(batteryBadge)
        gearButton = PillButton(frame: NSRect(x: 0, y: 0, width: 34, height: 26), symbol: "gearshape.fill", size: 13,
                                fillAlpha: 0, help: tr("설정", "Settings")) { [weak self] in self?.app.openSettings() }
        notch.content.addSubview(gearButton)
        buildChoiceBar()
    }

    // MARK: 여러 개 고르기

    // 사진 앱처럼, 고르는 동안에는 위쪽 줄이 취소, 고른 개수, 모두 선택으로 바뀐다
    private var cancelButton: PillButton!
    private var allButton: PillButton!
    private let choiceText = makeLabel("", 13, .semibold, frame: .zero)
    private var isChoosing = false

    private func buildChoiceBar() {
        cancelButton = PillButton(frame: NSRect(x: 0, y: 0, width: CGFloat(tr("취소", "Cancel").count) * 6 + 40, height: 26), title: tr("취소", "Cancel"), size: 12.5,
                                  help: tr("선택 취소", "Cancel selection")) { [weak self] in self?.cancelChoice() }
        allButton = PillButton(frame: NSRect(x: 0, y: 0, width: 88, height: 26), title: tr("모두 선택", "Select All"), size: 12.5,
                               help: tr("모두 선택", "Select all")) { [weak self] in
            guard let self = self else { return }
            let choice = self.choice
            if choice.count == choice.total { self.cancelChoice() } else if self.selected == .shelf { self.shelf.chooseAll() } else { self.clipPage.chooseAll() }
        }
        for view in [cancelButton, choiceText, allButton] as [NSView] {
            view.isHidden = true
            notch.content.addSubview(view)
        }
        shelf.onChoose = { [weak self] in self?.showChoice() }
        clipPage.onChoose = { [weak self] in self?.showChoice() }
    }

    private var choice: (count: Int, total: Int) { selected == .shelf ? shelf.choice : selected == .clipboard ? clipPage.choice : (0, 0) }

    // 고른 것이 있어서 풀었으면 true
    @discardableResult
    func cancelChoice() -> Bool {
        let hadChoice = isChoosing
        shelf.cancelChoice()
        clipPage.cancelChoice()
        return hadChoice
    }

    private func showChoice() {
        let choice = self.choice
        if choice.count > 0 {
            choiceText.stringValue = tr("\(choice.count)개 선택됨", "\(choice.count) Selected")
            allButton.setTitle(choice.count == choice.total ? tr("모두 해제", "Deselect All") : tr("모두 선택", "Select All"))
        }
        guard isChoosing != (choice.count > 0) else { return }
        isChoosing = choice.count > 0
        batteryBadge.isAway = isChoosing
        for tab in Tab.allCases where tab.isEnabled { Animate.show(tabs[tab.rawValue], !isChoosing) }
        for view in [tabHighlight, gearButton, batteryBadge] as [NSView] { Animate.show(view, !isChoosing) }
        for view in [cancelButton, choiceText, allButton] as [NSView] { Animate.show(view, isChoosing) }
        if !isChoosing { batteryBadge.refresh() }
    }

    private func connect() {
        notch.onNotchClick = { [weak self] in
            guard let self = self else { return }
            // ⌥를 누른 채 누르면 펼치지 않고 재생하거나 멈춘다
            if !self.notch.isOpen, NSEvent.modifierFlags.contains(.option), self.app.music.track != nil { return self.control(.toggle) }
            if self.notch.isOpen { self.close() } else { self.open() }
        }
        notch.onHover = { [weak self] inside in self?.hoverChanged(inside) }
        notch.onSwipe = { [weak self] direction in self?.swiped(direction) }
        notch.onSettled = { [weak self] in
            guard let self = self else { return }
            if !self.notch.isOpen { self.removeGuide() }
            self.panel.setFrame(self.notch.isOpen ? self.openFrame() : self.closedFrame(), display: true)
        }
        notch.contextMenu = { [weak self] in self?.app.makeMenu() ?? NSMenu() }
        notch.acceptsFiles = { Prefs[.shelf] }
        notch.onDragEnter = { [weak self] in
            guard let self = self else { return }
            if !self.notch.isOpen { self.openedByDrag = true }
            self.select(.shelf)
            self.shelf.isTargeted = true
            self.open(.shelf)
        }
        notch.onDragLeave = { [weak self] in
            self?.shelf.isTargeted = false
            self?.shelf.isSending = false
        }
        // 보관함에서 꺼낸 파일은 AirDrop 칸에만 놓을 수 있다
        notch.onDragMove = { [weak self] point, isOwn in
            guard let self = self, self.selected == .shelf else { return !isOwn }
            let isSending = self.shelf.isOverAirDrop(point)
            self.shelf.isSending = isSending
            self.shelf.isTargeted = !isSending && !isOwn
            return isSending || !isOwn
        }
        notch.onDrop = { [weak self] urls, point in
            guard let self = self else { return }
            let isSending = self.selected == .shelf && self.shelf.isOverAirDrop(point)
            self.shelf.isSending = false
            if isSending {
                self.openedByDrag = false
                self.shelf.isTargeted = false
                self.haptic(.levelChange)
                self.app.airDrop(urls)
                return
            }
            let wasOpenedByDrag = self.openedByDrag
            self.openedByDrag = false
            self.shelf.isTargeted = false
            self.app.shelfStore.add(urls)
            self.haptic(.levelChange)
            // 끌어와서 저절로 펼쳐졌다면, 담은 것을 잠깐 보여 주고 접는다
            if wasOpenedByDrag { self.closeAfterDrag(seconds: 1.8) }
        }
        shelf.onSend = { [weak self] urls in self?.app.airDrop(urls) }
        shelf.onDrag = { [weak self] isDragging in
            if isDragging { self?.app.startFileDrag() } else { self?.app.endFileDrag() }
        }
        timerPage.onChange = { [weak self] in self?.app.refresh() }
    }

    #if DEMO
    var demoChoice: Int { shelf.choice.count + clipPage.choice.count }
    @discardableResult
    func demoPick() -> (files: [String], text: String) {
        shelf.update()
        clipPage.update()
        if let last = app.shelfStore.files.last { shelf.toggle(last) }
        let clips = app.clips.clips
        for text in ["#FF6B7D", "Meet at 3 PM, second floor"] { if let clip = clips.first(where: { $0.text == text }) { clipPage.toggle(clip) } }
        return (shelf.sendable.map { $0.lastPathComponent }, clipPage.joined)
    }
    #endif

    // MARK: 파일을 끌고 오면 미리 펼치기

    // 노치 창은 모든 앱 위의 특별한 층에 있는데, 맥은 그 층의 창에 파일을 놓아 주지 않는다.
    // 그래서 끄는 동안에만 보이지 않는 창을 같은 자리의 보통 층에 깔아 대신 받고, 노치 창은 비켜 준다.
    private lazy var catcher = DropCatcher(for: notch)

    func startCatching() {
        guard notch.isOpen, app.isDraggingFile, !catcher.isVisible else { return }
        panel.ignoresMouseEvents = true
        catcher.setFrame(openFrame(), display: true)
        catcher.orderFrontRegardless()
    }

    func stopCatching() {
        panel.ignoresMouseEvents = false
        catcher.orderOut(nil)
    }

    func followDrag(_ mouse: NSPoint) {
        let screen = info.screen.frame
        let depth = screen.maxY - mouse.y
        let side = abs(mouse.x - screen.midX)
        if !notch.isOpen && screen.contains(mouse) && depth < 330 && side < 480 {
            openedByDrag = true
            open(.shelf)
            // 펼치느라 바쁠 때 파일이 들어오면 맥이 끌기를 놓쳐 버리기도 해서, 다 펼친 다음에 받기 시작한다
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 150_000_000)
                self?.startCatching()
            }
        } else if notch.isOpen && openedByDrag && (depth > 430 || side > 580) {
            close()
            stopCatching()
        }
    }

    func dragEnded() { if openedByDrag { closeAfterDrag(seconds: 0.6) } }

    private func closeAfterDrag(seconds: Double) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self = self, !self.app.isDraggingFile, self.selected == .shelf else { return }
            if self.openedByDrag || !self.panel.frame.contains(NSEvent.mouseLocation) { self.close() }
        }
    }

    // MARK: 밝기, 음량, 충전 표시

    func show(_ level: NotchView.Level, seconds: Double? = nil) {
        let seconds = seconds ?? Double(Prefs[.hudSeconds])
        levelCount += 1
        let count = levelCount
        let isNew = notch.level == nil
        notch.level = level
        if isNew { resizeClosed() }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self = self, self.levelCount == count else { return }
            self.notch.level = nil
            self.resizeClosed()
        }
    }

    // MARK: 이어폰 연결 표시

    private var deviceCount = 0

    // 짧은 표시. 이어폰 이름이 떠 있을 때는 끼어들지 않는다.
    func flash(_ symbol: String, _ text: String) {
        if let now = notch.device, !now.name.isEmpty { return }
        show(NotchView.Device(name: "", symbol: symbol, battery: nil, text: text), seconds: 1.1)
    }

    func show(_ device: NotchView.Device, seconds: Double) {
        guard !notch.isOpen else { return }
        deviceCount += 1
        let count = deviceCount
        notch.device = device
        resizeClosed()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard let self = self, self.deviceCount == count else { return }
            self.notch.device = nil
            self.resizeClosed()
        }
    }

    // MARK: 클립보드

    // 고른 글을 복사하고, 권한이 있으면 쓰던 앱에 바로 붙여넣는다
    private func paste(_ clip: ClipStore.Clip) {
        app.clips.use(clip)
        haptic(.levelChange)
        close()
        guard MediaKeys.askPermission(prompt: false) else { return announce(tr("복사됨 · ⌘V로 붙여넣기", "Copied · press ⌘V to paste"), symbol: "doc.on.clipboard") }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 180_000_000)
            ClipStore.pressPaste()
        }
    }

    // MARK: 거울

    // 거울을 볼 때는 노치가 더 내려온다
    private func updateHeight() {
        let mirror = selected == .mirror ? MirrorPage.extraHeight : 0
        var extra = mirror
        if let guide = guide {
            let base = notch.openSize.height - notch.extraHeight
            extra = guideCovers ? guide.frame.height - base : mirror + guide.frame.height
            guide.setFrameOrigin(NSPoint(x: 0, y: guideCovers ? 0 : info.size.height + Style.pageHeight + 24 + mirror))
        }
        guard extra != notch.extraHeight else { return }
        let grows = extra > notch.extraHeight
        notch.extraHeight = extra
        notch.arrange()
        guard notch.isOpen else { return }
        // 커질 때는 창부터 넓히고, 작아질 때는 움직임이 끝난 뒤 줄인다
        if grows { panel.setFrame(openFrame(), display: true) }
        notch.animate(to: notch.openSize, open: true)
    }

    // MARK: 처음 안내
    // 펼친 노치가 아래로 더 늘어나면서 고르는 칸이 나온다

    private var guide: NSView?
    private var guideCovers = false         // 홈까지 덮는지, 홈 아래에 붙는지

    func showGuide(_ view: NSView, covers: Bool, isForward: Bool) {
        let old = guide
        // 홈을 덮고 있었다면 밀지 않고 그 자리에서 걷어 낸다
        let slides = old != nil && !guideCovers && !covers
        if let old = old { Animate.leave(old, dx: !slides ? 0 : isForward ? -40 : 40, scale: 1, duration: slides ? 0.15 : 0.3) { old.removeFromSuperview() } }
        guide = view
        guideCovers = covers
        updateHeight()
        notch.content.addSubview(view)
        view.redrawAll()
        guard !covers else { return }
        Animate.reveal(view, delay: slides ? 0.12 : 0.2, dx: !slides ? 0 : isForward ? 40 : -40)
        if !slides { Animate.reveal(home, delay: 0.1) }
    }

    // 언어를 바꿔 노치를 새로 만들었을 때, 펼쳐져 있던 것처럼 바로 펼친 모습으로 둔다
    func openAtOnce() {
        guard !notch.isOpen else { return }
        select(.home)
        updatePages()
        panel.setFrame(openFrame(), display: true)
        notch.jump(to: notch.openSize)
        watchPointer()
    }

    private func removeGuide() {
        guard guide != nil else { return }
        guide?.removeFromSuperview()
        guide = nil
        updateHeight()
    }

    // MARK: 설정 반영

    func applyPrefs() {
        layoutStrip()
        // 노치 너비가 바뀌었으면 안의 화면들도 맞춘다
        let width = Style.openWidth - Style.margin * 2
        for page in pages where page.frame.width != width {
            page.setFrameSize(NSSize(width: width, height: page.frame.height))
        }
        notch.arrange()
        if notch.isOpen {
            panel.setFrame(openFrame(), display: true)
            notch.animate(to: notch.openSize, open: true)
        }
        memo.applyFont()
        home.reload()
        select(selected.isEnabled ? selected : .home)
        tabHighlight.frame = tabs[selected.rawValue].frame
        updatePages()
        refresh()
        notch.needsDisplay = true
    }

    // 노치 위쪽 줄: 켜 둔 탭은 왼쪽에 차례로, 배터리와 설정은 오른쪽에
    private func layoutStrip() {
        let y = max((info.size.height - 26) / 2, 3)
        let shown = Tab.ordered.filter { $0.isEnabled }
        // 탭이 많으면 노치에 가리지 않게 간격을 좁힌다
        let step = min((Style.openWidth / 2 - info.size.width / 2 - 20) / CGFloat(shown.count), 42)
        for tab in Tab.allCases {
            let button = tabs[tab.rawValue]
            button.isHidden = !tab.isEnabled || isChoosing
            if let place = shown.firstIndex(of: tab) {
                button.frame = NSRect(x: 16 + CGFloat(place) * step, y: y, width: step - 4, height: 26)
            }
        }
        gearButton.setFrameOrigin(NSPoint(x: Style.openWidth - 50, y: y))
        batteryBadge.place(right: Style.openWidth - 55, middle: y + 13)
        cancelButton.setFrameOrigin(NSPoint(x: Style.margin, y: y))
        choiceText.frame = NSRect(x: cancelButton.frame.maxX + 10, y: y + 4, width: 120, height: 18)
        allButton.setFrameOrigin(NSPoint(x: Style.openWidth - Style.margin - allButton.frame.width, y: y))
    }

    // 고른 움직임을 바로 볼 수 있게 노치를 한 번 펼쳤다 접는다
    func previewMotion() {
        guard !notch.isOpen else { return }
        open()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            self?.close()
        }
    }

    // MARK: 펼치고 접기

    func toggle() { if notch.isOpen { close() } else { open() } }

    func openTimer() {
        select(.timer)
        open(.timer)
    }

    // 펼쳐져 있으면 탭만 바꾸고, 접혀 있으면 그 탭으로 펼친다
    func show(_ tab: NotchTab) {
        if notch.isOpen { if selected != tab { select(tab) } } else { open(tab) }
    }

    // 접었다가 다시 펼쳐서 고른 움직임을 보여 준다
    func replay() {
        if guide != nil {
            // 고르는 중에는 접지 않고 움츠렸다가 다시 펴진다
            notch.animate(to: NSSize(width: notch.openSize.width - 110, height: notch.openSize.height - 90), open: true)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 260_000_000)
                guard let self = self, self.notch.isOpen else { return }
                self.notch.animate(to: self.notch.openSize, open: true)
            }
            return
        }
        close()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            self?.open()
        }
    }

    // 따로 정하지 않으면 언제나 홈부터 보여 준다
    func open(_ tab: NotchTab = .home) {
        guard !notch.isOpen else { return }
        if !app.isGuiding { removeGuide() }
        select(tab)
        app.closeAll(except: self)      // 한 번에 한 화면에서만 펼친다
        notch.peekText = nil
        notch.device = nil
        memo.reload()
        updatePages()
        panel.setFrame(openFrame(), display: true)
        notch.animate(to: notch.openSize, open: true)
        Animate.reveal(pages[selected.rawValue], delay: 0.14 / Double(Prefs.speed))
        haptic(.levelChange)
        watchPointer()
        app.updateMirror()
        if selected == .memo { focusMemo() }
    }

    func close() {
        guard notch.isOpen, !app.isGuiding else { return }
        cancelChoice()
        openedByDrag = false
        isHovered = false
        ignoresHover = isPointer(over: notch.closedSize(hovered: true), slack: 4)
        home.turnMirrorOff()
        panel.makeFirstResponder(nil)
        if panel.isKeyWindow {
            // 창을 뺐다가 다시 올리면 원래 쓰던 앱으로 키보드 입력이 돌아간다
            panel.orderOut(nil)
            bringForward()
        }
        notch.animate(to: notch.closedSize(hovered: false), open: false)
        app.updateMirror()
    }

    private func hoverChanged(_ inside: Bool) {
        guard !notch.isOpen, isHovered != inside else { return }
        isHovered = inside
        if inside { haptic(.alignment) } else { ignoresHover = false }
        notch.animate(to: notch.closedSize(hovered: inside), open: false)

        guard inside, Prefs[.hoverToOpen], !ignoresHover else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Prefs[.hoverDelay] * 1_000_000_000))
            guard let self = self, self.isHovered, !self.ignoresHover else { return }
            self.open()
        }
    }

    // MARK: 마우스가 벗어나면 접기
    // 펼쳐져 있는 동안 1초에 20번, 마우스가 보이는 노치 위에 있는지 직접 확인한다.

    private var pointerTimer: Timer?
    private var hasEntered = false
    private var leftAt: Date?
    private var ignoresHover = false        // 눌러서 접은 직후에는, 마우스가 한 번 벗어날 때까지 다시 펼치지 않는다

    private func isPointer(over size: NSSize, slack: CGFloat) -> Bool {
        frame(for: size, padding: 0).insetBy(dx: -slack, dy: -slack).contains(NSEvent.mouseLocation)
    }

    private func watchPointer() {
        hasEntered = false
        leftAt = nil
        guard pointerTimer == nil else { return }
        let timer = Timer(timeInterval: 0.05, target: self, selector: #selector(checkPointer), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    @objc private func checkPointer() {
        guard notch.isOpen else {
            pointerTimer?.invalidate()
            pointerTimer = nil
            return
        }
        guard Prefs[.hoverToOpen], !app.isGuiding else { return }
        if isPointer(over: notch.openSize, slack: 6) {
            hasEntered = true
            leftAt = nil
            return
        }
        // 막대를 끄는 중이거나, 파일을 끌고 있거나, 메모를 쓰는 중이면 접지 않는다
        let isBusy = NSEvent.pressedMouseButtons != 0 || openedByDrag || app.isDraggingFile
            || (selected == .memo && panel.isKeyWindow)
        guard hasEntered, !isBusy else {
            leftAt = nil
            return
        }
        // 살짝 스쳐 나간 것은 봐준다
        guard let left = leftAt else {
            leftAt = Date()
            return
        }
        if Date().timeIntervalSince(left) >= Double(Prefs[.leaveDelay]) { close() }
    }

    // 접힌 노치에서 바로 음악 조절하기
    func control(_ command: MediaCommand) {
        guard app.music.track != nil else { return }
        let symbol = command == .next ? "forward.fill" : command == .previous ? "backward.fill" : app.music.isPlaying ? "pause.fill" : "play.fill"
        app.music.send(command)
        haptic(.levelChange)
        flash(symbol, command == .toggle ? "" : command == .next ? tr("다음", "Next") : tr("이전", "Prev"))
    }

    private func swiped(_ direction: NotchView.Swipe) {
        guard Prefs[.gestures] else { return }
        switch direction {
        case .down: open()
        case .up: close()
        case .left, .right:
            guard notch.isOpen else { return control(direction == .left ? .next : .previous) }
            let enabled = Tab.ordered.filter { $0.isEnabled }
            guard let now = enabled.firstIndex(of: selected) else { return }
            let next = now + (direction == .left ? 1 : -1)
            if enabled.indices.contains(next) {
                haptic(.alignment)
                select(enabled[next])
            }
        }
    }

    private func haptic(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard Prefs[.haptics] else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    private func isAfter(_ tab: Tab, _ other: Tab) -> Bool {
        let order = Tab.ordered
        return (order.firstIndex(of: tab) ?? 0) > (order.firstIndex(of: other) ?? 0)
    }

    private func select(_ tab: Tab) {
        let previous = selected
        if previous != tab { cancelChoice() }
        selected = tab
        for (index, page) in pages.enumerated() {
            if index == tab.rawValue {
                Animate.stay(page)
                page.isHidden = false
            } else if notch.isOpen && index == previous.rawValue {
                // 보던 화면은 새 화면이 들어오는 반대쪽으로 밀려나며 사라진다
                Animate.leave(page, dx: isAfter(tab, previous) ? -30 : 30, scale: 1, duration: 0.16) { page.isHidden = true }
            } else {
                page.isHidden = true
            }
        }
        for (index, button) in tabs.enumerated() { button.setTint(Style.white(index == tab.rawValue ? 1 : 0.5)) }
        guard tab != previous else { return }
        if tab != .home { home.turnMirrorOff() }
        updateHeight()
        app.updateMirror()
        updatePages()
        if notch.isOpen {
            // 고른 탭이 있는 쪽에서 새 화면이 미끄러져 들어온다
            Animate.reveal(pages[tab.rawValue], dx: isAfter(tab, previous) ? 36 : -36)
            Animate.move(tabHighlight, to: tabs[tab.rawValue].frame)
            if tab == .memo { focusMemo() }
        } else {
            tabHighlight.frame = tabs[tab.rawValue].frame
        }
    }

    private func focusMemo() {
        panel.makeKey()
        memo.focus()
    }

    // MARK: 접힌 노치

    // 접힌 노치 아래로 짧은 글을 잠깐 보여 준다
    func announce(_ text: String, symbol: String? = nil) {
        guard !notch.isOpen else { return }
        notch.peekSymbol = symbol
        peekCount += 1
        let count = peekCount
        notch.peekText = text
        resizeClosed()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Prefs[.peekSeconds] * 1_000_000_000))
            guard let self = self, self.peekCount == count, self.notch.peekText != nil else { return }
            self.notch.peekText = nil
            self.resizeClosed()
        }
    }

    private func resizeClosed() {
        guard !notch.isOpen else { return }
        // 커질 때는 창부터 넓혀 두고, 작아질 때는 움직임이 끝난 뒤에 줄인다
        let now = panel.frame.size
        let next = closedFrame().size
        let width = max(now.width, next.width)
        let height = max(now.height, next.height)
        if width > now.width || height > now.height {
            panel.setFrame(frame(for: NSSize(width: width, height: height), padding: 0), display: true)
        }
        notch.animate(to: notch.closedSize(hovered: isHovered), open: false)
    }

    // 접힌 노치 양옆과 펼친 화면의 내용을 새로 고친다
    func refresh() {
        let oldWidth = notch.wingWidth
        // 곡이 넘어가는 사이에는 재생이 잠깐 끊긴다. 그때마다 접혔다 펴지지 않게 조금 기다렸다가 접는다.
        if app.music.isPlaying { lastPlaying = Date() }
        let isLive = app.music.track != nil && Date().timeIntervalSince(lastPlaying) < 1.5
        let liveMusic = isLive && Prefs[.liveMusic] ? app.music : nil
        var wings: NotchView.Wings?
        if app.timer.isActive {
            let isResting = app.timer.phase == .rest
            wings = NotchView.Wings(symbol: !app.timer.isRunning ? "pause.fill" : isResting ? "cup.and.saucer.fill" : "timer",
                                    music: liveMusic, text: app.timer.text)
            if isResting { wings?.color = .systemGreen }
        } else if liveMusic != nil {
            wings = NotchView.Wings(music: liveMusic)
        } else if Prefs.idleLeft != .none || Prefs.idleRight != .none {
            wings = NotchView.Wings(text: idleText(Prefs.idleRight), leftText: idleText(Prefs.idleLeft), color: Style.white(0.9))
        }
        notch.setWings(wings)
        if oldWidth != notch.wingWidth { resizeClosed() }
        if notch.isOpen { updatePages() }
    }

    private let timeFormat = ScreenNotch.format("h:mm")
    private let longTimeFormat = ScreenNotch.format("H:mm")
    private let dayFormat = ScreenNotch.format(tr("d일 E", "EEE d"))

    private static func format(_ pattern: String) -> DateFormatter {
        let format = DateFormatter()
        format.locale = Prefs.locale
        format.dateFormat = pattern
        return format
    }

    private func idleText(_ item: Prefs.IdleItem) -> String? {
        switch item {
        case .none: return nil
        case .time: return (Prefs[.clock24] ? longTimeFormat : timeFormat).string(from: Date())
        case .date: return dayFormat.string(from: Date())
        case .battery: return Battery.read().map { "\($0.percent)%" }
        }
    }

    func updatePages() {
        home.update()
        timerPage.update()
        shelf.update()
        clipPage.update()
        mirrorPage.update(isShown: notch.isOpen && selected == .mirror)
        batteryBadge.refresh()
    }
}

// 끄는 파일을 노치 대신 받는 보이지 않는 창
final class DropCatcher: NSPanel {
    private final class Sheet: NSView {
        weak var notch: NotchView?
        override func draw(_ dirtyRect: NSRect) {       // 완전히 투명하면 맥이 없는 창으로 여긴다
            NSColor.black.withAlphaComponent(0.005).setFill()
            dirtyRect.fill()
        }
        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { notch?.draggingEntered(sender) ?? [] }
        override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { notch?.draggingUpdated(sender) ?? [] }
        override func draggingExited(_ sender: NSDraggingInfo?) { notch?.draggingExited(sender) }
        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { notch?.performDragOperation(sender) ?? false }
    }

    init(for notch: NotchView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        // 끄는 그림(500)보다 아래에 있어야 맥이 파일을 놓아 준다
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let sheet = Sheet()
        sheet.notch = notch
        sheet.registerForDraggedTypes([.fileURL])
        contentView = sheet
    }
}
