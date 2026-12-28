import Observation
import UIKit

/// Lyft closed its ride website, so its fares only exist inside its app. iOS won't let us look
/// in there, but it will let a Shortcut open Lyft, take a screenshot and hand it to us.
@MainActor @Observable
final class AppHop: FareSource {
    static let shortcutName = "Cab Hustle"
    private static let readyKey = "lyftShortcutReady"

    let provider: Provider
    private(set) var status: SessionStatus = .idle
    private(set) var quotes: [Quote] = []
    private(set) var checkedAt: Date?
    var isSetUp: Bool {
        didSet { UserDefaults.standard.set(isSetUp, forKey: Self.readyKey) }
    }

    @ObservationIgnored private var waiting: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var giveUp: Task<Void, Never>?

    init(provider: Provider) {
        self.provider = provider
        isSetUp = UserDefaults.standard.bool(forKey: Self.readyKey)
    }

    func reset() {
        finish(.idle)
        quotes = []
        checkedAt = nil
    }

    /// Leaves for the other app and returns once the screenshot has been read, or we're back without one.
    func fetch(_ trip: Trip) async {
        guard isSetUp else {
            status = .needsSetup
            return
        }
        finish(.idle)
        status = .loading
        #if DEBUG
        if Fixtures.isActive {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { await receive(Fixtures.lyftScreen()) }
            return
        }
        #endif
        var link = URLComponents(string: "shortcuts://run-shortcut")!
        link.queryItems = [URLQueryItem(name: "name", value: Self.shortcutName)]
        guard await UIApplication.shared.open(link.url!) else {
            fail("Shortcuts isn't installed")
            return
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiting = $0 }
        } onCancel: {
            Task { @MainActor in self.finish(self.quotes.isEmpty ? .idle : .ready) }
        }
    }

    /// Reads a screenshot from the Shortcut, or one you picked yourself.
    func receive(_ image: CGImage) async {
        giveUp?.cancel()
        status = .loading
        let found = (try? await ScreenshotReader.quotes(in: image, from: provider)) ?? []
        if found.isEmpty {
            fail("No fare on screen")
        } else {
            quotes = found
            checkedAt = .now
            finish(.ready)
        }
    }

    /// You're back in Cab Hustle. The screenshot should land right behind you; if it doesn't, stop waiting.
    func appBecameActive() {
        guard waiting != nil else { return }
        giveUp?.cancel()
        giveUp = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { fail("Didn't get a fare") }
        }
    }

    func appLeft() { giveUp?.cancel() }

    private func fail(_ message: String) {
        quotes = [] // Never leave an old fare up as if it were current.
        checkedAt = nil
        finish(.failed(message))
    }

    private func finish(_ status: SessionStatus) {
        self.status = status
        giveUp?.cancel()
        giveUp = nil
        waiting?.resume()
        waiting = nil
    }
}
