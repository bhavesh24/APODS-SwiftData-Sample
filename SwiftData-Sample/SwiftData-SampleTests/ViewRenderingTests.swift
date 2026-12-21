//
//  ViewRenderingTests.swift
//  SwiftData-SampleTests
//
//  Lays out each screen in its states so view bodies run in unit tests. Images come from
//  the app's stub host, so nothing reaches the network.
//

import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import SwiftData_Sample

/// Serialized: each test puts a window on screen, and windows from tests running in
/// parallel would compete to be key and visible.
@MainActor @Suite(.serialized)
struct ViewRenderingTests {

    @Test func gridShowsSavedAPODsAndLoadsTheirThumbnails() async throws {
        let container = try Fixtures.container()
        for index in 0..<6 {
            container.mainContext.insert(try Fixtures.stubAPOD(index))
        }
        try container.mainContext.save()
        let defaults = Fixtures.defaults()
        defaults.set(APODViewModel.currentDataVersion, forKey: "apodDataVersion")
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: defaults)

        let window = show(APODView(apodViewModel: viewModel).modelContainer(container))
        defer { window.isHidden = true }

        #expect(window.bounds.width > 0)
        // The newest card's thumbnail is downloaded, shrunk and cached.
        let url = NSURL(string: "https://\(UITestStubURLProtocol.imageHost)/images/stub-0.png")!
        #expect(await waitUntil { viewModel.cache.object(forKey: url) != nil })
        let thumbnail = try #require(viewModel.cache.object(forKey: url))
        #expect(thumbnail.size.width <= 600)
        #expect(viewModel.isLoading == false)
    }

    @Test func gridLoadsAnEmptyStoreFromTheFeed() async throws {
        let container = try Fixtures.container()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: Fixtures.defaults())

        let window = show(APODView(apodViewModel: viewModel).modelContainer(container))
        defer { window.isHidden = true }

        #expect(await waitUntil { (try? container.mainContext.fetchCount(FetchDescriptor<APOD>())) == 100 })
        #expect(await waitUntil { !viewModel.isLoading })
    }

    @Test func gridShowsLoadingAndErrorStates() throws {
        let container = try Fixtures.container()
        let (manager, _) = Fixtures.manager { _ in .failure(.notConnectedToInternet) }

        let loading = APODViewModel(networkManager: manager, defaults: Fixtures.defaults())
        render(APODView(apodViewModel: loading).modelContainer(container), wait: 0)

        let failed = APODViewModel(networkManager: manager, defaults: Fixtures.defaults())
        failed.isLoading = false
        failed.error = "Something went wrong"
        let view = render(APODView(apodViewModel: failed).modelContainer(container))

        #expect(view.bounds.width > 0)
    }

    @Test func cardsRenderEveryKindOfEntry() throws {
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: Fixtures.defaults())
        for index in 0...5 {
            let apod = try Fixtures.stubAPOD(index)
            let view = render(APODCard(item: apod, apodViewModel: viewModel).frame(width: 180), wait: 0.1)
            #expect(view.bounds.width > 0, "entry \(index)")
        }
        // No image URL at all, and one that isn't a URL.
        render(APODCard(item: try Fixtures.apod(["title": "No image"]), apodViewModel: viewModel))
        render(APODCard(item: try Fixtures.apod(["media_type": "image", "hdurl": ""]), apodViewModel: viewModel))
    }

    @Test func aBrokenThumbnailIsNotCached() throws {
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: Fixtures.defaults())
        let broken = try Fixtures.stubAPOD(UITestStubURLProtocol.Special.brokenImage)

        render(APODCard(item: broken, apodViewModel: viewModel), wait: 0.5)

        #expect(viewModel.cache.object(forKey: NSURL(string: broken.imageURL!)!) == nil)
    }

    @Test func detailRendersEveryKindOfEntry() throws {
        for index in 0...5 {
            let apod = try Fixtures.stubAPOD(index)
            let view = render(NavigationStack { APODDetailView(apod: apod) }, wait: 0.1)
            #expect(view.bounds.width > 0, "entry \(index)")
        }
        let empty = try Fixtures.apod([:])
        render(NavigationStack { APODDetailView(apod: empty) })
    }

    @Test func appBuildsItsScene() {
        let app = SwiftData_SampleApp()
        _ = app.body
    }
}
