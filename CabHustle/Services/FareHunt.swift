import Observation
import SwiftUI

/// Checks Uber, then hops over to Lyft, and keeps the price history while you watch.
@MainActor @Observable
final class FareHunt {
    static let shared = FareHunt()

    enum Phase { case planning, hunting, results }

    static let watchInterval: Int = {
        #if DEBUG
        if Fixtures.isActive { return 3 }
        #endif
        return 45
    }()
    static let watchLimit: TimeInterval = 10 * 60

    private(set) var phase: Phase = .planning
    private(set) var trip: Trip?
    private(set) var history: [PricePoint] = []
    private(set) var lastChecked: Date?
    private(set) var isChecking = false
    private(set) var isWatching = false
    private(set) var nextCheck: Date?
    /// Goes up each time Uber's fare drops while watching.
    private(set) var dropCount = 0
    var category: RideCategory = .standard

    let uber = ProviderSession(provider: .uber)
    let lyft = AppHop(provider: .lyft)
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?

    func source(_ provider: Provider) -> any FareSource { provider == .uber ? uber : lyft }

    // MARK: Results

    /// Categories with a fare from either side. Ones you can actually compare come first.
    var categories: [RideCategory] {
        let available = RideCategory.allCases.filter { duel($0).cheapest != nil }
        return available.filter { isComparable($0) } + available.filter { !isComparable($0) }
    }

    var duel: Duel { duel(category) }

    func duel(_ category: RideCategory) -> Duel {
        func quote(_ provider: Provider) -> Quote? {
            source(provider).quotes.first { $0.category == category }
        }
        return Duel(category: category, uber: quote(.uber), lyft: quote(.lyft))
    }

    private func isComparable(_ category: RideCategory) -> Bool {
        let duel = duel(category)
        return duel.uber != nil && duel.lyft != nil
    }

    func points(for category: RideCategory) -> [PricePoint] {
        history.filter { $0.category == category }
    }

    func lowest(for category: RideCategory) -> PricePoint? {
        points(for: category).min { $0.cents < $1.cents }
    }

    // MARK: Running

    func start(_ trip: Trip) {
        cancel()
        self.trip = trip
        history = []
        lastChecked = nil
        category = .standard
        Provider.allCases.forEach { source($0).reset() }
        phase = .hunting
        checkTask = Task {
            await check(Provider.allCases)
            guard !Task.isCancelled else { return }
            settleCategory()
            phase = .results
        }
    }

    func refresh() {
        guard !isChecking, phase == .results else { return }
        checkTask = Task { await check(Provider.allCases) }
    }

    func retry(_ provider: Provider) {
        guard phase == .results, !isChecking else { return }
        checkTask = Task {
            await check([provider])
            if !Task.isCancelled { settleCategory() }
        }
    }

    /// After you've had Uber's page open: keep the fares if they're showing, otherwise load the trip again.
    func pageClosed() {
        Task {
            let foundFares = await uber.readNow()
            guard phase == .results else { return }
            if foundFares {
                record([.uber])
                settleCategory()
            } else if uber.status != .ready {
                retry(.uber)
            }
        }
    }

    /// A Lyft screenshot, either from the Shortcut or one you picked.
    func receiveScreenshot(_ image: CGImage) async {
        await lyft.receive(image)
        // While a check is running, it records the result itself.
        if !isChecking {
            record([.lyft])
            settleCategory()
        }
    }

    private func settleCategory() {
        if !categories.contains(category), let first = categories.first { category = first }
    }

    func cancel() {
        stopWatching()
        checkTask?.cancel()
        checkTask = nil
        isChecking = false
        uber.webView.stopLoading()
    }

    func finish() {
        cancel()
        phase = .planning
        trip = nil
    }

    private func check(_ providers: [Provider]) async {
        guard let trip else { return }
        isChecking = true
        // In order: iOS pauses Uber's page once we leave for Lyft.
        for provider in providers {
            await source(provider).fetch(trip)
            if Task.isCancelled { return }
        }
        guard !Task.isCancelled else { return }
        record(providers)
        isChecking = false
    }

    private func record(_ providers: [Provider]) {
        let now = Date.now
        for provider in providers where source(provider).status == .ready {
            for quote in source(provider).quotes {
                history.append(PricePoint(provider: provider, category: quote.category,
                                          cents: quote.fare.cents, date: now))
            }
            lastChecked = now
        }
    }

    // MARK: Watching

    /// Uber only. Checking Lyft means leaving for its app, which shouldn't happen on a timer.
    func startWatching() {
        guard !isWatching, phase == .results else { return }
        isWatching = true
        UIApplication.shared.isIdleTimerDisabled = true
        let end = Date.now + Self.watchLimit
        watchTask = Task {
            while !Task.isCancelled, Date.now < end {
                nextCheck = .now + Double(Self.watchInterval)
                try? await Task.sleep(for: .seconds(Self.watchInterval))
                if Task.isCancelled { return }
                nextCheck = nil
                // One provider may be mid-retry.
                while isChecking, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
                if Task.isCancelled { return }
                let before = duel.uber?.fare.cents
                // Its own task, so tapping Stop lets a check that's under way finish.
                let recheck = Task { await check([.uber]) }
                checkTask = recheck
                await recheck.value
                if Task.isCancelled { return }
                if let before, let after = duel.uber?.fare.cents, after < before { dropCount += 1 }
            }
            stopWatching()
        }
    }

    func stopWatching() {
        watchTask?.cancel()
        watchTask = nil
        isWatching = false
        nextCheck = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
