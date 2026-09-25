import XCTest
@testable import BananaBoat

final class BananaBoatParserTests: XCTestCase {
    private let parser = BoatParser()

    func testKnownTagsDoNotShatter() {
        let fragments = parser.parse("<html><body><b>Hi</b> <i>there</i></body></html>")
        XCTAssertFalse(fragments.contains(where: \.isShattered))
        XCTAssertEqual(fragments.map(\.text).joined(), "Hi there")
    }

    func testUnknownTagsAreIgnoredAndTextContinues() {
        let fragments = parser.parse("before<meta charset=utf-8><div>after</div>trail")
        XCTAssertEqual(fragments.map(\.text).joined(), "beforeaftertrail")
        XCTAssertFalse(fragments.contains(where: \.isShattered))
    }

    func testScriptBodiesAreSkipped() {
        let fragments = parser.parse("a<script>huge();</script>b<style>.x{}</style>c")
        XCTAssertEqual(fragments.map(\.text).joined(), "abc")
    }

    func testImplicitParagraphClosureBeforeTable() {
        let fragments = parser.parse("<p>hello<table><tr><td>cell</td></tr></table>")
        XCTAssertTrue(fragments.contains(where: \.layoutQuirkTriggered))
        let cell = fragments.first(where: { $0.text.contains("cell") })
        XCTAssertNotNil(cell)
        XCTAssertTrue(cell?.inTable == true)
    }

    func testBoldAppliesOnlyUntilClose() {
        let fragments = parser.parse("<b>loud</b>quiet")
        XCTAssertEqual(fragments.count, 2)
        XCTAssertEqual(fragments[0].text, "loud")
        XCTAssertTrue(fragments[0].isBold)
        XCTAssertEqual(fragments[1].text, "quiet")
        XCTAssertFalse(fragments[1].isBold)
    }

    func testSemanticStrongAndEmMapToBoldItalic() {
        XCTAssertEqual(BoatTag(rawName: "strong"), .b)
        XCTAssertEqual(BoatTag(rawName: "em"), .i)
        let fragments = parser.parse("<strong>A</strong><em>B</em>")
        XCTAssertTrue(fragments.contains(where: { $0.text == "A" && $0.isBold }))
        XCTAssertTrue(fragments.contains(where: { $0.text == "B" && $0.isItalic }))
    }

    func testHeadingLevels() {
        let fragments = parser.parse("<h1>Title</h1><p>Body")
        let heading = fragments.first(where: { $0.text.contains("Title") })
        XCTAssertEqual(heading?.headingLevel, 1)
        XCTAssertTrue(heading?.isBold == true)
    }

    func testImageSrcIsCaptured() {
        let model = parser.renderModel(
            from: #"<img src="pics/boat.gif" alt="Boat">"#,
            baseURLString: "http://example.com/index.html"
        )
        XCTAssertTrue(model.hasImages)
        let image = model.runs.first(where: { $0.imageURL != nil })
        XCTAssertEqual(image?.imageURL, "pics/boat.gif")
        XCTAssertEqual(image?.imageAlt, "Boat")
    }

    func testImageWidthHeightAreCaptured() {
        let model = parser.renderModel(
            from: #"<img src="big.png" width="800" height="600px" alt="Big">"#,
            baseURLString: "http://example.com/"
        )
        let image = model.runs.first(where: { $0.imageURL != nil })
        XCTAssertEqual(image?.imageWidth, 800)
        XCTAssertEqual(image?.imageHeight, 600)
    }

    func testImageDisplaySizeIsClamped() {
        let huge = BananaBoatController.clampedImageSize(
            htmlWidth: 1600,
            htmlHeight: 1200,
            intrinsic: nil
        )
        XCTAssertLessThanOrEqual(huge.width, 280)
        XCTAssertLessThanOrEqual(huge.height, 200)
        XCTAssertEqual(huge.width / huge.height, 1600.0 / 1200.0, accuracy: 0.05)

        let modest = BananaBoatController.clampedImageSize(
            htmlWidth: 100,
            htmlHeight: 50,
            intrinsic: nil
        )
        XCTAssertEqual(modest.width, 100)
        XCTAssertEqual(modest.height, 50)
    }

    func testTagVocabularyRejectsModernLayoutTags() {
        XCTAssertEqual(BoatTag(rawName: "div"), .unknownTag)
        XCTAssertEqual(BoatTag(rawName: "section"), .unknownTag)
        XCTAssertEqual(BoatTag(rawName: "TABLE"), .table)
        XCTAssertEqual(BoatTag(rawName: "Blink"), .blink)
        XCTAssertEqual(BoatTag(rawName: "H2"), .h2)
        XCTAssertEqual(BoatTag(rawName: "IMG"), .img)
    }

    func testCommentsAreSkipped() {
        let fragments = parser.parse("x<!-- comment --><b>y</b>")
        XCTAssertEqual(fragments.map(\.text).joined(), "xy")
        XCTAssertTrue(fragments.contains(where: \.isBold))
    }

    func testTitleAndHeadDoNotLeakIntoBody() {
        let model = parser.renderModel(
            from: #"<html><head><title>nytimes.com</title><meta charset="utf-8"></head><body><h1>Real Headline</h1><p>Story body here.</p></body></html>"#,
            baseURLString: "https://www.nytimes.com/"
        )
        let text = model.runs.map(\.text).joined()
        XCTAssertFalse(text.contains("nytimes.com"), text)
        XCTAssertTrue(text.contains("Real Headline"))
        XCTAssertTrue(text.contains("Story body"))
    }

    func testSiteNavEmbedsInsideBody() {
        let html = #"<html><body><h1>Story</h1></body></html>"#
        let links = [
            BoatNavLink(title: "SportsSports", url: "https://example.com/sports"),
            BoatNavLink(title: "News", url: "https://example.com/news"),
            BoatNavLink(title: "Sports", url: "https://example.com/sports-dup"),
        ]
        let embedded = BananaBoatState.embeddingSiteNav(links, into: html)
        XCTAssertTrue(embedded.contains(">Sports</a>"))
        XCTAssertFalse(embedded.contains("SportsSports"))
        XCTAssertEqual(embedded.components(separatedBy: ">Sports</a>").count - 1, 1)
        XCTAssertTrue(embedded.contains("<h1>Story</h1>"))

        let model = parser.renderModel(from: embedded, baseURLString: "https://example.com/")
        let text = model.runs.map(\.text).joined()
        XCTAssertTrue(text.contains("Site:"))
        XCTAssertTrue(text.contains("Sports"))
        XCTAssertTrue(model.runs.contains(where: { $0.linkURL?.contains("sports") == true }))
    }

    func testCollapseDoubledNavLabel() {
        XCTAssertEqual(BananaBoatState.collapseDoubledLabel("NFLNFL"), "NFL")
        XCTAssertEqual(BananaBoatState.collapseDoubledLabel("Sports"), "Sports")
    }

    func testFeedDiscoveryAndParse() {
        let html = #"<html><head><link rel="alternate" type="application/rss+xml" href="/svc/rss.xml"></head></html>"#
        let found = BoatFeed.discoverFeedURL(in: html, base: URL(string: "https://www.nytimes.com/")!)
        XCTAssertEqual(found?.absoluteString, "https://www.nytimes.com/svc/rss.xml")
        XCTAssertEqual(
            BoatFeed.knownFeedURL(for: URL(string: "https://www.nytimes.com/")!)?.absoluteString,
            "https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml"
        )
        let headlines = BoatFeed.headlineDocument(
            html: #"<a href="/a">This is a long enough headline one</a><a href="/b">This is a long enough headline two</a><a href="/c">This is a long enough headline three</a>"#,
            base: URL(string: "https://example.com/")!
        )
        XCTAssertTrue(headlines?.html.contains("headline one") == true)

        let xml = """
        <rss><channel><title>NYT Home</title>
        <item><title>A real story</title><link>https://nytimes.com/a</link>
        <description><![CDATA[Hello <img src="https://static.nytimes.com/pic.jpg"> world]]></description>
        </item></channel></rss>
        """
        let feed = BoatFeed.parse(xml: xml, feedURL: URL(string: "https://rss.nytimes.com/home.xml")!)
        XCTAssertEqual(feed.title, "NYT Home")
        XCTAssertEqual(feed.items.first?.title, "A real story")
        XCTAssertEqual(feed.items.first?.imageURL, "https://static.nytimes.com/pic.jpg")
        XCTAssertTrue(feed.items.first?.summary.contains("Hello") == true)
    }
}
