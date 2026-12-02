import Foundation

public struct EQProfile: Codable, Identifiable, Hashable {
    public var id: UUID
    public var name: String
    public var bands: [Double]
    public var builtIn: Bool

    public init(id: UUID = UUID(), name: String, bands: [Double], builtIn: Bool = false) {
        self.id = id
        self.name = name
        self.bands = bands
        self.builtIn = builtIn
    }

    // ID fissi così la selezione dei preset sopravvive ai riavvii
    public static let builtIns: [EQProfile] = [
        .init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: "Flat",
              bands: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0], builtIn: true),
        .init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, name: "Bass Boost",
              bands: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0], builtIn: true),
        .init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, name: "Music (V)",
              bands: [4, 3, 1.5, 0, -1.5, -1.5, 0, 1.5, 3, 3.5], builtIn: true),
        .init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!, name: "Voice / Podcast",
              bands: [-4, -3, -1, 0, 1.5, 3, 3, 1.5, 0, -1], builtIn: true),
        .init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!, name: "FPS (footsteps)",
              bands: [-3, -3, -2, -1, 0, 1, 3, 4.5, 3, 1], builtIn: true),
    ]
}

/// Salva i profili utente in ~/Library/Application Support/NovaEQ/profiles.json
public struct ProfileStore {
    public struct Snapshot: Codable {
        public var profiles: [EQProfile]
        public var selectedID: UUID?
        public var currentBands: [Double]

        public init(profiles: [EQProfile], selectedID: UUID?, currentBands: [Double]) {
            self.profiles = profiles
            self.selectedID = selectedID
            self.currentBands = currentBands
        }
    }

    public let url: URL

    public init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NovaEQ", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("profiles.json")
    }

    public func load() -> Snapshot {
        guard let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data)
        else {
            return Snapshot(profiles: [], selectedID: EQProfile.builtIns[0].id,
                            currentBands: EQProfile.builtIns[0].bands)
        }
        return snap
    }

    public func save(_ snap: Snapshot) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(snap) { try? data.write(to: url, options: .atomic) }
    }
}
