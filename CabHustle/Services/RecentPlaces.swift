import Foundation
import Observation

@MainActor @Observable
final class RecentPlaces {
    private(set) var places: [Place] = []
    @ObservationIgnored private let key = "recentPlaces"

    init() {
        #if DEBUG
        if Fixtures.isActive {
            places = Fixtures.recents
            return
        }
        #endif
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Place].self, from: data) {
            places = saved
        }
    }

    func add(_ place: Place) {
        places.removeAll { $0.name == place.name && $0.address == place.address }
        places.insert(place, at: 0)
        places = Array(places.prefix(8))
        save()
    }

    func remove(_ place: Place) {
        places.removeAll { $0 == place }
        save()
    }

    private func save() {
        #if DEBUG
        if Fixtures.isActive { return }
        #endif
        UserDefaults.standard.set(try? JSONEncoder().encode(places), forKey: key)
    }
}
