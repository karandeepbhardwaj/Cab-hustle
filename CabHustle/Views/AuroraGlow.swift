import SwiftUI

/// Light that runs around the edge of the screen while fares are being read.
///
/// The soft edge is blurred once and kept as an image. Each frame only moves the colours underneath it,
/// so the glow can stay on for a whole Live session without slowing the app or draining the battery.
struct AuroraGlow: View {
    /// Stays in the view tree while off, so turning it on is a plain fade that can't be dropped.
    var isOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Time is measured from here: angles counted from 2001 are too big for the gradient's
    /// precision, and it collapses to one colour.
    @State private var start = Date.now
    @State private var edge: Image?

    var body: some View {
        GeometryReader { proxy in
            // Phones with a Home indicator have rounded screens; the SE doesn't.
            let radius: CGFloat = proxy.safeAreaInsets.bottom > 0 ? 55 : 0
            let size = CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                              height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !isOn)) { context in
                let time = reduceMotion ? 0 : context.date.timeIntervalSince(start)
                ZStack {
                    colours(at: time * 0.7)
                    colours(at: 2 - time * 0.9).opacity(0.45)
                }
                .opacity(reduceMotion ? 0.8 : 0.86 + 0.14 * sin(time * 2.1))
            }
            .mask { edge?.resizable() }
            .ignoresSafeArea()
            .task(id: size) { edge = Self.drawEdge(size: size, radius: radius) }
        }
        .opacity(isOn ? 1 : 0)
        .animation(.easeInOut(duration: 0.5), value: isOn)
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Each band drifts at its own pace, so the colours swell and thin instead of just spinning.
    private func colours(at time: Double) -> some View {
        let count = Double(Theme.aurora.count)
        var stops = Theme.aurora.enumerated().map { index, color in
            let drift = index == 0 ? 0 : 0.055 * sin(time * 1.3 + Double(index) * 1.7)
            return Gradient.Stop(color: color, location: Double(index) / count + drift)
        }
        stops.append(.init(color: Theme.aurora[0], location: 1))
        return AngularGradient(stops: stops, center: .center, angle: .radians(time))
    }

    private static func drawEdge(size: CGSize, radius: CGFloat) -> Image? {
        guard size.width > 0, size.height > 0 else { return nil }
        func ring(_ width: CGFloat, blur: CGFloat, opacity: Double) -> some View {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(.white, lineWidth: width)
                .blur(radius: blur)
                .opacity(opacity)
        }
        let renderer = ImageRenderer(content: ZStack {
            ring(64, blur: 38, opacity: 0.55)
            ring(26, blur: 14, opacity: 0.6)
            ring(9, blur: 5, opacity: 0.8)
            ring(3, blur: 0.8, opacity: 1)
        }.frame(width: size.width, height: size.height))
        renderer.scale = 2
        return renderer.uiImage.map { Image(uiImage: $0) }
    }
}

#Preview {
    AuroraGlow().background(Theme.ink)
}
