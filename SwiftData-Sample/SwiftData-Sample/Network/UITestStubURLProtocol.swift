//
//  UITestStubURLProtocol.swift
//  SwiftData-Sample
//
//  Debug-only canned network responses for UI tests. The UI tests launch the app with
//  `launchArgument`; `NetworkManager.shared` then routes every request here, so the tests
//  never touch NASA's feed and always see the same 100 APODs.
//

#if DEBUG
import UIKit

final class UITestStubURLProtocol: URLProtocol {
    static let launchArgument = "-UITestStubNetwork"
    /// With this argument too, every feed request fails with HTTP 503.
    static let feedFailureArgument = "-UITestStubFeedFailure"

    static let imageCacheDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("UITestImageCache", isDirectory: true)

    static let imageHost = "assets.stub"
    static let entryCount = 100
    static let pageSize = 25
    /// The newest stub APOD's date; each following entry is one day earlier.
    static let newestDate = "2026-12-21"

    /// Entries with special content, by index (0 = newest). The rest are plain images.
    enum Special {
        /// HTML in the credit and explanation (a link and a numeric entity).
        static let richImage = 0
        /// A video with an .mp4 file in `basic_html`.
        static let videoFile = 1
        /// A video embedded from YouTube.
        static let youTubeVideo = 2
        /// A video whose page embeds nothing playable.
        static let unplayableVideo = 3
        /// A credit with its own label, as old APOD entries have.
        static let labelledCredit = 4
        /// An image whose file answers 404.
        static let brokenImage = 5
    }

    /// True when UI tests launched the app with `launchArgument`, or when the app is the
    /// host of a unit test run (so the host never calls NASA while the tests run).
    static func isActive(arguments: [String] = ProcessInfo.processInfo.arguments,
                         environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        arguments.contains(launchArgument) || environment["XCTestConfigurationFilePath"] != nil
    }

    /// Empties the stub image cache, so every UI test launch downloads (stub) images afresh.
    static func prepareForLaunch() {
        try? FileManager.default.removeItem(at: imageCacheDirectory)
    }

    struct Response: Sendable {
        var statusCode: Int
        var data: Data
    }

    // MARK: - Responses

    static func response(for url: URL, arguments: [String] = ProcessInfo.processInfo.arguments) -> Response {
        if url.host() == imageHost {
            return imageResponse(for: url)
        }
        if url.path().hasSuffix("/apod-basic") {
            if arguments.contains(feedFailureArgument) {
                return Response(statusCode: 503, data: Data("upstream connect error".utf8))
            }
            return feedResponse(for: url)
        }
        return Response(statusCode: 404, data: Data("Not Found".utf8))
    }

    /// One page of the feed: `per_page` entries (at most 25), newest first.
    static func feedResponse(for url: URL) -> Response {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> Int? { items.first { $0.name == name }?.value.flatMap(Int.init) }
        let perPage = min(value("per_page") ?? pageSize, pageSize)
        let page = max(value("page") ?? 1, 1)
        let start = (page - 1) * perPage
        let entries = (start..<min(start + perPage, entryCount)).map(entry)
        let data = (try? JSONSerialization.data(withJSONObject: entries)) ?? Data("[]".utf8)
        return Response(statusCode: 200, data: data)
    }

    /// A small PNG for `/images/…`; 404 for anything else on the image host.
    static func imageResponse(for url: URL) -> Response {
        guard url.path().hasPrefix("/images/") else {
            return Response(statusCode: 404, data: Data("Not Found".utf8))
        }
        let index = Int(url.deletingPathExtension().lastPathComponent.split(separator: "-").last ?? "") ?? 0
        let color = UIColor(hue: CGFloat(index % 12) / 12, saturation: 0.6, brightness: 0.8, alpha: 1)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        return Response(statusCode: 200, data: image.pngData() ?? Data())
    }

    /// The feed entry at `index` (0 = newest), in the `apod-basic` JSON shape.
    static func entry(_ index: Int) -> [String: String] {
        var entry = [
            "date": date(index),
            "title": "Stub APOD \(index + 1)",
            "media_type": "image",
            "url": "https://science.nasa.gov/image-article/stub-\(index)/",
            "hdurl": "https://\(imageHost)/images/stub-\(index).png",
            "explanation": "<strong>Explanation:</strong> The explanation of stub APOD \(index + 1).",
            "copyright": "<a href=\"https://example.com/\(index)\">Photographer \(index + 1)</a>",
            "alt": "A stub image, number \(index + 1).",
        ]
        switch index {
        case Special.richImage:
            entry["title"] = "Stub Galaxy"
            entry["copyright"] = "<a href=\"https://example.com/jane\">Jane Doe</a>"
            entry["explanation"] = "<strong>Explanation:</strong> A <a href=\"https://example.com\">stub</a>&#8217;s explanation &amp; more."
        case Special.videoFile:
            entry["title"] = "Stub Video File"
            entry["media_type"] = "video"
            entry["basic_html"] = "<video controls><source src=\"https://\(imageHost)/video/stub.mp4\" type=\"video/mp4\"></video>"
        case Special.youTubeVideo:
            entry["title"] = "Stub YouTube Video"
            entry["media_type"] = "video"
            entry["basic_html"] = "<iframe src=\"//www.youtube.com/embed/stubVideo01?rel=0\"></iframe>"
        case Special.unplayableVideo:
            entry["title"] = "Stub Unplayable Video"
            entry["media_type"] = "video"
            entry["basic_html"] = "<iframe src=\"https://example.com/player\"></iframe>"
        case Special.labelledCredit:
            entry["copyright"] = "<b> Image Credit &amp; Copyright: </b> Old Style Name"
        case Special.brokenImage:
            entry["hdurl"] = "https://\(imageHost)/missing/stub-\(index).png"
        default:
            break
        }
        return entry
    }

    /// `newestDate` minus `index` days, as "yyyy-MM-dd".
    static func date(_ index: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let formatter = Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash)
        let newest = (try? formatter.parse(newestDate)) ?? .now
        let day = calendar.date(byAdding: .day, value: -index, to: newest) ?? newest
        return day.formatted(formatter)
    }

    // MARK: - URLProtocol

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let stub = Self.response(for: url)
        let response = HTTPURLResponse(url: url, statusCode: stub.statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
