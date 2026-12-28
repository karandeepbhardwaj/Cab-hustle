import SwiftUI

struct HuntingPanel: View {
    let hunt: FareHunt

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Checking both").font(.display(.title))
                if let trip = hunt.trip {
                    Text("To \(trip.destination.name)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            HStack(spacing: 12) {
                ForEach(Provider.allCases) { LaneCard(session: hunt.session($0)) }
            }
            Button("Cancel") { hunt.finish() }
                .font(.headline)
                .foregroundStyle(.white.opacity(0.8))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
    }
}

private struct LaneCard: View {
    let session: ProviderSession

    private var fare: String? {
        (session.quotes.first { $0.category == .standard } ?? session.quotes.first)?.fare.text
    }

    private var note: String {
        switch session.status {
        case .idle, .loading: "Reading fares"
        case .ready: "Got it"
        case .needsSignIn: "Sign in needed"
        case .needsYou: "Needs a look"
        case .unavailable: "No rides"
        case .failed: "Couldn't load"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                ProviderBadge(provider: session.provider, size: 28)
                Text(session.provider.name).font(.headline)
            }
            ZStack(alignment: .leading) {
                Text(fare ?? "$00.00")
                    .font(.display(.title2))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .opacity(fare == nil ? 0 : 1)
                if fare == nil, session.status.isWorking { Shimmer().frame(height: 22) }
            }
            Text(note).font(.footnote).foregroundStyle(.white.opacity(0.65))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(highlight: session.status == .ready ? session.provider.color.opacity(0.6) : nil)
        .animation(.smooth, value: session.status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.provider.name): \(fare ?? note)")
    }
}

private struct Shimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            let x = reduceMotion ? 0 : phase * 2.4 - 1.2
            Capsule()
                .fill(.white.opacity(0.1))
                .overlay {
                    Capsule().fill(LinearGradient(colors: [.clear, .white.opacity(0.3), .clear],
                                                  startPoint: .init(x: x - 0.4, y: 0.5), endPoint: .init(x: x + 0.4, y: 0.5)))
                }
        }
    }
}
