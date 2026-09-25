import ChatCore
import XCTest

final class InviteTokenTests: XCTestCase {
    func testNormalizeBareToken() {
        XCTAssertEqual(InviteToken.normalize("  abc123  "), "abc123")
    }

    func testNormalizeXMPPURI() {
        let uri = "xmpp:buttle.me?register;preauth=tok_abc;ibr=y"
        XCTAssertEqual(InviteToken.normalize(uri), "tok_abc")
    }

    func testNormalizeQueryStyle() {
        let uri = "https://example.com/i?preauth=tok_xyz&other=1"
        XCTAssertEqual(InviteToken.normalize(uri), "tok_xyz")
    }

    func testNormalizeRosterInviteURI() {
        let uri = "xmpp:tom@buttle.me?roster;preauth=MTTNevS9bel3VNmLsgrNlbgR"
        XCTAssertEqual(InviteToken.normalize(uri), "MTTNevS9bel3VNmLsgrNlbgR")
        XCTAssertFalse(InviteToken.allowsRegistration(uri))
    }

    func testAllowsRegistrationIBR() {
        let uri = "xmpp:tom@buttle.me?roster;preauth=abc;ibr=y"
        XCTAssertTrue(InviteToken.allowsRegistration(uri))
    }

    func testAllowsRegistrationAccountURI() {
        let uri = "xmpp:buttle.me?register;preauth=abc"
        XCTAssertTrue(InviteToken.allowsRegistration(uri))
    }

    func testAllowsRegistrationBareToken() {
        XCTAssertTrue(InviteToken.allowsRegistration("MTTNevS9bel3VNmLsgrNlbgR"))
    }
}
