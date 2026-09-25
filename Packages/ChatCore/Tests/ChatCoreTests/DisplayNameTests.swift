import Foundation
@testable import ChatCore
import Testing

struct DisplayNameTests {
    @Test func strippingHostDropsAddresses() {
        #expect(DisplayName.strippingHost("adam@example.com") == "adam")
        #expect(DisplayName.strippingHost(" adam@example.com ") == "adam")
        #expect(DisplayName.strippingHost("Adam") == "Adam")
        #expect(DisplayName.strippingHost("Adam@Work") == "Adam@Work")
    }

    @Test func visibleNameNeverKeepsAHost() {
        let username = Username("adam")!
        #expect(DisplayName.visibleName(nickname: "adam@example.com", username: username).rawValue == "adam")
        #expect(DisplayName.visibleName(nickname: nil, username: username).rawValue == "adam")
        #expect(DisplayName.visibleName(nickname: "Adam", username: username).rawValue == "Adam")
    }
}
