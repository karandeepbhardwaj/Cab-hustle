import Observation
import UIKit
import UserNotifications

/// The app's side of Live: hands the trip to the recorder and shows what it has read.
@MainActor @Observable
final class LiveMode: NSObject {
    static let shared = LiveMode()

    private(set) var trip: Trip?
    private(set) var snapshot: LiveStore.Snapshot?
    private(set) var isRecording = false

    @ObservationIgnored private let store = LiveStore()
    @ObservationIgnored private var poll: Task<Void, Never>?
    #if DEBUG
    @ObservationIgnored private var fixtureTracker = LiveTracker()
    #endif

    override init() {
        super.init()
        // iOS may have closed the app while you were in the others. Pick up where you left off.
        if let session = store.session, let snapshot = store.snapshot, Self.isFresh(snapshot) {
            trip = session.trip
            startPolling()
        }
    }

    func start(_ trip: Trip) {
        self.trip = trip
        snapshot = nil
        isRecording = false
        store.snapshot = nil
        #if DEBUG
        fixtureTracker = LiveTracker()
        #endif
        store.session = LiveStore.Session(trip: trip, startedAt: .now)
        #if DEBUG
        if Fixtures.isActive { return }
        #endif
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        startPolling()
    }

    func open(_ provider: Provider) async {
        guard let trip = trip ?? store.session?.trip else { return }
        #if DEBUG
        if Fixtures.isActive { return await showFixture(provider) }
        #endif
        await provider.openApp(for: trip)
    }

    /// Removing the session tells the recorder to stop.
    func finish() {
        poll?.cancel()
        store.session = nil
        store.snapshot = nil
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        trip = nil
        snapshot = nil
        isRecording = false
    }

    func quote(_ provider: Provider, _ category: RideCategory) -> LiveQuote? {
        snapshot?.quotes.first { $0.quote.provider == provider && $0.quote.category == category }
    }

    func duel(_ category: RideCategory) -> Duel {
        Duel(category: category, uber: quote(.uber, category)?.quote, lyft: quote(.lyft, category)?.quote)
    }

    /// Kinds of ride seen so far, with the ones you can compare first.
    var categories: [RideCategory] {
        let seen = RideCategory.allCases.filter { duel($0).cheapest != nil }
        func isPair(_ category: RideCategory) -> Bool { duel(category).uber != nil && duel(category).lyft != nil }
        return seen.filter(isPair) + seen.filter { !isPair($0) }
    }

    private static func isFresh(_ snapshot: LiveStore.Snapshot) -> Bool {
        Date.now.timeIntervalSince(snapshot.heartbeat) < 6
    }

    private func startPolling() {
        poll?.cancel()
        poll = Task {
            while !Task.isCancelled {
                let latest = store.snapshot
                if latest?.quotes != snapshot?.quotes || latest?.history != snapshot?.history { snapshot = latest }
                let recording = latest.map(Self.isFresh) ?? false
                if recording != isRecording { isRecording = recording }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    #if DEBUG
    /// Stands in for opening an app: runs a drawn screen through the same reader and tracker the recorder uses.
    private func showFixture(_ provider: Provider) async {
        let seenBefore = fixtureTracker.quotes.contains { $0.quote.provider == provider }
        let screen = switch provider {
        case .uber: Fixtures.uberScreen(standard: seenBefore ? "$46.20" : "$52.64")
        case .lyft: Fixtures.lyftScreen()
        }
        let lines = await Task.detached { (try? ScreenshotReader.recognize(screen, level: .fast)) ?? [] }.value
        guard trip != nil else { return }
        for _ in 0..<2 { _ = fixtureTracker.ingest(lines) }
        isRecording = true
        snapshot = LiveStore.Snapshot(quotes: fixtureTracker.quotes, history: fixtureTracker.history, heartbeat: .now)
    }
    #endif
}

extension LiveMode: UNUserNotificationCenterDelegate {
    func listenForNotificationTaps() {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let name = response.notification.request.content.userInfo[LiveNotice.openKey] as? String
        await openFromNotification(name.flatMap(Provider.init(rawValue:)))
    }

    /// No banner while Cab Hustle is open: the same news is already on screen.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }

    private func openFromNotification(_ provider: Provider?) async {
        guard let provider else { return }
        await open(provider)
    }
}
