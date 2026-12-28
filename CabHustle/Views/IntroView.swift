import SwiftUI

struct IntroView: View {
    let hunt: FareHunt
    let onDone: () -> Void
    @State private var sheet: SourceSheet?

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            AuroraGlow()
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text("Two apps.\nOne price check.")
                    .font(.display(.largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Set up Uber and Lyft once. After that, Cab Hustle checks both for you and shows you the cheaper ride.")
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.top, 14)

                VStack(spacing: 10) {
                    AccountRow(provider: .uber, isReady: hunt.uber.account == .connected,
                               readyLabel: "Connected", label: "Sign in") { sheet = .uberPage }
                    AccountRow(provider: .lyft, isReady: hunt.lyft.isSetUp,
                               readyLabel: "Ready", label: "Set up") { sheet = .lyftSetup }
                }
                .padding(.top, 32)

                Label("Cab Hustle has no server. Your Uber sign-in stays on this iPhone.", systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 14)

                Spacer()
                Button("Continue", action: onDone)
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .frame(maxWidth: 560)
        }
        .preferredColorScheme(.dark)
        .sheet(item: $sheet) { SourceSheetView(sheet: $0, hunt: hunt) }
    }
}

struct ProviderBadge: View {
    let provider: Provider
    var size: CGFloat = 32

    var body: some View {
        Text(provider.name.prefix(1))
            .font(.system(size: size * 0.5, weight: .bold).width(.expanded))
            .foregroundStyle(provider.onColor)
            .frame(width: size, height: size)
            .background(provider.color, in: .rect(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct AccountRow: View {
    let provider: Provider
    let isReady: Bool
    let readyLabel: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ProviderBadge(provider: provider)
                Text(provider.name).font(.headline)
                Spacer()
                if isReady {
                    Label(readyLabel, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.mint)
                } else {
                    Text(label).foregroundStyle(.white.opacity(0.75))
                    Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.4))
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .padding(14)
            .frame(minHeight: 60)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
    }
}
