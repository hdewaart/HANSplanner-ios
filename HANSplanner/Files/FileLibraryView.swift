import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

private let mediaLibraryUploadChunkSize = 1024 * 1024

private enum FileLibraryUploadError: Error {
    case cancelled
}

private struct FileLibraryUploadEntry: Sendable {
    let url: URL
    let relativePath: String
    let size: Int64
}

private struct FileLibraryFFmpegProgressPresentation {
    let title: String
    let description: String
    let progress: Int
}

private func fileLibraryFFmpegProgressPresentation(
    for ffmpeg: PlannerMediaLibraryFFmpegState?,
    mediaType: String?
) -> FileLibraryFFmpegProgressPresentation? {
    guard let ffmpeg,
          ["pending", "queued", "processing"].contains(ffmpeg.status ?? "") else {
        return nil
    }

    let locale = PlannerApplicationLanguage.currentLocale
    let progress = min(max(ffmpeg.progress ?? (ffmpeg.status == "processing" ? 12 : 4), 0), 100)
    let title: String
    let description: String

    switch ffmpeg.stage {
    case "thumbnail":
        title = String(localized: "Generating thumbnail", locale: locale)
        description = mediaType == "audio"
            ? String(localized: "Creating the artwork thumbnail for this audio file.", locale: locale)
            : String(localized: "Creating the poster image for this file.", locale: locale)
    case "audio_preview", "audio_spectrum":
        title = String(localized: "Generating audio previews", locale: locale)
        description = String(localized: "Creating the playable audio preview and spectrum.", locale: locale)
    case "timeline":
        title = String(localized: "Generating timeline previews", locale: locale)
        description = String(localized: "Building the scrub timeline images.", locale: locale)
    case "preview":
        title = String(localized: "Generating video previews", locale: locale)
        if let currentFileIndex = ffmpeg.currentFileIndex,
           let totalFiles = ffmpeg.totalFiles {
            let rawQuality = ffmpeg.currentFileQuality?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let quality = rawQuality.isEmpty ? "MP4" : rawQuality
            let format = String(localized: "Rendering %@ preview %ld of %ld.", locale: locale)
            description = String(
                format: format,
                quality,
                currentFileIndex,
                totalFiles
            )
        } else {
            description = String(localized: "Rendering the playable MP4 preview files.", locale: locale)
        }
    default:
        if ffmpeg.status == "processing" {
            title = String(localized: "Extracting FFmpeg metadata", locale: locale)
            description = String(localized: "Reading the video and audio information.", locale: locale)
        } else {
            title = String(localized: "Queued for FFmpeg", locale: locale)
            description = String(localized: "Waiting for FFmpeg to start processing this file.", locale: locale)
        }
    }

    return FileLibraryFFmpegProgressPresentation(
        title: title,
        description: description,
        progress: progress
    )
}

private struct FileLibraryInfoProgressPanel: View {
    let title: String
    let description: String
    let progress: Double

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(PlannerPalette.mediaLibraryInfoProgressValue(for: colorScheme))
                    .scaleEffect(0.8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title.uppercased(with: PlannerApplicationLanguage.currentLocale))
                        .font(.caption.weight(.semibold))
                        .tracking(1.2)
                        .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressTitle(for: colorScheme))
                    Text(verbatim: description)
                        .font(.caption)
                        .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressDescription(for: colorScheme))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(Int(progress * 100))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressValue(for: colorScheme))
            }
            GeometryReader { geometry in
                let fraction = max(0.06, min(progress, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(PlannerPalette.mediaLibraryInfoProgressTrack(for: colorScheme))
                    Capsule()
                        .fill(PlannerPalette.mediaLibraryInfoProgressFill(for: colorScheme))
                        .frame(width: max(4, geometry.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text("\(Int(progress * 100))%"))
        }
        .padding(12)
        .background(
            PlannerPalette.mediaLibraryInfoProgressPanel(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    PlannerPalette.mediaLibraryInfoProgressBorder(for: colorScheme),
                    lineWidth: 1
                )
        }
    }
}

struct FileLibraryUploadProgressCard: View {
    let fileName: String
    let progress: Double
    let error: String?
    let isUploading: Bool
    let isSaving: Bool
    let isCanceling: Bool
    let onAction: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ProgressView()
                    .tint(PlannerPalette.primary)
                    .scaleEffect(1.35)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(verbatim: fileName)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: statusLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(1.2)
                        .foregroundStyle(PlannerPalette.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlannerPalette.primary.opacity(colorScheme == .dark ? 0.15 : 0.1),
                            in: Capsule()
                        )
                    if isUploading {
                        Menu {
                            Button(action: onAction) {
                                Text("Cancel upload")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: 32)
                                .contentShape(Circle())
                        }
                        .accessibilityLabel("Actions")
                        .disabled(isCanceling || isSaving)
                    } else {
                        Button("Done", action: onAction)
                            .disabled(isSaving)
                    }
                }

                FileLibraryInfoProgressPanel(
                    title: statusLabel,
                    description: fileName,
                    progress: progress
                )
                if let error {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(16)
        }
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    PlannerPalette.outline(for: colorScheme),
                    style: StrokeStyle(lineWidth: 1, dash: [6, 4])
                )
        }
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }

    private var statusLabel: String {
        if isSaving {
            return String(localized: "Saving files…", locale: PlannerApplicationLanguage.currentLocale)
        } else if isCanceling {
            return String(localized: "Canceling upload…", locale: PlannerApplicationLanguage.currentLocale)
        } else {
            return String(localized: "Uploading…", locale: PlannerApplicationLanguage.currentLocale)
        }
    }
}

private struct FileLibraryListEntry: Identifiable {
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

private enum FileLibrarySortValue {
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

private func fileLibrarySortedEntries(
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

private func fileLibrarySizeText(_ bytes: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}

private func fileLibraryIconName(for file: PlannerMediaLibraryItem) -> String {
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

private enum FileLibraryImageCache {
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

private enum FileLibraryTimelinePreviewCache {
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

private func fileLibraryDateTime(_ value: String?) -> String? {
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

private struct FileLibraryWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct FileLibraryVideoThumbnailBoundsPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]

    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

struct FileLibraryView: View {
    let session: PlannerSession
    let isVisible: Bool
    let tabActivationID: Int
    let sortOverride: String
    let sortByOverride: String
    let sortDirectionOverride: String
    let foldersOrderOverride: String
    var onSelectTab: (String) -> Void = { _ in }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var search = ""
    @State private var detailsHeaderTitle: LocalizedStringKey?
    @State private var detailsHeaderCount: Int?
    @State private var libraryWidth: CGFloat = 0
    @State private var submittedSearch = ""
    @State private var folderID: Int?
    @State private var currentFolder: PlannerMediaLibraryFolder?
    @State private var folderBreadcrumbs: [PlannerMediaLibraryFolder] = []
    @State private var folders: [PlannerMediaLibraryFolder] = []
    @State private var files: [PlannerMediaLibraryItem] = []
    @State private var ordering = PlannerMediaLibraryOrdering.default
    @State private var page = 1
    @State private var lastPage = 1
    @State private var filesTotal = 0
    @State private var filesTotalBytes = 0
    @State private var foldersExpanded = true
    @State private var filesExpanded = true
    @State private var refreshID = 0
    @State private var lastHandledTabActivationID = 0
    @State private var versionItemChangeRevision = 0
    @State private var pendingVersionItemChanges: [PlannerMediaLibraryItemsChange] = []
    @State private var commentsRefreshID = 0
    @State private var commentsRefreshItemIDs = Set<Int>()
    @State private var loadRequestID = UUID()
    @State private var isLoading = false
    @State private var failedPage: Int?
    @State private var errorMessage: String?
    @State private var isCreateFolderPresented = false
    @State private var newFolderName = ""
    @State private var isCreatingFolder = false
    @State private var folderCreateError: String?
    @State private var renamingFolder: PlannerMediaLibraryFolder?
    @State private var folderRenameName = ""
    @State private var isRenamingFolder = false
    @State private var folderRenameError: String?
    @State private var folderPendingDeletion: PlannerMediaLibraryFolder?
    @State private var isDeleteFolderConfirmationPresented = false
    @State private var isDeletingFolder = false
    @State private var folderDeleteError: String?
    @State private var isRecentlyDeletedPresented = false
    @State private var isUploadPickerPresented = false
    @State private var uploadPickerFoldersOnly = false
    @State private var isVersionPickerPresented = false
    @State private var versionUploadTargetID: Int?
    @State private var isUploadProgressPresented = false
    @State private var isUploading = false
    @State private var isSavingUpload = false
    @State private var isCancelingUpload = false
    @State private var uploadCancellationRequested = false
    @State private var uploadProgress = 0.0
    @State private var uploadFileName = ""
    @State private var uploadError: String?
    @State private var transferRequest: FileLibraryTransferRequest?
    @State private var transferMessage: String?
    @State private var selectedItemIDs: Set<Int> = []
    @State private var selectedEmptyFolderIDs: Set<Int> = []
    @State private var activeThumbnailScrubFileID: Int?
    @State private var activeThumbnailScrubProgress: CGFloat = 0
    @State private var activeThumbnailScrubIsDrag = false
    @State private var videoScrubGestureAxisIsHorizontal: Bool?
    @State private var videoThumbnailFrames: [Int: CGRect] = [:]

    private var activeSelectedEmptyFolderIDs: Set<Int> {
        selectedEmptyFolderIDs.intersection((folders + folderBreadcrumbs).map(\.id))
    }

    private enum FolderSelection { case none, partial, selected }

    // Like the web app, a folder is selected when all of its descendant items are selected.
    private func folderSelection(_ folder: PlannerMediaLibraryFolder) -> FolderSelection {
        let descendants = folder.descendantItemIDs
        if descendants.isEmpty {
            return selectedEmptyFolderIDs.contains(folder.id) ? .selected : .none
        }
        let selectedCount = descendants.filter { selectedItemIDs.contains($0) }.count
        if selectedCount == 0 { return .none }
        return selectedCount == descendants.count ? .selected : .partial
    }

    private var selectedFolders: [PlannerMediaLibraryFolder] {
        var seenIDs = Set<Int>()
        return (folderBreadcrumbs + folders).filter {
            seenIDs.insert($0.id).inserted && folderSelection($0) == .selected
        }
    }

    // Items of selected folders travel with their folder, so actions only send the remaining items.
    private var selectedLooseItemIDs: [Int] {
        let folderItemIDs = Set(selectedFolders.flatMap(\.descendantItemIDs))
        return selectedItemIDs.filter { !folderItemIDs.contains($0) }.sorted()
    }
    @State private var isBulkDeleteConfirmationPresented = false
    @State private var isDeletingItems = false
    @State private var bulkDeleteError: String?
    @State private var exportingFolderID: Int?
    @State private var folderExportShare: SharedFile?
    @State private var folderExportToast: String?
    @State private var downloadingFileID: Int?
    @State private var fileCardShare: SharedFile?
    @State private var fileCardShares: SharedFiles?
    @State private var fileCardDownloadError: String?
    @State private var fileCardActionError: String?
    @State private var shareLinkPickerFiles: [PlannerMediaLibraryItem] = []
    @State private var isShareLinksPickerPresented = false
    @State private var comparisonFiles: [PlannerMediaLibraryItem]?

    private let api = PlannerAPI()

    private var companyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var libraryGridColumnCount: Int {
        if libraryWidth >= 1536 { return 5 }
        if libraryWidth >= 1280 { return 4 }
        if libraryWidth >= 768 { return 3 }
        if libraryWidth >= 640 { return 2 }
        return 1
    }

    private var pageTaskID: String {
        "\(companyID ?? 0):\(submittedSearch):\(folderID ?? 0):\(refreshID):\(isVisible):\(scenePhase == .active)"
            + ":\(tabActivationID)"
    }

    private var createFolderSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Folder name", text: $newFolderName)
                        .textInputAutocapitalization(.words)
                        .disabled(isCreatingFolder)
                        .onChange(of: newFolderName) { _, value in
                            newFolderName = clampedTo120(value)
                            folderCreateError = nil
                        }
                }
                if let folderCreateError {
                    Section {
                        Text(verbatim: folderCreateError)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Create folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isCreateFolderPresented = false
                        folderCreateError = nil
                    }
                    .disabled(isCreatingFolder)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreatingFolder ? "Creating folder…" : "Create") {
                        Task { await createFolder() }
                    }
                    .disabled(isCreatingFolder || isBlankText(newFolderName))
                }
            }
        }
        .interactiveDismissDisabled(isCreatingFolder)
    }

    private func renameFolderSheet(_ folder: PlannerMediaLibraryFolder) -> some View {
        NavigationStack {
            Form {
                TextField("Folder name", text: $folderRenameName)
                    .textInputAutocapitalization(.words)
                    .disabled(isRenamingFolder)
                    .onChange(of: folderRenameName) { _, value in
                        folderRenameName = clampedTo120(value)
                        folderRenameError = nil
                    }
                if let folderRenameError {
                    Text(verbatim: folderRenameError)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("Rename folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        renamingFolder = nil
                        folderRenameError = nil
                    }
                    .disabled(isRenamingFolder)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isRenamingFolder ? "Renaming folder…" : "Save") {
                        Task { await renameFolder(folder) }
                    }
                    .disabled(isRenamingFolder || isBlankText(folderRenameName))
                }
            }
        }
        .interactiveDismissDisabled(isRenamingFolder)
    }

    private var sortingPreferencesID: String {
        "\(sortOverride):\(sortByOverride):\(sortDirectionOverride):\(foldersOrderOverride)"
    }

    private var realtimeTaskID: String {
        "\(companyID ?? 0):\(isVisible):\(scenePhase == .active)"
    }

    private var hidesAppChromeForCompactLandscape: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && verticalSizeClass == .compact
    }

    private var libraryScreen: some View {
            Group {
                if isRecentlyDeletedPresented {
                    FileLibraryRecentlyDeletedView(
                        session: session,
                        companyID: companyID,
                        onBack: { isRecentlyDeletedPresented = false },
                        onRestored: {
                            page = 1
                            refreshID += 1
                        }
                    )
                } else {
                    libraryContent
                }
            }
                .overlay(alignment: .bottomTrailing) {
                    if !isRecentlyDeletedPresented {
                        Menu {
                            Button("Upload files", systemImage: "doc") {
                                uploadPickerFoldersOnly = false
                                isUploadPickerPresented = true
                            }
                            .disabled(isUploading)
                            Button("Upload folder", systemImage: "folder") {
                                uploadPickerFoldersOnly = true
                                isUploadPickerPresented = true
                            }
                            .disabled(isUploading)
                            Button("Create folder", systemImage: "folder.badge.plus") {
                                newFolderName = ""
                                folderCreateError = nil
                                isCreateFolderPresented = true
                            }
                        } label: {
                            PlannerAddIcon(color: .white)
                                .frame(width: 56, height: 56)
                                .background(
                                    PlannerPalette.primary,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
                        }
                        .accessibilityLabel("Add")
                        .padding(.trailing, 16)
                        .padding(.bottom, 16)
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        if !hidesAppChromeForCompactLandscape {
                            PlannerAppHeader(
                                title: Text(detailsHeaderTitle ?? "File Library"),
                                titleBadge: detailsHeaderCount.map { $0 > 99 ? "99+" : String($0) },
                                company: session.activeCompany,
                                userName: session.user?.name ?? "HANSplanner",
                                onSelectTab: onSelectTab
                            ) {
                                EmptyView()
                            }
                        }
                        if !isRecentlyDeletedPresented {
                            HStack {
                                if folderID != nil {
                                    Button {
                                        if let currentFolder {
                                            folderID = currentFolder.parentID
                                            page = 1
                                        }
                                    } label: {
                                        Image(systemName: "arrow.left")
                                            .font(.title3)
                                            .frame(width: 40, height: 48)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Back")
                                    .disabled(currentFolder == nil)
                                }

                                PlannerInlineSearchField(
                                    prompt: "Search files and folders",
                                    text: $search
                                )
                                .frame(minWidth: 0, maxWidth: .infinity)

                                PlannerHeaderIconMenu(
                                    systemName: "ellipsis.vertical",
                                    accessibilityLabel: "More actions"
                                ) {
                                    Button("Recently Deleted", systemImage: "trash") {
                                        isRecentlyDeletedPresented = true
                                    }
                                    .accessibilityIdentifier("fileLibrary.recentlyDeleted.open")
                                }
                                .layoutPriority(1)
                                .accessibilityIdentifier("fileLibrary.moreActions")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                        }
                    }
                    .background(PlannerPalette.background(for: colorScheme))
                }
                .toolbar(.hidden, for: .navigationBar)
    }

    private var libraryWithSheets: some View {
            libraryScreen
                .sheet(isPresented: $isCreateFolderPresented) {
                    createFolderSheet
                }
                .sheet(item: $renamingFolder) { folder in
                    renameFolderSheet(folder)
                }
    }

    @ViewBuilder
    private var folderExportToastView: some View {
        if let toast = folderExportToast {
            Text(verbatim: toast)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: toast) {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    withAnimation { folderExportToast = nil }
                }
        }
    }

    private var uploadProgressCard: some View {
        FileLibraryUploadProgressCard(
            fileName: uploadFileName,
            progress: uploadProgress,
            error: uploadError,
            isUploading: isUploading,
            isSaving: isSavingUpload,
            isCanceling: isCancelingUpload,
            onAction: cancelOrDismissUpload
        )
    }

    private func cancelOrDismissUpload() {
        if isUploading {
            isCancelingUpload = true
            uploadCancellationRequested = true
        } else {
            isUploadProgressPresented = false
            uploadError = nil
        }
    }

    private var libraryWithTransfer: some View {
        libraryWithSheets
                .sheet(item: $transferRequest) { request in
                    NavigationStack {
                        FileLibraryDestinationPicker(
                            api: api,
                            session: session,
                            companyID: companyID,
                            request: request,
                            onFinished: { copyMessage in
                                if let copyMessage {
                                    transferMessage = copyMessage
                                }
                                clearItemSelection()
                                page = 1
                                refreshID += 1
                            }
                        )
                    }
                    .presentationDetents([.large])
                }
                .sheet(isPresented: $isShareLinksPickerPresented) {
                    FileLibraryShareLinksPicker(
                        api: api,
                        session: session,
                        companyID: companyID,
                        itemIDs: shareLinkPickerFiles.map(\.id),
                        onAdded: {
                            page = 1
                            refreshID += 1
                        }
                    )
                }
    }

    private var libraryRoot: some View {
        NavigationStack {
            libraryWithTransfer
                .alert(
                    "Copy queued",
                    isPresented: isPresentedBinding($transferMessage)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: transferMessage ?? "")
                }
                .sheet(item: $folderExportShare) { shared in
                    FileLibraryShareSheet(url: shared.url)
                }
                .sheet(item: $fileCardShare) { shared in
                    FileLibraryShareSheet(url: shared.url)
                }
                .sheet(item: $fileCardShares) { shared in
                    FileLibraryShareSheet(urls: shared.urls)
                }
                .alert(
                    "Could not download file",
                    isPresented: isPresentedBinding($fileCardDownloadError)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: fileCardDownloadError ?? "")
                }
                .alert(
                    "File action failed",
                    isPresented: isPresentedBinding($fileCardActionError)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: fileCardActionError ?? "")
                }
                .sheet(
                    isPresented: Binding(
                        get: { comparisonFiles != nil },
                        set: { if !$0 { comparisonFiles = nil } }
                    )
                ) {
                    if let comparisonFiles {
                        FileLibraryVersionCompareView(
                            items: comparisonFiles,
                            api: api,
                            session: session,
                            companyID: companyID
                        )
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                    }
                }
                .overlay(alignment: .bottom) {
                    folderExportToastView
                }
                .animation(.easeInOut(duration: 0.2), value: folderExportToast)
                .fileImporter(
                    isPresented: $isUploadPickerPresented,
                    allowedContentTypes: uploadPickerFoldersOnly ? [.folder] : [.item],
                    allowsMultipleSelection: true
                ) { result in
                    switch result {
                    case let .success(urls):
                        guard !urls.isEmpty else { return }
                        uploadFileName = String(
                            localized: "Preparing upload…",
                            locale: PlannerApplicationLanguage.currentLocale
                        )
                        uploadProgress = 0
                        uploadError = nil
                        isUploadProgressPresented = true
                        Task { await uploadFiles(urls) }
                    case let .failure(error):
                        uploadFileName = ""
                        uploadProgress = 0
                        uploadError = error.localizedDescription
                        isUploadProgressPresented = true
                    }
                }
                .fileImporter(
                    isPresented: $isVersionPickerPresented,
                    allowedContentTypes: [.item],
                    allowsMultipleSelection: false
                ) { result in
                    guard let versionTarget = versionUploadTargetID else { return }
                    versionUploadTargetID = nil
                    switch result {
                    case let .success(urls):
                        guard let url = urls.first else { return }
                        uploadFileName = String(
                            localized: "Preparing upload…",
                            locale: PlannerApplicationLanguage.currentLocale
                        )
                        uploadProgress = 0
                        uploadError = nil
                        isUploadProgressPresented = true
                        Task { await uploadFiles([url], versionOf: versionTarget) }
                    case let .failure(error):
                        uploadFileName = ""
                        uploadProgress = 0
                        uploadError = error.localizedDescription
                        isUploadProgressPresented = true
                    }
                }
                .navigationDestination(for: Int.self) { itemID in
                    FileLibraryDetailsView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        initialItemID: itemID,
                        startInEditMode: false,
                        siblingItemIDs: siblingFileIDs,
                        canLoadMoreFiles: page < lastPage,
                        onLoadNextSibling: { currentID in
                            await loadNextSiblingItemID(after: currentID)
                        },
                        versionItemChangeRevision: versionItemChangeRevision,
                        versionItemChanges: pendingVersionItemChanges,
                        onVersionItemChangesProcessed: { revision in
                            if revision == versionItemChangeRevision {
                                pendingVersionItemChanges = []
                            }
                        },
                        commentsRefreshID: commentsRefreshID,
                        commentsRefreshItemIDs: commentsRefreshItemIDs,
                        onUpdated: { refreshID += 1 },
                        onHeaderTitleChanged: { title, count in
                            detailsHeaderTitle = title
                            detailsHeaderCount = count
                        },
                        onUploadVersion: { targetID in
                            versionUploadTargetID = targetID
                            isVersionPickerPresented = true
                        },
                        uploadProgress: uploadProgress,
                        uploadFileName: uploadFileName,
                        uploadError: uploadError,
                        isUploadProgressPresented: isUploadProgressPresented,
                        isUploading: isUploading,
                        isSavingUpload: isSavingUpload,
                        isCancelingUpload: isCancelingUpload,
                        onUploadProgressAction: cancelOrDismissUpload
                    )
                }
                .confirmationDialog(
                    "Delete folder",
                    isPresented: $isDeleteFolderConfirmationPresented,
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) {
                        guard let folder = folderPendingDeletion else { return }
                        Task { await deleteFolder(folder) }
                    }
                    .disabled(isDeletingFolder)
                    Button("Cancel", role: .cancel) {
                        folderPendingDeletion = nil
                    }
                } message: {
                    Text("This also moves all nested folders and files to Recently Deleted. You can restore them later.")
                }
                .alert(
                    "Could not delete folder",
                    isPresented: isPresentedBinding($folderDeleteError)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: folderDeleteError ?? "")
                }
                .confirmationDialog(
                    !selectedFolders.isEmpty ? "Delete selected items" : "Delete selected files",
                    isPresented: $isBulkDeleteConfirmationPresented,
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) {
                        Task { await deleteSelectedItems() }
                    }
                    .disabled(isDeletingItems)
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if selectedFolders.isEmpty {
                        Text("Selected files will be moved to Recently Deleted. You can restore them later.")
                    } else {
                        Text("Selected items will be moved to Recently Deleted. You can restore them later.")
                    }
                }
                .alert(
                    "Could not delete files",
                    isPresented: isPresentedBinding($bulkDeleteError)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: bulkDeleteError ?? "")
                }
        }
    }

    var body: some View {
        libraryRoot
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: FileLibraryWidthPreferenceKey.self, value: geometry.size.width)
            }
        }
        .onPreferenceChange(FileLibraryWidthPreferenceKey.self) { libraryWidth = $0 }
        .toolbar(
            hidesAppChromeForCompactLandscape ? .hidden : .automatic,
            for: .tabBar
        )
        .task(id: search) {
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
            if submittedSearch != query {
                submittedSearch = query
                page = 1
            }
        }
        .onChange(of: folderID) { _, newFolderID in
            guard newFolderID != nil, !search.isEmpty else { return }
            search = ""
        }
        .onChange(of: sortingPreferencesID) { _, _ in
            page = 1
            refreshID += 1
        }
        .task(id: pageTaskID) {
            guard isVisible, scenePhase == .active else { return }
            let requestedPage: Int?
            if lastHandledTabActivationID != tabActivationID {
                lastHandledTabActivationID = tabActivationID
                page = 1
                requestedPage = 1
            } else {
                requestedPage = nil
            }
            await loadPage(requestedPage: requestedPage)
        }
        .task(id: realtimeTaskID) {
            guard isVisible, scenePhase == .active,
                  let companyID,
                  let url = PlannerCalendarRealtimeConfiguration.currentURL() else {
                return
            }
            await listenForMediaLibraryChanges(
                url: url,
                api: api,
                session: session,
                companyID: companyID
            ) {
                page = 1
                refreshID += 1
            } onItemsChanged: { change in
                page = 1
                refreshID += 1
                if change.action == "comments_changed" {
                    commentsRefreshItemIDs = change.itemIDs
                    commentsRefreshID += 1
                } else {
                    pendingVersionItemChanges.append(change)
                    versionItemChangeRevision += 1
                }
            }
        }
    }

    @ViewBuilder
    private var libraryContent: some View {
        if isLoading && files.isEmpty && folders.isEmpty && !isUploadProgressPresented {
            ProgressView("Loading files…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, files.isEmpty && folders.isEmpty && !isUploadProgressPresented {
            ContentUnavailableView {
                Label("Couldn’t load files", systemImage: "exclamationmark.triangle")
            } description: {
                Text(verbatim: errorMessage)
            } actions: {
                Button("Try again") {
                    page = 1
                    refreshID += 1
                }
                .buttonStyle(.borderedProminent)
            }
            .accessibilityIdentifier("fileLibrary.loadError")
        } else if files.isEmpty && folders.isEmpty && !isLoading && !isUploadProgressPresented {
            ContentUnavailableView("No files or folders were found.", systemImage: "folder")
                .accessibilityIdentifier("fileLibrary.content.loaded")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if isUploadProgressPresented {
                        uploadProgressCard
                    }
                    if let currentFolder {
                        let ancestors: [(id: Int?, name: String)] = folderBreadcrumbs.isEmpty
                            ? (currentFolder.path ?? "")
                                .split(separator: "/")
                                .map(String.init)
                                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                                .dropLast()
                                .map { (id: nil, name: $0) }
                            : folderBreadcrumbs.dropLast().map { (id: $0.id, name: $0.name) }
                        HStack(spacing: 8) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 4) {
                                    Button("All files") {
                                        folderID = nil
                                        page = 1
                                    }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(PlannerPalette.primary)
                                    if !folderBreadcrumbs.isEmpty {
                                        ForEach(folderBreadcrumbs) { crumb in
                                            let isCurrent = crumb.id == folderBreadcrumbs.last?.id
                                            Image(systemName: "chevron.right")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            folderSelectionCheckbox(
                                                for: crumb,
                                                isSelected: folderSelection(crumb) == .selected,
                                                isPartiallySelected: folderSelection(crumb) == .partial,
                                                hitSize: 32
                                            )
                                            if isCurrent {
                                                Text(verbatim: crumb.name)
                                                    .font(.subheadline.weight(.bold))
                                                    .lineLimit(1)
                                            } else {
                                                Button(crumb.name) {
                                                    folderID = crumb.id
                                                    page = 1
                                                }
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(PlannerPalette.primary)
                                                .lineLimit(1)
                                            }
                                        }
                                    } else {
                                    ForEach(Array(ancestors.enumerated()), id: \.offset) { _, ancestor in
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if let ancestorID = ancestor.id {
                                            Button(ancestor.name) {
                                                folderID = ancestorID
                                                page = 1
                                            }
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(PlannerPalette.primary)
                                            .lineLimit(1)
                                        } else {
                                            Text(verbatim: ancestor.name)
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "folder.fill")
                                        .font(.subheadline)
                                        .foregroundStyle(PlannerPalette.primary)
                                    Text(verbatim: currentFolder.name)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 4)
                    } else {
                        Text("All files")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                    }

                    let sortedEntries = fileLibrarySortedEntries(files: files, folders: folders, ordering: ordering)
                    if sortedEntries.contains(where: { $0.folder != nil }) {
                        fileLibrarySectionHeader(
                            title: "Folders",
                            summary: folderSectionSummary,
                            expanded: $foldersExpanded
                        )
                        if foldersExpanded {
                            LazyVGrid(
                                columns: Array(
                                    repeating: GridItem(.flexible()),
                                    count: libraryGridColumnCount
                                ),
                                alignment: .leading,
                                spacing: 10
                            ) {
                                ForEach(sortedEntries.filter { $0.folder != nil }) { entry in
                                    if let folder = entry.folder {
                                        folderRow(folder)
                                    }
                                }
                            }
                        }
                    }
                    if sortedEntries.contains(where: { $0.file != nil }) {
                        fileLibrarySectionHeader(
                            title: "Files",
                            summary: fileSectionSummary,
                            expanded: $filesExpanded
                        )
                        if filesExpanded {
                            LazyVGrid(
                                columns: Array(
                                    repeating: GridItem(.flexible()),
                                    count: libraryGridColumnCount
                                ),
                                alignment: .leading,
                                spacing: 10
                            ) {
                                ForEach(sortedEntries.filter { $0.file != nil }) { entry in
                                    if let file = entry.file {
                                        fileRow(file)
                                    }
                                }
                            }
                        }
                    }

                    if let errorMessage {
                        Text(verbatim: errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    } else if let failedPage {
                        Button("Retry loading files") {
                            Task { await loadPage(requestedPage: failedPage) }
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    } else if filesExpanded && page < lastPage {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .task(id: page) {
                                guard !isLoading, failedPage == nil, page < lastPage else { return }
                                await loadPage(requestedPage: page + 1)
                            }
                        }
                }
                .padding(16)
            }
            .coordinateSpace(name: "fileLibraryScroll")
            .onPreferenceChange(FileLibraryVideoThumbnailBoundsPreferenceKey.self) {
                videoThumbnailFrames = $0
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .named("fileLibraryScroll"))
                    .onChanged { value in
                        if videoScrubGestureAxisIsHorizontal == nil {
                            videoScrubGestureAxisIsHorizontal =
                                abs(value.translation.width) > abs(value.translation.height)
                        }
                        guard videoScrubGestureAxisIsHorizontal == true else {
                            activeThumbnailScrubFileID = nil
                            activeThumbnailScrubIsDrag = false
                            return
                        }
                        if let (fileID, frame) = videoThumbnailFrames.first(where: {
                            $0.value.contains(value.location)
                        }) {
                            activeThumbnailScrubFileID = fileID
                            activeThumbnailScrubProgress = min(
                                max((value.location.x - frame.minX) / max(frame.width, 1), 0),
                                1
                            )
                            activeThumbnailScrubIsDrag = true
                        } else if activeThumbnailScrubIsDrag,
                                  let fileID = activeThumbnailScrubFileID,
                                  let frame = videoThumbnailFrames[fileID] {
                            activeThumbnailScrubProgress = min(
                                max((value.location.x - frame.minX) / max(frame.width, 1), 0),
                                1
                            )
                        }
                    }
                    .onEnded { _ in
                        videoScrubGestureAxisIsHorizontal = nil
                        if activeThumbnailScrubIsDrag {
                            activeThumbnailScrubFileID = nil
                            activeThumbnailScrubIsDrag = false
                        }
                    }
            )
            .id(tabActivationID)
            .refreshable {
                await loadPage(requestedPage: 1)
            }
            .accessibilityIdentifier("fileLibrary.content.loaded")
        }
    }

    private var folderSectionSummary: String {
        let bytes = folders.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
        return "\(folders.count) Folders · \(fileLibrarySizeText(bytes))"
    }

    private var siblingFileIDs: [Int] {
        let sortedIDs = fileLibrarySortedEntries(files: files, folders: folders, ordering: ordering)
            .compactMap { $0.file?.id }
        guard !selectedItemIDs.isEmpty else { return sortedIDs }
        return sortedIDs.filter { selectedItemIDs.contains($0) }
    }

    @MainActor
    private func loadNextSiblingItemID(after currentID: Int) async -> (itemID: Int?, error: String?) {
        guard isVisible, scenePhase == .active else { return (nil, nil) }
        while page < lastPage {
            await loadPage(requestedPage: page + 1)
            if failedPage != nil {
                return (nil, errorMessage)
            }
            if let currentIndex = siblingFileIDs.firstIndex(of: currentID),
               currentIndex + 1 < siblingFileIDs.count {
                return (siblingFileIDs[currentIndex + 1], nil)
            }
        }
        return (nil, nil)
    }

    private var fileSectionSummary: String {
        let count = filesTotal > 0 ? filesTotal : files.count
        let bytes = filesTotalBytes > 0 ? filesTotalBytes : files.reduce(0) { $0 + ($1.sizeBytes ?? 0) }
        return "\(count) Files • \(fileLibrarySizeText(bytes))"
    }

    private func fileLibrarySectionHeader(
        title: LocalizedStringKey,
        summary: String,
        expanded: Binding<Bool>
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                expanded.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PlannerPalette.primary)
                    Text(verbatim: summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded.wrappedValue ? 0 : -90))
            }
            .contentShape(Rectangle())
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
    }

    private func folderRow(_ folder: PlannerMediaLibraryFolder) -> some View {
        let fileCount = folder.itemCount == 1 ? "1 file" : "\(folder.itemCount) files"
        let countText = [fileCount, folder.sizeHuman]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        let uploadedAt = fileLibraryDateTime(folder.uploadedAt)
        let selection = folderSelection(folder)
        let isSelected = selection == .selected
        let isPartiallySelected = selection == .partial

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                folderID = folder.id
                search = ""
                submittedSearch = ""
                page = 1
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    FileLibraryFolderPreview(
                        folder: folder,
                        api: api,
                        session: session,
                        companyID: companyID
                    )
                    .overlay {
                        if isSelected {
                            Rectangle()
                                .fill(PlannerPalette.mediaLibrarySelectionThumbnailOverlay)
                                .allowsHitTesting(false)
                        }
                    }
                    Text(verbatim: folder.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topLeading) {
                folderSelectionCheckbox(
                    for: folder,
                    isSelected: isSelected,
                    isPartiallySelected: isPartiallySelected
                )
            }
            HStack(spacing: 8) {
                Text(verbatim: countText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    Button("Move to…", systemImage: "arrow.right.doc.on.clipboard") {
                        transferRequest = FileLibraryTransferRequest(
                            name: folder.name,
                            subject: .folder(folder.id),
                            isCopy: false
                        )
                    }
                    Button("Copy to…", systemImage: "doc.on.doc") {
                        transferRequest = FileLibraryTransferRequest(
                            name: folder.name,
                            subject: .folder(folder.id),
                            isCopy: true
                        )
                    }
                    Button("Delete folder", systemImage: "trash", role: .destructive) {
                        folderPendingDeletion = folder
                        folderDeleteError = nil
                        isDeleteFolderConfirmationPresented = true
                    }
                } label: {
                    Image(systemName: "ellipsis.vertical")
                        .font(.title3)
                        .foregroundStyle(PlannerPalette.primary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More actions")
                .disabled(isRenamingFolder || isDeletingFolder)
            }
            Divider()
                .padding(.horizontal, 14)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if let uploadedBy = folder.uploadedBy?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !uploadedBy.isEmpty {
                        Text("Uploader: \(uploadedBy)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let uploadedAt {
                        Text("Date uploaded: \(uploadedAt)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    folderRenameName = folder.name
                    folderRenameError = nil
                    renamingFolder = folder
                } label: {
                    PlannerEditIcon(size: 16)
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                }
                .overlay {
                    Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rename folder")
                .disabled(isRenamingFolder || isDeletingFolder)
                Button {
                    Task { await downloadFolder(folder) }
                } label: {
                    if exportingFolderID == folder.id {
                        ProgressView()
                            .tint(.primary)
                            .frame(width: 32, height: 32)
                    } else {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 32, height: 32)
                    }
                }
                .overlay {
                    Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Download")
                .disabled(
                    exportingFolderID != nil ||
                        isRenamingFolder ||
                        isDeletingFolder
                )
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? PlannerPalette.mediaLibrarySelectionCardFill(for: colorScheme) : Color.clear,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(PlannerPalette.cardFill(for: colorScheme))
                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(PlannerPalette.mediaLibrarySelectionCardBorder(for: colorScheme), lineWidth: 4)
            } else if isPartiallySelected {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(PlannerPalette.mediaLibrarySelectionPartialBorder(for: colorScheme), lineWidth: 2)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            }
        }
        .padding(.top, 18)
        .overlay(alignment: .topLeading) {
            FileLibraryFolderTabShape()
                .fill(isSelected || isPartiallySelected
                    ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme).opacity(0.45)
                    : PlannerPalette.primary.opacity(0.22))
                .overlay {
                    FileLibraryFolderTabShape()
                        .stroke(
                            isSelected || isPartiallySelected
                                ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme)
                                : PlannerPalette.primary.opacity(0.55),
                            lineWidth: 1
                        )
                }
                .frame(width: 96, height: 18)
                .padding(.leading, 16)
        }
        .contextMenu {
            Button(isSelected ? "Deselect" : "Select", systemImage: "checkmark.circle") {
                toggleFolderSelection(folder)
            }
        }
    }

    private func folderSelectionCheckbox(
        for folder: PlannerMediaLibraryFolder,
        isSelected: Bool,
        isPartiallySelected: Bool,
        hitSize: CGFloat = 44
    ) -> some View {
        let isFilled = isSelected || isPartiallySelected
        return Button {
            toggleFolderSelection(folder)
        } label: {
            ZStack {
                Circle()
                    .fill(isFilled
                    ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme)
                        : PlannerPalette.mediaLibrarySelectionCheckboxIdleFill)
                Circle()
                    .stroke(
                    isFilled ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme) : Color.white,
                        lineWidth: 2
                    )
                if isFilled {
                    Image(systemName: isSelected ? "checkmark" : "minus")
                        .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PlannerPalette.mediaLibrarySelectionAccentContent(for: colorScheme))
                }
            }
            .frame(width: 24, height: 24)
            .frame(width: hitSize, height: hitSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            isSelected
                ? Text("Deselect folder \(folder.name)")
                : Text("Select folder \(folder.name)")
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func fileRow(_ file: PlannerMediaLibraryItem) -> some View {
        let metadata = [
            file.width.flatMap { width in file.height.map { "\(width)×\($0)" } },
            file.sizeHuman
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        let uploadedAt = fileLibraryDateTime(file.uploadedAt)

        return fileRowContainer(file) {
            VStack(spacing: 0) {
                FileLibraryThumbnail(
                    file: file,
                    api: api,
                    session: session,
                    companyID: companyID,
                    isScrubbing: Binding(
                        get: { activeThumbnailScrubFileID == file.id },
                        set: { isActive in
                            if isActive {
                                activeThumbnailScrubFileID = file.id
                            } else if activeThumbnailScrubFileID == file.id {
                                activeThumbnailScrubFileID = nil
                                activeThumbnailScrubIsDrag = false
                            }
                        }
                    ),
                    isDragScrubbing: Binding(
                        get: { activeThumbnailScrubFileID == file.id && activeThumbnailScrubIsDrag },
                        set: { isActive in
                            if isActive {
                                activeThumbnailScrubFileID = file.id
                                activeThumbnailScrubIsDrag = true
                            } else if activeThumbnailScrubFileID == file.id {
                                activeThumbnailScrubIsDrag = false
                            }
                        }
                    ),
                    scrubProgress: Binding(
                        get: {
                            activeThumbnailScrubFileID == file.id
                                ? activeThumbnailScrubProgress
                                : 0
                        },
                        set: {
                            activeThumbnailScrubFileID = file.id
                            activeThumbnailScrubProgress = $0
                        }
                    )
                )
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        Text(verbatim: file.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .accessibilityIdentifier("fileLibrary.fileTitle")
                        Spacer(minLength: 0)
                        if let processingLabel = file.processingLabel?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !processingLabel.isEmpty {
                            let colors = PlannerPalette.mediaLibraryProcessingBadgeColors(
                                for: file.processingStatus
                            )
                            Text(verbatim: processingLabel)
                                .textCase(.uppercase)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(colors.content)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(colors.fill, in: Capsule())
                                .overlay {
                                    Capsule().stroke(colors.border, lineWidth: 1)
                                }
                        }
                    }
                    HStack(spacing: 8) {
                        if !metadata.isEmpty {
                            Text(verbatim: metadata)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    if let folderPath = file.folderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !folderPath.isEmpty {
                        Text(verbatim: folderPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let ffmpegProgress = fileLibraryFFmpegProgressPresentation(
                        for: file.ffmpeg,
                        mediaType: file.mediaType
                    ) {
                        FileLibraryInfoProgressPanel(
                            title: ffmpegProgress.title,
                            description: ffmpegProgress.description,
                            progress: Double(ffmpegProgress.progress) / 100
                        )
                        .accessibilityIdentifier("fileLibrary.ffmpegProgress")
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if let uploadedBy = file.uploadedBy?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !uploadedBy.isEmpty {
                        Text("Uploader: \(uploadedBy)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Uploader: Unknown")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let uploadedAt {
                        Text("\(Text("Uploaded")): \(uploadedAt)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    HStack(spacing: 8) {
                        fileCardActionsMenu(file)
                        NavigationLink {
                            FileLibraryDetailsView(
                                api: api,
                                session: session,
                                companyID: companyID,
                                initialItemID: file.id,
                                startInEditMode: true,
                                siblingItemIDs: siblingFileIDs,
                                canLoadMoreFiles: page < lastPage,
                                onLoadNextSibling: { currentID in
                                    await loadNextSiblingItemID(after: currentID)
                                },
                                versionItemChangeRevision: versionItemChangeRevision,
                                versionItemChanges: pendingVersionItemChanges,
                                onVersionItemChangesProcessed: { revision in
                                    if revision == versionItemChangeRevision {
                                        pendingVersionItemChanges = []
                                    }
                                },
                                commentsRefreshID: commentsRefreshID,
                                commentsRefreshItemIDs: commentsRefreshItemIDs,
                                onUpdated: { refreshID += 1 },
                                onHeaderTitleChanged: { title, count in
                                    detailsHeaderTitle = title
                                    detailsHeaderCount = count
                                },
                                onUploadVersion: { targetID in
                                    versionUploadTargetID = targetID
                                    isVersionPickerPresented = true
                                },
                                uploadProgress: uploadProgress,
                                uploadFileName: uploadFileName,
                                uploadError: uploadError,
                                isUploadProgressPresented: isUploadProgressPresented,
                                isUploading: isUploading,
                                isSavingUpload: isSavingUpload,
                                isCancelingUpload: isCancelingUpload,
                                onUploadProgressAction: cancelOrDismissUpload
                            )
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 32, height: 32)
                        }
                        .overlay {
                            Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit")
                        .accessibilityIdentifier("fileLibrary.openEditDetails")

                        Button {
                            Task { await downloadFileFromCard(file) }
                        } label: {
                            if downloadingFileID == file.id {
                                ProgressView()
                                    .tint(.primary)
                                    .frame(width: 32, height: 32)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(width: 32, height: 32)
                            }
                        }
                        .overlay {
                            Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Download")
                        .disabled(downloadingFileID != nil)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 14)
            .overlay(alignment: .top) {
                Divider().padding(.horizontal, 14)
            }
        }
    }

    private func fileCardActionsMenu(_ file: PlannerMediaLibraryItem) -> some View {
        let itemIDs = selectedItemIDs.contains(file.id)
            ? selectedItemIDs.sorted()
            : [file.id]
        let menuFiles = itemIDs.compactMap { id in files.first { $0.id == id } }
        return Menu {
            Button(
                itemIDs.count == 1
                    ? String(localized: "1 selection", locale: PlannerApplicationLanguage.currentLocale)
                    : String(
                        format: String(localized: "%d selections", locale: PlannerApplicationLanguage.currentLocale),
                        itemIDs.count
                    )
            ) {}
            .disabled(true)
            Button("E-Mail / Share", systemImage: "envelope") {
                Task { await shareFilesFromCard(menuFiles) }
            }
            if selectedItemIDs.contains(file.id) && selectedItemIDs.count > 1 {
                Button("Compare Assets", systemImage: "rectangle.split.2x1") {
                    comparisonFiles = Array(menuFiles.prefix(2))
                }
            }
            Button("Add to Share Links", systemImage: "folder.badge.plus") {
                shareLinkPickerFiles = menuFiles
                isShareLinksPickerPresented = true
            }
            Divider()
            Button("Download", systemImage: "square.and.arrow.down") {
                if menuFiles.count == 1, let menuFile = menuFiles.first {
                    Task { await downloadFileFromCard(menuFile) }
                } else {
                    Task { await shareFilesFromCard(menuFiles) }
                }
            }
            Button("Duplicate", systemImage: "doc.on.doc") {
                Task { await duplicateFilesFromCard(menuFiles) }
            }
            Button("Copy to…", systemImage: "doc.on.doc") {
                transferRequest = FileLibraryTransferRequest(
                    name: menuFiles.count == 1 ? file.title : "\(menuFiles.count) selected items",
                    subject: .selection(folderIDs: [], itemIDs: itemIDs),
                    isCopy: true
                )
            }
            Button("Move to…", systemImage: "folder") {
                transferRequest = FileLibraryTransferRequest(
                    name: menuFiles.count == 1 ? file.title : "\(menuFiles.count) selected items",
                    subject: .selection(folderIDs: [], itemIDs: itemIDs),
                    isCopy: false
                )
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                selectedItemIDs = Set(itemIDs)
                isBulkDeleteConfirmationPresented = true
            }
        } label: {
            Image(systemName: "ellipsis.vertical")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("fileLibrary.cardMoreActions")
        .simultaneousGesture(
            TapGesture().onEnded {
                selectItemForActions(file.id)
            }
        )
    }

    @MainActor
    private func shareFilesFromCard(_ selectedFiles: [PlannerMediaLibraryItem]) async {
        guard let companyID else {
            fileCardDownloadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        guard !selectedFiles.isEmpty else { return }
        downloadingFileID = selectedFiles.first?.id
        fileCardDownloadError = nil
        defer { downloadingFileID = nil }
        do {
            var urls: [URL] = []
            for file in selectedFiles {
                urls.append(try await api.downloadMediaLibraryFile(
                    session: session,
                    companyID: companyID,
                    itemID: file.id,
                    filename: file.downloadFilename
                ))
            }
            guard !Task.isCancelled else { return }
            fileCardShares = SharedFiles(urls: urls)
        } catch is CancellationError {
            return
        } catch {
            fileCardDownloadError = error.localizedDescription
        }
    }

    @MainActor
    private func duplicateFilesFromCard(_ selectedFiles: [PlannerMediaLibraryItem]) async {
        guard let companyID else {
            fileCardActionError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        do {
            try await api.copyMediaLibraryItems(
                session: session,
                companyID: companyID,
                itemIDs: selectedFiles.map(\.id),
                destinationFolderID: folderID,
                copyComments: false
            )
            page = 1
            refreshID += 1
            transferMessage = String(
                localized: "The duplicate has been queued.",
                locale: PlannerApplicationLanguage.currentLocale
            )
        } catch {
            fileCardActionError = error.localizedDescription
        }
    }

    private struct FileLibraryFolderTabShape: Shape {
        func path(in rect: CGRect) -> Path {
            let radius = min(8, rect.height / 2)
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + radius, y: rect.minY),
                control: CGPoint(x: rect.minX, y: rect.minY)
            )
            path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + radius),
                control: CGPoint(x: rect.maxX, y: rect.minY)
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            return path
        }
    }

    private struct FileLibraryFolderPreview: View {
        let folder: PlannerMediaLibraryFolder
        let api: PlannerAPI
        let session: PlannerSession
        let companyID: Int?

        private var previews: [PlannerMediaLibraryPreview] {
            Array(folder.previewImages.prefix(3))
        }

        private let gap: CGFloat = 2

        var body: some View {
            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    previewContent
                    folderBadge
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(
                                colors: [
                                    .clear,
                                    PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.55),
                                    PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.85)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    .allowsHitTesting(false)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background(
                LinearGradient(
                    colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipped()
        }

        @ViewBuilder
        private var previewContent: some View {
            if previews.isEmpty {
                Image(systemName: "folder.fill")
                    .font(.largeTitle)
                    .foregroundStyle(PlannerPalette.primary.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { proxy in
                    previewLayout(size: proxy.size)
                }
            }
        }

        @ViewBuilder
        private func previewLayout(size: CGSize) -> some View {
            if previews.count == 1 {
                tile(previews[0])
                    .frame(width: size.width, height: size.height)
            } else if previews.count == 2 {
                HStack(spacing: gap) {
                    tile(previews[0])
                        .frame(width: (size.width - gap) / 2, height: size.height)
                    tile(previews[1])
                        .frame(width: (size.width - gap) / 2, height: size.height)
                }
            } else {
                HStack(spacing: gap) {
                    tile(previews[0])
                        .frame(width: (size.width - gap) * 2 / 3, height: size.height)
                    VStack(spacing: gap) {
                        tile(previews[1])
                            .frame(height: (size.height - gap) / 2)
                        tile(previews[2])
                            .frame(height: (size.height - gap) / 2)
                    }
                    .frame(width: (size.width - gap) / 3)
                }
            }
        }

        private func tile(_ preview: PlannerMediaLibraryPreview) -> some View {
            FileLibraryPreviewTile(
                preview: preview,
                api: api,
                session: session,
                companyID: companyID
            )
        }

        private var folderBadge: some View {
            let colors = PlannerPalette.mediaLibraryCategoryBadgeColors(for: "folder")
            return Text("Folders")
                .textCase(.uppercase)
                .font(.caption2.weight(.semibold))
                .tracking(1)
                .foregroundStyle(colors.content)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(colors.fill, in: Capsule())
                .overlay {
                    Capsule().stroke(colors.border, lineWidth: 1)
                }
        }
    }

    private struct FileLibraryPreviewTile: View {
        let preview: PlannerMediaLibraryPreview
        let api: PlannerAPI
        let session: PlannerSession
        let companyID: Int?

        @State private var image: UIImage?

        var body: some View {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(PlannerPalette.primary.opacity(0.75))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .task(id: "\(preview.id):\(preview.updatedAt ?? 0):\(companyID ?? 0)") {
                do {
                    image = try await FileLibraryImageCache.image(
                        updatedAt: preview.updatedAt.map { String($0) },
                        itemID: preview.id,
                        companyID: companyID,
                        directURL: preview.url,
                        api: api,
                        session: session
                    )
                } catch is CancellationError {
                    return
                } catch {
                    image = nil
                }
            }
        }
    }

    private struct FileLibraryThumbnail: View {
        let file: PlannerMediaLibraryItem
        let api: PlannerAPI
        let session: PlannerSession
        let companyID: Int?

        @Environment(\.colorScheme) private var colorScheme
        @State private var image: UIImage?
        @Binding private var isScrubbing: Bool
        @Binding private var isDragScrubbing: Bool
        @Binding private var scrubProgress: CGFloat
        @State private var previousHoverLocation: CGPoint? = nil
        @State private var timelinePreviewTrack: [PlannerMediaLibraryTimelinePreviewCue] = []
        @State private var timelinePreviewTrackLoaded = false
        @State private var scrubPreviewImage: UIImage?

        init(
            file: PlannerMediaLibraryItem,
            api: PlannerAPI,
            session: PlannerSession,
            companyID: Int?,
            isScrubbing: Binding<Bool>,
            isDragScrubbing: Binding<Bool>,
            scrubProgress: Binding<CGFloat>
        ) {
            self.file = file
            self.api = api
            self.session = session
            self.companyID = companyID
            self._isScrubbing = isScrubbing
            self._isDragScrubbing = isDragScrubbing
            self._scrubProgress = scrubProgress
        }

        private var taskID: String {
            "\(file.id):\(file.updatedAt ?? ""):\(companyID ?? 0)"
        }

        private var isVideo: Bool {
            file.mediaType?.lowercased() == "video"
                || file.mimeType?.lowercased().hasPrefix("video/") == true
        }

        private var isIcoImage: Bool {
            let fileExtension = (
                file.fileExtension ?? URL(fileURLWithPath: file.downloadFilename).pathExtension
            )
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
                .lowercased()
            let mimeType = file.mimeType?.lowercased()
            return fileExtension == "ico"
                || mimeType == "image/x-icon"
                || mimeType == "image/vnd.microsoft.icon"
        }

        private var scrubDuration: Double {
            timelinePreviewTrack.map(\.endSeconds).max() ?? 0
        }

        private var scrubTime: Double {
            Double(scrubProgress) * scrubDuration
        }

        private var scrubCue: PlannerMediaLibraryTimelinePreviewCue? {
            timelinePreviewTrack.cue(at: scrubTime)
        }

        private func updateScrub(at x: CGFloat, width: CGFloat) {
            guard width > 0 else { return }
            scrubProgress = min(max(x / width, 0), 1)
            isScrubbing = true
        }

        private func loadTimelinePreviewTrack() async {
            guard !timelinePreviewTrackLoaded,
                  isVideo,
                  let companyID else { return }
            let cacheKey = FileLibraryTimelinePreviewCache.trackKey(
                companyID: companyID,
                itemID: file.id,
                updatedAt: file.updatedAt
            )
            if let cachedTrack = FileLibraryTimelinePreviewCache.track(for: cacheKey) {
                timelinePreviewTrack = cachedTrack
                timelinePreviewTrackLoaded = true
                return
            }
            do {
                let previewRequest = try api.mediaLibraryPreviewRequest(
                    session: session,
                    companyID: companyID,
                    itemID: file.id
                )
                let cues = try await TimelinePreviewLoader.loadTrack(for: previewRequest)
                FileLibraryTimelinePreviewCache.cacheTrack(cues, for: cacheKey)
                timelinePreviewTrack = cues
                timelinePreviewTrackLoaded = true
            } catch is CancellationError {
                return
            } catch {
                NSLog(
                    "Could not load timeline preview cues for item %@: %@",
                    String(file.id),
                    error.localizedDescription
                )
                timelinePreviewTrackLoaded = true
            }
        }

        private func loadScrubPreview(for cue: PlannerMediaLibraryTimelinePreviewCue) async {
            guard let companyID else { return }
            do {
                let sheetImage: UIImage
                let sheetCacheKey = "\(companyID):\(cue.sheetURL.absoluteString)" as NSString
                if let cachedImage = FileLibraryTimelinePreviewCache.sheet(for: sheetCacheKey) {
                    sheetImage = cachedImage
                } else {
                    let previewRequest = try api.mediaLibraryPreviewRequest(
                        session: session,
                        companyID: companyID,
                        itemID: file.id
                    )
                    let decoded = try await TimelinePreviewLoader.loadSheet(
                        for: cue,
                        request: previewRequest
                    )
                    FileLibraryTimelinePreviewCache.cacheSheet(decoded, for: sheetCacheKey)
                    sheetImage = decoded
                }
                scrubPreviewImage = TimelinePreviewLoader.frame(from: sheetImage, cue: cue)
            } catch is CancellationError {
                return
            } catch {
                NSLog(
                    "Could not load a timeline preview frame for item %@: %@",
                    String(file.id),
                    error.localizedDescription
                )
                scrubPreviewImage = nil
            }
        }

        private func countPill(systemImage: String, count: Int) -> some View {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                Text(verbatim: count > 99 ? "99+" : "\(count)")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(PlannerPalette.mediaLibraryCountPillFill, in: Capsule())
        }

        private var categoryLabel: String? {
            let category = [file.displayCategory, file.mediaType]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            return category
        }

        private var localizedCategoryLabel: LocalizedStringKey? {
            guard let categoryLabel else { return nil }
            switch categoryLabel.lowercased() {
            case "image": return "Images"
            case "video": return "Videos"
            case "video_masters": return "Video masters"
            case "wip": return "WIP"
            case "offline_edit": return "Offline edit"
            case "artwork": return "Artwork"
            case "print": return "Print"
            case "purchase_order": return "Purchase order (PO)"
            case "audio": return "Audio"
            case "document": return "Documents"
            case "archive": return "Archives"
            case "folder", "folders": return "Folders"
            case "other": return "Other"
            default: return nil
            }
        }

        var body: some View {
            Group {
                if let image {
                    if isIcoImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: image.size.width, maxHeight: image.size.height)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    }
                } else {
                    Image(systemName: fileLibraryIconName(for: file))
                        .font(.title3)
                        .foregroundStyle(PlannerPalette.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background {
                GeometryReader { geometry in
                    if isVideo {
                        Color.clear.preference(
                            key: FileLibraryVideoThumbnailBoundsPreferenceKey.self,
                            value: [
                                file.id: geometry.frame(in: .named("fileLibraryScroll"))
                            ]
                        )
                    }
                }
            }
            .background(
                LinearGradient(
                    colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipped()
            .overlay {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        if isScrubbing, let scrubPreviewImage {
                            Image(uiImage: scrubPreviewImage)
                                .resizable()
                                .scaledToFit()
                                .frame(width: geometry.size.width, height: geometry.size.height)
                        }
                    }
                    .contentShape(Rectangle())
                    .onContinuousHover(coordinateSpace: .local) { phase in
                        switch phase {
                        case .active(let location):
                            if let previous = previousHoverLocation {
                                let deltaX = location.x - previous.x
                                let deltaY = location.y - previous.y
                                if abs(deltaX) > 0 && abs(deltaX) > abs(deltaY) {
                                    updateScrub(at: location.x, width: geometry.size.width)
                                } else {
                                    isScrubbing = false
                                }
                            }
                            previousHoverLocation = location
                        case .ended:
                            previousHoverLocation = nil
                            if !isDragScrubbing {
                                isScrubbing = false
                            }
                        }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                let versionCount = file.versionsCount ?? 0
                let commentCount = file.commentsCount ?? 0
                if versionCount > 1 || commentCount > 0 {
                    HStack(spacing: 6) {
                        if versionCount > 1 {
                            countPill(systemImage: "square.stack.3d.up", count: versionCount)
                        }
                        if commentCount > 0 {
                            countPill(systemImage: "bubble.left", count: commentCount)
                        }
                    }
                    .padding(12)
                }
            }
            .overlay(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let publicationColors = PlannerPalette.mediaLibraryPublicationBadgeColors(
                            for: file.publicationStatus
                        ) {
                            Text(
                                file.publicationStatus == "failed"
                                    ? LocalizedStringKey("Publish failed")
                                    : LocalizedStringKey("Published")
                            )
                            .textCase(.uppercase)
                            .font(.caption2.weight(.semibold))
                            .tracking(1)
                            .foregroundStyle(publicationColors.content)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(publicationColors.fill, in: Capsule())
                            .overlay {
                                Capsule().stroke(publicationColors.border, lineWidth: 1)
                            }
                        }
                        if let categoryLabel {
                            let colors = PlannerPalette.mediaLibraryCategoryBadgeColors(
                                for: file.displayCategory ?? file.mediaType
                            )
                            Group {
                                if let localizedCategoryLabel {
                                    Text(localizedCategoryLabel)
                                } else {
                                    Text(verbatim: categoryLabel)
                                }
                            }
                            .textCase(.uppercase)
                            .font(.caption2.weight(.semibold))
                            .tracking(1)
                            .foregroundStyle(colors.content)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(colors.fill, in: Capsule())
                            .overlay {
                                Capsule().stroke(colors.border, lineWidth: 1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    if let duration = file.durationHuman?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !duration.isEmpty {
                        Text(verbatim: duration)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(PlannerPalette.mediaLibraryDurationPillFill, in: Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [
                            .clear,
                            PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.55),
                            PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.85)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .overlay {
                GeometryReader { geometry in
                    if isScrubbing, scrubCue != nil {
                        Rectangle()
                            .fill(Color.red)
                            .frame(width: 1, height: geometry.size.height)
                            .position(
                                x: geometry.size.width * scrubProgress,
                                y: geometry.size.height / 2
                            )
                        Text(verbatim: formatVideoScrubTime(scrubTime))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 4))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, 8)
                    }
                }
                .allowsHitTesting(false)
            }
            .task(id: taskID) {
                image = nil
                timelinePreviewTrack = []
                timelinePreviewTrackLoaded = false
                scrubPreviewImage = nil
                do {
                    image = try await FileLibraryImageCache.image(
                        updatedAt: file.updatedAt,
                        itemID: file.id,
                        companyID: companyID,
                        api: api,
                        session: session
                    )
                } catch is CancellationError {
                    return
                } catch {
                    image = nil
                }
            }
            .task(id: isScrubbing) {
                guard isScrubbing, !timelinePreviewTrackLoaded else { return }
                await loadTimelinePreviewTrack()
            }
            .task(id: scrubCue) {
                guard isScrubbing, let scrubCue else {
                    scrubPreviewImage = nil
                    return
                }
                await loadScrubPreview(for: scrubCue)
            }
        }
    }

    @ViewBuilder
    private func fileRowContainer<Label: View, Footer: View>(
        _ file: PlannerMediaLibraryItem,
        @ViewBuilder label: () -> Label,
        @ViewBuilder footer: () -> Footer
    ) -> some View {
        let isSelected = selectedItemIDs.contains(file.id)
        let cardShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 0) {
            NavigationLink(value: file.id) {
                label()
                    .overlay {
                        if isSelected {
                            Rectangle()
                                .fill(PlannerPalette.mediaLibrarySelectionThumbnailOverlay)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                fileSelectionCheckbox(for: file, isSelected: isSelected)
                    .padding(4)
            }
            footer()
        }
        .background(
            isSelected ? PlannerPalette.mediaLibrarySelectionCardFill(for: colorScheme) : Color.clear,
            in: cardShape
        )
        .background(PlannerPalette.cardFill(for: colorScheme), in: cardShape)
        .overlay {
            if isSelected {
                cardShape.strokeBorder(PlannerPalette.mediaLibrarySelectionCardBorder(for: colorScheme), lineWidth: 4)
            }
        }
        .clipShape(cardShape)
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }

    private func fileSelectionCheckbox(for file: PlannerMediaLibraryItem, isSelected: Bool) -> some View {
        Button {
            toggleItemSelection(file.id)
        } label: {
            ZStack {
                Circle()
                    .fill(isSelected
                        ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme)
                        : PlannerPalette.mediaLibrarySelectionCheckboxIdleFill)
                Circle()
                    .stroke(
                        isSelected ? PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme) : Color.white,
                        lineWidth: 2
                    )
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PlannerPalette.mediaLibrarySelectionAccentContent(for: colorScheme))
                }
            }
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            isSelected
                ? Text("Deselect \(file.title)")
                : Text("Select \(file.title)")
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectItemForActions(_ itemID: Int) {
        selectedItemIDs.insert(itemID)
    }

    private func toggleItemSelection(_ itemID: Int) {
        if selectedItemIDs.contains(itemID) {
            selectedItemIDs.remove(itemID)
        } else {
            selectedItemIDs.insert(itemID)
        }
    }

    private func toggleFolderSelection(_ folder: PlannerMediaLibraryFolder) {
        let select = folderSelection(folder) != .selected
        if folder.descendantItemIDs.isEmpty {
            if select {
                selectedEmptyFolderIDs.insert(folder.id)
            } else {
                selectedEmptyFolderIDs.remove(folder.id)
            }
        } else if select {
            selectedItemIDs.formUnion(folder.descendantItemIDs)
        } else {
            selectedItemIDs.subtract(folder.descendantItemIDs)
        }
    }

    private func clearItemSelection() {
        selectedItemIDs = []
        selectedEmptyFolderIDs = []
    }

    @MainActor
    private func deleteSelectedItems() async {
        guard let companyID else {
            bulkDeleteError = String(
                localized: "The selected files could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        let itemIDs = selectedLooseItemIDs
        let folderIDs = selectedFolders.map(\.id).sorted()
        guard !itemIDs.isEmpty || !folderIDs.isEmpty else { return }
        isDeletingItems = true
        bulkDeleteError = nil
        defer { isDeletingItems = false }
        do {
            for folderID in folderIDs {
                try await api.deleteMediaLibraryFolder(
                    session: session,
                    companyID: companyID,
                    folderID: folderID
                )
            }
            if !itemIDs.isEmpty {
                try await api.deleteMediaLibraryItemsBulk(
                    session: session,
                    companyID: companyID,
                    itemIDs: itemIDs
                )
            }
            guard !Task.isCancelled else { return }
            let deletedCurrentFolder = folderBreadcrumbs.contains { folderIDs.contains($0.id) }
            clearItemSelection()
            if deletedCurrentFolder { folderID = nil }
            page = 1
            refreshID += 1
        } catch is CancellationError {
            return
        } catch {
            bulkDeleteError = error.localizedDescription
        }
    }

    @MainActor
    private func downloadFolder(_ folder: PlannerMediaLibraryFolder) async {
        guard let companyID else {
            folderExportToast = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        guard exportingFolderID == nil else { return }
        exportingFolderID = folder.id
        folderExportToast = nil
        defer { exportingFolderID = nil }
        do {
            let queued = try await api.queueMediaLibraryFolderExport(
                session: session,
                companyID: companyID,
                folderID: folder.id
            )
            var export = queued
            var attempts = 0
            while !["ready", "failed", "canceled"].contains(export.status), attempts < 300 {
                try await Task.sleep(nanoseconds: 2_000_000_000)
                export = try await api.getMediaLibraryExport(
                    session: session,
                    companyID: companyID,
                    exportID: queued.id
                )
                attempts += 1
            }
            guard export.status == "ready", let downloadURL = export.downloadURL else {
                folderExportToast = String(
                    localized: "The file could not be downloaded.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
                return
            }
            let cleanedName = folder.name
                .components(separatedBy: CharacterSet(charactersIn: "/\\<>:\"|?*"))
                .joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let url = try await api.downloadMediaLibraryExport(
                session: session,
                companyID: companyID,
                downloadURL: downloadURL,
                filename: "\(cleanedName.isEmpty ? "folder-\(folder.id)" : cleanedName).zip"
            )
            guard !Task.isCancelled else { return }
            folderExportToast = String(
                localized: "Folder zip is ready.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            folderExportShare = SharedFile(url: url)
        } catch is CancellationError {
            return
        } catch {
            folderExportToast = String(
                localized: "The file could not be downloaded.",
                locale: PlannerApplicationLanguage.currentLocale
            )
        }
    }

    @MainActor
    private func downloadFileFromCard(_ file: PlannerMediaLibraryItem) async {
        guard let companyID else {
            fileCardDownloadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        downloadingFileID = file.id
        fileCardDownloadError = nil
        defer { downloadingFileID = nil }
        do {
            let url = try await api.downloadMediaLibraryFile(
                session: session,
                companyID: companyID,
                itemID: file.id,
                filename: file.downloadFilename
            )
            guard !Task.isCancelled else { return }
            fileCardShare = SharedFile(url: url)
        } catch is CancellationError {
            return
        } catch {
            fileCardDownloadError = error.localizedDescription
        }
    }

    private func createFolder() async {
        guard let companyID else {
            folderCreateError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        isCreatingFolder = true
        folderCreateError = nil
        defer { isCreatingFolder = false }

        do {
            _ = try await api.createMediaLibraryFolder(
                session: session,
                companyID: companyID,
                name: name,
                parentFolderID: folderID
            )
            guard !Task.isCancelled else { return }
            isCreateFolderPresented = false
            newFolderName = ""
            page = 1
            refreshID += 1
        } catch is CancellationError {
            return
        } catch {
            folderCreateError = error.localizedDescription
        }
    }

    @MainActor
    private func renameFolder(_ folder: PlannerMediaLibraryFolder) async {
        guard let companyID else {
            folderRenameError = String(
                localized: "The folder could not be renamed.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isRenamingFolder = true
        folderRenameError = nil
        defer { isRenamingFolder = false }
        do {
            _ = try await api.renameMediaLibraryFolder(
                session: session,
                companyID: companyID,
                folderID: folder.id,
                name: folderRenameName
            )
            guard !Task.isCancelled else { return }
            renamingFolder = nil
            page = 1
            refreshID += 1
        } catch is CancellationError {
            return
        } catch {
            folderRenameError = error.localizedDescription
        }
    }

    @MainActor
    private func deleteFolder(_ folder: PlannerMediaLibraryFolder) async {
        guard let companyID else {
            folderDeleteError = String(
                localized: "The folder could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isDeletingFolder = true
        folderDeleteError = nil
        defer { isDeletingFolder = false }
        do {
            try await api.deleteMediaLibraryFolder(
                session: session,
                companyID: companyID,
                folderID: folder.id
            )
            guard !Task.isCancelled else { return }
            folderPendingDeletion = nil
            page = 1
            refreshID += 1
        } catch is CancellationError {
            return
        } catch {
            folderDeleteError = error.localizedDescription
        }
    }

    private nonisolated static func mediaLibraryUploadEntries(
        for urls: [URL]
    ) throws -> [FileLibraryUploadEntry] {
        var entries: [FileLibraryUploadEntry] = []
        let fileManager = FileManager.default

        for selectedURL in urls {
            let selectedValues = try selectedURL.resourceValues(forKeys: [.isDirectoryKey])
            guard selectedValues.isDirectory == true else {
                entries.append(FileLibraryUploadEntry(
                    url: selectedURL,
                    relativePath: "",
                    size: try mediaLibraryUploadFileSize(for: selectedURL)
                ))
                continue
            }

            let rootName = selectedURL.lastPathComponent
            var enumerationError: Error?
            guard let enumerator = fileManager.enumerator(
                at: selectedURL,
                includingPropertiesForKeys: [
                    .isDirectoryKey,
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ],
                options: [],
                errorHandler: { _, error in
                    enumerationError = error
                    return false
                }
            ) else {
                throw PlannerAPIError.invalidResponse(String(
                    localized: "Could not read the selected folder.",
                    locale: PlannerApplicationLanguage.currentLocale
                ))
            }

            let rootComponents = selectedURL.standardizedFileURL.pathComponents
            while let childURL = enumerator.nextObject() as? URL {
                let values = try childURL.resourceValues(forKeys: [
                    .isDirectoryKey,
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ])
                if values.isSymbolicLink == true {
                    enumerator.skipDescendants()
                    continue
                }
                guard values.isDirectory != true, values.isRegularFile == true else { continue }

                let childComponents = childURL.standardizedFileURL.pathComponents
                guard childComponents.starts(with: rootComponents),
                      childComponents.count > rootComponents.count else {
                    throw PlannerAPIError.invalidResponse(String(
                        localized: "The folder structure contains a name or path the file library cannot store.",
                        locale: PlannerApplicationLanguage.currentLocale
                    ))
                }
                var relativeComponents = [rootName]
                relativeComponents.append(contentsOf: childComponents.dropFirst(rootComponents.count))
                let relativePath = relativeComponents.joined(separator: "/")
                try validateMediaLibraryUploadPath(relativePath)
                entries.append(FileLibraryUploadEntry(
                    url: childURL,
                    relativePath: relativePath,
                    size: try mediaLibraryUploadFileSize(for: childURL)
                ))
            }
            if let enumerationError {
                throw enumerationError
            }
        }

        guard !entries.isEmpty else {
            throw PlannerAPIError.invalidResponse(String(
                localized: "The selected folder contains no files.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
        return entries
    }

    private nonisolated static func validateMediaLibraryUploadPath(_ path: String) throws {
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        let isValid = path.utf8.count <= 512 &&
            segments.count <= 21 &&
            segments.allSatisfy { segment in
                !segment.isEmpty &&
                    segment != "." &&
                    segment != ".." &&
                    segment.count <= 120 &&
                    !segment.contains("\\") &&
                    segment.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 }
            }
        guard isValid else {
            throw PlannerAPIError.invalidResponse(String(
                localized: "The folder structure contains a name or path the file library cannot store.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    private nonisolated static func mediaLibraryUploadFileSize(for url: URL) throws -> Int64 {
        let hasSecurityScope = url.startAccessingSecurityScopedResource()
        defer {
            if hasSecurityScope {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        guard let size = values.fileSize, size > 0 else {
            let message: String
            if values.fileSize == 0 {
                message = String(
                    format: String(
                        localized: "Cannot upload an empty file: %@.",
                        locale: PlannerApplicationLanguage.currentLocale
                    ),
                    url.lastPathComponent
                )
            } else {
                message = String(
                    format: String(
                        localized: "Could not determine the size of %@.",
                        locale: PlannerApplicationLanguage.currentLocale
                    ),
                    url.lastPathComponent
                )
            }
            throw PlannerAPIError.invalidResponse(message)
        }
        return Int64(size)
    }

    @MainActor
    private func uploadFiles(_ urls: [URL], versionOf: Int? = nil) async {
        guard let companyID else {
            uploadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isUploading = true
        isSavingUpload = false
        isCancelingUpload = false
        uploadCancellationRequested = false
        uploadError = nil
        let destinationFolderID = folderID
        var uploadIDs: [String] = []
        defer {
            isUploading = false
            isSavingUpload = false
            isCancelingUpload = false
            uploadCancellationRequested = false
        }

        do {
            var scopedURLs: [URL] = []
            for url in urls where url.startAccessingSecurityScopedResource() {
                scopedURLs.append(url)
            }
            defer {
                scopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
            }
            let files = try await Task.detached(priority: .userInitiated) {
                try Self.mediaLibraryUploadEntries(for: urls)
            }.value
            let totalBytes = files.reduce(Int64(0)) { $0 + $1.size }
            var uploadedBytes: Int64 = 0

            for file in files {
                if uploadCancellationRequested {
                    throw FileLibraryUploadError.cancelled
                }
                let url = file.url
                uploadFileName = file.relativePath.isEmpty
                    ? url.lastPathComponent
                    : file.relativePath
                let fileSize = file.size
                let mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
                    ?? "application/octet-stream"
                let fileUUID = UUID().uuidString
                let hasSecurityScope = url.startAccessingSecurityScopedResource()

                do {
                    try await api.startMediaLibraryUpload(
                        session: session,
                        companyID: companyID,
                        fileUUID: fileUUID,
                        fileName: url.lastPathComponent,
                        fileSize: fileSize,
                        folderID: destinationFolderID
                    )
                    uploadIDs.append(fileUUID)
                    let fileHandle = try FileHandle(forReadingFrom: url)
                    defer { try? fileHandle.close() }
                    let totalChunks = Int(
                        (fileSize + Int64(mediaLibraryUploadChunkSize) - 1)
                            / Int64(mediaLibraryUploadChunkSize)
                    )
                    var fileBytesRead: Int64 = 0

                    for chunkIndex in 0..<totalChunks {
                        if uploadCancellationRequested {
                            throw FileLibraryUploadError.cancelled
                        }
                        let chunkLength = Int(
                            min(
                                Int64(mediaLibraryUploadChunkSize),
                                fileSize - fileBytesRead
                            )
                        )
                        guard let chunk = try fileHandle.read(upToCount: chunkLength),
                              chunk.count == chunkLength else {
                            throw PlannerAPIError.invalidResponse(
                                String(
                                    format: String(
                                        localized: "The file changed while uploading: %@.",
                                        locale: PlannerApplicationLanguage.currentLocale
                                    ),
                                    url.lastPathComponent
                                )
                            )
                        }
                        try await api.uploadMediaLibraryChunk(
                            session: session,
                            companyID: companyID,
                            fileUUID: fileUUID,
                            fileName: url.lastPathComponent,
                            fileSize: fileSize,
                            chunkIndex: chunkIndex,
                            totalChunks: totalChunks,
                            mimeType: mimeType,
                            chunk: chunk
                        )
                        fileBytesRead += Int64(chunk.count)
                        uploadProgress = Double(uploadedBytes + fileBytesRead) / Double(totalBytes)
                    }
                    let trailingData = try fileHandle.read(upToCount: 1) ?? Data()
                    guard trailingData.isEmpty else {
                        throw PlannerAPIError.invalidResponse(
                            String(
                                format: String(
                                    localized: "The file changed while uploading: %@.",
                                    locale: PlannerApplicationLanguage.currentLocale
                                ),
                                url.lastPathComponent
                            )
                        )
                    }
                    try await api.completeMediaLibraryUpload(
                        session: session,
                        companyID: companyID,
                        fileUUID: fileUUID,
                        fileName: url.lastPathComponent,
                        fileSize: fileSize,
                        totalChunks: totalChunks,
                        mimeType: mimeType
                    )
                    uploadedBytes += fileSize
                    if hasSecurityScope {
                        url.stopAccessingSecurityScopedResource()
                    }
                } catch {
                    if hasSecurityScope {
                        url.stopAccessingSecurityScopedResource()
                    }
                    throw error
                }
            }

            if uploadCancellationRequested {
                throw FileLibraryUploadError.cancelled
            }
            isSavingUpload = true
            uploadFileName = String(
                localized: "Saving files…",
                locale: PlannerApplicationLanguage.currentLocale
            )
            _ = try await api.saveMediaLibraryUploads(
                session: session,
                companyID: companyID,
                fileUUIDs: uploadIDs,
                folderID: destinationFolderID,
                folderPaths: versionOf == nil ? files.map(\.relativePath) : [],
                versionOf: versionOf
            )
            isSavingUpload = false
            uploadProgress = 1
            page = 1
            refreshID += 1
            isUploadProgressPresented = false
        } catch {
            var cleanupFailed = false
            for fileUUID in uploadIDs.reversed() {
                do {
                    try await api.cancelMediaLibraryUpload(
                        session: session,
                        companyID: companyID,
                        fileUUID: fileUUID
                    )
                } catch {
                    cleanupFailed = true
                }
            }
            if error is FileLibraryUploadError {
                uploadError = String(
                    localized: "Upload canceled.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            } else {
                uploadError = error.localizedDescription
            }
            if cleanupFailed {
                uploadError?.append(
                    "\n" + String(
                        localized: "Temporary upload data could not be removed from the server.",
                        locale: PlannerApplicationLanguage.currentLocale
                    )
                )
            }
        }
    }

    @MainActor
    private func loadPage(requestedPage: Int? = nil) async {
        guard isVisible, scenePhase == .active else { return }
        guard let companyID else {
            files = []
            folders = []
            currentFolder = nil
            failedPage = nil
            errorMessage = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }

        let requestedPage = requestedPage ?? page
        let requestID = UUID()
        loadRequestID = requestID
        isLoading = true
        failedPage = nil
        errorMessage = nil
        defer {
            if loadRequestID == requestID {
                isLoading = false
            }
        }

        do {
            let response = try await api.getMediaLibraryPage(
                session: session,
                companyID: companyID,
                search: submittedSearch,
                folderID: folderID,
                page: requestedPage,
                sortOverride: sortOverride,
                sortByOverride: sortByOverride == "none" ? "" : sortByOverride,
                sortDirectionOverride: sortDirectionOverride,
                foldersInItemOrderOverride: foldersOrderOverride == "together"
            )
            guard !Task.isCancelled, loadRequestID == requestID else { return }
            if requestedPage == 1 {
                files = response.items
            } else {
                var existingIDs = Set(files.map(\.id))
                files.append(contentsOf: response.items.filter { existingIDs.insert($0.id).inserted })
            }
            folders = response.folders
            ordering = response.ordering
            currentFolder = response.currentFolder
            folderBreadcrumbs = response.folderBreadcrumbs
            page = response.currentPage
            lastPage = response.lastPage
            filesTotal = response.filesTotal
            filesTotalBytes = response.filesTotalBytes
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, loadRequestID == requestID else { return }
            failedPage = requestedPage
            errorMessage = error.localizedDescription
        }
    }
}

func isPresentedBinding<T>(_ value: Binding<T?>) -> Binding<Bool> {
    Binding(
        get: { value.wrappedValue != nil },
        set: { if !$0 { value.wrappedValue = nil } }
    )
}

func clampedTo120(_ value: String) -> String {
    value.count > 120 ? String(value.prefix(120)) : value
}

private func isBlankText(_ value: String) -> Bool {
    value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
