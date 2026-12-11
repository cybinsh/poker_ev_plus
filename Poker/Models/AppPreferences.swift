import Foundation
import Observation

@Observable
final class AppPreferences {
    private enum Keys {
        static let profitColorScheme = "poker.profitColorScheme"
        static let defaultEntryMode = "poker.defaultEntryMode"
        static let defaultDurationHours = "poker.defaultDurationHours"
        static let defaultBlinds = "poker.defaultBlinds"
    }

    private let defaults: UserDefaults

    var profitColorScheme: ProfitColorScheme {
        didSet { defaults.set(profitColorScheme.rawValue, forKey: Keys.profitColorScheme) }
    }

    var defaultEntryMode: EntryMode {
        didSet { defaults.set(defaultEntryMode.rawValue, forKey: Keys.defaultEntryMode) }
    }

    var defaultDurationHours: Double {
        didSet { defaults.set(defaultDurationHours, forKey: Keys.defaultDurationHours) }
    }

    var defaultBlinds: String {
        didSet { defaults.set(defaultBlinds, forKey: Keys.defaultBlinds) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let raw = defaults.string(forKey: Keys.profitColorScheme),
           let scheme = ProfitColorScheme(rawValue: raw) {
            self.profitColorScheme = scheme
        } else {
            self.profitColorScheme = .redUpGreenDown
        }

        if let raw = defaults.string(forKey: Keys.defaultEntryMode),
           let mode = EntryMode(rawValue: raw) {
            self.defaultEntryMode = mode
        } else {
            self.defaultEntryMode = .directNet
        }

        let storedDuration = defaults.double(forKey: Keys.defaultDurationHours)
        self.defaultDurationHours = storedDuration > 0 ? storedDuration : 4.0

        let storedBlinds = defaults.string(forKey: Keys.defaultBlinds) ?? ""
        self.defaultBlinds = storedBlinds.isEmpty ? "2/4" : storedBlinds
    }
}
