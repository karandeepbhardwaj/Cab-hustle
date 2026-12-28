import Observation
import UIKit
import WebKit

enum SessionStatus: Equatable {
    case idle
    case loading
    case ready
    case needsSignIn
    case needsSetup
    case needsYou
    case unavailable
    case failed(String)

    var isWorking: Bool { self == .loading }
}

/// Somewhere fares come from: Uber's web page, or a screenshot of Lyft's app.
@MainActor
protocol FareSource: AnyObject, Observable {
    var provider: Provider { get }
    var status: SessionStatus { get }
    var quotes: [Quote] { get }
    var checkedAt: Date? { get }
    func fetch(_ trip: Trip) async
    func reset()
}

/// A provider's web page, signed in as you, kept alive behind the interface.
@MainActor @Observable
final class ProviderSession: NSObject, FareSource {
    enum Account: String { case unknown, connected, signedOut }

    let provider: Provider
    private(set) var status: SessionStatus = .idle
    private(set) var quotes: [Quote] = []
    private(set) var checkedAt: Date?
    private(set) var account: Account {
        didSet { UserDefaults.standard.set(account.rawValue, forKey: accountKey) }
    }

    @ObservationIgnored let webView: WKWebView
    /// Where the web view lives when it isn't being shown in a sheet.
    @ObservationIgnored weak var stage: UIView?
    @ObservationIgnored private var pageCommitted = false
    @ObservationIgnored private var loadError: String?
    @ObservationIgnored private var fetchID = 0

    private static let extractor: String = {
        guard let url = Bundle.main.url(forResource: "FareExtractor", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            fatalError("FareExtractor.js is missing from the app bundle")
        }
        return source
    }()

    private var accountKey: String { "account.\(provider.rawValue)" }

    init(provider: Provider) {
        self.provider = provider
        account = UserDefaults.standard.string(forKey: "account.\(provider.rawValue)")
            .flatMap(Account.init) ?? .unknown

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1 CabHustle/1.0"
        configuration.allowsInlineMediaPlayback = true
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
    }

    // MARK: Reading fares

    /// Loads the trip and waits until fares appear, or until we know why they won't.
    func fetch(_ trip: Trip) async {
        fetchID += 1
        let id = fetchID
        status = .loading
        load(Provider.uberWebURL(for: trip))
        await readUntilSettled(timeout: .seconds(35))
        // A newer fetch owns the state now.
        guard id == fetchID else { return }
        if Task.isCancelled {
            status = quotes.isEmpty ? .idle : .ready
        } else if status != .ready {
            quotes = [] // Never leave an old fare up as if it were current.
            checkedAt = nil
        }
    }

    private func readUntilSettled(timeout: Duration) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        var previous: PageReading?
        var repeats = 0

        while clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(700))
            if Task.isCancelled { return }
            if let loadError {
                status = .failed(loadError)
                return
            }
            // Until the new page commits, the old page's fares are still in there.
            guard pageCommitted, let reading = await read() else { continue }
            repeats = reading == previous ? repeats + 1 : 0
            previous = reading

            // Fares arrive a few at a time, so wait for two matching looks.
            if repeats >= 1, !reading.quotes(from: provider).isEmpty {
                accept(reading)
                return
            }
            // Pages flash sign-in and empty states while loading. Only believe ones that last.
            guard repeats >= 4 else { continue }
            if reading.challenge {
                status = .needsYou
                return
            }
            if reading.signIn {
                status = .needsSignIn
                account = .signedOut
                return
            }
            if reading.unavailable {
                status = .unavailable
                return
            }
        }
        if !Task.isCancelled { status = .needsYou }
    }

    /// Takes whatever is on the page right now. Used after you've had the page open yourself.
    func readNow() async -> Bool {
        guard let reading = await read() else { return false }
        if !reading.quotes(from: provider).isEmpty {
            accept(reading)
            return true
        }
        if reading.signIn {
            account = .signedOut
        } else if account != .connected, webView.url?.host()?.hasSuffix("\(provider.rawValue).com") == true {
            account = .connected
        }
        return false
    }

    func read() async -> PageReading? {
        guard let json = try? await webView.evaluateJavaScript(Self.extractor) as? String else { return nil }
        return try? JSONDecoder().decode(PageReading.self, from: Data(json.utf8))
    }

    private func accept(_ reading: PageReading) {
        quotes = reading.quotes(from: provider)
        account = .connected
        checkedAt = .now
        status = .ready
    }

    func reset() {
        quotes = []
        checkedAt = nil
        status = .idle
    }

    // MARK: Loading

    func load(_ url: URL) {
        pageCommitted = false
        loadError = nil
        #if DEBUG
        if Fixtures.isActive {
            webView.loadHTMLString(Fixtures.uberPage(), baseURL: Provider.uberHome)
            return
        }
        #endif
        webView.load(URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 25))
    }

    func openHomeIfNeeded() {
        if webView.url == nil { load(Provider.uberHome) }
    }

    func signOut() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
            .filter { $0.displayName.localizedCaseInsensitiveContains(provider.rawValue) }
        await store.removeData(ofTypes: types, for: records)
        reset()
        account = .signedOut
        load(Provider.uberHome)
    }

    func returnToStage() {
        guard let stage else { return }
        webView.frame = stage.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        stage.addSubview(webView)
    }
}

extension ProviderSession: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        pageCommitted = true
        loadError = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(error)
    }

    private func report(_ error: Error) {
        let error = error as NSError
        // A redirect or a newer load replaced this one, or we refused to leave for the app.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        if error.domain == "WebKitErrorDomain", error.code == 102 { return }
        loadError = error.code == NSURLErrorNotConnectedToInternet ? "You're offline" : "\(provider.name) didn't load"
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadError = "\(provider.name) stopped responding"
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        // Stay on the web page: links like uber:// would throw you out to the other app.
        guard ["https", "http", "about", "blob", "data"].contains(scheme) else { return .cancel }
        // Tapped links can open the installed app as universal links; loads we start can't.
        if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame == true,
           action.request.httpMethod == "GET" {
            webView.load(action.request)
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // There are no tabs here, so open pop-ups in place.
        webView.load(action.request)
        return nil
    }
}
