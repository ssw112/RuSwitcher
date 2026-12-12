import XCTest
import AppKit
@testable import RuSwitcher

final class CyrillicBothDictsTests: XCTestCase {
    private let key = Dict.cyrillicBothDictsKey

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: key)
        super.tearDown()
    }

    @MainActor
    private func requireDictionaries() throws {
        let langs = NSSpellChecker.shared.availableLanguages.map { String($0.prefix(2)) }
        for l in ["uk", "ru", "en"] where !langs.contains(l) {
            throw XCTSkip("NSSpellChecker has no \(l) dictionary on this machine")
        }
    }

    // MARK: pure parts

    func testDictionaryLanguagesExpansion() {
        XCTAssertEqual(Dict.dictionaryLanguages(for: "uk", both: true), ["uk", "ru"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "ru", both: true), ["uk", "ru"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "uk-UA", both: true), ["uk", "ru"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "ru_RU", both: true), ["uk", "ru"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "en", both: true), ["en"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "he", both: true), ["he"])
        XCTAssertEqual(Dict.dictionaryLanguages(for: "uk", both: false), ["uk"])
    }

    func testSettingDefaultsToTrueAndCanBeDisabled() {
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertTrue(Dict.cyrillicBothDicts)
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertFalse(Dict.cyrillicBothDicts)
        UserDefaults.standard.set(true, forKey: key)
        XCTAssertTrue(Dict.cyrillicBothDicts)
    }

    func testShortWordsUkraineSideUsesRussianList() {
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(ShortWords.common("uk"), ShortWords.common("ru"))
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertNil(ShortWords.common("uk"))
    }

    // MARK: dictionary-backed

    @MainActor
    func testRussianWordIsValidTargetOnUkrainianSide() throws {
        try requireDictionaries()
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertTrue(Dict.isValidTarget("привет", lang: "uk"))
        XCTAssertTrue(Dict.isValidTarget("привіт", lang: "uk"))
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertFalse(Dict.isValidTarget("привет", lang: "uk"))
    }

    @MainActor
    func testAbcGhbdtnConvertsToCyrillic() throws {
        try requireDictionaries()
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(LayoutDetector.decide(typed: "ghbdtn", converted: "привет",
                                             currentLang: "en", otherLang: "uk", capsLock: false),
                       .switchToConverted)
        // Ukrainian target still converts.
        XCTAssertEqual(LayoutDetector.decide(typed: "ghbdn", converted: "привіт",
                                             currentLang: "en", otherLang: "uk", capsLock: false),
                       .switchToConverted)
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertEqual(LayoutDetector.decide(typed: "ghbdtn", converted: "привет",
                                             currentLang: "en", otherLang: "uk", capsLock: false),
                       .keep)
    }

    @MainActor
    func testRussianWordOnCyrillicSideStaysWhenImageIsNotEnglish() throws {
        try requireDictionaries()
        UserDefaults.standard.removeObject(forKey: key)
        XCTAssertEqual(LayoutDetector.decide(typed: "привет", converted: "ghbdtn",
                                             currentLang: "uk", otherLang: "en", capsLock: false),
                       .keep)
    }

    /// Russian words whose ABC key image is a valid English word (found by scanning
    /// /usr/share/dict/words against NSSpellChecker): never convert them to English.
    @MainActor
    func testRussianWordWithEnglishImageIsKept() throws {
        try requireDictionaries()
        UserDefaults.standard.removeObject(forKey: key)
        let pairs = [("муке", "vert"), ("зуде", "pelt"), ("лузе", "kept")]
        for (ru, en) in pairs {
            XCTAssertTrue(Dict.isValidWord(en, lang: "en"), "\(en) should be English")
            XCTAssertFalse(Dict.isValidWord(ru, lang: "uk", expand: false), "\(ru) should not be Ukrainian")
            XCTAssertTrue(Dict.isValidWord(ru, lang: "ru", expand: false), "\(ru) should be Russian")
            XCTAssertEqual(LayoutDetector.decide(typed: ru, converted: en,
                                                 currentLang: "uk", otherLang: "en", capsLock: false),
                           .keep, ru)
        }
        // With the option off the old uk-only behaviour returns (the word is converted).
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertEqual(LayoutDetector.decide(typed: "муке", converted: "vert",
                                             currentLang: "uk", otherLang: "en", capsLock: false),
                       .switchToConverted)
    }
}
