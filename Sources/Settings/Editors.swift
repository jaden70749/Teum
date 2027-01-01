import AppKit

// MARK: - 위젯 편집기 (설정 창의 '화면 구성')

// 진짜 위젯을 작게 줄여서 보여 준다. 내용도 실시간으로 바뀐다.
final class WidgetPreview: FlippedView {
    private let widget: WidgetView
    private let canvas = FlippedView()
    var scale: CGFloat          // 바꾼 뒤에는 크기도 다시 정해 줘야 한다

    convenience init(kind: WidgetKind, context: WidgetContext, scale: CGFloat) {
        self.init(widget: WidgetView.make(kind, context: context), scale: scale)
    }

    init(widget: WidgetView, scale: CGFloat) {
        self.scale = scale
        self.widget = widget
        super.init(frame: .zero)
        canvas.addSubview(widget)
        addSubview(canvas)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func refresh() { widget.refresh() }

    // 누르거나 끄는 것은 이 미리보기를 담고 있는 칸이 받는다
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        guard newSize.width > 0, newSize.height > 0 else { return }
        let real = NSSize(width: newSize.width / scale, height: newSize.height / scale)
        canvas.frame = NSRect(origin: .zero, size: newSize)
        canvas.setBoundsSize(real)              // 안쪽 좌표를 실제 크기로 두면 그만큼 줄어들어 보인다
        widget.frame = NSRect(origin: .zero, size: real)
    }
}

// 위쪽 미리보기 안의 위젯 하나. 끌어서 옮기고 × 버튼으로 뺀다.
final class EditorBlock: FlippedView {
    let kind: WidgetKind
    var onGrab: ((NSEvent) -> Void)?
    var onMove: ((NSEvent) -> Void)?
    var onDrop: (() -> Void)?
    var isHeld = false { didSet { alphaValue = isHeld ? 0.8 : 1 } }
    private let preview: WidgetPreview
    private let removeButton: PillButton

    init(kind: WidgetKind, context: WidgetContext, scale: CGFloat, onRemove: @escaping () -> Void) {
        self.kind = kind
        preview = WidgetPreview(kind: kind, context: context, scale: scale)
        removeButton = PillButton(frame: NSRect(x: 5, y: 5, width: 20, height: 20), symbol: "xmark", size: 9,
                                  help: tr("\(kind.name) 빼기", "Remove \(kind.name)"), action: onRemove)
        super.init(frame: .zero)
        removeButton.bounces = false
        removeButton.onColor = .systemRed
        removeButton.isOn = true
        // 빨간 달력 위에서도 보이게 하얀 테를 두른다
        let back = CircleView(frame: removeButton.frame.insetBy(dx: -1.5, dy: -1.5))
        addSubview(preview)
        addSubview(back)
        addSubview(removeButton)
        toolTip = tr("끌어서 순서 바꾸기", "Drag to reorder")
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func refresh() { preview.refresh() }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        preview.frame = bounds
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit == nil || hit is PillButton ? hit : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // 창 전체가 따라 움직이지 않게 한다
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { onGrab?(event) }
    override func mouseDragged(with event: NSEvent) { onMove?(event) }
    override func mouseUp(with event: NSEvent) { onDrop?() }
}

// 갤러리의 위젯 하나. 누르면 넣고, 다시 누르면 뺀다.
final class GalleryCell: Clickable {
    private let preview: WidgetPreview
    private let badge = makeIcon("checkmark.circle.fill", 17, .controlAccentColor, frame: .zero)
    private let badgeBack = CircleView()
    private let ring = RingBorder()
    private let pictureHeight: CGFloat
    private let kind: WidgetKind
    private let scale: CGFloat
    private var inset: CGFloat = -1

    init(frame: NSRect, kind: WidgetKind, context: WidgetContext, scale: CGFloat, action: @escaping () -> Void) {
        pictureHeight = Style.pageHeight * scale
        self.kind = kind
        self.scale = scale
        preview = WidgetPreview(kind: kind, context: context, scale: scale)
        super.init(frame: frame)
        bounces = false
        onClick = action
        toolTip = kind.name
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(kind.name)
        placePicture()
        badge.frame = NSRect(x: frame.width - 23, y: 3, width: 20, height: 20)
        badgeBack.frame = badge.frame.insetBy(dx: 3, dy: 3)
        let label = makeLabel(kind.name, 11, .medium, .labelColor,
                              frame: NSRect(x: -4, y: pictureHeight + 4, width: frame.width + 8, height: 15), align: .center)
        ring.frame = NSRect(x: 0, y: 0, width: frame.width, height: pictureHeight)
        let views: [NSView] = [preview, ring, badgeBack, badge, label]
        views.forEach { addSubview($0) }
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override var mouseDownCanMoveWindow: Bool { false }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    // 종이 달력은 제 모양이 따로 있어서, 테두리에 닿지 않게 조금 작게 넣는다
    private func placePicture() {
        let wanted: CGFloat = kind == .calendar && Prefs[.calendarStyle] == 0 ? 8 : 0
        guard wanted != inset else { return }
        inset = wanted
        preview.scale = scale * (1 - inset * 2 / pictureHeight)
        preview.frame = NSRect(x: 0, y: 0, width: bounds.width, height: pictureHeight).insetBy(dx: inset, dy: inset)
    }

    func refresh() {
        placePicture()
        preview.refresh()
    }

    func show(isUsed: Bool, fits: Bool) {
        isOn = isUsed
        alphaValue = isUsed || fits ? 1 : 0.35      // 자리가 모자라면 흐리게
        badge.isHidden = !isUsed
        badgeBack.isHidden = !isUsed
    }

    override func draw(_ dirtyRect: NSRect) {
        let picture = NSRect(x: 0, y: 0, width: bounds.width, height: pictureHeight)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: picture, xRadius: 12, yRadius: 12).fill()
        ring.color = isOn ? .controlAccentColor : isHovered ? Style.white(0.35) : nil
    }
}

// 위젯 그림 위에 그리는 테두리
final class RingBorder: FlippedView {
    var color: NSColor? { didSet { if color != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        guard let color = color else { return }
        let ring = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.25, dy: 1.25), xRadius: 11, yRadius: 11)
        ring.lineWidth = 2.5
        color.setStroke()
        ring.stroke()
    }
}

// 체크 표시 뒤의 하얀 동그라미
final class CircleView: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        NSBezierPath(ovalIn: bounds).fill()
    }
}

final class WidgetEditor: FlippedView {
    static let height: CGFloat = 362
    var onChange: (() -> Void)?

    private let context: WidgetContext
    private static let inset: CGFloat = 10
    // 노치 홈 화면(너비 584)을 설정 창 너비에 맞게 줄인 비율
    private var boardScale: CGFloat { (440 - Self.inset * 2) / (Style.openWidth - Style.margin * 2) }
    private var shownScale: CGFloat = 0
    private let galleryScale: CGFloat = 0.59
    private var blockHeight: CGFloat { Style.pageHeight * boardScale }
    private var board: NSRect { NSRect(x: 0, y: 0, width: 440, height: blockHeight + Self.inset * 2) }
    private var blocks: [EditorBlock] = []
    private var cells: [(kind: WidgetKind, view: GalleryCell)] = []
    private let emptyLabel = makeLabel(tr("아래에서 위젯을 골라 넣으세요", "Pick widgets below to add them"), 12, .medium, Style.white(0.5),
                                       frame: NSRect(x: 40, y: 55, width: 360, height: 17), align: .center)
    private var grabOffset: CGFloat = 0

    init(origin: NSPoint, context: WidgetContext) {
        self.context = context
        super.init(frame: NSRect(x: origin.x, y: origin.y, width: 440, height: Self.height))
        addSubview(emptyLabel)
        buildGallery()
        reload()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    // 넓은 음악 위젯이 있는 첫 줄에는 네 개, 둘째 줄에는 다섯 개가 들어간다
    private func buildGallery() {
        var x: CGFloat = 0
        var y: CGFloat = 144
        for kind in WidgetKind.allCases {
            let real = CGFloat(kind.slots) * 137 + CGFloat(kind.slots - 1) * WidgetKind.gap
            let width = (real * galleryScale).rounded()
            if x + width > bounds.width {
                x = 0
                y += Style.pageHeight * galleryScale + 28
            }
            let place = NSRect(x: x, y: y, width: width, height: Style.pageHeight * galleryScale + 20)
            let cell = GalleryCell(frame: place, kind: kind, context: context, scale: galleryScale) { [weak self] in
                self?.toggle(kind)
            }
            cells.append((kind, cell))
            addSubview(cell)
            x += width + 8.5
        }
    }

    private var kinds: [WidgetKind] { blocks.map { $0.kind } }

    // 위젯 안의 시계, 노래, 배터리 같은 내용을 새로 고친다
    func refresh() {
        blocks.forEach { $0.refresh() }
        cells.forEach { $0.view.refresh() }
    }

    // 저장된 목록을 다시 읽어서 보여 준다
    func reload() {
        let wanted = Prefs.visibleWidgets
        if shownScale != boardScale {
            // 노치 너비가 바뀌면 줄이는 비율도 달라지므로 새로 만든다
            shownScale = boardScale
            blocks.forEach { $0.removeFromSuperview() }
            blocks = []
            needsDisplay = true
        }
        if wanted != kinds {
            blocks.filter { !wanted.contains($0.kind) }.forEach { $0.removeFromSuperview() }
            let old = blocks
            blocks = wanted.map { kind in old.first { $0.kind == kind } ?? makeBlock(kind) }
        }
        for (block, frame) in zip(blocks, frames()) { block.frame = frame }
        emptyLabel.isHidden = !blocks.isEmpty
        let used = wanted.reduce(0) { $0 + $1.slots }
        for cell in cells {
            cell.view.show(isUsed: wanted.contains(cell.kind), fits: used + cell.kind.slots <= WidgetKind.slotCount)
        }
        refresh()
    }

    private func frames() -> [NSRect] {
        WidgetKind.places(for: kinds, width: board.width - Self.inset * 2, gap: WidgetKind.gap * boardScale).map {
            NSRect(x: Self.inset + $0.x, y: Self.inset, width: $0.width, height: blockHeight)
        }
    }

    private func toggle(_ kind: WidgetKind) {
        var list = kinds
        if let index = list.firstIndex(of: kind) {
            list.remove(at: index)
        } else {
            guard list.reduce(kind.slots, { $0 + $1.slots }) <= WidgetKind.slotCount else { return NSSound.beep() }
            if kind == .music {
                Prefs[.music] = true
                list.insert(kind, at: 0)
            } else {
                list.append(kind)
            }
        }
        save(list)
    }

    private func save(_ list: [WidgetKind]) {
        Prefs.widgets = list
        reload()
        onChange?()
    }

    // MARK: 끌어서 옮기기

    private func makeBlock(_ kind: WidgetKind) -> EditorBlock {
        let block = EditorBlock(kind: kind, context: context, scale: boardScale) { [weak self] in self?.toggle(kind) }
        block.onGrab = { [weak self, weak block] event in
            guard let self = self, let block = block else { return }
            self.grabOffset = self.convert(event.locationInWindow, from: nil).x - block.frame.minX
            block.isHeld = true
            block.layer?.zPosition = 10
        }
        block.onMove = { [weak self, weak block] event in
            guard let self = self, let block = block else { return }
            self.drag(block, to: self.convert(event.locationInWindow, from: nil).x - self.grabOffset)
        }
        block.onDrop = { [weak self, weak block] in
            guard let self = self, let block = block else { return }
            block.isHeld = false
            block.layer?.zPosition = 0
            self.arrange(except: nil)
            if self.kinds != Prefs.visibleWidgets { self.save(self.kinds) }
        }
        addSubview(block)
        return block
    }

    private func drag(_ block: EditorBlock, to x: CGFloat) {
        block.setFrameOrigin(NSPoint(x: min(max(x, 2), board.width - block.frame.width - 2), y: Self.inset))
        // 끌고 있는 칸보다 왼쪽에 있는 칸의 수가 새 순서가 된다
        let places = frames()
        let place = blocks.enumerated().filter { $0.element !== block && places[$0.offset].midX < block.frame.midX }.count
        guard let now = blocks.firstIndex(where: { $0 === block }), now != place else { return }
        blocks.remove(at: now)
        blocks.insert(block, at: place)
        arrange(except: block)
    }

    // 자리를 비켜 주는 동안만 짧게 미끄러진다
    private func arrange(except held: EditorBlock?) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            for (block, frame) in zip(blocks, frames()) where block !== held { block.animator().frame = frame }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        NSBezierPath(roundedRect: board, xRadius: 24, yRadius: 24).fill()
    }
}

// MARK: - 탭 편집기

// 탭 하나. 누르면 켜고 끄고, 끌면 순서가 바뀐다.
final class TabBlock: FlippedView {
    let tab: NotchTab
    var onClick: (() -> Void)?
    var onMove: ((CGFloat) -> Void)?
    var onDrop: (() -> Void)?
    private let icon: NSImageView
    private var startX: CGFloat = 0
    private var grabX: CGFloat = 0
    private var isDragging = false

    init(tab: NotchTab) {
        self.tab = tab
        icon = makeIcon(tab.symbol, 14, .white, frame: NSRect(x: 0, y: 0, width: 46, height: 30))
        super.init(frame: NSRect(x: 0, y: 0, width: 46, height: 30))
        addSubview(icon)
        toolTip = tab == .home ? tr("홈은 언제나 맨 앞에 있어요", "Home always comes first") : tr("\(tab.title) · 누르면 켜고 끄고, 끌면 순서가 바뀌어요", "\(tab.title) · click to turn on or off, drag to reorder")
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(tab.title)
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    func refresh() {
        icon.alphaValue = tab.isEnabled ? 1 : 0.25
        needsDisplay = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        grabX = event.locationInWindow.x
        startX = frame.minX
        isDragging = false
    }
    override func mouseDragged(with event: NSEvent) {
        let moved = event.locationInWindow.x - grabX
        if abs(moved) > 4 { isDragging = true }
        if isDragging { onMove?(startX + moved) }
    }
    override func mouseUp(with event: NSEvent) {
        if isDragging { onDrop?() } else { onClick?() }
        isDragging = false
    }

    override func draw(_ dirtyRect: NSRect) {
        Style.white(tab.isEnabled ? 0.16 : 0.05).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15).fill()
    }
}

final class TabEditor: FlippedView {
    var onChange: (() -> Void)?
    private var blocks: [TabBlock] = []
    private let battery = BatteryBadge()

    init(origin: NSPoint) {
        super.init(frame: NSRect(x: origin.x, y: origin.y, width: 440, height: 46))
        for tab in NotchTab.ordered {
            let block = TabBlock(tab: tab)
            if let flag = tab.flag {
                block.onClick = { [weak self] in
                    Prefs[flag].toggle()
                    self?.reload()
                    self?.onChange?()
                }
                block.onMove = { [weak self, weak block] x in
                    if let block = block { self?.drag(block, to: x) }
                }
                block.onDrop = { [weak self] in
                    guard let self = self else { return }
                    NotchTab.ordered = self.blocks.map { $0.tab }
                    self.place(except: nil)
                    self.onChange?()
                }
            }
            blocks.append(block)
            addSubview(block)
        }
        addSubview(battery)
        reload()
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func reload() {
        let order = NotchTab.ordered
        blocks.sort { (order.firstIndex(of: $0.tab) ?? 0) < (order.firstIndex(of: $1.tab) ?? 0) }
        blocks.forEach { $0.refresh() }
        place(except: nil)
        battery.refresh()
        battery.place(right: bounds.width - 18, middle: bounds.midY)
    }

    private func drag(_ block: TabBlock, to x: CGFloat) {
        block.setFrameOrigin(NSPoint(x: min(max(x, 58), 10 + CGFloat(blocks.count) * 52), y: 8))
        let place = min(max(Int(((block.frame.minX - 10) / 52).rounded()), 1), blocks.count - 1)      // 0번은 홈 자리
        guard let now = blocks.firstIndex(where: { $0 === block }), now != place else { return }
        blocks.remove(at: now)
        blocks.insert(block, at: place)
        self.place(except: block)
    }

    private func place(except held: TabBlock?) {
        for (index, block) in blocks.enumerated() where block !== held {
            block.setFrameOrigin(NSPoint(x: 10 + CGFloat(index) * 52, y: 8))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 23, yRadius: 23).fill()
    }
}
