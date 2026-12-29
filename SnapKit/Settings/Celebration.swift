import AppKit
import QuartzCore

/// AppKit port of ConfettiView and ConfettiAnimationView, ConfettiSwiftUI 3.0.0.
/// https://github.com/simibac/ConfettiSwiftUI/blob/3.0.0/Sources/ConfettiSwiftUI.swift
/// Copyright (c) 2020 Simon Bachmann. MIT, see Resources/Confetti-LICENSE.txt.
@MainActor
enum Celebration {
    private static let count = 45
    private static let spread: CGFloat = 45 * .pi / 180
    private static let colors: [NSColor] = [.systemBlue, .systemRed, .systemGreen, .systemYellow,
                                            .systemPink, .systemPurple, .systemOrange]

    static func play(in view: NSView) -> CALayer? {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let host = view.layer else { return nil }

        let container = CALayer()
        container.frame = view.bounds
        host.addSublayer(container)

        let size = view.bounds.size
        let inset: CGFloat = 12
        let run = size.width / 2 - inset
        let rise = size.height - 2 * inset
        let radius = hypot(run, rise)
        let aim = atan2(rise, run)
        let rainHeight = size.height + 2 * inset
        let explosion = radius / 1300
        let rainDelay = explosion * 0.1
        let rainDuration = (rainHeight + radius) / 200
        let extraOnLeft = Bool.random()
        for left in [true, false] {
            let number = count / 2 + (left == extraOnLeft ? count % 2 : 0)
            let origin = CGPoint(x: left ? inset : size.width - inset, y: inset)
            for index in 0..<number {
                // 分层采样整个扇面，避免少量纸片随机挤到一侧。
                let fraction = (CGFloat(index) + .random(in: 0..<1)) / CGFloat(number)
                let angle = aim + (fraction - 0.5) * spread
                let reach = min(radius, rise / sin(angle))
                let distance = pow(CGFloat.random(in: 0.01...1), 2.0 / 7.0) * reach
                let apex = CGPoint(x: origin.x + (left ? 1 : -1) * distance * cos(angle),
                                   y: origin.y + distance * sin(angle))
                let paper = makePaper()
                container.addSublayer(paper)
                let duration = 0.2 + explosion + Double.random(in: 0...999) / 2100
                animate(paper, from: origin, to: apex, duration: duration,
                        rainHeight: rainHeight, rainDelay: rainDelay, rainDuration: rainDuration)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + rainDelay + rainDuration) { [weak container] in
            container?.removeFromSuperlayer()
        }
        return container
    }

    private static func makePaper() -> CAShapeLayer {
        let paper = CAShapeLayer()
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        paper.bounds = rect
        paper.fillColor = colors.randomElement()!.cgColor
        switch Int.random(in: 0..<4) {
        case 0:
            paper.path = CGPath(ellipseIn: rect, transform: nil)
        case 1:
            let triangle = CGMutablePath()
            triangle.addLines(between: [CGPoint(x: rect.midX, y: rect.minY),
                                        CGPoint(x: rect.minX, y: rect.maxY),
                                        CGPoint(x: rect.maxX, y: rect.maxY)])
            triangle.closeSubpath()
            paper.path = triangle
        case 2:
            paper.path = CGPath(rect: rect.insetBy(dx: 0, dy: rect.height * 0.4), transform: nil)
        default:
            paper.path = CGPath(rect: rect, transform: nil)
        }
        return paper
    }

    private static func animate(_ paper: CALayer, from origin: CGPoint, to apex: CGPoint,
                                duration: Double, rainHeight: CGFloat, rainDelay: Double, rainDuration: Double) {
        // 两段运动叠加；模型位置始终在底边外，动画结束时不会闪回顶点。
        paper.position = CGPoint(x: apex.x, y: apex.y - rainHeight)
        let burst = CABasicAnimation(keyPath: "position")
        burst.isAdditive = true
        burst.fromValue = CGPoint(x: origin.x - apex.x, y: origin.y - apex.y)
        burst.toValue = CGPoint.zero
        burst.timingFunction = CAMediaTimingFunction(controlPoints: 0.1, 0.8, 0, 1)
        burst.duration = duration
        paper.add(burst, forKey: "burst")

        let rain = CABasicAnimation(keyPath: "position.y")
        rain.isAdditive = true
        rain.fromValue = rainHeight
        rain.toValue = 0
        rain.timingFunction = CAMediaTimingFunction(controlPoints: 0.12, 0, 0.39, 0)
        rain.beginTime = CACurrentMediaTime() + rainDelay
        rain.fillMode = .backwards
        rain.duration = rainDuration
        paper.add(rain, forKey: "rain")

        for axis in ["x", "z"] {
            let spin = CABasicAnimation(keyPath: "transform.rotation." + axis)
            spin.fromValue = 0
            spin.toValue = (Bool.random() ? 2 : -2) * Double.pi
            spin.duration = .random(in: 0.501...2.201)
            spin.repeatCount = .infinity
            paper.add(spin, forKey: axis)
        }
    }
}
