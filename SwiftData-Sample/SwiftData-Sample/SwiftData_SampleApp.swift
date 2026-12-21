//
//  SwiftData_SampleApp.swift
//  SwiftData-Sample
//
//  Created by Bhavesh on 09/01/24.
//

import SwiftUI
import SwiftData

@main
struct SwiftData_SampleApp: App {
    /// True in Debug builds run by tests (see `UITestStubURLProtocol.isActive`).
    private let isUITestRun: Bool

    init() {
        #if DEBUG
        isUITestRun = UITestStubURLProtocol.isActive()
        if isUITestRun {
            UITestStubURLProtocol.prepareForLaunch()
        }
        #else
        isUITestRun = false
        #endif
    }

    var body: some Scene {
        WindowGroup {
            APODView()
        }
        // UI test runs start from an empty store every launch, so each test sees the stub data.
        .modelContainer(for: APOD.self, inMemory: isUITestRun)
    }
}
