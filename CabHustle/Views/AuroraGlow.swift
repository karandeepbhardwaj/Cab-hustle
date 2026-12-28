import SwiftUI

/// Light that runs around the edge of the screen while fares are being read.
struct AuroraGlow: View {
    /// Stays in the view tree while off, so turning it on is a plain fade that can't be dropped.
    var isOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Time is measured from here: angles counted from 2001 are too big for the gradient's
    /// precision, and it collapses to one colour.
    @State private var start = Date.now

    var body: some View {
        GeometryReader { proxy in
            // Phones with a Home indicator have rounded screens; the SE doesn't.
            let radius: CGFloat = proxy.safeAreaInsets.bottom > 0 ? 55 : 0
            TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || !isOn)) { context in
                let time = reduceMotion ? 0 : context.date.timeIntervalSince(start)
                ZStack {
                    ring(radius, width: 64, blur: 38, time: time * 0.6, opacity: 0.55)
                    ring(radius, width: 26, blur: 14, time: -time * 0.85 + 2, opacity: 0.7)
                    ring(radius, width: 9, blur: 5, time: time * 1.1 + 4, opacity: 0.9)
                    ring(radius, width: 3, blur: 0.8, time: time * 1.1 + 4, opacity: 1)
                }
                .compositingGroup()
                .opacity(reduceMotion ? 0.8 : 0.86 + 0.14 * sin(time * 2.1))
            }
            .ignoresSafeArea()
        }
        .opacity(isOn ? 1 : 0)
        .animation(.easeInOut(duration: 0.5), value: isOn)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ring(_ radius: CGFloat, width: CGFloat, blur: CGFloat, time: Double, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .stroke(AngularGradient(stops: stops(at: time), center: .center, angle: .radians(time)), lineWidth: width)
            .blur(radius: blur)
            .opacity(opacity)
    }

    /// Each band drifts at its own pace, so the colours swell and thin instead of just spinning.
    private func stops(at time: Double) -> [Gradient.Stop] {
        let count = Double(Theme.aurora.count)
        var stops = Theme.aurora.enumerated().map { index, color in
            let drift = index == 0 ? 0 : 0.055 * sin(time * 0.9 + Double(index) * 1.7)
            return Gradient.Stop(color: color, location: Double(index) / count + drift)
        }
        stops.append(.init(color: Theme.aurora[0], location: 1))
        return stops
    }
}

#Preview {
    AuroraGlow().background(Theme.ink)
}
