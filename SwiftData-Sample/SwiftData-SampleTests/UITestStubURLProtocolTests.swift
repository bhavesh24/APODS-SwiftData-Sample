//
//  UITestStubURLProtocolTests.swift
//  SwiftData-SampleTests
//
//  The canned feed the UI tests rely on.
//

import Foundation
import Testing
import UIKit
@testable import SwiftData_Sample

struct UITestStubURLProtocolTests {

    private let feed = "https://science.nasa.gov/wp-json/wp/v2/apod-basic"

    @Test func servesFourPagesOf25NewestFirst() throws {
        var dates: [String] = []
        for page in 1...5 {
            let response = UITestStubURLProtocol.response(for: URL(string: "\(feed)?page=\(page)&per_page=25")!, arguments: [])
            #expect(response.statusCode == 200)
            let entries = try #require(JSONSerialization.jsonObject(with: response.data) as? [[String: String]])
            #expect(entries.count == (page <= 4 ? 25 : 0))
            dates += entries.compactMap { $0["date"] }
        }
        #expect(dates.count == 100)
        #expect(dates.first == UITestStubURLProtocol.newestDate)
        #expect(dates == dates.sorted(by: >))
        #expect(Set(dates).count == 100)
    }

    @Test func capsPerPageAndDefaultsMissingParams() throws {
        let big = UITestStubURLProtocol.response(for: URL(string: "\(feed)?per_page=100")!, arguments: [])
        let none = UITestStubURLProtocol.response(for: URL(string: feed)!, arguments: [])
        for response in [big, none] {
            let entries = try #require(JSONSerialization.jsonObject(with: response.data) as? [Any])
            #expect(entries.count == 25)
        }
    }

    @Test func failsTheFeedOnRequest() {
        let response = UITestStubURLProtocol.response(
            for: URL(string: feed)!, arguments: [UITestStubURLProtocol.feedFailureArgument])
        #expect(response.statusCode == 503)
    }

    @Test func servesImagesAndNotFound() throws {
        let host = UITestStubURLProtocol.imageHost
        let image = UITestStubURLProtocol.response(for: URL(string: "https://\(host)/images/stub-3.png")!, arguments: [])
        #expect(image.statusCode == 200)
        #expect(UIImage(data: image.data) != nil)

        let missing = UITestStubURLProtocol.response(for: URL(string: "https://\(host)/missing/stub-5.png")!, arguments: [])
        #expect(missing.statusCode == 404)

        let other = UITestStubURLProtocol.response(for: URL(string: "https://example.com/anything")!, arguments: [])
        #expect(other.statusCode == 404)
    }

    @Test func specialEntriesDecodeAsIntended() throws {
        typealias Special = UITestStubURLProtocol.Special
        #expect(try Fixtures.stubAPOD(Special.richImage).credit == "Credit: Jane Doe")
        #expect(try Fixtures.stubAPOD(Special.richImage).explanationText == "A stub’s explanation & more.")
        #expect(try Fixtures.stubAPOD(Special.videoFile).videoURL == "https://\(UITestStubURLProtocol.imageHost)/video/stub.mp4")
        #expect(try Fixtures.stubAPOD(Special.youTubeVideo).videoURL == "https://www.youtube.com/watch?v=stubVideo01")
        #expect(try Fixtures.stubAPOD(Special.unplayableVideo).videoURL == nil)
        #expect(try Fixtures.stubAPOD(Special.labelledCredit).credit == "Image Credit & Copyright: Old Style Name")
        #expect(try Fixtures.stubAPOD(10).credit == "Credit: Photographer 11")
    }

    @Test func isActiveForUITestsAndUnitTestHosts() {
        #expect(UITestStubURLProtocol.isActive(arguments: [UITestStubURLProtocol.launchArgument], environment: [:]))
        #expect(UITestStubURLProtocol.isActive(arguments: [], environment: ["XCTestConfigurationFilePath": "/x"]))
        #expect(!UITestStubURLProtocol.isActive(arguments: [], environment: [:]))
    }

    @Test func prepareForLaunchEmptiesTheImageCache() throws {
        let directory = UITestStubURLProtocol.imageCacheDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        UITestStubURLProtocol.prepareForLaunch()

        #expect(!FileManager.default.fileExists(atPath: directory.path()))
    }

    @Test func answersThroughURLSession() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UITestStubURLProtocol.self]
        let session = URLSession(configuration: configuration)

        let (data, response) = try await session.data(from: URL(string: "\(feed)?page=2")!)

        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(!data.isEmpty)
    }
}
