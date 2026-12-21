//
//  APODCard.swift
//  SwiftData-Sample
//
//  Created by Bhavesh on 10/01/24.
//

import ImageIO
import SwiftUI
import UIKit

/// One APOD in the home grid: a square thumbnail, the title and the credit.
struct APODCard: View {
    let item: APOD
    let apodViewModel: APODViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnail
            Text(item.title ?? "")
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let credit = item.credit {
                Text(credit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("apod-card-\(item.date ?? "")")
    }

    private var thumbnail: some View {
        // Square cell; the image fills it and is cropped.
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                APODThumbnail(urlString: item.imageURL, cache: apodViewModel.cache,
                              networkManager: apodViewModel.networkManager)
            }
            .overlay(alignment: .bottomTrailing) {
                if item.APODMediaTypeEnum == .video {
                    Image(systemName: "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .shadow(radius: 3)
                        .padding(6)
                        .accessibilityLabel("Video")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// Loads an APOD image through `NetworkManager.loadImageData` (cached on disk in the
/// temp directory) and shrinks it to thumbnail size before display, so the grid never
/// holds full-size images (often 3–5 MB files) in memory. Thumbnails are kept in the
/// view model's `NSCache`.
private struct APODThumbnail: View {
    let urlString: String?
    let cache: NSCache<NSURL, UIImage>
    let networkManager: NetworkManager
    @State private var image: UIImage?
    @State private var failed = false

    /// Longest side in pixels: about a 200 pt cell at 3x.
    private static let maxPixelSize = 600

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if failed || url == nil {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .task(id: urlString) { await load() }
    }

    private var url: URL? { urlString.flatMap(URL.init(string:)) }

    private func load() async {
        guard let url else { return }
        if let cached = cache.object(forKey: url as NSURL) {
            image = cached
            return
        }
        let data = await withCheckedContinuation { continuation in
            networkManager.loadImageData(url: url) { data, _ in
                continuation.resume(returning: data)
            }
        }
        guard let data else {
            failed = true
            return
        }
        let maxPixelSize = Self.maxPixelSize
        let thumbnail = await Task.detached(priority: .userInitiated) {
            Self.downsample(data, maxPixelSize: maxPixelSize)
        }.value
        guard let thumbnail else {
            failed = true
            return
        }
        cache.setObject(thumbnail, forKey: url as NSURL)
        image = thumbnail
    }

    /// Decodes a smaller version of the image straight from its data with ImageIO,
    /// without decoding the full-size bitmap first.
    nonisolated private static func downsample(_ data: Data, maxPixelSize: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
