import Foundation
@testable import ChatCore
import Testing

struct UsernameTests {
    @Test func canonicalizeIsLowercaseAndTrimmed() {
        #expect(Username.canonicalize("  TGibbons ") == "tgibbons")
        #expect(Username.canonicalize("TOM") == "tom")
        #expect(Username.canonicalize("tOm") == "tom")
    }

    @Test func variantsResolveToTheSameUsername() {
        let names = ["tom", "TOM", "Tom", "tOm"].compactMap { Username(rawValue: $0) }
        #expect(names.count == 4)
        #expect(Set(names).count == 1)
        #expect(names.first?.rawValue == "tom")
    }

    @Test func grammarAcceptsSimpleASCII() {
        #expect(Username("tgibbons") != nil)
        #expect(Username("adam27") != nil)
        #expect(Username("bad_stars") != nil)
    }

    @Test func grammarRejectsInvalidInput() {
        #expect(Username.validate("aa") == .tooShort)
        #expect(Username.validate("1tom") == .invalidGrammar)
        #expect(Username.validate("tom-gibb") == .invalidGrammar)
        #expect(Username.validate("tom.gibb") == .invalidGrammar)
        #expect(Username.validate("tom gibb") == .invalidGrammar)
        #expect(Username.validate("admin") == .reserved)
    }
}
