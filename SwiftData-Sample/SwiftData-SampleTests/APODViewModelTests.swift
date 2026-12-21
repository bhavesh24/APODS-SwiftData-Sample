//
//  APODViewModelTests.swift
//  SwiftData-SampleTests
//
//  Loading, deduplicating and replacing saved APODs. Feeds come from the app's UI test
//  stub (100 entries) or from per-test `StubURLProtocol` hosts; stores are in memory.
//

import Foundation
import SwiftData
import Testing
@testable import SwiftData_Sample

@MainActor
struct APODViewModelTests {

    @Test func loadsTheLatest100IntoAnEmptyStore() async throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: defaults)

        await viewModel.loadIfNeeded(context: container.mainContext)

        let saved = try container.mainContext.fetch(FetchDescriptor<APOD>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        #expect(saved.count == 100)
        #expect(Set(saved.compactMap(\.date)).count == 100)
        #expect(saved.first?.title == "Stub Galaxy")
        #expect(viewModel.error == nil)
        #expect(viewModel.isLoading == false)
        #expect(defaults.integer(forKey: "apodDataVersion") == APODViewModel.currentDataVersion)
    }

    @Test func doesNotFetchWhenTheStoreIsCurrent() async throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        defaults.set(APODViewModel.currentDataVersion, forKey: "apodDataVersion")
        container.mainContext.insert(try Fixtures.stubAPOD(7))
        try container.mainContext.save()
        let (manager, host) = Fixtures.manager { _ in .failure(.notConnectedToInternet) }
        let viewModel = APODViewModel(networkManager: manager, defaults: defaults)

        await viewModel.loadIfNeeded(context: container.mainContext)

        #expect(StubURLProtocol.requests(to: host).isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<APOD>()) == 1)
        #expect(viewModel.isLoading == false)
        #expect(viewModel.error == nil)
    }

    @Test func replacesEntriesFromTheOldAPI() async throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        defaults.set(APODViewModel.currentDataVersion, forKey: "apodDataVersion")
        let legacy = try Fixtures.apod(["date": "2020-01-01", "url": "https://apod.nasa.gov/apod/image/a.jpg"])
        container.mainContext.insert(legacy)
        container.mainContext.insert(try Fixtures.apod(["date": "2020-01-02"])) // no url at all
        try container.mainContext.save()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: defaults)

        await viewModel.loadIfNeeded(context: container.mainContext)

        let dates = try container.mainContext.fetch(FetchDescriptor<APOD>()).compactMap(\.date)
        #expect(dates.count == 100)
        #expect(!dates.contains("2020-01-01"))
    }

    @Test func replacesAStoreSavedByAnOlderDataVersion() async throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        defaults.set(APODViewModel.currentDataVersion - 1, forKey: "apodDataVersion")
        let old = try Fixtures.apod(["date": "2020-01-01", "url": "https://science.nasa.gov/old/"])
        container.mainContext.insert(old)
        try container.mainContext.save()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: defaults)

        await viewModel.loadIfNeeded(context: container.mainContext)

        let dates = try container.mainContext.fetch(FetchDescriptor<APOD>()).compactMap(\.date)
        #expect(dates.count == 100)
        #expect(!dates.contains("2020-01-01"))
        #expect(defaults.integer(forKey: "apodDataVersion") == APODViewModel.currentDataVersion)
    }

    @Test func keepsAnEmptyStoreWhenOnlyTheVersionIsOld() throws {
        let container = try Fixtures.container()
        let defaults = Fixtures.defaults()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: defaults)

        try viewModel.removeLegacyEntries(context: container.mainContext)

        #expect(defaults.integer(forKey: "apodDataVersion") == APODViewModel.currentDataVersion)
    }

    @Test func dropsRepeatedDatesAcrossPages() async throws {
        // Page 2 starts with the last entry of page 1, as when an APOD is published mid-fetch.
        let (manager, host) = Fixtures.manager { url in
            let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "page" }?.value.flatMap(Int.init) ?? 1
            let start = (page - 1) * 25 - (page > 1 ? 1 : 0)
            let entries = (start..<start + 25).map(UITestStubURLProtocol.entry)
            return .success(data: try! JSONSerialization.data(withJSONObject: entries))
        }
        let container = try Fixtures.container()
        let viewModel = APODViewModel(networkManager: manager, defaults: Fixtures.defaults())

        await viewModel.getAPODS(context: container.mainContext)

        #expect(StubURLProtocol.requests(to: host).count == 4)
        let saved = try container.mainContext.fetch(FetchDescriptor<APOD>())
        #expect(saved.count == 99)
        #expect(Set(saved.compactMap(\.date)).count == 99)
    }

    @Test func showsAnErrorWhenTheFeedFails() async throws {
        let (manager, _) = Fixtures.manager { _ in .success(statusCode: 503, data: Data()) }
        let container = try Fixtures.container()
        let viewModel = APODViewModel(networkManager: manager, defaults: Fixtures.defaults())

        await viewModel.loadIfNeeded(context: container.mainContext)

        #expect(viewModel.error == "We're facing some issues!")
        #expect(viewModel.isLoading == false)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<APOD>()) == 0)
    }

    @Test func showsAnErrorWhenTheFeedIsNotJSON() async throws {
        let (manager, _) = Fixtures.manager { _ in .success(data: Data("<html>".utf8)) }
        let container = try Fixtures.container()
        let viewModel = APODViewModel(networkManager: manager, defaults: Fixtures.defaults())

        await viewModel.getAPODS(context: container.mainContext)

        #expect(viewModel.error != nil)
        #expect(viewModel.isLoading == false)
    }

    @Test func retryClearsTheErrorOnSuccess() async throws {
        let container = try Fixtures.container()
        let viewModel = APODViewModel(networkManager: Fixtures.stubFeedManager(), defaults: Fixtures.defaults())
        viewModel.error = "Earlier failure"

        await viewModel.getAPODS(context: container.mainContext)

        #expect(viewModel.error == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<APOD>()) == 100)
    }
}
