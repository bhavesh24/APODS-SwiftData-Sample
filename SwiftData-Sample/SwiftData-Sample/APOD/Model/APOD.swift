//
//  APOD.swift
//  SwiftData-Sample
//
//  Created by Bhavesh on 09/01/24.
//

import SwiftData
import Foundation

@Model class APOD: Decodable {
    
    public var date: String?
    public var explanation: String?
    public var hdUrl: String?
    public var isFavorite: Bool
    public var mediaType: String?
    public var thumbnail: String?
    public var title: String?
    public var url: String?
    /// Plain-text credit line, e.g. "Credit: Jane Doe", built from the feed's
    /// HTML `copyright` (or `credit`) field. Nil if the feed gives none.
    public var credit: String?
    /// The feed's description of the image, for VoiceOver. Nil for entries saved
    /// before it was added.
    public var alt: String?
    /// For videos: the playable source found in the feed's `basic_html`, either a
    /// video file (e.g. an .mp4 on assets.science.nasa.gov) or a YouTube watch URL.
    /// Nil for images, or when the page embeds something else.
    public var videoURL: String?
    
    enum CodingKeys: String, CodingKey {
        case date
        case explanation
        case hdUrl = "hdurl"
        case mediaType = "media_type"
        case thumbnail = "thumbnail_url"
        case title
        case url
        case credit
        case copyright
        case alt
        case basicHTML = "basic_html"
    }
    
    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        explanation = try? container.decode(String?.self, forKey: .explanation)
        hdUrl = try? container.decode(String?.self, forKey: .hdUrl)
        mediaType = try? container.decode(String?.self, forKey: .mediaType)
        thumbnail = try? container.decode(String?.self, forKey: .thumbnail)
        title = try? container.decode(String?.self, forKey: .title)
        url = try? container.decode(String?.self, forKey: .url)
        date = try? container.decode(String?.self, forKey: .date)
        let copyrightHTML = try? container.decode(String?.self, forKey: .copyright)
        let creditHTML = try? container.decode(String?.self, forKey: .credit)
        credit = APOD.creditLine(fromHTML: copyrightHTML ?? creditHTML)
        alt = try? container.decode(String?.self, forKey: .alt)
        isFavorite = false
        if mediaType == APODMediaType.video.rawValue {
            let basicHTML = try? container.decode(String?.self, forKey: .basicHTML)
            videoURL = APOD.videoURL(fromHTML: basicHTML)
        }
    }
}

enum APODMediaType: String {
    case image
    case video
    case unknown
}

enum Constants {
    static let noSpace = ""
}

extension APOD {
    var APODMediaTypeEnum: APODMediaType {
        if let apodMediaType = APODMediaType(rawValue: mediaType ?? Constants.noSpace) {
              return apodMediaType
          }
          return APODMediaType.unknown
    }
   
    /// The apod-basic feed puts the image in `hdurl` for both images and videos
    /// (a still frame for videos); `url` is the APOD web page.
    var imageURL: String? {
      switch APODMediaTypeEnum {
      case .image, .video:
          return hdUrl
      default:
          return nil
      }
   }
}

extension APOD {
    /// Turns the feed's HTML credit (e.g. `<a href="…">Jane Doe</a>` or
    /// `<b> Image Credit &amp; Copyright: </b> …`) into one plain-text line.
    /// Adds "Credit: " unless the text already starts with its own label.
    static func creditLine(fromHTML html: String?) -> String? {
        guard let text = plainText(fromHTML: html) else { return nil }
        let hasLabel = text.prefix(60).contains(/(?i)(credit|copyright)[^:]*:/)
        return hasLabel ? text : "Credit: " + text
    }

    /// Strips tags, decodes entities and tidies spacing. Nil if nothing is left.
    static func plainText(fromHTML html: String?) -> String? {
        guard let html else { return nil }
        // Line-breaking tags become spaces; inline tags (links, bold) are removed without
        // adding one, so `<a>ESA</a>’s` stays "ESA’s", as a browser would show it.
        var text = html.replacing(/(?i)<\/?(?:br|p|div|li|ul|ol|h[1-6]|tr|td|table|blockquote)\b[^>]*>/, with: " ")
        text = text.replacing(/<[^>]*>/, with: "")
        text = decodeHTMLEntities(text)
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        text = text.replacing(/\ ([,.;:!?)])/) { String($0.output.1) }
        text = text.replacing(/\(\s+/, with: "(")
        // Old entries often break a line before a possessive: `</a>\n’s` or "Titan 's".
        text = text.replacing(/(\w)\s+(['’]s\b)/) { "\($0.output.1)\($0.output.2)" }
        return text.isEmpty ? nil : text
    }

    /// Finds the video an APOD page embeds. Only `src` attributes count (`<source>`,
    /// `<video>`, `<iframe>`), so links in the explanation text are ignored. Prefers a
    /// video file; otherwise turns a YouTube embed into a watch URL.
    static func videoURL(fromHTML html: String?) -> String? {
        guard let html else { return nil }
        let sources = html.matches(of: /(?i)\bsrc\s*=\s*["']([^"']+)["']/).map { match in
            let src = String(match.output.1)
            return src.hasPrefix("//") ? "https:" + src : src
        }
        if let file = sources.first(where: { isVideoFile($0) }) {
            return file
        }
        for src in sources {
            if let id = src.firstMatch(of: /(?i)youtube(?:-nocookie)?\.com\/embed\/([A-Za-z0-9_-]{6,})/)?.output.1 {
                return "https://www.youtube.com/watch?v=\(id)"
            }
        }
        return nil
    }

    /// True for a direct video file that AVPlayer can stream (not a web page).
    static func isVideoFile(_ urlString: String) -> Bool {
        guard let path = URL(string: urlString)?.path().lowercased() else { return false }
        return [".mp4", ".mov", ".m4v", ".m3u8"].contains { path.hasSuffix($0) }
    }

    /// The explanation as plain text, without the feed's leading "Explanation:" label.
    var explanationText: String? {
        guard let text = APOD.plainText(fromHTML: explanation) else { return nil }
        let body = text.replacing(/^(?i)explanation:\s*/, with: "")
        return body.isEmpty ? nil : body
    }

    /// The date for display, e.g. "21 December 2026" (format follows the device locale).
    var displayDate: String? {
        guard let date,
              let parsed = try? Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash).parse(date)
        else { return date }
        // Parsed as midnight UTC; format in UTC too so the day can't shift.
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.timeZone = .gmt
        return parsed.formatted(style)
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        let named = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&apos;": "'", "&nbsp;": " "]
        var result = text.replacing(/&#(x?)([0-9a-fA-F]+);/) { match in
            let radix = match.output.1.isEmpty ? 10 : 16
            guard let code = UInt32(match.output.2, radix: radix), let scalar = Unicode.Scalar(code) else {
                return String(match.output.0)
            }
            return String(Character(scalar))
        }
        for (entity, character) in named {
            result = result.replacing(entity, with: character)
        }
        return result
    }
}
