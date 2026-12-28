import SwiftUI

struct RootView: View {
    private let hunt = FareHunt.shared
    private let live = LiveMode.shared
    @AppStorage("mode") private var mode: Mode = .auto
    @State private var location = LocationService()
    @State private var recents = RecentPlaces()

    @State private var chosenPickup: Place?
    @State private var destination: Place?
    @State private var sheet: SourceSheet?
    @Environment(\.scenePhase) private var scenePhase
    @State private var panelHeight: CGFloat = 380
    @AppStorage("hasSeenIntro") private var hasSeenIntro = false

    /// Read from the window, because SwiftUI's own bottom inset changes with the keyboard.
    private var homeInset: CGFloat {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return scene?.windows.first?.safeAreaInsets.bottom ?? 0
    }

    private var pickup: Place? { chosenPickup ?? location.current }

    var body: some View {
        ZStack(alignment: .bottom) {
            WebStage(session: hunt.uber)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            TripMap(pickup: live.trip?.pickup ?? pickup, destination: live.trip?.destination ?? destination, bottomInset: panelHeight + homeInset)
                .ignoresSafeArea()
                .background(Theme.ink)

            LinearGradient(colors: [Theme.ink.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 140)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            panel

            AuroraGlow(isOn: hunt.isChecking || live.isRecording)
        }
        // Search runs in a sheet. Its keyboard mustn't push this layout around underneath.
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(.dark)
        .tint(Theme.mint)
        .animation(.smooth(duration: 0.45), value: hunt.phase)
        .animation(.smooth(duration: 0.45), value: live.trip)
        .sensoryFeedback(.impact(weight: .medium), trigger: hunt.phase) { _, new in new == .hunting }
        .sensoryFeedback(.success, trigger: hunt.phase) { _, new in new == .results }
        .sensoryFeedback(.success, trigger: hunt.dropCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: live.isRecording) { _, new in new }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { hunt.lyft.appBecameActive() }
            if phase == .background { hunt.lyft.appLeft() }
        }
        .sheet(item: $sheet) { SourceSheetView(sheet: $0, hunt: hunt) }
        .fullScreenCover(isPresented: Binding(get: { !hasSeenIntro }, set: { hasSeenIntro = !$0 })) {
            IntroView(hunt: hunt) {
                hasSeenIntro = true
                location.request()
            }
        }
        .onAppear { if hasSeenIntro { location.request() } }
    }

    private var panel: some View {
        Group {
            if let trip = live.trip {
                LivePanel(live: live, trip: trip)
            } else {
                switch hunt.phase {
                case .planning:
                    PlanPanel(hunt: hunt, location: location, recents: recents,
                              pickup: Binding(get: { pickup }, set: { chosenPickup = $0 }),
                              destination: $destination, sheet: $sheet, mode: $mode) {
                        guard let pickup, let destination else { return }
                        recents.add(destination)
                        let trip = Trip(pickup: pickup, destination: destination)
                        switch mode {
                        case .auto: hunt.start(trip)
                        case .live: live.start(trip)
                        }
                    }
                case .hunting:
                    HuntingPanel(hunt: hunt)
                case .results:
                    ResultsPanel(hunt: hunt, sheet: $sheet)
                }
            }
        }
        .transition(.opacity)
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                .fill(Theme.ink)
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                        .stroke(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded() } action: { panelHeight = $0 }
    }
}
