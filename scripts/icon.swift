import AppKit

// 아이콘을 크기별 그림으로 만든다: icon <폴더>
MainActor.assumeIsolated {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1])
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
            try! AppIcon.png(pixels: size * scale)!.write(to: folder.appendingPathComponent(name))
        }
    }
}
