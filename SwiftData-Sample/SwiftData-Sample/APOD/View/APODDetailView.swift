//
//  APODDetailView.swift
//  SwiftData-Sample
//

import SwiftUI
import SwiftData

/// One APOD: the full-size image, title, date, credit, explanation and a link to NASA's page.
struct APODDetailView: View {
    let apod: APOD

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                image

                VStack(alignment: .leading, spacing: 4) {
                    Text(apod.title ?? "")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    if let date = apod.displayDate {
                        Text(date)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if let credit = apod.credit {
                    Text(credit)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let explanation = apod.explanationText {
                    Text(explanation)
                        .font(.body)
                        .textSelection(.enabled)
                }

                if let link = apod.url.flatMap(URL.init(string:)) {
                    Link(destination: link) {
                        Label(isVideo ? "Watch on NASA" : "View on NASA", systemImage: "safari")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var isVideo: Bool { apod.APODMediaTypeEnum == .video }

    @ViewBuilder private var image: some View {
        if let imageURL = apod.imageURL.flatMap(URL.init(string:)) {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            if isVideo {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 56))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .shadow(radius: 4)
                            }
                        }
                case .failure:
                    imagePlaceholder {
                        Label("Image unavailable", systemImage: "photo")
                            .foregroundStyle(.secondary)
                    }
                default:
                    imagePlaceholder { ProgressView() }
                }
            }
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(apod.alt ?? apod.title ?? "")
            .accessibilityAddTraits(.isImage)
        }
    }

    private func imagePlaceholder(@ViewBuilder _ content: () -> some View) -> some View {
        Rectangle()
            .fill(.quaternary)
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay { content() }
    }
}

#Preview {
    let container = try! ModelContainer(for: APOD.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let json = """
    {"date": "2026-12-21", "title": "NGC 1365: The Great Barred Spiral Galaxy", "media_type": "image",
     "url": "https://science.nasa.gov/image-article/apod-2026-december-21-ngc-1365-the-great-barred-spiral-galaxy/",
     "hdurl": "https://assets.science.nasa.gov/content/dam/science/cds/apod/apod/2026/december/NGC1365_Bayliss.jpg",
     "explanation": "<strong>Explanation:</strong> Have you heard of <a href=\\"#\\">barred spiral galaxies</a>? NGC 1365 is one.",
     "copyright": "<a href=\\"#\\">Michele Hernandez Bayliss</a>",
     "alt": "A colorful spiral galaxy with a central bar."}
    """
    let apod = try! JSONDecoder().decode(APOD.self, from: Data(json.utf8))
    container.mainContext.insert(apod)
    return NavigationStack { APODDetailView(apod: apod) }
        .modelContainer(container)
}
