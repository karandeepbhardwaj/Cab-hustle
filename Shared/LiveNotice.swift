import UserNotifications

/// What the recorder tells you while you're in another app. Tapping one opens the app named under `openKey`.
enum LiveNotice {
    static let openKey = "open"

    static func content(for event: LiveTracker.Event) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.sound = .default
        switch event {
        case .found(let quote):
            let next = quote.provider.other
            content.title = "\(quote.provider.name) is \(quote.fare.text)"
            content.body = "Tap to check \(next.name)."
            content.userInfo = [openKey: next.rawValue]
        case .verdict(let verdict):
            let prices = "Uber \(verdict.uber.fare.text), Lyft \(verdict.lyft.fare.text)."
            if let winner = verdict.winner {
                content.title = "\(winner.provider.name) is \(Fare.format(verdict.savingCents)) cheaper"
                content.body = "\(prices) Tap to open \(winner.provider.name)."
                content.userInfo = [openKey: winner.provider.rawValue]
            } else {
                content.title = "Same price on both"
                content.body = prices
            }
        }
        return content
    }
}
