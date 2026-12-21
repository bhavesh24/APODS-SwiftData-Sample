//
//  ContentView.swift
//  SwiftData-Sample
//
//  Created by Bhavesh on 09/01/24.
//

import SwiftUI
import SwiftData

struct APODView: View {
    @StateObject var apodViewModel: APODViewModel
    @Environment(\.modelContext) private var context: ModelContext
    @Query(sort: \APOD.date, order: .reverse) var apods: [APOD]

    /// `apodViewModel` is injectable for tests.
    init(apodViewModel: @autoclosure @escaping () -> APODViewModel = APODViewModel()) {
        _apodViewModel = StateObject(wrappedValue: apodViewModel())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    // Adaptive columns: 2 on iPhone portrait, more on wider screens.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12, alignment: .top)], spacing: 20) {
                        ForEach(apods) { item in
                            NavigationLink(value: item) {
                                APODCard(item: item, apodViewModel: apodViewModel)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }.navigationTitle("APODS")
                    .navigationDestination(for: APOD.self) { apod in
                        APODDetailView(apod: apod)
                    }
                    .task {
                        await apodViewModel.loadIfNeeded(context: context)
                    }
                if apods.isEmpty {
                    if apodViewModel.isLoading {
                        ProgressView()
                    } else if let error = apodViewModel.error {
                        ContentUnavailableView {
                            Label("Couldn't load APODs", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(error)
                        } actions: {
                            Button("Retry") {
                                Task { await apodViewModel.getAPODS(context: context) }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
        }
    }
    
}

#Preview {
    APODView()
}
