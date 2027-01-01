import AppKit
import QuartzCore

// MARK: - 이어폰 배터리

enum Earbuds {
    // 맥에 들어 있는 시스템 정보 도구에 물어본다. 블루투스 권한을 따로 받지 않아도 된다.
    static func battery(of name: String) async -> Int? {
        await Task.detached(priority: .userInitiated) { () -> Int? in
            let tool = Process()
            let pipe = Pipe()
            tool.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
            tool.arguments = ["SPBluetoothDataType", "-json"]
            tool.standardOutput = pipe
            tool.standardError = FileHandle.nullDevice
            guard (try? tool.run()) != nil else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            tool.waitUntilExit()
            return battery(of: name, in: data)
        }.value
    }

    // 양쪽이 따로 있으면 적게 남은 쪽을 보여 준다. 한쪽만 꺼냈으면 그쪽만 본다.
    static func battery(of name: String, in data: Data) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let reports = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        let wanted = simplify(name)
        for device in reports.flatMap({ $0["device_connected"] as? [[String: Any]] ?? [] }) {
            for (title, info) in device where simplify(title) == wanted {
                guard let info = info as? [String: Any] else { continue }
                func percent(_ part: String) -> Int? {
                    (info["device_batteryLevel" + part] as? String).flatMap { Int($0.filter { $0.isNumber }) }.flatMap { $0 > 0 ? $0 : nil }
                }
                return [percent("Left"), percent("Right")].compactMap { $0 }.min() ?? percent("Main") ?? percent("Single") ?? percent("")
            }
        }
        return nil
    }

    private static func simplify(_ name: String) -> String {
        name.replacingOccurrences(of: "\u{00a0}", with: " ").replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// 남은 배터리만큼 채워지는 동그라미
final class BatteryRing: NSView {
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2 - 1.6, startAngle: .pi / 2, endAngle: -.pi * 1.5, clockwise: true)
        for ring in [track, arc] {
            ring.path = path
            ring.fillColor = nil
            ring.lineWidth = 3
            ring.lineCap = .round
            layer?.addSublayer(ring)
        }
        track.strokeColor = Style.white(0.2).cgColor
        arc.strokeEnd = 0
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func show(_ percent: Int) {
        let value = CGFloat(min(max(percent, 0), 100)) / 100
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.strokeColor = (percent <= 20 ? NSColor.systemRed : .systemGreen).cgColor
        arc.strokeEnd = value
        CATransaction.commit()
        guard !Animate.isReduced else { return }
        let fill = CABasicAnimation(keyPath: "strokeEnd")
        fill.fromValue = 0
        fill.toValue = value
        fill.duration = 0.8
        fill.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
        arc.add(fill, forKey: "fill")
    }
}
