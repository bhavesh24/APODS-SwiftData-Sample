//
//  APODViewModel.swift
//  SwiftData-Sample
//
//  Created by Bhavesh on 10/01/24.
//

import Foundation
import SwiftData
import SwiftUI

@MainActor class APODViewModel: ObservableObject {
    @Published var error: String?
    @Published var isLoading: Bool = true
    let networkManager: NetworkManager
    private let defaults: UserDefaults
    let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.countLimit = 100 // 100 items
        cache.totalCostLimit = 1024 * 1024 * 100
        return cache
    }()

    /// `networkManager` and `defaults` are injectable for tests.
    init(networkManager: NetworkManager = .shared(), defaults: UserDefaults = .standard) {
        self.networkManager = networkManager
        self.defaults = defaults
    }
    
    /// The feed returns at most 25 entries per page, newest first; 4 pages = the latest 100.
    private static let pageSize = 25
    private static let pageCount = 4
    /// Entries saved before the move to the apod-basic feed have links outside this host.
    private static let currentHost = "science.nasa.gov"
    /// Bump when saved APODs need fields they weren't saved with; older stores are
    /// replaced once. 2 = `videoURL` added.
    static let currentDataVersion = 2
    private static let dataVersionKey = "apodDataVersion"

    /// Clears out entries from the old API, then fetches if the store is empty.
    func loadIfNeeded(context: ModelContext) async {
        do {
            try removeLegacyEntries(context: context)
            if try context.fetchCount(FetchDescriptor<APOD>()) == 0 {
                await getAPODS(context: context)
            } else {
                isLoading = false
            }
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    /// Deletes all saved APODs, so the store refills with a clean "latest 100", if any
    /// came from the old api.nasa.gov feed (their image links no longer load) or the
    /// store was saved by an older data version (missing fields such as `videoURL`).
    func removeLegacyEntries(context: ModelContext) throws {
        let isOutdated = defaults.integer(forKey: Self.dataVersionKey) < Self.currentDataVersion
        let saved = try context.fetch(FetchDescriptor<APOD>())
        let hasLegacy = saved.contains { apod in
            URL(string: apod.url ?? Constants.noSpace)?.host() != Self.currentHost
        }
        if (isOutdated && !saved.isEmpty) || hasLegacy {
            try context.delete(model: APOD.self)
            try context.save()
        }
        defaults.set(Self.currentDataVersion, forKey: Self.dataVersionKey)
    }

    func getAPODS(context: ModelContext) async {
        error = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let networkManager = self.networkManager
            let pages = try await withThrowingTaskGroup(of: (Int, Data).self) { group in
                for page in 1...Self.pageCount {
                    group.addTask {
                        let data = try await networkManager.getData(queryParams: [
                            QueryParams.perPage: String(Self.pageSize),
                            QueryParams.page: String(page),
                        ])
                        return (page, data)
                    }
                }
                var results: [(Int, Data)] = []
                for try await result in group { results.append(result) }
                return results.sorted { $0.0 < $1.0 }.map(\.1)
            }
            // A new APOD published between requests shifts the pages, so drop repeated dates.
            var seenDates = Set<String>()
            var apodsDecoded: [APOD] = []
            for data in pages {
                for apod in try JSONDecoder().decode([APOD].self, from: data)
                where seenDates.insert(apod.date ?? Constants.noSpace).inserted {
                    apodsDecoded.append(apod)
                }
            }
            print(context.container.configurations.first?.url.path(percentEncoded: false) as Any)
            let bgImporter = BackgroundImporter(modelContainer: context.container, apods: apodsDecoded)
            try await bgImporter.backgroundInsert()
        } catch {
            self.error = error.localizedDescription
        }
    }
    
}
