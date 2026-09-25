import Foundation
@testable import ChatCore
import Testing

struct UserProfileTests {
    @Test func oldJSONWithoutLinkFieldsStillDecodes() throws {
        let data = Data(#"{"v":1,"about":"hi","mood":"ok","location":"here"}"#.utf8)
        let profile = try UserProfile.decodeJSON(data)
        #expect(profile.about == "hi")
        #expect(profile.linkURL == "")
        #expect(profile.linkName == "")
        #expect(profile.linkURL2 == "")
        #expect(profile.linkName2 == "")
    }

    @Test func linkPairRequiresBothOrNeither() {
        #expect(UserProfile().linkPair == .none)
        #expect(UserProfile(linkURL: "https://example.com").linkPair == .missingName)
        #expect(UserProfile(linkName: "Site").linkPair == .missingURL)
        #expect(UserProfile(linkURL: "javascript:alert(1)", linkName: "x").linkPair == .invalidURL)
        #expect(
            UserProfile(linkURL: "example.com", linkName: " Site ").linkPair
                == .complete(url: "https://example.com", name: "Site")
        )
    }

    @Test func secondLinkPairIsIndependent() {
        #expect(UserProfile(linkURL2: "https://example.com").linkPair2 == .missingName)
        #expect(UserProfile(linkName2: "Site").linkPair2 == .missingURL)
        let both = UserProfile(
            linkURL: "one.example",
            linkName: "One",
            linkURL2: "two.example",
            linkName2: " Two "
        )
        #expect(both.linkPair == .complete(url: "https://one.example", name: "One"))
        #expect(both.linkPair2 == .complete(url: "https://two.example", name: "Two"))
        #expect(both.completeLinks.map(\.name) == ["One", "Two"])
    }

    @Test func secondLinkRoundTripsJSON() throws {
        let profile = UserProfile(
            linkURL: "https://one.example",
            linkName: "One",
            linkURL2: "https://two.example",
            linkName2: "Two"
        )
        let decoded = try UserProfile.decodeJSON(try profile.jsonData())
        #expect(decoded.linkURL == "https://one.example")
        #expect(decoded.linkName == "One")
        #expect(decoded.linkURL2 == "https://two.example")
        #expect(decoded.linkName2 == "Two")
    }

    @Test func linkNameIsCappedAtTwentyCharacters() {
        let long = String(repeating: "a", count: 25)
        let profile = UserProfile(linkURL: "https://example.com", linkName: long).clamped()
        #expect(profile.linkName.count == UserProfile.linkNameMaxLength)
        #expect(profile.linkName == String(repeating: "a", count: 20))
    }
}
