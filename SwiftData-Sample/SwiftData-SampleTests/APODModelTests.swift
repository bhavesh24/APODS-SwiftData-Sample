//
//  APODModelTests.swift
//  SwiftData-SampleTests
//
//  Decoding the apod-basic feed and the HTML helpers on `APOD`.
//

import Foundation
import Testing
@testable import SwiftData_Sample

struct APODDecodingTests {

    @Test func decodesAnImageEntry() throws {
        let apod = try Fixtures.apod([
            "date": "2026-12-21",
            "title": "NGC 1365",
            "media_type": "image",
            "url": "https://science.nasa.gov/image-article/ngc-1365/",
            "hdurl": "https://assets.science.nasa.gov/ngc1365.jpg",
            "explanation": "<strong>Explanation:</strong> A barred spiral.",
            "copyright": "<a href=\"#\">Jane Doe</a>",
            "credit": "<a href=\"#\">Someone Else</a>",
            "alt": "A spiral galaxy.",
        ])

        #expect(apod.date == "2026-12-21")
        #expect(apod.title == "NGC 1365")
        #expect(apod.url == "https://science.nasa.gov/image-article/ngc-1365/")
        #expect(apod.hdUrl == "https://assets.science.nasa.gov/ngc1365.jpg")
        #expect(apod.credit == "Credit: Jane Doe", "copyright wins over credit")
        #expect(apod.alt == "A spiral galaxy.")
        #expect(apod.isFavorite == false)
        #expect(apod.thumbnail == nil)
        #expect(apod.videoURL == nil)
        #expect(apod.APODMediaTypeEnum == .image)
        #expect(apod.imageURL == "https://assets.science.nasa.gov/ngc1365.jpg")
        #expect(apod.explanationText == "A barred spiral.")
    }

    @Test func fallsBackToCreditWithoutCopyright() throws {
        let apod = try Fixtures.apod(["credit": "<b>NASA</b>"])
        #expect(apod.credit == "Credit: NASA")
    }

    @Test func decodesAnEmptyEntryToNils() throws {
        let apod = try Fixtures.apod([:])
        #expect(apod.date == nil)
        #expect(apod.title == nil)
        #expect(apod.credit == nil)
        #expect(apod.APODMediaTypeEnum == .unknown)
        #expect(apod.imageURL == nil)
        #expect(apod.explanationText == nil)
        #expect(apod.displayDate == nil)
    }

    @Test func decodesAVideoWithItsSource() throws {
        let apod = try Fixtures.apod([
            "media_type": "video",
            "hdurl": "https://example.com/still.jpg",
            "basic_html": "<iframe src=\"https://www.youtube.com/embed/abcdef123\"></iframe>",
        ])
        #expect(apod.APODMediaTypeEnum == .video)
        #expect(apod.imageURL == "https://example.com/still.jpg", "videos show their still frame")
        #expect(apod.videoURL == "https://www.youtube.com/watch?v=abcdef123")
    }

    @Test func ignoresBasicHTMLForImages() throws {
        let apod = try Fixtures.apod([
            "media_type": "image",
            "basic_html": "<video src=\"https://example.com/a.mp4\"></video>",
        ])
        #expect(apod.videoURL == nil)
    }

    @Test func unknownMediaTypeHasNoImage() throws {
        let apod = try Fixtures.apod(["media_type": "other", "hdurl": "https://example.com/x.jpg"])
        #expect(apod.APODMediaTypeEnum == .unknown)
        #expect(apod.imageURL == nil)
    }

    @Test func decodesAFeedPage() throws {
        let data = UITestStubURLProtocol.feedResponse(for: URL(string: "https://x/apod-basic?per_page=25&page=1")!).data
        let apods = try JSONDecoder().decode([APOD].self, from: data)
        #expect(apods.count == 25)
        #expect(apods.first?.title == "Stub Galaxy")
    }
}

struct APODTextTests {

    @Test(arguments: [
        ("<a href=\"#\">Jane Doe</a>", "Credit: Jane Doe"),
        ("<b> Image Credit &amp; Copyright: </b> Old Style Name", "Image Credit & Copyright: Old Style Name"),
        ("Illustration Credit &amp; Copyright: ESA", "Illustration Credit & Copyright: ESA"),
        ("Copyright: Someone", "Copyright: Someone"),
    ])
    func creditLine(html: String, expected: String) {
        #expect(APOD.creditLine(fromHTML: html) == expected)
    }

    @Test func creditLineIsNilWithoutText() {
        #expect(APOD.creditLine(fromHTML: nil) == nil)
        #expect(APOD.creditLine(fromHTML: "<a href=\"#\"> </a>") == nil)
    }

    @Test(arguments: [
        ("<a>ESA</a>’s probe", "ESA’s probe"),
        ("Titan\n 's moons", "Titan's moons"),
        ("one<br>two<p>three</p>", "one two three"),
        ("A ( <i>B</i> ) , c .", "A (B), c."),
        ("&lt;tag&gt; &quot;q&quot; &apos;a&apos; x&nbsp;y", "<tag> \"q\" 'a' x y"),
        ("&#8217; &#x2019;", "’ ’"),
        ("bad &#xFFFFFFFF; entity", "bad &#xFFFFFFFF; entity"),
        ("  lots   of\n\tspace  ", "lots of space"),
    ])
    func plainText(html: String, expected: String) {
        #expect(APOD.plainText(fromHTML: html) == expected)
    }

    @Test func plainTextIsNilWhenEmpty() {
        #expect(APOD.plainText(fromHTML: nil) == nil)
        #expect(APOD.plainText(fromHTML: "<p></p>") == nil)
    }

    @Test func explanationTextDropsOnlyTheLabel() throws {
        #expect(try Fixtures.apod(["explanation": "Explanation: Hi"]).explanationText == "Hi")
        #expect(try Fixtures.apod(["explanation": "No label here."]).explanationText == "No label here.")
        #expect(try Fixtures.apod(["explanation": "<b>Explanation:</b>"]).explanationText == nil)
    }

    @Test func displayDateUsesALongDateAndKeepsTheDay() throws {
        let apod = try Fixtures.apod(["date": "2026-12-21"])
        let text = try #require(apod.displayDate)
        #expect(text.contains("2026"))
        #expect(text.contains("21"))
        #expect(text != "2026-12-21")
    }

    @Test func displayDateFallsBackToTheRawText() throws {
        #expect(try Fixtures.apod(["date": "someday"]).displayDate == "someday")
    }
}

struct APODVideoURLTests {

    @Test func prefersAVideoFileOverYouTube() {
        let html = """
        <iframe src="https://www.youtube.com/embed/abcdef123"></iframe>
        <video><source src="https://assets.science.nasa.gov/clip.MP4" type="video/mp4"></video>
        """
        #expect(APOD.videoURL(fromHTML: html) == "https://assets.science.nasa.gov/clip.MP4")
    }

    @Test func turnsAProtocolRelativeYouTubeEmbedIntoAWatchURL() {
        let html = "<iframe SRC = '//www.youtube-nocookie.com/embed/xyz_-9876?rel=0'></iframe>"
        #expect(APOD.videoURL(fromHTML: html) == "https://www.youtube.com/watch?v=xyz_-9876")
    }

    @Test func ignoresLinksThatAreNotSources() {
        let html = "<a href=\"https://example.com/movie.mp4\">movie</a> <iframe src=\"https://vimeo.com/1\"></iframe>"
        #expect(APOD.videoURL(fromHTML: html) == nil)
        #expect(APOD.videoURL(fromHTML: nil) == nil)
    }

    @Test(arguments: [
        ("https://x.com/a.mp4", true), ("https://x.com/a.mov?t=1", true), ("https://x.com/a.M4V", true),
        ("https://x.com/live.m3u8", true), ("https://x.com/page.html", false), ("https://x.com/mp4", false),
    ])
    func recognisesVideoFiles(url: String, isFile: Bool) {
        #expect(APOD.isVideoFile(url) == isFile)
    }
}
