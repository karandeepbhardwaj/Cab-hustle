import SwiftUI

struct PlanPanel: View {
    enum Field: String, Identifiable {
        case pickup, destination
        var id: String { rawValue }
    }

    let hunt: FareHunt
    let location: LocationService
    let recents: RecentPlaces
    @Binding var pickup: Place?
    @Binding var destination: Place?
    @Binding var sheet: SourceSheet?
    @Binding var mode: Mode
    let onStart: () -> Void

    @State private var editing: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                Text("Where to?").font(.display(.title))
                Spacer()
                if mode == .auto { accountsMenu }
            }
            .frame(minHeight: 44)

            tripCard

            if destination == nil, !recents.places.isEmpty {
                recentList
            }

            VStack(alignment: .leading, spacing: 8) {
                Picker("How to check", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(mode.summary)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.65))
                    .contentTransition(.opacity)
            }

            Button("Compare fares", action: onStart)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(pickup == nil || destination == nil)
        }
        .sheet(item: $editing) { field in
            PlaceSearchView(field: field, location: location, recents: recents) { place in
                if field == .pickup { pickup = place } else { destination = place }
            }
        }
    }

    private func isReady(_ provider: Provider) -> Bool {
        provider == .uber ? hunt.uber.account == .connected : hunt.lyft.isSetUp
    }

    private var accountsMenu: some View {
        Menu {
            Button(isReady(.uber) ? "Uber: connected" : "Sign in to Uber",
                   systemImage: isReady(.uber) ? "checkmark.circle" : "person.crop.circle") { sheet = .uberPage }
            Button(isReady(.lyft) ? "Lyft: ready" : "Set up Lyft",
                   systemImage: isReady(.lyft) ? "checkmark.circle" : "square.stack.3d.up") { sheet = .lyftSetup }
        } label: {
            HStack(spacing: 6) {
                ForEach(Provider.allCases) { provider in
                    ProviderBadge(provider: provider, size: 30)
                        .opacity(isReady(provider) ? 1 : 0.4)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Accounts")
    }

    private var tripCard: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                row(.pickup, title: pickup?.name ?? (location.isDenied ? "Set pickup" : "Finding you…"), isSet: pickup != nil)
                Divider().overlay(.white.opacity(0.06)).padding(.leading, 46)
                row(.destination, title: destination?.name ?? "Destination", isSet: destination != nil)
            }
            if pickup != nil, destination != nil {
                Button {
                    let old = pickup
                    withAnimation(.snappy) {
                        pickup = destination
                        destination = old
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 48, height: 48)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Swap pickup and destination")
                .padding(.trailing, 4)
            }
        }
        .card()
    }

    private func row(_ field: Field, title: String, isSet: Bool) -> some View {
        Button { editing = field } label: {
            HStack(spacing: 14) {
                Group {
                    if field == .pickup {
                        Circle().strokeBorder(.white, lineWidth: 3)
                    } else {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.mint)
                    }
                }
                .frame(width: 12, height: 12)
                .frame(width: 18)
                Text(title)
                    .font(.body.weight(isSet ? .medium : .regular))
                    .foregroundStyle(isSet ? .white : .white.opacity(0.6))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(field == .pickup ? "Pickup, \(title)" : "Destination, \(title)")
        .accessibilityIdentifier(field.rawValue)
    }

    private var recentList: some View {
        VStack(spacing: 0) {
            ForEach(recents.places.prefix(3)) { place in
                PlaceRow(name: place.name, detail: place.address, icon: "clock") {
                    withAnimation(.snappy) { destination = place }
                }
            }
        }
    }
}

struct PlaceRow: View {
    let name: String
    let detail: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.07), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.medium)).foregroundStyle(.white)
                    if !detail.isEmpty {
                        Text(detail).font(.footnote).foregroundStyle(.white.opacity(0.6))
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
    }
}
