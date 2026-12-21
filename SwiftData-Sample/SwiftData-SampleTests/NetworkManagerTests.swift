//
//  NetworkManagerTests.swift
//  SwiftData-SampleTests
//

import Foundation
import Testing
@testable import SwiftData_Sample

struct NetworkManagerTests {

    // MARK: - getData

    @Test func getDataSendsSortedQueryParams() async throws {
        let (manager, host) = Fixtures.manager { _ in .success(data: Data("[]".utf8)) }

        let data = try await manager.getData(queryParams: [QueryParams.page: "2", QueryParams.perPage: "25"])

        #expect(data == Data("[]".utf8))
        let url = try #require(StubURLProtocol.requests(to: host).first)
        #expect(url.absoluteString == "https://\(host)/wp-json/wp/v2/apod-basic?page=2&per_page=25")
    }

    @Test func getDataThrowsOnAnHTTPError() async throws {
        let (manager, _) = Fixtures.manager { _ in .success(statusCode: 503, data: Data("down".utf8)) }

        await #expect {
            _ = try await manager.getData(queryParams: [:])
        } throws: { error in
            guard case NetworkError.invalidResponse(let data, _) = error else { return false }
            return data == Data("down".utf8)
        }
    }

    @Test func getDataPassesOnTransportErrors() async throws {
        let (manager, _) = Fixtures.manager { _ in .failure(.notConnectedToInternet) }

        await #expect(throws: URLError.self) {
            _ = try await manager.getData(queryParams: [:])
        }
    }

    @Test func getDataRejectsAnInvalidBaseURL() async throws {
        let manager = NetworkManager(session: StubURLProtocol.makeSession(), baseURL: "http://[bad",
                                     imageCacheDirectory: Fixtures.temporaryDirectory())

        await #expect {
            _ = try await manager.getData(queryParams: [:])
        } throws: { error in
            guard case NetworkError.invalidURL = error else { return false }
            return true
        }
    }

    @Test func networkErrorsHaveMessages() {
        #expect(NetworkError.invalidURL.localizedDescription == "Invalid URL")
        #expect(NetworkError.invalidResponse(nil, nil).localizedDescription == "We're facing some issues!")
    }

    // MARK: - Images

    @Test func loadImageDataDownloadsOnceThenUsesTheDiskCache() async throws {
        let (manager, host) = Fixtures.manager { _ in .success(data: Fixtures.pngData) }
        let url = URL(string: "https://\(host)/images/a.png")!

        let first = await load(url, with: manager)
        let second = await load(url, with: manager)

        #expect(first.data == Fixtures.pngData)
        #expect(second.data == Fixtures.pngData)
        #expect(StubURLProtocol.requests(to: host).count == 1)
        #expect(FileManager.default.fileExists(atPath: manager.imageCacheDirectory.appendingPathComponent("a.png").path()))
    }

    @Test func loadImageDataDoesNotCacheAnErrorPage() async throws {
        let (manager, host) = Fixtures.manager { _ in .success(statusCode: 404, data: Data("Not Found".utf8)) }
        let url = URL(string: "https://\(host)/images/missing.png")!

        let first = await load(url, with: manager)
        let second = await load(url, with: manager)

        #expect(first.data == nil)
        #expect(first.error is NetworkError)
        #expect(second.data == nil)
        #expect(StubURLProtocol.requests(to: host).count == 2)
    }

    @Test func loadImageDataReportsTransportErrors() async throws {
        let (manager, host) = Fixtures.manager { _ in .failure(.timedOut) }

        let result = await load(URL(string: "https://\(host)/images/slow.png")!, with: manager)

        #expect(result.data == nil)
        #expect((result.error as? URLError)?.code == .timedOut)
    }

    @Test func downloadReplacesAnExistingFile() async throws {
        let (manager, host) = Fixtures.manager { _ in .success(data: Data("new".utf8)) }
        let directory = Fixtures.temporaryDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("file.bin")
        try Data("old".utf8).write(to: file)

        let error = await withCheckedContinuation { continuation in
            manager.download(url: URL(string: "https://\(host)/file.bin")!, toFile: file) { continuation.resume(returning: $0) }
        }

        #expect(error == nil)
        #expect(try Data(contentsOf: file) == Data("new".utf8))
    }

    @Test func downloadReportsFileSystemErrors() async throws {
        let (manager, host) = Fixtures.manager { _ in .success(data: Data("x".utf8)) }
        let file = Fixtures.temporaryDirectory().appendingPathComponent("no-such-folder/file.bin")

        let error = await withCheckedContinuation { continuation in
            manager.download(url: URL(string: "https://\(host)/file.bin")!, toFile: file) { continuation.resume(returning: $0) }
        }

        #expect(error != nil)
    }

    // MARK: - Shared instance

    @Test func sharedUsesTheStubOnlyWhenTestsAskForIt() {
        let stubbed = NetworkManager.shared(arguments: [UITestStubURLProtocol.launchArgument], environment: [:])
        #expect(stubbed.imageCacheDirectory == UITestStubURLProtocol.imageCacheDirectory)
        #expect(stubbed.session?.configuration.protocolClasses?.first == UITestStubURLProtocol.self)

        let hosted = NetworkManager.shared(arguments: [], environment: ["XCTestConfigurationFilePath": "/x"])
        #expect(hosted.imageCacheDirectory == UITestStubURLProtocol.imageCacheDirectory)

        let real = NetworkManager.shared(arguments: [], environment: [:])
        #expect(real.imageCacheDirectory == NetworkManager.defaultImageCacheDirectory)
        #expect(real.baseURL == NetworkConstants.baseUrl)
    }

    // MARK: - Helpers

    private struct Loaded: Sendable {
        var data: Data?
        var error: (any Error)?
    }

    private func load(_ url: URL, with manager: NetworkManager) async -> Loaded {
        await withCheckedContinuation { continuation in
            manager.loadImageData(url: url) { data, error in
                continuation.resume(returning: Loaded(data: data, error: error))
            }
        }
    }
}
