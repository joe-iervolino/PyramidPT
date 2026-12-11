import Foundation

struct Preferences: Codable, Equatable {
    var soundOn = true
    var saveToHealth = true

    init() {}

    /// Missing keys keep their defaults, so preferences saved by earlier versions keep loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        soundOn = try c.decodeIfPresent(Bool.self, forKey: .soundOn) ?? true
        saveToHealth = try c.decodeIfPresent(Bool.self, forKey: .saveToHealth) ?? true
    }
}

/// Small JSON-in-UserDefaults store for settings and the in-progress workout.
enum Store {
    enum Key: String {
        case settings = "pyramid.settings"
        case preferences = "pyramid.preferences"
        case workout = "pyramid.workoutInProgress"
        case savedWorkoutStart = "pyramid.savedWorkoutStart"
    }

    static func load<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key.rawValue) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ key: Key) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key.rawValue)
    }
}
