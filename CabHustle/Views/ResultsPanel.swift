import Charts
import PhotosUI
import SwiftUI

struct ResultsPanel: View {
    @Bindable var hunt: FareHunt
    @Binding var sheet: SourceSheet?

    @State private var picked: Provider?
    @State private var screenshot: PhotosPickerItem?

    private var duel: Duel { hunt.duel }
    private var selected: Quote? { picked.flatMap { duel[$0] } ?? duel.cheapest }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if hunt.categories.count > 1 {
                CategoryPicker(categories: hunt.categories, selection: $hunt.category) { hunt.duel($0).cheapest?.fare.cents }
            }
            HStack(alignment: .top, spacing: 12) {
                ForEach(Provider.allCases) { provider in
                    FareCard(provider: provider, quote: duel[provider], checkedAt: hunt.source(provider).checkedAt,
                             isWorking: hunt.source(provider).status.isWorking, problem: problem(provider),
                             isWinner: duel.winner?.provider == provider,
                             isSelected: selected?.provider == provider && duel.uber != nil && duel.lyft != nil) {
                        if duel[provider] != nil {
                            withAnimation(.snappy) { picked = provider }
                        } else {
                            recover(provider)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if hunt.lyft.quotes.isEmpty {
                PhotosPicker(selection: $screenshot, matching: .screenshots) {
                    Label("Use a Lyft screenshot", systemImage: "photo.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
            }

            if hunt.uber.status == .ready || hunt.isWatching || !hunt.categories.isEmpty { watchCard }

            if let selected, let trip = hunt.trip {
                Button { book(selected.provider, trip) } label: {
                    Text("Book \(selected.provider.name) · \(selected.fare.text)")
                        .contentTransition(.numericText())
                }
                .buttonStyle(PrimaryButtonStyle(tint: selected.provider.color))
                .accessibilityIdentifier("book")
            } else {
                Button("Try again") { hunt.refresh() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(hunt.isChecking)
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
        .onChange(of: hunt.category) { picked = nil }
        .onChange(of: screenshot) { _, item in
            guard let item else { return }
            screenshot = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data)?.cgImage else { return }
                await hunt.receiveScreenshot(image)
            }
        }
    }

    // MARK: Header

    private var headline: String {
        guard duel.cheapest != nil else { return "No fares yet" }
        if let winner = duel.winner {
            return "\(winner.provider.name) saves you \(Fare.format(duel.savingCents))"
        }
        if duel.uber != nil, duel.lyft != nil { return "Same price" }
        return "Only \(duel.cheapest!.provider.name) so far"
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(headline)
                    .font(.display(.title2))
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("headline")
                if let trip = hunt.trip {
                    Text("To \(trip.destination.name)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
            }
            .animation(.smooth, value: headline)
            Spacer()
            Button { hunt.finish() } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 36, height: 36)
                    .background(.white.opacity(0.08), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("New trip")
        }
    }

    // MARK: Watching

    private var watchCard: some View {
        let points = hunt.points(for: hunt.category)
        let hasTrend = Set(points.map(\.date)).count > 1
        return VStack(spacing: 12) {
            if hasTrend { PriceChart(points: points).frame(height: 84) }
            HStack(spacing: 12) {
                watchStatus
                Spacer(minLength: 0)
                Button("Check both again", systemImage: "arrow.clockwise") { hunt.refresh() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(PillButtonStyle(isRound: true))
                    .disabled(hunt.isChecking)
                Button(hunt.isWatching ? "Stop" : "Watch Uber",
                       systemImage: hunt.isWatching ? "stop.fill" : "waveform.path.ecg") {
                    hunt.isWatching ? hunt.stopWatching() : hunt.startWatching()
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .padding(14)
        .card()
        .animation(.smooth, value: hasTrend)
    }

    @ViewBuilder private var watchStatus: some View {
        VStack(alignment: .leading, spacing: 2) {
            if hunt.isChecking {
                Text("Checking again…").font(.subheadline.weight(.medium))
            } else if let next = hunt.nextCheck {
                HStack(spacing: 4) {
                    Text("Next check")
                    Text(timerInterval: Date.now...max(next, .now), countsDown: true).monospacedDigit()
                }
                .font(.subheadline.weight(.medium))
            } else if let checked = hunt.lastChecked {
                Text("Checked \(checked, format: .dateTime.hour().minute())").font(.subheadline.weight(.medium))
            }
            if let low = hunt.lowest(for: hunt.category), Set(hunt.history.map(\.date)).count > 1 {
                Text("Low: \(low.provider.name) \(Fare.format(low.cents))")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
            } else {
                Text("Fares change fast")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    // MARK: Actions

    private func problem(_ provider: Provider) -> (title: String, action: String) {
        switch hunt.source(provider).status {
        case .needsSetup: ("One-time setup", "Set up")
        case .needsSignIn: ("Signed out", "Sign in")
        case .needsYou: ("Couldn't find a fare", "Open page")
        case .unavailable: ("No rides right now", "Try again")
        case .failed(let message): (message, "Try again")
        case .ready: ("Didn't see this ride", provider == .uber ? "Open page" : "Check again")
        case .idle: ("Not checked", "Check")
        case .loading: ("Reading fares", "")
        }
    }

    private func recover(_ provider: Provider) {
        switch hunt.source(provider).status {
        case .needsSetup: sheet = .lyftSetup
        case .needsSignIn, .needsYou: sheet = .uberPage
        case .failed, .unavailable, .idle: hunt.retry(provider)
        case .loading: break
        case .ready: if provider == .uber { sheet = .uberPage } else { hunt.retry(.lyft) }
        }
    }

    private func book(_ provider: Provider, _ trip: Trip) {
        hunt.stopWatching()
        Task { await provider.openApp(for: trip) }
    }
}

struct FareCard: View {
    let provider: Provider
    let quote: Quote?
    let checkedAt: Date?
    var isWorking = false
    /// Shown when there's no fare: what's going on, and what tapping does about it.
    let problem: (title: String, action: String)
    let isWinner: Bool
    let isSelected: Bool
    let action: () -> Void

    /// Fares go stale quickly, so say so once one is a couple of minutes old.
    private var age: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            if let checked = checkedAt, context.date.timeIntervalSince(checked) >= 120 {
                Text("\(Int(context.date.timeIntervalSince(checked) / 60)) min old")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.aurora[4])
            }
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ProviderBadge(provider: provider, size: 26)
                    Text(provider.name).font(.headline).lineLimit(1)
                    Spacer(minLength: 0)
                    if isWinner {
                        Text("Lower")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.black)
                            .fixedSize()
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Theme.mint, in: .capsule)
                    }
                }
                if let quote {
                    Text(quote.fare.text)
                        .font(.display(.title))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(quote.fare.cents)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text([quote.rideName, quote.etaMinutes.map { "\($0) min away" }].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(2)
                    age
                } else {
                    Text(problem.title)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    if !problem.action.isEmpty {
                        Text(problem.action).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.mint)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card(highlight: isSelected ? provider.color : nil)
            .contentShape(.rect)
            .opacity(isWorking ? 0.6 : 1)
            .animation(.smooth, value: quote)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("fare-\(provider.rawValue)")
    }
}

struct PriceChart: View {
    let points: [PricePoint]

    private var range: ClosedRange<Double> {
        let dollars = points.map { Double($0.cents) / 100 }
        let low = dollars.min() ?? 0, high = dollars.max() ?? 1
        let padding = max((high - low) * 0.25, 0.5)
        return (low - padding)...(high + padding)
    }

    var body: some View {
        Chart(points) { point in
            LineMark(x: .value("Time", point.date), y: .value("Fare", Double(point.cents) / 100))
                .foregroundStyle(by: .value("App", point.provider.name))
                .lineStyle(.init(lineWidth: 2.5, lineCap: .round))
                .interpolationMethod(.linear)
            PointMark(x: .value("Time", point.date), y: .value("Fare", Double(point.cents) / 100))
                .foregroundStyle(by: .value("App", point.provider.name))
                .symbolSize(28)
        }
        .chartForegroundStyleScale([Provider.uber.name: Provider.uber.color, Provider.lyft.name: Provider.lyft.color])
        .chartYScale(domain: range)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(.white.opacity(0.08))
                AxisValueLabel {
                    if let dollars = value.as(Double.self) {
                        Text("$\(dollars, format: .number.precision(.fractionLength(0...1)))").foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .accessibilityLabel("Fares since your first check")
    }
}

struct CategoryPicker: View {
    let categories: [RideCategory]
    @Binding var selection: RideCategory
    let price: (RideCategory) -> Int?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(categories) { category in
                    let isOn = selection == category
                    Button {
                        withAnimation(.snappy) { selection = category }
                    } label: {
                        HStack(spacing: 6) {
                            Text(category.title)
                            if let cents = price(category) {
                                Text(Fare.format(cents)).monospacedDigit().opacity(0.65)
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isOn ? .black : .white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(isOn ? .white : .white.opacity(0.08), in: .capsule)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -20)
    }
}
