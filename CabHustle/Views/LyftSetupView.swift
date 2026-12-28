import SwiftUI

enum SourceSheet: String, Identifiable {
    case uberPage, lyftSetup
    var id: String { rawValue }
}

struct SourceSheetView: View {
    let sheet: SourceSheet
    let hunt: FareHunt

    var body: some View {
        switch sheet {
        case .uberPage: ProviderPageSheet(session: hunt.uber).onDisappear { hunt.pageClosed() }
        case .lyftSetup: LyftSetupView(hunt: hunt)
        }
    }
}

/// Walks through building the Shortcut. iOS gives apps no way to add one for you.
struct LyftSetupView: View {
    let hunt: FareHunt
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private struct Step: Identifiable {
        let id: Int
        let name: String
        let detail: String
        let icon: String
    }

    private let steps = [
        Step(id: 1, name: "Get Trip Link", detail: "Search for Cab Hustle", icon: "link"),
        Step(id: 2, name: "Open URLs", detail: "It fills in the trip link", icon: "safari"),
        Step(id: 3, name: "Wait", detail: "Set it to 6 seconds", icon: "timer"),
        Step(id: 4, name: "Take Screenshot", detail: "Leave it as it is", icon: "camera.viewfinder"),
        Step(id: 5, name: "Read Fares", detail: "Search for Cab Hustle", icon: "text.viewfinder"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Lyft only shows fares in its app. A Shortcut can open it, read the fare and bring you straight back.")
                        .foregroundStyle(.white.opacity(0.75))

                    (Text("Make a new shortcut, name it ") + Text(AppHop.shortcutName).bold()
                        + Text(", and add these actions in order:"))

                    VStack(spacing: 0) {
                        ForEach(steps) { step in
                            HStack(spacing: 14) {
                                Image(systemName: step.icon)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.name).font(.body.weight(.semibold))
                                    Text(step.detail).font(.footnote).foregroundStyle(.white.opacity(0.65))
                                }
                                Spacer(minLength: 0)
                                Text("\(step.id)").font(.footnote.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 62)
                            .accessibilityElement(children: .combine)
                            if step.id < steps.count { Divider().overlay(.white.opacity(0.06)).padding(.leading, 60) }
                        }
                    }
                    .card()

                    Text("The first time it runs, iOS asks for permission. Choose Always Allow.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(20)
            }
            .background(Theme.ink)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    Button("Open Shortcuts") { openURL(URL(string: "shortcuts://create-shortcut")!) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button("I've added it") {
                        hunt.lyft.isSetUp = true
                        dismiss()
                        hunt.retry(.lyft)
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .padding(.horizontal, 20)
                .background(Theme.ink)
            }
            .navigationTitle("Set up Lyft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}
