import CoreGraphics

// 그림이 선명하게 찍히도록, 고를 수 있으면 레티나 화면 모드로 바꾼다.
let screen = CGMainDisplayID()
let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
let modes = (CGDisplayCopyAllDisplayModes(screen, options) as? [CGDisplayMode]) ?? []
for mode in modes { print("\(mode.width)x\(mode.height) pixels \(mode.pixelWidth)x\(mode.pixelHeight)") }
let sharp = modes.filter { $0.pixelWidth >= $0.width * 2 && $0.width >= 960 && $0.width <= 1720 }
if let best = sharp.max(by: { $0.width < $1.width }) {
    print("choosing \(best.width)x\(best.height) @2x:", CGDisplaySetDisplayMode(screen, best, nil).rawValue)
} else {
    print("no retina mode")
}
