import SwiftUI
import UIKit
import WebKit

let mediaLibraryUploadChunkSize = 1024 * 1024

enum FileLibraryUploadError: Error {
    case cancelled
}

struct FileLibraryUploadEntry: Sendable {
    let url: URL
    let relativePath: String
    let size: Int64
}

struct FileLibraryListEntry: Identifiable {
    let folder: PlannerMediaLibraryFolder?
    let file: PlannerMediaLibraryItem?

    var id: String {
        if let folder { return "folder-\(folder.id)" }
        return "file-\(file!.id)"
    }

    func sortValue(using ordering: PlannerMediaLibraryOrdering) -> FileLibrarySortValue? {
        let sortBy = ordering.sortBy
        let sort = ordering.sort

        switch sortBy {
        case "file":
            return .text(folder?.name ?? file?.displayTitle ?? file?.originalFilename ?? "")
        case "category":
            return .text(folder == nil ? (file?.displayCategory ?? file?.mediaType ?? "") : "folder")
        case "uploaded_by":
            return (folder?.uploadedBy ?? file?.uploadedBy).map(FileLibrarySortValue.text)
        case "uploaded_at":
            return fileLibraryTimestamp(folder?.uploadedAt ?? file?.uploadedAt).map(FileLibrarySortValue.number)
        case "size":
            return (folder?.sizeBytes ?? file?.sizeBytes).map { .number(Double($0)) }
        case "resolution":
            guard let width = file?.width, let height = file?.height else { return nil }
            return .number(Double(width) * Double(height))
        case "status":
            guard folder == nil else { return nil }
            return (file?.processingLabel ?? file?.processingStatus).map(FileLibrarySortValue.text)
        case "publication_status":
            guard folder == nil else { return nil }
            return file?.publicationStatus.map(FileLibrarySortValue.text)
        case "versions":
            guard folder == nil else { return nil }
            return .number(Double(file?.versionsCount ?? 0))
        case "comments":
            guard folder == nil else { return nil }
            return .number(Double(file?.commentsCount ?? 0))
        case "id", "id_descending", nil:
            if sort == "recently_updated" {
                return fileLibraryTimestamp(
                    file?.updatedAt ?? folder?.uploadedAt ?? file?.uploadedAt
                ).map(FileLibrarySortValue.number)
            }
            if ["newest", "oldest", "id", "id_descending"].contains(sort) {
                if let timestamp = fileLibraryTimestamp(folder?.uploadedAt ?? file?.uploadedAt) {
                    return .number(timestamp)
                }
                return .number(Double(folder?.latestItemID ?? folder?.id ?? file?.id ?? 0))
            }
            return .number(Double(folder?.latestItemID ?? folder?.id ?? file?.id ?? 0))
        default:
            return nil
        }
    }
}

enum FileLibrarySortValue {
    case number(Double)
    case text(String)
}

private func fileLibraryTimestamp(_ value: String?) -> Double? {
    guard let value, !value.isEmpty else { return nil }
    let fractionalFormatter = ISO8601DateFormatter()
    fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractionalFormatter.date(from: value) {
        return date.timeIntervalSince1970
    }
    return ISO8601DateFormatter().date(from: value)?.timeIntervalSince1970
}

private func compareFileLibraryValues(
    _ first: FileLibrarySortValue?,
    _ second: FileLibrarySortValue?
) -> Int {
    switch (first, second) {
    case (nil, .some): return 1
    case (.some, nil): return -1
    case (nil, nil): return 0
    case let (.number(first), .number(second)):
        return first == second ? 0 : (first < second ? -1 : 1)
    case let (.text(first), .text(second)):
        switch first.compare(
            second,
            options: [.numeric, .caseInsensitive, .diacriticInsensitive],
            locale: .current
        ) {
        case .orderedAscending: return -1
        case .orderedDescending: return 1
        case .orderedSame: return 0
        }
    case (.number, .text):
        return 0
    case (.text, .number):
        return 0
    }
}

func fileLibrarySortedEntries(
    files: [PlannerMediaLibraryItem],
    folders: [PlannerMediaLibraryFolder],
    ordering: PlannerMediaLibraryOrdering
) -> [FileLibraryListEntry] {
    let entries = folders.map { FileLibraryListEntry(folder: $0, file: nil) } +
        files.map { FileLibraryListEntry(folder: nil, file: $0) }
    let direction = ordering.sortBy != nil
        ? (ordering.sortDir == "asc" ? 1 : -1)
        : (ordering.sort == "oldest" || ordering.sort == "id" ? 1 : -1)
    let sorted = entries.enumerated().sorted { first, second in
        let comparison = compareFileLibraryValues(
            first.element.sortValue(using: ordering),
            second.element.sortValue(using: ordering)
        ) * direction
        return comparison == 0 ? first.offset < second.offset : comparison < 0
    }.map { $0.element }

    guard !ordering.foldersInItemOrder else { return sorted }
    return sorted.filter { $0.folder != nil } + sorted.filter { $0.file != nil }
}

func fileLibrarySizeText(_ bytes: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}

func fileLibraryIconName(for file: PlannerMediaLibraryItem) -> String {
    let mediaType = file.mediaType?.lowercased()
    let mimeType = file.mimeType?.lowercased() ?? ""
    let fileExtension = (
        file.fileExtension ?? URL(fileURLWithPath: file.downloadFilename).pathExtension
    ).lowercased()

    if mediaType == "image" || mimeType.hasPrefix("image/") {
        return "photo"
    }
    if mediaType == "video" ||
        mimeType.hasPrefix("video/") ||
        ["mov", "mp4", "m4v", "avi", "mkv", "webm"].contains(fileExtension) {
        return "film"
    }
    if mediaType == "audio" ||
        mimeType.hasPrefix("audio/") ||
        ["mp3", "wav", "m4a", "aac", "flac", "ogg"].contains(fileExtension) {
        return "waveform"
    }
    if mediaType == "archive" ||
        ["zip", "rar", "7z", "tar", "gz"].contains(fileExtension) {
        return "archivebox"
    }
    if mimeType == "application/pdf" || fileExtension == "pdf" {
        return "doc.richtext"
    }
    return "doc"
}

enum FileLibraryImageCache {
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    static func image(
        updatedAt: String?,
        itemID: Int,
        companyID: Int?,
        directURL: String? = nil,
        api: PlannerAPI,
        session: PlannerSession
    ) async throws -> UIImage? {
        let key = "\(companyID ?? 0):\(itemID):\(updatedAt ?? "")" as NSString
        if let cached = images.object(forKey: key) {
            return cached
        }
        if let directURL,
           let directData = await api.getMediaLibraryPreviewURLBytes(
               directURL,
               session: session,
               companyID: companyID
           ),
           let directImage = await decodedImage(directData) {
            images.setObject(directImage, forKey: key)
            return directImage
        }
        guard let companyID else { return nil }
        if let thumbnailData = try? await api.getMediaLibraryThumbnail(
            session: session,
            companyID: companyID,
            itemID: itemID
        ), let thumbnail = await decodedImage(thumbnailData) {
            images.setObject(thumbnail, forKey: key)
            return thumbnail
        }
        if let previewData = try? await api.getMediaLibraryPreview(
            session: session,
            companyID: companyID,
            itemID: itemID
        ), let preview = await decodedImage(previewData) {
            images.setObject(preview, forKey: key)
            return preview
        }
        return nil
    }

    private static func decodedImage(_ data: Data) async -> UIImage? {
        if let image = UIImage(data: data) {
            return image
        }
        guard let svg = String(data: data, encoding: .utf8),
              svg.range(of: "<svg", options: .caseInsensitive) != nil else {
            return nil
        }
        return await SVGThumbnailRenderer.image(from: data)
    }
}

private final class FileLibraryTimelinePreviewTrackCacheEntry: NSObject {
    let cues: [PlannerMediaLibraryTimelinePreviewCue]

    init(cues: [PlannerMediaLibraryTimelinePreviewCue]) {
        self.cues = cues
    }
}

enum FileLibraryTimelinePreviewCache {
    private static let tracks: NSCache<NSString, FileLibraryTimelinePreviewTrackCacheEntry> = {
        let cache = NSCache<NSString, FileLibraryTimelinePreviewTrackCacheEntry>()
        cache.countLimit = 160
        return cache
    }()
    private static let sheets: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 80
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    static func trackKey(companyID: Int, itemID: Int, updatedAt: String?) -> NSString {
        "\(companyID):\(itemID):\(updatedAt ?? "")" as NSString
    }

    static func track(for key: NSString) -> [PlannerMediaLibraryTimelinePreviewCue]? {
        tracks.object(forKey: key)?.cues
    }

    static func cacheTrack(
        _ cues: [PlannerMediaLibraryTimelinePreviewCue],
        for key: NSString
    ) {
        tracks.setObject(FileLibraryTimelinePreviewTrackCacheEntry(cues: cues), forKey: key)
    }

    static func sheet(for key: NSString) -> UIImage? {
        sheets.object(forKey: key)
    }

    static func cacheSheet(_ image: UIImage, for key: NSString) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        sheets.setObject(image, forKey: key, cost: cost)
    }
}

@MainActor
private final class SVGThumbnailRenderer: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var continuation: CheckedContinuation<UIImage?, Never>?

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 640, height: 360),
            configuration: configuration
        )
        super.init()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.navigationDelegate = self
    }

    static func image(from data: Data) async -> UIImage? {
        await SVGThumbnailRenderer().render(data)
    }

    private func render(_ data: Data) async -> UIImage? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            let encodedSVG = data.base64EncodedString()
            let html = """
            <!doctype html>
            <html>
              <head>
                <meta name="viewport" content="width=device-width, initial-scale=1">
                <style>
                  html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; }
                  img { display: block; width: 100%; height: 100%; object-fit: contain; }
                </style>
              </head>
              <body>
                <img src="data:image/svg+xml;base64,\(encodedSVG)">
              </body>
            </html>
            """
            webView.loadHTMLString(html, baseURL: URL(string: "about:blank"))
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        DispatchQueue.main.async { [weak self, weak webView] in
            guard let self, let webView else { return }
            webView.takeSnapshot(with: nil) { [weak self] image, _ in
                self?.finish(image)
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        finish(nil)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        finish(nil)
    }

    private func finish(_ image: UIImage?) {
        continuation?.resume(returning: image)
        continuation = nil
    }
}

func fileLibraryDateTime(_ value: String?) -> String? {
    guard let value, !value.isEmpty else { return nil }
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    guard let date = fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value) else {
        return PlannerDateFormatting.displayDate(value, locale: PlannerApplicationLanguage.currentLocale)
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = "dd/MM/yyyy HH:mm"
    return formatter.string(from: date)
}

struct FileLibraryWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct FileLibraryVideoThumbnailBoundsPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}
