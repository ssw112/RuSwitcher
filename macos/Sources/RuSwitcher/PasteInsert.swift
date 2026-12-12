import Foundation

/// Settings for the paste-based insert used in apps that reorder per-character keystrokes
/// (Wave terminal): the whole replacement goes in with one Cmd+V instead of one unicode
/// key event per character. Pure parsing/clamping, kept apart from TextConverter for tests.
enum PasteInsert {
    static let appsKey = "ua.pasteInsertApps"
    static let gapKey = "ua.pasteGapUs"
    static let restoreDelayKey = "ua.pasteRestoreDelayUs"

    static let defaultApps = ["dev.commandline.waveterm"]
    static let defaultGapUs = 40_000
    static let gapRange = 5_000...300_000
    static let defaultRestoreDelayUs = 150_000
    static let restoreDelayRange = 20_000...2_000_000

    /// Bundle ids that get the paste insert. Absent key → default list; an explicitly empty
    /// array disables the feature.
    static func apps(_ d: UserDefaults = .standard) -> [String] {
        guard d.object(forKey: appsKey) != nil, let list = d.stringArray(forKey: appsKey) else { return defaultApps }
        return list
    }

    /// Frontmost bundle id if it is on the list, else nil (nil = keep the per-character insert).
    static func bundleIDIfListed(_ id: String?, _ d: UserDefaults = .standard) -> String? {
        guard let id, apps(d).contains(id) else { return nil }
        return id
    }

    /// Pause between the end of the erase and the paste, µs.
    static func gapUs(_ d: UserDefaults = .standard) -> UInt32 {
        clamped(d, gapKey, def: defaultGapUs, range: gapRange)
    }

    /// Wait after Cmd+V before the pasteboard is restored, µs.
    static func restoreDelayUs(_ d: UserDefaults = .standard) -> UInt32 {
        clamped(d, restoreDelayKey, def: defaultRestoreDelayUs, range: restoreDelayRange)
    }

    private static func clamped(_ d: UserDefaults, _ key: String, def: Int, range: ClosedRange<Int>) -> UInt32 {
        guard let v = (d.object(forKey: key) as? NSNumber)?.intValue else { return UInt32(def) }
        return UInt32(min(max(v, range.lowerBound), range.upperBound))
    }
}
