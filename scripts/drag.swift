import AppKit

// 다른 앱 흉내를 내는 창. 파일을 끌어다 노치에 놓고, 보관함에서 다시 꺼내 본다.
// 쓰는 법: drag in <파일> <놓을 x> <놓을 y>   또는   drag out <집을 x> <집을 y> [놓을 x] [놓을 y]      (화면 왼쪽 위가 0, 0)
final class Box: NSView, NSDraggingSource {
    var file: URL?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemYellow.setFill()
        bounds.fill()
    }
    private var isDragging = false
    override func mouseDown(with event: NSEvent) { print("box: mouse down") }
    override func mouseDragged(with event: NSEvent) {
        guard !isDragging, let file = file else { return }
        isDragging = true
        let item = NSDraggingItem(pasteboardWriter: file as NSURL)
        item.setDraggingFrame(NSRect(x: 20, y: 20, width: 40, height: 40), contents: NSWorkspace.shared.icon(forFile: file.path))
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { [.copy, .move, .link, .generic] }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) { print("box: drag ended, operation \(operation.rawValue)") }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { file == nil ? .copy : [] }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        print("box: received \(urls.map { $0.lastPathComponent })")
        return true
    }
}

setvbuf(stdout, nil, _IONBF, 0)
let words = CommandLine.arguments
if words[1] == "click" {        // 마우스를 옮겨 가서 누른다: drag click <x> <y>
    let spot = CGPoint(x: Double(words[2])!, y: Double(words[3])!)
    for step in 0...20 {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: spot.x, y: spot.y + 60 - Double(step) * 3), mouseButton: .left)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.02)
    }
    Thread.sleep(forTimeInterval: 0.5)
    // 사람 손처럼 누른 채 조금 떨린다
    for (type, shake) in [(CGEventType.leftMouseDown, 0.0), (.leftMouseDragged, 1), (.leftMouseDragged, 2), (.leftMouseUp, 2)] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: spot.x + shake, y: spot.y), mouseButton: .left)?.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.06)
    }
    Thread.sleep(forTimeInterval: 0.6)
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let screen = NSScreen.main!.frame
let window = NSWindow(contentRect: NSRect(x: 462, y: screen.height - 600, width: 100, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
window.level = .floating
let box = Box(frame: NSRect(x: 0, y: 0, width: 100, height: 80))
box.registerForDraggedTypes([.fileURL])
window.contentView = box
window.orderFrontRegardless()
let home = CGPoint(x: 512, y: 560)
let isIn = words[1] == "in"
if isIn { box.file = URL(fileURLWithPath: words[2]) }
let spot = CGPoint(x: Double(words[isIn ? 3 : 2])!, y: Double(words[isIn ? 4 : 3])!)
let other = words.count > 5 ? CGPoint(x: Double(words[4])!, y: Double(words[5])!) : home
let (from, to) = isIn ? (home, spot) : (spot, other)

Thread.detachNewThread {
    func send(_ type: CGEventType, _ point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    Thread.sleep(forTimeInterval: 1)
    send(.mouseMoved, from)
    Thread.sleep(forTimeInterval: 0.3)
    send(.leftMouseDown, from)
    Thread.sleep(forTimeInterval: 0.2)
    for step in 1...60 {
        let part = Double(step) / 60
        send(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))
        Thread.sleep(forTimeInterval: 0.025)
    }
    for wiggle in 0..<20 {         // 놓기 전에 잠깐 머문다
        send(.leftMouseDragged, CGPoint(x: to.x + Double(wiggle % 2), y: to.y))
        Thread.sleep(forTimeInterval: 0.05)
    }
    send(.leftMouseUp, to)
    print("box: mouse up")
    Thread.sleep(forTimeInterval: 2.5)
    exit(0)
}
app.run()
