import Foundation

/// The two files the app and the recorder share. Each side only writes its own, so they can't clash.
struct LiveStore {
    static let appGroup = "group.com.karandeepbhardwaj.cabhustle"

    /// Written by the app: what's being compared. No file means the recorder should stop.
    struct Session: Codable, Equatable {
        let trip: Trip
        let startedAt: Date
    }

    /// Written by the recorder.
    struct Snapshot: Codable, Equatable {
        var quotes: [LiveQuote] = []
        var history: [PricePoint] = []
        var heartbeat: Date
    }

    let folder: URL

    init() {
        // Unsigned simulator builds have no shared folder.
        folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)
            ?? FileManager.default.temporaryDirectory
    }

    var session: Session? {
        get { read("session.json") }
        nonmutating set { write(newValue, to: "session.json") }
    }

    var snapshot: Snapshot? {
        get { read("snapshot.json") }
        nonmutating set { write(newValue, to: "snapshot.json") }
    }

    private func read<Value: Decodable>(_ name: String) -> Value? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write<Value: Encodable>(_ value: Value?, to name: String) {
        let url = folder.appendingPathComponent(name)
        if let value, let data = try? JSONEncoder().encode(value) {
            // The recorder keeps going while the phone is locked.
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
