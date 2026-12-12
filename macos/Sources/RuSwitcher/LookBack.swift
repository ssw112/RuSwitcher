import Foundation

/// A finished word kept by KeyboardMonitor so that the auto pipeline can look back one word:
/// when word N converts, a short word N-1 typed just before it in the same layout converts too
/// ("иге црфе" -> "but what": "иге" survives its own check because it is a Russian word).
struct LookBackWord {
    let keys: [TypedKey]
    /// Spaces typed after the word: 0 right after sentence punctuation, 1 once Space came.
    var spaces: Int
    /// Layout id at the moment the word ended.
    let layoutID: String
    let bundleID: String?
}

enum LookBack {
    static let enabledKey = "ua.lookBack"
    static let maxLettersKey = "ua.lookBackMaxLetters"
    static let defaultMaxLetters = 5
    static let maxLettersRange = 1...12
    /// One-letter words are valid in almost every dictionary, so a look-back word needs two.
    static let minLetters = 2

    /// Default true when the key is absent.
    static func enabled(_ d: UserDefaults = .standard) -> Bool {
        d.object(forKey: enabledKey) as? Bool ?? true
    }

    static func maxLetters(_ d: UserDefaults = .standard) -> Int {
        guard let v = (d.object(forKey: maxLettersKey) as? NSNumber)?.intValue else { return defaultMaxLetters }
        return min(max(v, maxLettersRange.lowerBound), maxLettersRange.upperBound)
    }

    /// What the look-back adds to a conversion of word N.
    struct Plan: Equatable {
        /// Letters of word N-1 (core, punctuation excluded). For the log only.
        let letters: Int
        /// Characters on screen to erase for word N-1 including its boundary space.
        let eraseCount: Int
        /// Word N-1 as typed, with its boundary space.
        let original: String
        /// Word N-1 converted, with its boundary space.
        let converted: String
    }

    /// Everything the rule needs from the outside world; stubbed in tests.
    struct Deps {
        var convert: ([TypedKey]) -> (original: String, converted: String)?
        /// Lower-case word, language of the target layout.
        var isValidTarget: (String) -> Bool
        /// Same dictionary check as resolveTrailing uses for a split of the trailing letters.
        var isValidWord: (String) -> Bool
        var isDenied: (_ typed: String, _ converted: String) -> Bool
        /// Trailing punctuation of word N-1 through the layout pair.
        var punctThroughPair: (String) -> String
    }

    /// nil = do not look back. `prev` is word N-1, `current` is word N, both snapshots taken by
    /// KeyboardMonitor at their word end. The monitor already guarantees that nothing was typed,
    /// deleted, clicked or navigated between them; this checks the content rules.
    static func plan(prev: LookBackWord, current: LookBackWord,
                     frontBundleID: String?, currentLayoutID: String,
                     maxLetters: Int, deps: Deps) -> Plan? {
        guard prev.spaces == 1,
              prev.layoutID == current.layoutID, prev.layoutID == currentLayoutID,
              let bundle = prev.bundleID, bundle == current.bundleID, bundle == frontBundleID,
              prev.keys.allSatisfy({ $0.char == nil }),   // forwarded remote text has no keys to retype
              let pair = deps.convert(prev.keys) else { return nil }
        let typed = Array(pair.original), conv = Array(pair.converted)
        guard typed.count == prev.keys.count, conv.count == typed.count else { return nil }

        let core = LayoutDetector.trailingCoreLength(typed: pair.original, converted: pair.converted,
                                                     suffixConvertible: true)
        guard core >= minLetters, core <= maxLetters else { return nil }
        // Trailing punctuation: a key like "." is a letter on the other layout ("levf." is
        // "дума." or "думаю"); only an unambiguous split is used.
        if core < typed.count {
            guard LayoutDetector.resolveTrailing(typed: typed, converted: conv, coreLength: core,
                                                 isValid: deps.isValidWord) == .extend(0) else { return nil }
        }
        let typedCore = String(typed[..<core]), convCore = String(conv[..<core])
        guard convCore.allSatisfy({ $0.isLetter }), !typedCore.contains(where: { $0.isNumber }),
              !LayoutDetector.mixesLatinAndCyrillic(convCore),
              deps.isValidTarget(convCore.lowercased()),
              !deps.isDenied(typedCore, convCore) else { return nil }

        let typedSuffix = String(typed[core...])
        let convSuffix = typedSuffix.isEmpty ? "" : deps.punctThroughPair(typedSuffix)
        return Plan(letters: core,
                    eraseCount: prev.keys.count + 1,
                    original: pair.original + " ",
                    converted: convCore + convSuffix + " ")
    }
}
