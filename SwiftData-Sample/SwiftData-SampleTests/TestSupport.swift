//
//  TestSupport.swift
//  SwiftData-SampleTests
//
//  Shared helpers: a stub network, APOD fixtures, in-memory stores and view rendering.
//

import Foundation
import os
import SwiftData
import SwiftUI
import UIKit
@testable import SwiftData_Sample

/// Answers `URLSession` requests from handlers registered per host, and records them.
/// Each test uses its own random host, so tests running in parallel never share stubs.
final class StubURLProtocol: URLProtocol {
    enum Stub: Sendable {
        case success(statusCode: Int = 200, data: Data)
        case failure(URLError.Code)
    }

    typealias Handler = @Sendable (URL) -> Stub

    private struct State {
        var handlers: [String: Handler] = [:]
        var requests: [String: [URL]] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    /// A new random host whose requests `handler` answers.
    static func host(_ handler: @escaping Handler) -> String {
        let host = "stub-\(UUID().uuidString.prefix(8).lowercased()).test"
        state.withLock { $0.handlers[host] = handler }
        return host
    }

    static func requests(to host: String) -> [URL] {
        state.withLock { $0.requests[host] ?? [] }
    }

    /// A session whose requests are all answered by this protocol.
    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host() else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let handler = Self.state.withLock { state -> Handler? in
            state.requests[host, default: []].append(url)
            return state.handlers[host]
        }
        switch handler?(url) {
        case let .success(statusCode, data):
            let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
        }
    }

    override func stopLoading() {}
}

enum Fixtures {
    /// Decodes one APOD from feed-shaped JSON fields.
    static func apod(_ fields: [String: String]) throws -> APOD {
        let data = try JSONSerialization.data(withJSONObject: fields)
        return try JSONDecoder().decode(APOD.self, from: data)
    }

    /// The stub feed's entry at `index`, decoded (see `UITestStubURLProtocol.Special`).
    static func stubAPOD(_ index: Int) throws -> APOD {
        try apod(UITestStubURLProtocol.entry(index))
    }

    /// An empty in-memory store for APODs.
    @MainActor static func container() throws -> ModelContainer {
        try ModelContainer(for: APOD.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// A network manager whose feed and images come from the app's UI test stub, with
    /// its own image cache folder.
    static func stubFeedManager() -> NetworkManager {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UITestStubURLProtocol.self]
        return NetworkManager(session: URLSession(configuration: configuration),
                              baseURL: "https://feed.stub/wp-json/wp/v2/apod-basic",
                              imageCacheDirectory: temporaryDirectory())
    }

    /// A network manager answered by `handler`, on its own host and cache folder.
    static func manager(_ handler: @escaping StubURLProtocol.Handler) -> (NetworkManager, host: String) {
        let host = StubURLProtocol.host(handler)
        let manager = NetworkManager(session: StubURLProtocol.makeSession(),
                                     baseURL: "https://\(host)/wp-json/wp/v2/apod-basic",
                                     imageCacheDirectory: temporaryDirectory())
        return (manager, host)
    }

    static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("tests-\(UUID().uuidString)", isDirectory: true)
    }

    /// A fresh, empty `UserDefaults` suite.
    static func defaults() -> UserDefaults {
        let name = "tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    static let pngData: Data = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 6)).image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 6))
    }.pngData()!
}

/// Hosts `view` in an on-screen window and lays it out, so its body (and `.task`s) run.
/// The window is hidden afterwards, which cancels the view's tasks.
@MainActor @discardableResult
func render(_ view: some View, size: CGSize = CGSize(width: 390, height: 844), wait: TimeInterval = 0.05) -> UIView {
    let window = show(view, size: size)
    RunLoop.main.run(until: Date().addingTimeInterval(wait))
    window.isHidden = true
    return window.rootViewController!.view
}

/// Hosts `view` in an on-screen window and leaves it showing; hide it when done.
/// The window joins the host app's scene: iOS doesn't promise to show a window without a
/// scene, and a view that never appears never starts its `.task`.
@MainActor
func show(_ view: some View, size: CGSize = CGSize(width: 390, height: 844)) -> UIWindow {
    let hosting = UIHostingController(rootView: view)
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow()
    window.frame = CGRect(origin: .zero, size: size)
    window.rootViewController = hosting
    window.makeKeyAndVisible()
    hosting.view.setNeedsLayout()
    hosting.view.layoutIfNeeded()
    return window
}

/// Waits until `condition` is true or `timeout` passes. It suspends between checks (rather
/// than spinning the run loop), so main-actor work such as a view's `.task` can run.
/// The timeout is generous because CI simulators can be much slower than a local one.
@MainActor
func waitUntil(timeout: TimeInterval = 15, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() && Date() < deadline {
        try? await Task.sleep(for: .milliseconds(20))
    }
    return condition()
}
