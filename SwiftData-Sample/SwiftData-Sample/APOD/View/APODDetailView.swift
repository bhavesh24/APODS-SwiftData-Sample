//
//  APODDetailView.swift
//  SwiftData-Sample
//

import AVKit
import SwiftUI
import SwiftData

/// One APOD: the full-size image (or video), title, date, credit, explanation and a link
/// to NASA's page.
struct APODDetailView: View {
    let apod: APOD
    /// Created when the user taps play, so a video file isn't downloaded until then.
    @State private var player: AVPlayer?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                media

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
                        Label("View on NASA", systemImage: "safari")
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
        }
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { player?.pause() }
    }

    /// Where a video plays: in the app (a video file) or outside it (YouTube).
    private enum VideoSource {
        case file(URL)
        case youtube(URL)
    }

    private var videoSource: VideoSource? {
        guard apod.APODMediaTypeEnum == .video,
              let string = apod.videoURL, let url = URL(string: string) else { return nil }
        return APOD.isVideoFile(string) ? .file(url) : .youtube(url)
    }

    @ViewBuilder private var media: some View {
        if let player {
            VideoPlayer(player: player)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            image
                .overlay { playControl }
        }
    }

    @ViewBuilder private var playControl: some View {
        switch videoSource {
        case .file(let url):
            Button {
                startPlayback(url)
            } label: {
                playIcon
            }
            .accessibilityLabel("Play video")
        case .youtube(let url):
            Link(destination: url) {
                playIcon
            }
            .accessibilityLabel("Watch on YouTube")
            .accessibilityHint("Opens outside the app")
        case nil:
            EmptyView()
        }
    }

    private var playIcon: some View {
        Image(systemName: "play.circle.fill")
            .font(.system(size: 56))
            .foregroundStyle(.white.opacity(0.9))
            .shadow(radius: 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
    }

    private func startPlayback(_ url: URL) {
        // Play sound even when the ring/silent switch is on silent, like other video apps.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let player = AVPlayer(url: url)
        self.player = player
        player.play()
    }

    @ViewBuilder private var image: some View {
        if let imageURL = apod.imageURL.flatMap(URL.init(string:)) {
            AsyncImage(url: imageURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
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
