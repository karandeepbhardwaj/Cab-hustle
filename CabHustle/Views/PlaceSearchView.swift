import SwiftUI

struct PlaceSearchView: View {
    let field: PlanPanel.Field
    let location: LocationService
    let recents: RecentPlaces
    let onPick: (Place?) -> Void

    @State private var search = PlaceSearch()
    @State private var isResolving = false
    @AppStorage("city") private var city: City = .toronto
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if location.current == nil {
                    Picker("Search near", selection: $city) {
                        ForEach(City.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .plainRow()
                }
                if search.query.isEmpty {
                    if field == .pickup, let current = location.current {
                        // Nil means "follow my location".
                        PlaceRow(name: "Current location", detail: current.address, icon: "location.fill") { pick(nil) }
                            .plainRow()
                    }
                    ForEach(recents.places) { place in
                        PlaceRow(name: place.name, detail: place.address, icon: "clock") { pick(place) }
                            .plainRow()
                            .swipeActions {
                                Button("Remove", role: .destructive) { recents.remove(place) }
                            }
                    }
                } else {
                    ForEach(search.suggestions, id: \.self) { suggestion in
                        PlaceRow(name: suggestion.title, detail: suggestion.subtitle, icon: "mappin") {
                            isResolving = true
                            Task {
                                if let place = await search.resolve(suggestion) { pick(place) }
                                isResolving = false
                            }
                        }
                        .plainRow()
                    }
                    if search.hasFailed {
                        Text("Search isn't working right now. Check your connection and try again.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                            .plainRow()
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .disabled(isResolving)
            .safeAreaInset(edge: .top) { searchField }
            .navigationTitle(field == .pickup ? "Pickup" : "Destination")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            isFocused = true
            recentre()
        }
        .onChange(of: city) { recentre() }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
            TextField("Address or place", text: $search.query)
                .focused($isFocused)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if isResolving {
                ProgressView()
            } else if !search.query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { search.query = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .card(radius: 18)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Theme.ink)
    }

    private func recentre() {
        search.centre(on: location.current?.coordinate ?? city.coordinate)
    }

    private func pick(_ place: Place?) {
        onPick(place)
        dismiss()
    }
}

private extension View {
    func plainRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 2, leading: 20, bottom: 2, trailing: 20))
    }
}
