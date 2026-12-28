import AppIntents
import UIKit
import UniformTypeIdentifiers

/// First action in the Shortcut: which link to open.
struct GetTripLink: AppIntent {
    static let title: LocalizedStringResource = "Get Trip Link"
    static let description = IntentDescription("Gives the Lyft link for the trip you're comparing.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<URL> {
        guard let trip = FareHunt.shared.trip else { throw ActionError.noTrip }
        return .result(value: Provider.lyft.appURL(for: trip))
    }
}

/// Last action in the Shortcut: brings Cab Hustle back and reads the screenshot.
struct ReadFares: AppIntent {
    static let title: LocalizedStringResource = "Read Fares"
    static let description = IntentDescription("Reads Lyft's fares from a screenshot and compares them.")
    static let openAppWhenRun = true

    @Parameter(title: "Screenshot", supportedContentTypes: [.image], inputConnectionBehavior: .connectToPreviousIntentResult)
    var screenshot: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let image = UIImage(data: screenshot.data)?.cgImage else { throw ActionError.badImage }
        guard FareHunt.shared.trip != nil else { throw ActionError.noTrip }
        await FareHunt.shared.receiveScreenshot(image)
        return .result()
    }
}

enum ActionError: Error, CustomLocalizedStringResourceConvertible {
    case noTrip, badImage

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noTrip: "Start a comparison in Cab Hustle first."
        case .badImage: "That screenshot couldn't be opened."
        }
    }
}
