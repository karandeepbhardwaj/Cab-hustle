import Observation
import SwiftUI

/// Runs both providers at once, keeps the price history and re-checks while you watch.
@MainActor @Observable
final class FareHunt {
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
    /// Goes up each time the best fare drops while watching.
    private(set) var dropCount = 0
    var category: RideCategory = .standard

    let sessions: [Provider: ProviderSession]
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?

    init() {
        sessions = Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, ProviderSession(provider: $0)) })
    }

    func session(_ provider: Provider) -> ProviderSession { sessions[provider]! }

    // MARK: Results

    /// Categories with a fare from either side. Ones you can actually compare come first.
    var categories: [RideCategory] {
        let available = RideCategory.allCases.filter { duel($0).cheapest != nil }
        return available.filter { isComparable($0) } + available.filter { !isComparable($0) }
    }

    var duel: Duel { duel(category) }

    func duel(_ category: RideCategory) -> Duel {
        func quote(_ provider: Provider) -> Quote? {
            session(provider).quotes.first { $0.category == category }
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
        sessions.values.forEach { $0.reset() }
        phase = .hunting
        checkTask = Task {
            await check(Provider.allCases)
            guard !Task.isCancelled else { return }
            if !categories.contains(category), let first = categories.first { category = first }
            phase = .results
        }
    }

    func refresh() {
        guard !isChecking, phase == .results else { return }
        checkTask = Task { await check(Provider.allCases) }
    }

    func retry(_ provider: Provider) {
        guard phase == .results, !session(provider).status.isWorking else { return }
        checkTask = Task {
            await check([provider])
            if !Task.isCancelled, !categories.contains(category), let first = categories.first { category = first }
        }
    }

    /// After you've had the page open: keep the fares if they're showing, otherwise load the trip again.
    func pageClosed(_ provider: Provider) {
        Task {
            let foundFares = await session(provider).readNow()
            guard phase == .results else { return }
            if foundFares {
                record([provider])
                if !categories.contains(category), let first = categories.first { category = first }
            } else if session(provider).status != .ready {
                retry(provider)
            }
        }
    }

    func cancel() {
        stopWatching()
        checkTask?.cancel()
        checkTask = nil
        isChecking = false
        sessions.values.forEach { $0.webView.stopLoading() }
    }

    func finish() {
        cancel()
        phase = .planning
        trip = nil
    }

    private func check(_ providers: [Provider]) async {
        guard let trip else { return }
        isChecking = true
        await withTaskGroup(of: Void.self) { group in
            for provider in providers {
                let session = session(provider)
                group.addTask { await session.fetch(trip) }
            }
        }
        guard !Task.isCancelled else { return }
        record(providers)
        isChecking = false
    }

    private func record(_ providers: [Provider]) {
        let now = Date.now
        for provider in providers where session(provider).status == .ready {
            for quote in session(provider).quotes {
                history.append(PricePoint(provider: provider, category: quote.category,
                                          cents: quote.fare.cents, date: now))
            }
            lastChecked = now
        }
    }

    // MARK: Watching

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
                let before = duel.cheapest?.fare.cents
                // Its own task, so tapping Stop lets a check that's under way finish.
                let recheck = Task { await check(Provider.allCases) }
                checkTask = recheck
                await recheck.value
                if Task.isCancelled { return }
                if let before, let after = duel.cheapest?.fare.cents, after < before { dropCount += 1 }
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
