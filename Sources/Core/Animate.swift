import AppKit
import QuartzCore

// MARK: - 움직임 모음

@MainActor
enum Animate {
    static var isReduced: Bool {
        #if DEMO
        return false            // 찍는 맥에는 동작 줄이기가 켜져 있다
        #else
        return NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }

    // 가운데를 기준으로 크기를 바꾸는 변환
    private static func transform(_ view: NSView, scale: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0) -> NSValue {
        let anchor = view.layer?.anchorPoint ?? .zero
        let cx = view.bounds.width * (0.5 - anchor.x) * (1 - scale)
        let cy = view.bounds.height * (0.5 - anchor.y) * (1 - scale)
        let moved = CATransform3DMakeTranslation(cx + dx, cy + dy, 0)
        return NSValue(caTransform3D: CATransform3DScale(moved, scale, scale, 1))
    }

    private static func spring(stiffness: CGFloat, damping: CGFloat) -> CASpringAnimation {
        let animation = CASpringAnimation(keyPath: "transform")
        animation.stiffness = stiffness
        animation.damping = damping
        animation.duration = animation.settlingDuration
        animation.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        return animation
    }

    // 살짝 작고 흐린 상태에서 제자리로 나타난다
    static func appear(_ view: NSView, delay: Double, scale: CGFloat = 0.9, dx: CGFloat = 0) {
        if view.layer == nil { view.wantsLayer = true }         // 막 만든 뷰에는 아직 레이어가 없다
        guard let layer = view.layer else { return }
        let start = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = view.alphaValue
        fade.duration = 0.34
        fade.beginTime = start
        fade.fillMode = .backwards
        layer.add(fade, forKey: "appear.fade")
        guard !isReduced else { return }
        let move = spring(stiffness: Prefs.motion.stiffness * 0.75, damping: Prefs.motion.damping * 0.9)
        move.fromValue = transform(view, scale: scale, dx: dx)
        move.beginTime = start
        move.fillMode = .backwards
        layer.add(move, forKey: "appear.move")
    }

    // 흐려지면서 물러나고, 다 사라지면 finish를 부른다. 그 전에 stay로 되돌리면 부르지 않는다.
    static func leave(_ view: NSView, dx: CGFloat = 0, scale: CGFloat = 0.94, duration: Double = 0.2,
                      then finish: @escaping @MainActor () -> Void) {
        guard let layer = view.layer, view.window?.isVisible == true, !view.isHiddenOrHasHiddenAncestor else { return finish() }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? 1
        fade.toValue = 0
        let move = CABasicAnimation(keyPath: "transform")
        move.toValue = transform(view, scale: scale, dx: dx)
        for animation in [fade, move] {
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        layer.add(fade, forKey: "leave.fade")
        if !isReduced { layer.add(move, forKey: "leave.move") }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard isLeaving(view) else { return }
            finish()
            stay(view)
        }
    }

    private static func isLeaving(_ view: NSView) -> Bool { view.layer?.animation(forKey: "leave.fade") != nil }

    // 물러나던 것을 그만두고 제자리에 둔다
    static func stay(_ view: NSView) {
        view.layer?.removeAnimation(forKey: "leave.fade")
        view.layer?.removeAnimation(forKey: "leave.move")
    }

    // isHidden을 바로 바꾸는 대신 서서히 보이거나 숨긴다. 이미 그 상태면 아무것도 하지 않는다.
    static func show(_ view: NSView, _ isShown: Bool, scale: CGFloat = 0.94) {
        if isShown {
            guard view.isHidden || isLeaving(view) else { return }
            stay(view)
            view.isHidden = false
            appear(view, delay: 0, scale: scale)
        } else if !view.isHidden && !isLeaving(view) {
            leave(view, scale: scale) { view.isHidden = true }
        }
    }

    // 더 갈 곳이 없을 때 그쪽으로 살짝 밀렸다 돌아온다
    static func nudge(_ view: NSView, dx: CGFloat) {
        guard !isReduced, let layer = view.layer else { return }
        let push = CAKeyframeAnimation(keyPath: "transform.translation.x")
        push.values = [0, dx, 0]
        push.keyTimes = [0, 0.3, 1]
        push.duration = 0.3
        layer.add(push, forKey: "nudge")
    }

    // 화면 안의 조각들이 하나씩 차례로 나타난다
    static func reveal(_ page: NSView, delay: Double = 0, dx: CGFloat = 0) {
        for (index, piece) in page.subviews.filter({ !$0.isHidden }).enumerated() {
            appear(piece, delay: delay + Double(min(index, 10)) * 0.035, dx: dx)
        }
    }

    // 누르면 쏙 들어가고, 떼면 튀어나온다
    static func press(_ view: NSView, isDown: Bool) {
        guard !isReduced, let layer = view.layer else { return }
        let current = layer.presentation()?.transform ?? CATransform3DIdentity
        if isDown {
            let shrink = CABasicAnimation(keyPath: "transform")
            shrink.fromValue = NSValue(caTransform3D: current)
            shrink.toValue = transform(view, scale: 0.9)
            shrink.duration = 0.12
            shrink.fillMode = .forwards
            shrink.isRemovedOnCompletion = false
            layer.add(shrink, forKey: "press")
        } else {
            let release = spring(stiffness: 420, damping: 14)
            release.fromValue = NSValue(caTransform3D: current)
            layer.add(release, forKey: "press")
        }
    }

    // 아이콘이 바뀔 때 톡 튀어나온다
    static func pop(_ view: NSView, from scale: CGFloat = 0.6) {
        guard !isReduced, let layer = view.layer else { return }
        let animation = spring(stiffness: 420, damping: 17)
        animation.fromValue = transform(view, scale: scale)
        layer.add(animation, forKey: "pop")
    }

    // 달력 종이를 위쪽 끝을 축으로 넘겨 올린다. 걸리는 시간을 돌려준다.
    static func turnPage(_ view: NSView) -> Double {
        guard !isReduced, let layer = view.layer, let parent = layer.superlayer else { return 0 }
        let isFlipped = parent.contentsAreFlipped()
        let top = (isFlipped ? layer.frame.minY : layer.frame.maxY) - layer.position.y
        let middle = layer.frame.midX - layer.position.x
        var eye = CATransform3DIdentity
        eye.m34 = -1 / 420                      // 가까운 쪽이 커 보이게 한다
        let steps = 24
        let turn = CAKeyframeAnimation(keyPath: "transform")
        turn.values = (0...steps).map { step -> NSValue in
            let time = CGFloat(step) / CGFloat(steps)
            let angle = time * time * (3 - 2 * time) * 1.75        // 천천히 들렸다가 휙 넘어간다
            var place = CATransform3DMakeTranslation(-middle, -top, 0)
            place = CATransform3DConcat(place, CATransform3DMakeRotation(isFlipped ? angle : -angle, 1, 0, 0))
            place = CATransform3DConcat(place, eye)
            return NSValue(caTransform3D: CATransform3DConcat(place, CATransform3DMakeTranslation(middle, top, 0)))
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0, 0]
        fade.keyTimes = [0, 0.72, 0.92, 1]
        for animation in [turn, fade] {
            animation.duration = 0.55
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        layer.add(turn, forKey: "turn")
        layer.add(fade, forKey: "turn.fade")
        return 0.55
    }

    // 글자나 그림이 바뀔 때 부드럽게 겹치며 바뀐다
    static func crossfade(_ view: NSView, duration: Double = 0.35) {
        let animation = CATransition()
        animation.type = .fade
        animation.duration = duration
        view.layer?.add(animation, forKey: "crossfade")
    }

    // 위치나 크기를 튕기듯 옮긴다
    static func move(_ view: NSView, to frame: NSRect, duration: Double = 0.38) {
        guard !isReduced else {
            view.frame = frame
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.4, 0.55, 1)
            view.animator().frame = frame
        }
    }
}
