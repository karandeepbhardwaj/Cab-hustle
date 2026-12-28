import ReplayKit
import SwiftUI

struct LivePanel: View {
    let live: LiveMode
    let trip: Trip

    @State private var category: RideCategory = .standard

    private var duel: Duel { live.duel(category) }
    /// The app you haven't looked at yet.
    private var missing: Provider? { Provider.allCases.first { duel[$0] == nil } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if live.categories.count > 1 {
                CategoryPicker(categories: live.categories, selection: $category) { live.duel($0).cheapest?.fare.cents }
            }
            HStack(alignment: .top, spacing: 12) {
                ForEach(Provider.allCases) { provider in
                    FareCard(provider: provider, quote: duel[provider], checkedAt: live.quote(provider, category)?.date,
                             problem: live.isRecording ? ("Not seen yet", "Open \(provider.name)") : ("Not seen yet", ""),
                             isWinner: duel.winner?.provider == provider,
                             isSelected: duel.winner?.provider == provider) {
                        Task { await provider.openApp(for: trip) }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if hasTrend {
                PriceChart(points: points).frame(height: 84).padding(14).card()
            }

            Text(hint)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)

            if !live.isRecording {
                // Off by default, and apps can't read or change it.
                Label("To see alerts while recording, turn on Settings › Notifications › Screen Sharing › Allow Notifications.",
                      systemImage: "bell.badge")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }

            mainButton
        }
        .animation(.smooth, value: live.snapshot)
        .animation(.smooth, value: live.isRecording)
        .onChange(of: live.categories) { _, categories in
            if !categories.contains(category), let first = categories.first { category = first }
        }
    }

    private var points: [PricePoint] {
        live.snapshot?.history.filter { $0.category == category } ?? []
    }

    private var hasTrend: Bool {
        Provider.allCases.contains { provider in points.filter { $0.provider == provider }.count > 1 }
    }

    private var headline: String {
        if let winner = duel.winner { return "\(winner.provider.name) saves you \(Fare.format(duel.savingCents))" }
        if duel.uber != nil, duel.lyft != nil { return "Same price" }
        if let missing, duel.cheapest != nil { return "Now check \(missing.name)" }
        return live.isRecording ? "Watching" : "Go live"
    }

    private var hint: String {
        live.isRecording
            ? "Flip between the apps as much as you like. Come back here any time to see which is cheaper."
            : "Start a screen recording, then open each app. Fares are read as they appear, and nothing is saved."
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.display(.title2))
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("headline")
                Text("To \(trip.destination.name)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer()
            Button { live.finish() } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 36, height: 36)
                    .background(.white.opacity(0.08), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("End live")
        }
    }

    @ViewBuilder private var mainButton: some View {
        if !live.isRecording {
            BroadcastButton()
        } else if let missing {
            Button("Open \(missing.name)") { Task { await missing.openApp(for: trip) } }
                .buttonStyle(PrimaryButtonStyle(tint: missing.color))
        } else if let best = duel.cheapest {
            Button { Task { await best.provider.openApp(for: trip) } } label: {
                Text("Book \(best.provider.name) · \(best.fare.text)").contentTransition(.numericText())
            }
            .buttonStyle(PrimaryButtonStyle(tint: best.provider.color))
            .accessibilityIdentifier("book")
        }
    }
}

/// iOS only lets its own button start a system-wide recording, so it sits invisibly over ours.
private struct BroadcastButton: View {
    var body: some View {
        Label("Start recording", systemImage: "record.circle")
            .font(.headline)
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Theme.mint, in: .capsule)
            .accessibilityHidden(true)
            .overlay { SystemPicker() }
    }

    private struct SystemPicker: UIViewRepresentable {
        func makeUIView(context: Context) -> Container { Container() }
        func updateUIView(_ uiView: Container, context: Context) {}
    }

    private final class Container: UIView {
        private let picker = RPSystemBroadcastPickerView()

        init() {
            super.init(frame: .zero)
            picker.preferredExtension = Bundle.main.bundleIdentifier.map { $0 + ".live" }
            picker.showsMicrophoneButton = false
            addSubview(picker)
            for case let button as UIButton in picker.subviews {
                button.setImage(nil, for: .normal)
                button.accessibilityLabel = "Start recording"
            }
        }

        required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

        override func layoutSubviews() {
            super.layoutSubviews()
            picker.frame = bounds
            // The tappable part is normally icon-sized. Fill the whole button instead.
            picker.subviews.forEach { $0.frame = picker.bounds }
        }
    }
}
