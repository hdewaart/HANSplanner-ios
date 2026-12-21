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

struct FileLibraryView: View {
    let session: PlannerSession
    let isVisible: Bool
    let sortOverride: String
    let sortByOverride: String
    let sortDirectionOverride: String
    let foldersOrderOverride: String
    var onSelectTab: (String) -> Void = { _ in }
    var onBack: () -> Void = {}

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var search = ""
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

    private var isSelectingItems: Bool { selectionCount > 0 }
    private var selectionCount: Int { selectedItemIDs.count + activeSelectedEmptyFolderIDs.count }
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
    @State private var fileCardDownloadError: String?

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
            libraryContent
                .safeAreaInset(edge: .bottom) {
                    if isSelectingItems {
                        fileSelectionBar
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        if !hidesAppChromeForCompactLandscape {
                            PlannerAppHeader(
                                title: Text("File Library"),
                                company: session.activeCompany,
                                userName: session.user?.name ?? "HANSplanner",
                                onSelectTab: onSelectTab
                            ) {
                                EmptyView()
                            }
                        }
                        HStack {
                            Button {
                            if let currentFolder {
                                folderID = currentFolder.parentID
                                page = 1
                            } else {
                                onBack()
                            }
                            } label: {
                            Image(systemName: "arrow.left")
                                .font(.title3)
                                .frame(width: 40, height: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Back")
                            .disabled(folderID != nil && currentFolder == nil)

                            PlannerInlineSearchField(
                                prompt: "Search files and folders",
                                text: $search
                            )
                            .frame(maxWidth: .infinity)

                            PlannerHeaderIconMenu(
                            systemName: "plus",
                            accessibilityLabel: "Add"
                            ) {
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
                            Button("Recently Deleted", systemImage: "trash") {
                                isRecentlyDeletedPresented = true
                            }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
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
                .alert(
                    "Could not download file",
                    isPresented: isPresentedBinding($fileCardDownloadError)
                ) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(verbatim: fileCardDownloadError ?? "")
                }
                .overlay(alignment: .bottom) {
                    folderExportToastView
                }
                .animation(.easeInOut(duration: 0.2), value: folderExportToast)
                .sheet(isPresented: $isRecentlyDeletedPresented) {
                    NavigationStack {
                        FileLibraryRecentlyDeletedView(
                            session: session,
                            companyID: companyID,
                            onRestored: {
                                page = 1
                                refreshID += 1
                            }
                        )
                    }
                    .presentationDetents([.large])
                }
                .sheet(isPresented: $isUploadProgressPresented) {
                    NavigationStack {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(verbatim: uploadFileName)
                                .font(.headline)
                                .lineLimit(2)
                            ProgressView(value: uploadProgress)
                            Text("\(Int(uploadProgress * 100))%")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let uploadError {
                                Text(verbatim: uploadError)
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(20)
                        .navigationTitle("Uploading files")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button {
                                    if isUploading {
                                        isCancelingUpload = true
                                        uploadCancellationRequested = true
                                    } else {
                                        isUploadProgressPresented = false
                                        uploadError = nil
                                    }
                                } label: {
                                    if isSavingUpload {
                                        Text("Saving files…")
                                    } else if isUploading {
                                        Text("Cancel upload")
                                    } else {
                                        Text("Done")
                                    }
                                }
                                .disabled(isCancelingUpload || isSavingUpload)
                            }
                        }
                    }
                    .interactiveDismissDisabled(isUploading)
                }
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
                        siblingItemIDs: siblingFileIDs,
                        realtimeRefreshID: refreshID,
                        onUpdated: { refreshID += 1 },
                        onUploadVersion: { targetID in
                            versionUploadTargetID = targetID
                            isVersionPickerPresented = true
                        }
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
            await loadPage()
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
            }
        }
    }

    @ViewBuilder
    private var libraryContent: some View {
        if isLoading && files.isEmpty && folders.isEmpty {
            ProgressView("Loading files…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, files.isEmpty && folders.isEmpty {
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
        } else if files.isEmpty && folders.isEmpty && !isLoading {
            ContentUnavailableView("No files or folders were found.", systemImage: "folder")
                .accessibilityIdentifier("fileLibrary.content.loaded")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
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
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .semibold))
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
            isSelected ? PlannerPalette.mediaLibrarySelectionCardFill : Color.clear,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(PlannerPalette.mediaLibrarySelectionAccent, lineWidth: 4)
            } else if isPartiallySelected {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(PlannerPalette.mediaLibrarySelectionAccent.opacity(0.8), lineWidth: 2)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            }
        }
        .padding(.top, 18)
        .overlay(alignment: .topLeading) {
            FileLibraryFolderTabShape()
                .fill(isSelected || isPartiallySelected
                    ? PlannerPalette.mediaLibrarySelectionAccent.opacity(0.45)
                    : PlannerPalette.primary.opacity(0.22))
                .overlay {
                    FileLibraryFolderTabShape()
                        .stroke(
                            isSelected || isPartiallySelected
                                ? PlannerPalette.mediaLibrarySelectionAccent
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
                        ? PlannerPalette.mediaLibrarySelectionAccent
                        : PlannerPalette.mediaLibrarySelectionCheckboxIdleFill)
                Circle()
                    .stroke(
                        isFilled ? PlannerPalette.mediaLibrarySelectionAccent : Color.white,
                        lineWidth: 2
                    )
                if isFilled {
                    Image(systemName: isSelected ? "checkmark" : "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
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
                    companyID: companyID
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
                    if !metadata.isEmpty {
                        Text(verbatim: metadata)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let folderPath = file.folderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !folderPath.isEmpty {
                        Text(verbatim: folderPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
                        NavigationLink {
                            FileLibraryDetailsView(
                                api: api,
                                session: session,
                                companyID: companyID,
                                initialItemID: file.id,
                                siblingItemIDs: siblingFileIDs,
                                realtimeRefreshID: refreshID,
                                onUpdated: { refreshID += 1 },
                                onUploadVersion: { targetID in
                                    versionUploadTargetID = targetID
                                    isVersionPickerPresented = true
                                }
                            )
                        } label: {
                            Image(systemName: "eye")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 32, height: 32)
                        }
                        .overlay {
                            Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("File details")
                        .accessibilityIdentifier("fileLibrary.fileDetails")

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
            ZStack(alignment: .bottomLeading) {
                previewContent
                LinearGradient(
                    colors: [
                        .clear,
                        PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.55),
                        PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
                folderBadge
                    .padding(.leading, 12)
                    .padding(.bottom, 12)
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

        private var taskID: String {
            "\(file.id):\(file.updatedAt ?? ""):\(companyID ?? 0)"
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
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: fileLibraryIconName(for: file))
                        .font(.title3)
                        .foregroundStyle(PlannerPalette.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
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
            .task(id: taskID) {
                image = nil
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
            isSelected ? PlannerPalette.mediaLibrarySelectionCardFill : Color.clear,
            in: cardShape
        )
        .background(PlannerPalette.cardFill(for: colorScheme), in: cardShape)
        .overlay {
            if isSelected {
                cardShape.strokeBorder(PlannerPalette.mediaLibrarySelectionAccent, lineWidth: 4)
            }
        }
        .clipShape(cardShape)
        .contextMenu {
            Button(isSelected ? "Deselect" : "Select", systemImage: "checkmark.circle") {
                toggleItemSelection(file.id)
            }
        }
    }

    private func fileSelectionCheckbox(for file: PlannerMediaLibraryItem, isSelected: Bool) -> some View {
        Button {
            toggleItemSelection(file.id)
        } label: {
            ZStack {
                Circle()
                    .fill(isSelected
                        ? PlannerPalette.mediaLibrarySelectionAccent
                        : PlannerPalette.mediaLibrarySelectionCheckboxIdleFill)
                Circle()
                    .stroke(
                        isSelected ? PlannerPalette.mediaLibrarySelectionAccent : Color.white,
                        lineWidth: 2
                    )
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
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

    private var fileSelectionBar: some View {
        HStack(spacing: 4) {
            Button {
                clearItemSelection()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear selection")
            Text(verbatim: String(
                localized: "\(selectionCount) selected",
                locale: PlannerApplicationLanguage.currentLocale
            ))
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            Spacer(minLength: 4)
            Button("Move") {
                presentBulkTransfer(isCopy: false)
            }
            .disabled(!isSelectingItems || isDeletingItems)
            Button("Copy") {
                presentBulkTransfer(isCopy: true)
            }
            .disabled(!isSelectingItems || isDeletingItems)
            Button("Delete", role: .destructive) {
                isBulkDeleteConfirmationPresented = true
            }
            .disabled(!isSelectingItems || isDeletingItems)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(PlannerPalette.cardFill(for: colorScheme))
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

    private func presentBulkTransfer(isCopy: Bool) {
        let itemIDs = selectedLooseItemIDs
        let folderIDs = selectedFolders.map(\.id).sorted()
        guard !itemIDs.isEmpty || !folderIDs.isEmpty else { return }
        transferRequest = FileLibraryTransferRequest(
            name: String(
                localized: "\(selectionCount) selected items",
                locale: PlannerApplicationLanguage.currentLocale
            ),
            subject: .selection(folderIDs: folderIDs, itemIDs: itemIDs),
            isCopy: isCopy
        )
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
            try await api.createMediaLibraryFolder(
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
            try await api.saveMediaLibraryUploads(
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

@MainActor
private struct FileLibraryTransferRequest: Identifiable {
    enum Subject {
        case item(Int)
        case items([Int])
        case selection(folderIDs: [Int], itemIDs: [Int])
        case folder(Int)
    }

    let id = UUID()
    let name: String
    let subject: Subject
    let isCopy: Bool
}

private struct FileLibraryDestinationRow: Identifiable {
    let folder: PlannerMediaLibraryFolder
    let depth: Int

    var id: Int { folder.id }
}

private struct FileLibraryDestinationPicker: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let request: FileLibraryTransferRequest
    let onFinished: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folders: [PlannerMediaLibraryFolder] = []
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var destinationID: Int?
    @State private var copyComments = false
    @State private var isSubmitting = false
    @State private var submitError: String?

    private var excludedFolderIDs: Set<Int> {
        let rootIDs: [Int]
        switch request.subject {
        case let .folder(rootID): rootIDs = [rootID]
        case let .selection(folderIDs, _): rootIDs = folderIDs
        default: return []
        }
        var excluded = Set(rootIDs)
        var changed = true
        while changed {
            changed = false
            for folder in folders {
                if let parentID = folder.parentID,
                   excluded.contains(parentID),
                   !excluded.contains(folder.id) {
                    excluded.insert(folder.id)
                    changed = true
                }
            }
        }
        return excluded
    }

    private var destinationRows: [FileLibraryDestinationRow] {
        let excluded = excludedFolderIDs
        let children = Dictionary(grouping: folders, by: \.parentID)
        var rows: [FileLibraryDestinationRow] = []
        func append(_ parentID: Int?, _ depth: Int) {
            for folder in children[parentID] ?? [] where !excluded.contains(folder.id) {
                rows.append(FileLibraryDestinationRow(folder: folder, depth: depth))
                append(folder.id, depth + 1)
            }
        }
        append(nil, 0)
        return rows
    }

    var body: some View {
        Form {
            Section {
                Text(verbatim: request.name)
                    .font(.headline)
                    .lineLimit(2)
            }
            Section {
                if isLoading {
                    ProgressView()
                } else if let loadError {
                    Text(verbatim: loadError)
                        .foregroundStyle(.red)
                } else {
                    destinationButton(title: Text("File library root"), depth: 0, id: nil)
                    ForEach(destinationRows) { row in
                        destinationButton(
                            title: Text(verbatim: row.folder.name),
                            depth: row.depth,
                            id: row.folder.id
                        )
                    }
                }
            } header: {
                Text(LocalizedStringKey(request.isCopy ? "Copy to folder" : "Move to folder"))
            }
            if request.isCopy {
                Section {
                    Toggle("Copy comments", isOn: $copyComments)
                        .disabled(isSubmitting)
                }
            }
            if let submitError {
                Section {
                    Text(verbatim: submitError)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(LocalizedStringKey(request.isCopy ? "Copy to folder" : "Move to folder"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadFolders() }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .disabled(isSubmitting)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(LocalizedStringKey(request.isCopy ? "Copy" : "Move")) {
                    Task { await submit() }
                }
                .disabled(isLoading || loadError != nil || isSubmitting)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    private func destinationButton(title: Text, depth: Int, id: Int?) -> some View {
        Button {
            destinationID = id
        } label: {
            HStack(spacing: 10) {
                Image(systemName: id == nil ? "house" : "folder.fill")
                    .foregroundStyle(PlannerPalette.primary)
                title
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if destinationID == id {
                    Image(systemName: "checkmark")
                        .foregroundStyle(PlannerPalette.primary)
                }
            }
            .padding(.leading, CGFloat(depth) * 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSubmitting)
    }

    @MainActor
    private func loadFolders() async {
        guard let companyID else {
            loadError = String(
                localized: "The folders could not be loaded.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            isLoading = false
            return
        }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            folders = try await api.getMediaLibraryFolderTree(session: session, companyID: companyID)
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    @MainActor
    private func submit() async {
        guard let companyID else {
            submitError = String(
                localized: "The file could not be moved or copied.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isSubmitting = true
        submitError = nil
        defer { isSubmitting = false }
        do {
            switch (request.subject, request.isCopy) {
            case let (.items(itemIDs), false):
                try await api.moveMediaLibraryItems(
                    session: session,
                    companyID: companyID,
                    itemIDs: itemIDs,
                    destinationFolderID: destinationID
                )
            case let (.items(itemIDs), true):
                try await api.copyMediaLibraryItems(
                    session: session,
                    companyID: companyID,
                    itemIDs: itemIDs,
                    destinationFolderID: destinationID,
                    copyComments: copyComments
                )
            case let (.selection(folderIDs, itemIDs), false):
                for folderID in folderIDs {
                    try await api.moveMediaLibraryFolder(
                        session: session,
                        companyID: companyID,
                        folderID: folderID,
                        destinationFolderID: destinationID
                    )
                }
                if !itemIDs.isEmpty {
                    try await api.moveMediaLibraryItems(
                        session: session,
                        companyID: companyID,
                        itemIDs: itemIDs,
                        destinationFolderID: destinationID
                    )
                }
            case let (.selection(folderIDs, itemIDs), true):
                for folderID in folderIDs {
                    try await api.copyMediaLibraryFolder(
                        session: session,
                        companyID: companyID,
                        folderID: folderID,
                        destinationFolderID: destinationID,
                        copyComments: copyComments
                    )
                }
                if !itemIDs.isEmpty {
                    try await api.copyMediaLibraryItems(
                        session: session,
                        companyID: companyID,
                        itemIDs: itemIDs,
                        destinationFolderID: destinationID,
                        copyComments: copyComments
                    )
                }
            case let (.item(itemID), false):
                try await api.moveMediaLibraryItems(
                    session: session,
                    companyID: companyID,
                    itemIDs: [itemID],
                    destinationFolderID: destinationID
                )
            case let (.folder(folderID), false):
                try await api.moveMediaLibraryFolder(
                    session: session,
                    companyID: companyID,
                    folderID: folderID,
                    destinationFolderID: destinationID
                )
            case let (.item(itemID), true):
                try await api.copyMediaLibraryItems(
                    session: session,
                    companyID: companyID,
                    itemIDs: [itemID],
                    destinationFolderID: destinationID,
                    copyComments: copyComments
                )
            case let (.folder(folderID), true):
                try await api.copyMediaLibraryFolder(
                    session: session,
                    companyID: companyID,
                    folderID: folderID,
                    destinationFolderID: destinationID,
                    copyComments: copyComments
                )
            }
            guard !Task.isCancelled else { return }
            onFinished(request.isCopy ? String(
                localized: "The copy has been queued and will appear shortly.",
                locale: PlannerApplicationLanguage.currentLocale
            ) : nil)
            dismiss()
        } catch is CancellationError {
            return
        } catch {
            submitError = error.localizedDescription
        }
    }
}

private struct FileLibraryRecentlyDeletedView: View {
    let session: PlannerSession
    let companyID: Int?
    let onRestored: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folders: [PlannerMediaLibraryDeletedFolder] = []
    @State private var files: [PlannerMediaLibraryDeletedItem] = []
    @State private var nextPageURL: String?
    @State private var currentPage = 1
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var restoringFolderID: Int?
    @State private var restoringFileID: Int?
    @State private var pendingPermanentDelete: FileLibraryPermanentDeleteTarget?
    @State private var permanentDeleteInProgress: FileLibraryPermanentDeleteTarget?

    private let api = PlannerAPI()

    var body: some View {
        List {
            Section {
                Text("Deleted files are kept for 30 days, then permanently deleted.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Folders") {
                if folders.isEmpty && !isLoading && loadError == nil {
                    ContentUnavailableView("No deleted folders", systemImage: "folder")
                }
                ForEach(folders) { folder in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: folder.name)
                                .font(.headline)
                            if let path = folder.path, !path.isEmpty {
                                Text(verbatim: path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("Nested folders: \(folder.folderCount) · files: \(folder.itemCount)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let deletedAt = folder.deletedAt, let date = formattedDeletedDate(deletedAt) {
                                Text("Deleted: \(date)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 8) {
                            Button(restoringFolderID == folder.id ? "Restoring…" : "Restore") {
                                Task { await restore(folder) }
                            }
                            .disabled(isActionInProgress)
                            Button("Delete permanently", role: .destructive) {
                                pendingPermanentDelete = FileLibraryPermanentDeleteTarget(
                                    id: folder.id,
                                    name: folder.name,
                                    isFolder: true
                                )
                                actionError = nil
                            }
                            .disabled(isActionInProgress)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Files") {
                if files.isEmpty && !isLoading && loadError == nil {
                    ContentUnavailableView("No deleted files", systemImage: "doc")
                }
                ForEach(files) { file in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: file.filename)
                                .font(.headline)
                                .lineLimit(2)
                            Text("Version \(file.version)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let deletedAt = file.deletedAt, let date = formattedDeletedDate(deletedAt) {
                                Text("Deleted: \(date)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 8) {
                            Button(restoringFileID == file.id ? "Restoring…" : "Restore") {
                                Task { await restore(file) }
                            }
                            .disabled(isActionInProgress || file.isProtected)
                            if !file.isProtected {
                                Button("Delete permanently", role: .destructive) {
                                    pendingPermanentDelete = FileLibraryPermanentDeleteTarget(
                                        id: file.id,
                                        name: file.filename,
                                        isFolder: false
                                    )
                                    actionError = nil
                                }
                                .disabled(isActionInProgress)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if let actionError {
                Section {
                    Text(verbatim: actionError)
                        .foregroundStyle(.red)
                }
            }
            if let loadError {
                Section {
                    Text(verbatim: loadError)
                        .foregroundStyle(.red)
                    Button("Try again") {
                        Task { await loadPage(1) }
                    }
                    .disabled(isLoading)
                }
            }
            if isLoading {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            } else if nextPageURL != nil {
                Button("Load more") {
                    Task { await loadPage(currentPage + 1) }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Recently Deleted")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .task {
            await loadPage(1)
        }
        .refreshable {
            await loadPage(1)
        }
        .confirmationDialog(
            "Delete permanently?",
            isPresented: Binding(
                get: { pendingPermanentDelete != nil },
                set: { isPresented in
                    if !isPresented && !isActionInProgress {
                        pendingPermanentDelete = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button(
                permanentDeleteInProgress == nil ? "Delete permanently" : "Deleting…",
                role: .destructive
            ) {
                guard let target = pendingPermanentDelete else { return }
                Task { await permanentlyDelete(target) }
            }
            .disabled(isActionInProgress)
            Button("Cancel", role: .cancel) {
                pendingPermanentDelete = nil
            }
            .disabled(isActionInProgress)
        } message: {
            if let target = pendingPermanentDelete {
                Text(verbatim: target.name)
            }
            Text("This action cannot be undone.")
        }
    }

    private var isActionInProgress: Bool {
        restoringFolderID != nil || restoringFileID != nil || permanentDeleteInProgress != nil
    }

    private func loadPage(_ requestedPage: Int) async {
        guard !isLoading else { return }
        guard let companyID else {
            loadError = String(
                localized: "The recently deleted items could not be loaded.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }

        if requestedPage == 1 {
            folders = []
            files = []
            nextPageURL = nil
            loadError = nil
        }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await api.getRecentlyDeletedMediaLibraryPage(
                session: session,
                companyID: companyID,
                page: requestedPage
            )
            folders = response.folders
            if requestedPage == 1 {
                files = response.items
            } else {
                files = response.items.reduce(into: files) { accumulated, item in
                    if !accumulated.contains(where: { $0.id == item.id }) {
                        accumulated.append(item)
                    }
                }
            }
            nextPageURL = response.nextPageURL
            currentPage = requestedPage
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func restore(_ folder: PlannerMediaLibraryDeletedFolder) async {
        guard let companyID else { return }
        restoringFolderID = folder.id
        actionError = nil
        defer { restoringFolderID = nil }
        do {
            try await api.restoreMediaLibraryFolder(
                session: session,
                companyID: companyID,
                folderID: folder.id
            )
            folders.removeAll { $0.id == folder.id }
            onRestored()
        } catch is CancellationError {
            return
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func restore(_ file: PlannerMediaLibraryDeletedItem) async {
        guard let companyID else { return }
        restoringFileID = file.id
        actionError = nil
        defer { restoringFileID = nil }
        do {
            try await api.restoreMediaLibraryItem(
                session: session,
                companyID: companyID,
                itemID: file.id
            )
            files.removeAll { $0.id == file.id }
            onRestored()
        } catch is CancellationError {
            return
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func permanentlyDelete(_ target: FileLibraryPermanentDeleteTarget) async {
        guard let companyID else {
            actionError = String(
                localized: "The item could not be permanently deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            pendingPermanentDelete = nil
            return
        }
        permanentDeleteInProgress = target
        actionError = nil
        defer { permanentDeleteInProgress = nil }
        do {
            if target.isFolder {
                try await api.permanentlyDeleteMediaLibraryFolder(
                    session: session,
                    companyID: companyID,
                    folderID: target.id
                )
                folders.removeAll { $0.id == target.id }
            } else {
                try await api.permanentlyDeleteMediaLibraryItem(
                    session: session,
                    companyID: companyID,
                    itemID: target.id
                )
                files.removeAll { $0.id == target.id }
            }
            pendingPermanentDelete = nil
            onRestored()
        } catch is CancellationError {
            return
        } catch {
            actionError = error.localizedDescription
            pendingPermanentDelete = nil
        }
    }

    private func formattedDeletedDate(_ value: String) -> String? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) {
            return date.formatted(date: .abbreviated, time: .omitted)
        }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = formatter.date(from: value) else { return nil }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

private struct FileLibraryPermanentDeleteTarget {
    let id: Int
    let name: String
    let isFolder: Bool
}

private func isPresentedBinding<T>(_ value: Binding<T?>) -> Binding<Bool> {
    Binding(
        get: { value.wrappedValue != nil },
        set: { if !$0 { value.wrappedValue = nil } }
    )
}

private func clampedTo120(_ value: String) -> String {
    value.count > 120 ? String(value.prefix(120)) : value
}

private func isBlankText(_ value: String) -> Bool {
    value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

private struct FileLibraryDetailsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let initialItemID: Int
    let siblingItemIDs: [Int]
    let realtimeRefreshID: Int
    let onUpdated: () -> Void
    let onUploadVersion: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var currentItemID: Int?
    @State private var isVersionsPresented = false
    @State private var isCommentsPresented = false
    @State private var isFullscreenImagePresented = false
    @State private var file: PlannerMediaLibraryItem?
    @State private var previewImage: UIImage?
    @State private var isLoading = true
    @State private var documentPreview: PlannerMediaLibraryDocumentPreview?
    @State private var mediaPreviewRequest: PlannerMediaLibraryPreviewRequest?
    @State private var versions: [PlannerMediaLibraryVersion] = []
    @State private var isLoadingVersions = true
    @State private var versionsError: String?
    @State private var isPreviewLoading = false
    @State private var isDownloading = false
    @State private var errorMessage: String?
    @State private var previewError: String?
    @State private var downloadError: String?
    @State private var sharedFile: SharedFile?
    @State private var isEditPresented = false
    @State private var editDraft = PlannerMediaLibraryEditData()
    @State private var editError: String?
    @State private var isSavingDetails = false
    @State private var isDeletingEditedFile = false
    @State private var comments: [PlannerMediaLibraryComment] = []
    @State private var isLoadingComments = true
    @State private var commentsError: String?
    @State private var commentDraft = ""
    @State private var commentVisibility = "public"
    @State private var replyToComment: PlannerMediaLibraryComment?
    @State private var editingComment: PlannerMediaLibraryComment?
    @State private var editCommentDraft = ""
    @State private var editCommentVisibility = "public"
    @State private var commentPendingDeletion: PlannerMediaLibraryComment?
    @State private var commentActionError: String?
    @State private var isSavingComment = false
    @State private var transferRequest: FileLibraryTransferRequest?
    @State private var transferMessage: String?

    private var itemID: Int { currentItemID ?? initialItemID }

    private var currentSiblingIndex: Int? {
        siblingItemIDs.firstIndex(of: itemID)
    }

    private var previousItemID: Int? {
        guard !siblingItemIDs.isEmpty else { return nil }
        guard let index = currentSiblingIndex else { return siblingItemIDs.last }
        return index > 0 ? siblingItemIDs[index - 1] : nil
    }

    private var nextItemID: Int? {
        guard !siblingItemIDs.isEmpty else { return nil }
        guard let index = currentSiblingIndex else { return siblingItemIDs.first }
        return index + 1 < siblingItemIDs.count ? siblingItemIDs[index + 1] : nil
    }

    private func open(_ id: Int?) {
        guard let id else { return }
        file = nil
        isLoading = true
        currentItemID = id
    }

    var body: some View {
        VStack(spacing: 0) {
            previewHeader
            Group {
                if isLoading && file == nil {
                    ProgressView("Loading file details…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage, file == nil {
                    ContentUnavailableView {
                        Label("Couldn’t load file", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(verbatim: errorMessage)
                    } actions: {
                        Button("Try again") {
                            Task { await loadFile() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if let file {
                    fileDetails(file)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(
            UIDevice.current.userInterfaceIdiom == .phone && verticalSizeClass == .compact
                ? .hidden
                : .automatic,
            for: .tabBar
        )
        .sheet(isPresented: $isVersionsPresented) {
            versionsDrawer
        }
        .sheet(isPresented: $isCommentsPresented) {
            commentsDrawer
        }
        .fullScreenCover(isPresented: $isFullscreenImagePresented) {
            if let previewImage {
                FileLibraryFullscreenImage(image: previewImage) {
                    isFullscreenImagePresented = false
                }
            }
        }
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
                        } else {
                            Task { await loadFile() }
                        }
                        onUpdated()
                    }
                )
            }
            .presentationDetents([.large])
        }
        .alert(
            "Copy queued",
            isPresented: Binding(
                get: { transferMessage != nil },
                set: { if !$0 { transferMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: transferMessage ?? "")
        }
        .sheet(isPresented: $isEditPresented) {
            NavigationStack {
                if let file {
                    FileLibraryEditDetailsSheet(
                        api: api,
                        session: session,
                        companyID: companyID,
                        file: file,
                        draft: $editDraft,
                        error: $editError,
                        isSaving: $isSavingDetails,
                        isDeleting: $isDeletingEditedFile,
                        onSave: saveDetails,
                        onDelete: deleteEditedFile
                    )
                } else {
                    ProgressView("Loading file details…")
                }
            }
            .interactiveDismissDisabled(isSavingDetails || isDeletingEditedFile)
        }
        .confirmationDialog(
            "Delete this comment?",
            isPresented: Binding(
                get: { commentPendingDeletion != nil },
                set: { if !$0 { commentPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                guard let comment = commentPendingDeletion else { return }
                commentPendingDeletion = nil
                Task { await deleteComment(comment) }
            }
            Button("Cancel", role: .cancel) {
                commentPendingDeletion = nil
            }
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .task(id: "\(companyID ?? 0):\(itemID):\(realtimeRefreshID)") {
            await loadFile()
        }
        .task(id: "\(companyID ?? 0):\(itemID):\(realtimeRefreshID)") {
            await loadVersions()
        }
        .task(id: "\(companyID ?? 0):\(itemID):\(realtimeRefreshID)") {
            await loadComments()
        }
    }

    private func fileDetails(_ file: PlannerMediaLibraryItem) -> some View {
        FileLibraryPreviewCard(
            kind: FileLibraryPreviewKind.resolve(for: file),
            title: file.title,
            fileName: file.downloadFilename,
            image: previewImage,
            document: documentPreview,
            mediaRequest: mediaPreviewRequest,
            isLoading: isPreviewLoading,
            error: previewError,
            onImageTap: { isFullscreenImagePresented = true }
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private var previewHeader: some View {
        let kind: FileLibraryPreviewKind = file.map { FileLibraryPreviewKind.resolve(for: $0) } ?? FileLibraryPreviewKind.none
        let versionCount = versions.isEmpty ? nil : versions.count
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                previewTitle
                previewButtons(kind: kind, versionCount: versionCount)
            }
            VStack(alignment: .leading, spacing: 8) {
                previewTitle
                previewButtons(kind: kind, versionCount: versionCount)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var previewTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: file?.title ?? String(localized: "File details", locale: locale))
                .font(.headline)
                .lineLimit(1)
            Text("Preview")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func previewButtons(kind: FileLibraryPreviewKind, versionCount: Int?) -> some View {
        HStack(spacing: 8) {
            if kind == .image, previewImage != nil {
                FileLibraryPreviewIconButton(
                    systemName: "arrow.up.left.and.arrow.down.right",
                    label: "Full screen"
                ) {
                    isFullscreenImagePresented = true
                }
            }
            FileLibraryPreviewIconButton(
                systemName: "chevron.left",
                label: "Previous file",
                isEnabled: previousItemID != nil
            ) {
                open(previousItemID)
            }
            FileLibraryPreviewIconButton(
                systemName: "chevron.right",
                label: "Next file",
                isEnabled: nextItemID != nil
            ) {
                open(nextItemID)
            }
            FileLibraryPreviewIconButton(
                systemName: "square.stack.3d.up",
                label: "Versions",
                badge: versionCount
            ) {
                isVersionsPresented = true
            }
            FileLibraryPreviewIconButton(
                systemName: "bubble.left",
                label: "Comments",
                badge: comments.isEmpty ? nil : comments.count
            ) {
                isCommentsPresented = true
            }
            if let file {
                FileLibraryPreviewIconButton(
                    systemName: "pencil",
                    label: "Edit file details",
                    isEnabled: !isSavingDetails && !isDeletingEditedFile
                ) {
                    beginEditing(file)
                }
                .accessibilityIdentifier("fileLibrary.editDetails")
            }
            FileLibraryPreviewIconButton(systemName: "xmark", label: "Close") {
                dismiss()
            }
        }
    }

    private var versionsDrawer: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        isVersionsPresented = false
                        onUploadVersion(itemID)
                    } label: {
                        Label("Upload new version", systemImage: "arrow.up.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)

                    if let downloadError {
                        Text(verbatim: downloadError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    versionsCard
                }
                .padding(16)
            }
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { isVersionsPresented = false }
                }
            }
        }
        .sheet(item: $sharedFile) { sharedFile in
            FileLibraryShareSheet(url: sharedFile.url)
                .presentationDetents([.medium, .large])
        }
        .presentationDetents([.medium, .large])
    }

    private var commentsDrawer: some View {
        NavigationStack {
            ScrollView {
                commentsSection
                    .padding(16)
            }
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { isCommentsPresented = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var versionsCard: some View {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Version history")
                        .font(.headline)
                        .foregroundStyle(PlannerPalette.primary)
                    if isLoadingVersions {
                        ProgressView()
                    } else if let versionsError {
                        Text(verbatim: versionsError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Try again") {
                            Task { await loadVersions() }
                        }
                        .buttonStyle(.bordered)
                    } else if versions.isEmpty {
                        Text("No versions are available.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(versions) { version in
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text("Version \(version.version)")
                                            .font(.body.weight(.semibold))
                                        if version.isLatest {
                                            Text("Latest")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(PlannerPalette.primary)
                                        }
                                    }
                                    Text(verbatim: version.item.downloadFilename)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    if let uploadedBy = version.item.uploadedBy, !uploadedBy.isEmpty {
                                        Text(verbatim: uploadedBy)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if let uploadedAt = PlannerDateFormatting.displayDate(
                                        version.item.uploadedAt,
                                        locale: locale
                                    ) {
                                        Text(verbatim: uploadedAt)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                Button {
                                    Task { await download(version.item) }
                                } label: {
                                    if isDownloading {
                                        ProgressView()
                                    } else {
                                        Label("Download version", systemImage: "arrow.down.to.line")
                                    }
                                }
                                .buttonStyle(.bordered)
                                .disabled(isDownloading)
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlannerPalette.cardFill(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Comments")
                    .font(.headline)
                    .foregroundStyle(PlannerPalette.primary)
                Spacer()
                Text(verbatim: String(comments.count))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlannerPalette.surface(for: colorScheme),
                        in: Capsule()
                    )
            }
            if isLoadingComments {
                ProgressView()
            } else if let commentsError {
                Text(verbatim: commentsError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                Button("Try again") {
                    Task { await loadComments() }
                }
                .buttonStyle(.bordered)
            } else if comments.isEmpty {
                Text("No comments yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(comments) { comment in
                    commentRow(comment)
                }
            }

            TextField("Write a comment…", text: $commentDraft, axis: .vertical)
                .lineLimit(2...5)
                .disabled(isSavingComment)
                .onChange(of: commentDraft) { _, value in
                    if value.unicodeScalars.count > 2000 {
                        commentDraft = String(value.unicodeScalars.prefix(2000))
                    }
                }
            if let commentActionError {
                Text(verbatim: commentActionError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            HStack(spacing: 10) {
                if replyToComment != nil {
                    HStack(spacing: 6) {
                        Text("Replying")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Cancel") {
                            replyToComment = nil
                        }
                        .disabled(isSavingComment)
                    }
                } else {
                    Picker("Visibility", selection: $commentVisibility) {
                        Text("Public").tag("public")
                        Text("Internal").tag("internal")
                    }
                    .pickerStyle(.menu)
                    .disabled(isSavingComment)
                }
                Spacer(minLength: 4)
                Button {
                    Task { await submitComment() }
                } label: {
                    if isSavingComment {
                        ProgressView()
                    } else {
                        Label("Add comment", systemImage: "paperplane.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    isSavingComment
                        || commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

    private func commentRow(_ comment: PlannerMediaLibraryComment) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let displayName = comment.displayName, !displayName.isEmpty {
                    Text(verbatim: displayName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                if let createdAt = commentCreatedAtLabel(comment.createdAt) {
                    Text(verbatim: "· \(createdAt)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if comment.isEdited {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Edited")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Label(
                    LocalizedStringKey(
                        comment.visibility == "internal" ? "Internal" : "Public"
                    ),
                    systemImage: comment.visibility == "internal" ? "lock.fill" : "globe"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    PlannerPalette.surface(for: colorScheme),
                    in: Capsule()
                )
            }

            if editingComment?.id == comment.id {
                TextField("Write a comment…", text: $editCommentDraft, axis: .vertical)
                    .lineLimit(2...5)
                    .disabled(isSavingComment)
                    .onChange(of: editCommentDraft) { _, value in
                        if value.unicodeScalars.count > 2000 {
                            editCommentDraft = String(value.unicodeScalars.prefix(2000))
                        }
                    }
                if comment.parentID == nil {
                    Picker("Visibility", selection: $editCommentVisibility) {
                        Text("Public").tag("public")
                        Text("Internal").tag("internal")
                    }
                    .pickerStyle(.segmented)
                    .disabled(isSavingComment)
                }
                HStack {
                    Button("Save") {
                        Task { await saveCommentEdit(comment) }
                    }
                    .disabled(
                        isSavingComment
                            || editCommentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    Button("Cancel") {
                        editingComment = nil
                    }
                    .disabled(isSavingComment)
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    if let marker = commentMarker(comment) {
                        Text(verbatim: marker)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PlannerPalette.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                PlannerPalette.primary.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }
                    Text(verbatim: comment.body)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 14) {
                    Button {
                        replyToComment = comment
                        commentActionError = nil
                    } label: {
                        Label("Reply", systemImage: "arrowshape.turn.up.left")
                    }
                    .disabled(isSavingComment)
                    if comment.canEdit {
                        Button {
                            editingComment = comment
                            editCommentDraft = comment.body
                            editCommentVisibility = comment.visibility
                            commentActionError = nil
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .disabled(isSavingComment)
                        Button {
                            Task { await toggleCommentCompletion(comment) }
                        } label: {
                            Label(
                                comment.isCompleted ? "Reopen" : "Complete",
                                systemImage: comment.isCompleted
                                    ? "arrow.uturn.backward"
                                    : "checkmark.circle"
                            )
                        }
                        .disabled(isSavingComment)
                    }
                    if comment.canDelete {
                        Button(role: .destructive) {
                            commentPendingDeletion = comment
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .disabled(isSavingComment)
                    }
                }
                .font(.caption2)
                .buttonStyle(.borderless)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    comment.parentID == nil
                        ? PlannerPalette.outline(for: colorScheme)
                        : PlannerPalette.primary.opacity(0.6),
                    lineWidth: 1
                )
        }
        .padding(.leading, comment.parentID == nil ? 0 : 14)
    }

    private func commentCreatedAtLabel(_ value: String?) -> String? {
        guard let value else { return nil }
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = isoFormatter.date(from: value)
                ?? ISO8601DateFormatter().date(from: value) else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func commentMarker(_ comment: PlannerMediaLibraryComment) -> String? {
        if let timeSeconds = comment.timeSeconds,
           timeSeconds.isFinite,
           timeSeconds >= 0,
           timeSeconds < Double(Int.max) {
            let seconds = Int(timeSeconds)
            return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
        }
        return comment.pageNumber.map { "#\($0)" }
    }

    @MainActor
    private func loadComments() async {
        guard let companyID else {
            commentsError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            isLoadingComments = false
            return
        }
        isLoadingComments = true
        commentsError = nil
        defer { isLoadingComments = false }
        do {
            let loadedComments = try await api.getMediaLibraryComments(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
            guard !Task.isCancelled else { return }
            comments = loadedComments
        } catch is CancellationError {
            return
        } catch {
            commentsError = error.localizedDescription
        }
    }

    @MainActor
    private func submitComment() async {
        guard let companyID else {
            commentActionError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        let body = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !isSavingComment else { return }
        isSavingComment = true
        commentActionError = nil
        defer { isSavingComment = false }
        do {
            _ = try await api.createMediaLibraryComment(
                session: session,
                companyID: companyID,
                itemID: itemID,
                body: body,
                visibility: replyToComment?.visibility ?? commentVisibility,
                parentID: replyToComment?.id
            )
            commentDraft = ""
            replyToComment = nil
            onUpdated()
            await loadComments()
        } catch is CancellationError {
            return
        } catch {
            commentActionError = error.localizedDescription
        }
    }

    @MainActor
    private func saveCommentEdit(_ comment: PlannerMediaLibraryComment) async {
        guard let companyID else { return }
        let body = editCommentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !isSavingComment else { return }
        isSavingComment = true
        commentActionError = nil
        defer { isSavingComment = false }
        do {
            _ = try await api.updateMediaLibraryComment(
                session: session,
                companyID: companyID,
                itemID: itemID,
                commentID: comment.id,
                body: body,
                visibility: comment.parentID == nil ? editCommentVisibility : nil
            )
            editingComment = nil
            onUpdated()
            await loadComments()
        } catch is CancellationError {
            return
        } catch {
            commentActionError = error.localizedDescription
        }
    }

    @MainActor
    private func toggleCommentCompletion(_ comment: PlannerMediaLibraryComment) async {
        guard let companyID, !isSavingComment else { return }
        isSavingComment = true
        commentActionError = nil
        defer { isSavingComment = false }
        do {
            _ = try await api.updateMediaLibraryComment(
                session: session,
                companyID: companyID,
                itemID: itemID,
                commentID: comment.id,
                isCompleted: !comment.isCompleted
            )
            onUpdated()
            await loadComments()
        } catch is CancellationError {
            return
        } catch {
            commentActionError = error.localizedDescription
        }
    }

    @MainActor
    private func deleteComment(_ comment: PlannerMediaLibraryComment) async {
        guard let companyID else { return }
        isSavingComment = true
        commentActionError = nil
        defer { isSavingComment = false }
        do {
            try await api.deleteMediaLibraryComment(
                session: session,
                companyID: companyID,
                itemID: itemID,
                commentID: comment.id
            )
            onUpdated()
            await loadComments()
        } catch is CancellationError {
            return
        } catch {
            commentActionError = error.localizedDescription
        }
    }

    private func beginEditing(_ file: PlannerMediaLibraryItem) {
        editDraft = PlannerMediaLibraryEditData(file: file)
        editError = nil
        isEditPresented = true
    }

    @MainActor
    private func saveDetails() async {
        guard let companyID, let file else {
            editError = String(
                localized: "The file details could not be saved.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isSavingDetails = true
        editError = nil
        defer { isSavingDetails = false }
        do {
            let updatedFile = try await api.updateMediaLibraryDetails(
                session: session,
                companyID: companyID,
                itemID: itemID,
                edit: editDraft
            )
            guard !Task.isCancelled else { return }
            self.file = updatedFile
            isEditPresented = false
            onUpdated()
        } catch is CancellationError {
            return
        } catch {
            editError = error.localizedDescription
        }
    }

    @MainActor
    private func deleteEditedFile() async {
        guard let companyID else {
            editError = String(
                localized: "The file could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isDeletingEditedFile = true
        editError = nil
        defer { isDeletingEditedFile = false }
        do {
            try await api.deleteMediaLibraryItemsBulk(
                session: session,
                companyID: companyID,
                itemIDs: [itemID]
            )
            guard !Task.isCancelled else { return }
            isEditPresented = false
            onUpdated()
            dismiss()
        } catch is CancellationError {
            return
        } catch {
            editError = error.localizedDescription
        }
    }

    @MainActor
    private func loadFile() async {
        guard let companyID else {
            errorMessage = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            isLoading = false
            return
        }
        isLoading = true
        errorMessage = nil
        previewError = nil
        previewImage = nil
        documentPreview = nil
        mediaPreviewRequest = nil
        do {
            let loadedFile = try await api.getMediaLibraryDetails(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
            guard !Task.isCancelled else { return }
            file = loadedFile
            isLoading = false

            switch FileLibraryPreviewKind.resolve(for: loadedFile) {
            case .none:
                return
            case .media:
                let previewSources = (
                    loadedFile.mediaType?.lowercased() == "video"
                        || loadedFile.mimeType?.lowercased().hasPrefix("video/") == true
                ) ? loadedFile.previewSources : []
                mediaPreviewRequest = try api.mediaLibraryPreviewRequest(
                    session: session,
                    companyID: companyID,
                    itemID: itemID,
                    previewSources: previewSources
                )
                return
            case .image, .document:
                break
            }

            isPreviewLoading = true
            defer { isPreviewLoading = false }
            do {
                if FileLibraryPreviewKind.resolve(for: loadedFile) == .document {
                    let document = try await api.getMediaLibraryDocumentPreview(
                        session: session,
                        companyID: companyID,
                        itemID: itemID
                    )
                    guard !Task.isCancelled else { return }
                    documentPreview = document
                    return
                }
                let data = try await api.getMediaLibraryPreview(
                    session: session,
                    companyID: companyID,
                    itemID: itemID
                )
                guard !Task.isCancelled else { return }
                guard let image = UIImage(data: data) else {
                    previewError = String(
                        localized: "The image preview could not be decoded.",
                        locale: PlannerApplicationLanguage.currentLocale
                    )
                    return
                }
                previewImage = image
            } catch is CancellationError {
                return
            } catch {
                previewError = error.localizedDescription
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    private func loadVersions() async {
        guard let companyID else {
            versionsError = String(
                localized: "Version history could not be loaded.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            isLoadingVersions = false
            return
        }
        isLoadingVersions = true
        versionsError = nil
        versions = []
        defer { isLoadingVersions = false }
        do {
            let loadedVersions = try await api.getMediaLibraryVersions(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
            guard !Task.isCancelled else { return }
            versions = loadedVersions
        } catch is CancellationError {
            return
        } catch {
            versionsError = error.localizedDescription
        }
    }

    @MainActor
    private func download(_ file: PlannerMediaLibraryItem) async {
        guard let companyID else {
            downloadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isDownloading = true
        downloadError = nil
        defer { isDownloading = false }
        do {
            let url = try await api.downloadMediaLibraryFile(
                session: session,
                companyID: companyID,
                itemID: file.id,
                filename: file.downloadFilename
            )
            guard !Task.isCancelled else { return }
            sharedFile = SharedFile(url: url)
        } catch is CancellationError {
            return
        } catch {
            downloadError = error.localizedDescription
        }
    }
}

private struct FileLibraryEditOption: Identifiable {
    let value: String
    let label: LocalizedStringKey

    var id: String { value }
}

private struct FileLibrarySpotDeliControls: View {
    @Binding var broadcasters: [String]
    @Binding var exchange: Bool
    @Binding var tagOn: Bool
    let isDisabled: Bool

    private let broadcasterOptions = ["Ster", "Ad Alliance", "Talpa"]

    private var broadcasterSummary: String {
        broadcasters.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Only used in SpotDeli.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    broadcasterSelector
                    toggleControl("Exchange", isOn: $exchange)
                    toggleControl("Tag-on", isOn: $tagOn)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    broadcasterSelector
                    HStack(spacing: 12) {
                        toggleControl("Exchange", isOn: $exchange)
                        toggleControl("Tag-on", isOn: $tagOn)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(uiColor: .separator), lineWidth: 1)
        }
    }

    private var broadcasterSelector: some View {
        HStack(spacing: 8) {
            Text("Broadcasters")
                .font(.body.weight(.semibold))
            Menu {
                ForEach(broadcasterOptions, id: \.self) { broadcaster in
                    Toggle(
                        broadcaster,
                        isOn: Binding(
                            get: { broadcasters.contains(broadcaster) },
                            set: { isSelected in
                                if isSelected && !broadcasters.contains(broadcaster) {
                                    broadcasters.append(broadcaster)
                                } else if !isSelected {
                                    broadcasters.removeAll { $0 == broadcaster }
                                }
                            }
                        )
                    )
                }
            } label: {
                HStack(spacing: 8) {
                    Text(broadcasterSummary.isEmpty ? "Not set" : broadcasterSummary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(width: 220, height: 40)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(uiColor: .separator), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func toggleControl(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 4) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(Text(label))
                .disabled(isDisabled)
            Text(label)
                .fixedSize()
        }
    }
}

private struct FileLibraryEditDetailsSheet: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let file: PlannerMediaLibraryItem
    @Binding var draft: PlannerMediaLibraryEditData
    @Binding var error: String?
    @Binding var isSaving: Bool
    @Binding var isDeleting: Bool
    let onSave: () async -> Void
    let onDelete: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var activeTab = 0
    @State private var relationTab = 0
    @State private var projectSearch = ""
    @State private var relationSearch = ""
    @State private var tagInput = ""
    @State private var advertiserOptions: [String] = []
    @State private var isLoadingAdvertisers = false
    @State private var advertiserLookupError: String?
    @State private var projects: [PlannerProject] = []
    @State private var relations: [PlannerMediaLibraryRelation] = []
    @State private var selectorError: String?
    @State private var pendingProjectDetails: PlannerProjectDetails?
    @State private var showProjectCopyConfirmation = false
    @State private var showDeleteConfirmation = false
    @FocusState private var isAdvertiserFocused: Bool

    private let categories: [FileLibraryEditOption] = [
        .init(value: "video_masters", label: "Video masters"),
        .init(value: "video", label: "Videos"),
        .init(value: "image", label: "Images"),
        .init(value: "audio", label: "Audio"),
        .init(value: "document", label: "Documents"),
        .init(value: "archive", label: "Archives"),
        .init(value: "wip", label: "WIP"),
        .init(value: "offline_edit", label: "Offline edit"),
        .init(value: "artwork", label: "Artwork"),
        .init(value: "print", label: "Print"),
        .init(value: "purchase_order", label: "Purchase order (PO)"),
        .init(value: "other", label: "Other")
    ]

    private let contents: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "generic", label: "Generic"),
        .init(value: "master", label: "Master"),
        .init(value: "olv", label: "OLV (online version)"),
        .init(value: "tvc", label: "TVC Content (TV commercial)")
    ]

    private let statuses: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "waiting_for_approval", label: "Waiting for approval"),
        .init(value: "rejected", label: "Rejected"),
        .init(value: "approved", label: "Approved")
    ]

    private var relationName: String {
        switch relationTab {
        case 0: draft.accountName
        case 1: draft.agencyName
        default: draft.productionCompanyName
        }
    }

    private var contentOptions: [FileLibraryEditOption] {
        guard !draft.content.isEmpty, !contents.contains(where: { $0.value == draft.content }) else {
            return contents
        }
        return contents + [FileLibraryEditOption(
            value: draft.content,
            label: LocalizedStringKey(draft.content)
        )]
    }

    private var statusOptions: [FileLibraryEditOption] {
        guard !draft.status.isEmpty, !statuses.contains(where: { $0.value == draft.status }) else {
            return statuses
        }
        return statuses + [FileLibraryEditOption(
            value: draft.status,
            label: LocalizedStringKey(draft.status)
        )]
    }

    var body: some View {
        Form {
            Picker("Editor tab", selection: $activeTab) {
                Text("Details").tag(0)
                Text("File information").tag(1)
                Text("Derivatives").tag(2)
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            if activeTab == 0 {
                detailsForm
            } else if activeTab == 1 {
                Section("File information") {
                    if file.fileInformation.isEmpty {
                        Text("No file information is available.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(file.fileInformation) { row in
                            if row.isSection {
                                Text(row.label)
                                    .font(.headline)
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.leading, CGFloat(row.depth) * 12)
                            } else {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.label)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(row.value)
                                        .font(.body)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.leading, CGFloat(row.depth) * 12)
                            }
                        }
                    }
                }
            } else {
                Section("Derivatives") {
                    if file.derivatives.isEmpty {
                        Text("No generated derivatives are available for this file yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(file.derivatives) { derivative in
                            VStack(alignment: .leading, spacing: 6) {
                                LabeledContent("Method", value: derivative.method)
                                if let type = derivative.type {
                                    LabeledContent("Type", value: type)
                                }
                                if let params = derivative.params {
                                    LabeledContent("Parameters", value: params)
                                }
                                if derivative.width != nil || derivative.height != nil {
                                    LabeledContent(
                                        "Dimensions",
                                        value: "\(derivative.width.map(String.init) ?? "—") × \(derivative.height.map(String.init) ?? "—")"
                                    )
                                }
                                if let size = derivative.sizeHuman {
                                    LabeledContent("Size", value: size)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }

            if let selectorError {
                Section {
                    Text(verbatim: selectorError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            if let error {
                Section {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Edit media details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .disabled(isSaving || isDeleting)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    commitPendingTags()
                    Task { await onSave() }
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Save")
                    }
                }
                .disabled(isSaving || isDeleting || draft.filename.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty)
                .accessibilityIdentifier("fileLibrary.saveDetails")
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Delete", role: .destructive) {
                    showDeleteConfirmation = true
                }
                .disabled(isSaving || isDeleting)
            }
        }
        .confirmationDialog(
            "Use project details?",
            isPresented: $showProjectCopyConfirmation,
            titleVisibility: .visible
        ) {
            Button("Use project details") {
                guard let project = pendingProjectDetails else { return }
                copyProjectDetails(project)
                pendingProjectDetails = nil
            }
            Button("Keep current details", role: .cancel) {
                pendingProjectDetails = nil
            }
        } message: {
            Text("Changing the project number can also update the account, agency, production company, product, and title. Continue?")
        }
        .confirmationDialog(
            "Delete this file?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move to Recently Deleted", role: .destructive) {
                Task { await onDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can restore this file later.")
        }
        .task(id: "\(companyID ?? 0):\(projectSearch)") {
            await searchProjects()
        }
        .task(id: "\(companyID ?? 0):\(draft.advertiser)") {
            await searchAdvertisers()
        }
        .task(id: "\(companyID ?? 0):\(relationTab):\(relationSearch)") {
            await searchRelations()
        }
    }

    @ViewBuilder
    private var detailsForm: some View {
        Section {
            Text("Add a filename, description, project relations, product, and title without changing the original file.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField("Filename", text: $draft.filename)
                .textInputAutocapitalization(.sentences)
                .onChange(of: draft.filename) { _, value in
                    draft.filename = clampedTo120(value)
                }
            TextField("Search projects", text: $projectSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            ForEach(projects) { project in
                Button {
                    Task { await selectProject(project) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Project \(project.projectNumber)")
                            .font(.body.weight(.medium))
                        Text([project.product, project.title]
                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(isSaving || isDeleting)
            }
            TextField(
                "Project number",
                text: Binding(
                    get: { draft.projectNumber },
                    set: { value in
                        draft.projectNumber = String(value.filter(\.isNumber).prefix(20))
                        draft.projectID = nil
                    }
                )
            )
            .keyboardType(.numberPad)
            if draft.projectID != nil || !draft.projectNumber.isEmpty {
                Button("Clear project", role: .destructive) {
                    draft.projectID = nil
                    draft.projectNumber = ""
                }
            }
        } header: {
            Text("Project")
        }

        Section("Project relations") {
            Picker("Relation type", selection: $relationTab) {
                Text("Account").tag(0)
                Text("Agency").tag(1)
                Text("Production Company").tag(2)
            }
            .pickerStyle(.segmented)
            TextField("Search relations", text: $relationSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(draft.projectID == nil && draft.projectNumber.isEmpty)
            if !relationName.isEmpty {
                LabeledContent("Selected", value: relationName)
                Button("Clear relation", role: .destructive) {
                    setRelation(nil)
                }
            }
            ForEach(relations) { relation in
                Button {
                    setRelation(relation)
                    relationSearch = ""
                } label: {
                    Text(verbatim: relation.name)
                }
                .disabled(isSaving || isDeleting || (draft.projectID == nil && draft.projectNumber.isEmpty))
            }
        }

        Section("Editorial details") {
            TextField("Product", text: $draft.product)
                .onChange(of: draft.product) { _, value in
                    if value.count > 100 { draft.product = String(value.prefix(100)) }
                }
            TextField("Title", text: $draft.title)
                .onChange(of: draft.title) { _, value in
                    if value.count > 100 { draft.title = String(value.prefix(100)) }
                }
            TextField("Description", text: $draft.description, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: draft.description) { _, value in
                    if value.count > 1000 { draft.description = String(value.prefix(1000)) }
                }
            TextField("Advertiser", text: $draft.advertiser)
                .focused($isAdvertiserFocused)
                .onChange(of: draft.advertiser) { _, value in
                    if value.count > 40 { draft.advertiser = String(value.prefix(40)) }
                }
            if isAdvertiserFocused {
                if isLoadingAdvertisers {
                    ProgressView("Loading advertisers...")
                }
                if let advertiserLookupError {
                    Text(verbatim: advertiserLookupError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                ForEach(advertiserOptions, id: \.self) { advertiser in
                    Button {
                        draft.advertiser = advertiser
                        isAdvertiserFocused = false
                    } label: {
                        Text(verbatim: advertiser)
                    }
                    .disabled(isSaving || isDeleting)
                }
                let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty && !advertiserOptions.contains(where: {
                    $0.caseInsensitiveCompare(query) == .orderedSame
                }) {
                    Button {
                        draft.advertiser = query
                        isAdvertiserFocused = false
                    } label: {
                        Label("Create \"\(query)\"", systemImage: "plus")
                    }
                    .disabled(isSaving || isDeleting)
                }
            }
            Picker("Category", selection: $draft.displayCategory) {
                Text("Not set").tag("")
                ForEach(categories) { category in
                    Text(category.label).tag(category.value)
                }
            }
            Picker("Content", selection: $draft.content) {
                ForEach(contentOptions) { content in
                    Text(content.label).tag(content.value)
                }
            }
            .onChange(of: draft.content) { _, value in
                if value.isEmpty {
                    draft.status = ""
                    draft.comment = ""
                }
            }
        }

        if !draft.content.isEmpty {
            Section("Approval") {
                Picker("Status", selection: $draft.status) {
                    ForEach(statusOptions) { status in
                        Text(status.label).tag(status.value)
                    }
                }
                TextField("Approved By", text: $draft.approvedBy)
                    .onChange(of: draft.approvedBy) { _, value in
                        draft.approvedBy = clampedTo120(value)
                    }
                FileLibrarySpotDeliControls(
                    broadcasters: $draft.broadcasters,
                    exchange: $draft.exchange,
                    tagOn: $draft.tagOn,
                    isDisabled: isSaving || isDeleting
                )
                TextField("Comment", text: $draft.comment)
                    .onChange(of: draft.comment) { _, value in
                        if value.count > 40 { draft.comment = String(value.prefix(40)) }
                    }
            }
        }

        Section("Tags") {
            FileLibraryTagInput(tags: $draft.tags, input: $tagInput)
        }
    }

    private func commitPendingTags() {
        draft.tags = normalizedFileLibraryTags(
            draft.tags + tagInput.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        tagInput = ""
    }

    private func searchProjects() async {
        guard let companyID else {
            projects = []
            return
        }
        let query = projectSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            projects = try await api.getProjects(
                session: session,
                companyID: companyID,
                search: query,
                page: 1
            ).data
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func searchAdvertisers() async {
        guard let companyID else {
            advertiserOptions = []
            return
        }
        let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoadingAdvertisers = true
        defer { isLoadingAdvertisers = false }
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            advertiserOptions = try await api.getAdvertiserSuggestions(
                session: session,
                companyID: companyID,
                search: query
            )
            advertiserLookupError = nil
        } catch is CancellationError {
            return
        } catch {
            advertiserLookupError = error.localizedDescription
        }
    }

    private func searchRelations() async {
        guard let companyID else {
            relations = []
            return
        }
        let query = relationSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            let results = try await api.getMediaLibraryRelations(
                session: session,
                companyID: companyID,
                search: query
            )
            guard !Task.isCancelled else { return }
            relations = results
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func selectProject(_ project: PlannerProject) async {
        guard let companyID else { return }
        do {
            let details = try await api.getProjectDetails(
                session: session,
                companyID: companyID,
                projectID: project.id
            )
            draft.projectID = details.id
            draft.projectNumber = String(details.projectNumber)
            pendingProjectDetails = details
            showProjectCopyConfirmation = true
            projectSearch = ""
            projects = []
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func copyProjectDetails(_ project: PlannerProjectDetails) {
        draft.title = project.title ?? ""
        draft.product = project.product ?? ""
        draft.accountID = project.accountID
        draft.accountName = project.account?.name ?? ""
        draft.agencyID = project.agencyID
        draft.agencyName = project.agency?.name ?? ""
        draft.productionCompanyID = project.productionCompanyID
        draft.productionCompanyName = project.productionCompany?.name ?? ""
        draft.description = project.description ?? ""
        draft.advertiser = project.advertiser ?? ""
    }

    private func setRelation(_ relation: PlannerMediaLibraryRelation?) {
        switch relationTab {
        case 0:
            draft.accountID = relation?.id
            draft.accountName = relation?.name ?? ""
        case 1:
            draft.agencyID = relation?.id
            draft.agencyName = relation?.name ?? ""
        default:
            draft.productionCompanyID = relation?.id
            draft.productionCompanyName = relation?.name ?? ""
        }
    }
}

private func normalizedFileLibraryTags(_ tags: [String]) -> [String] {
    var seen = Set<String>()
    return tags.compactMap { tag in
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
        return trimmed
    }
}

private struct FileLibraryTagInput: View {
    @Binding var tags: [String]
    @Binding var input: String
    @FocusState private var isFocused: Bool

    var body: some View {
        FileLibraryTagFlowLayout {
            ForEach(Array(tags.enumerated()), id: \.offset) { index, tag in
                HStack(spacing: 5) {
                    Text(tag)
                        .lineLimit(1)
                    Button {
                        tags.remove(at: index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove tag")
                }
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.secondary.opacity(0.14), in: Capsule())
            }

            TextField("For example: promo, homepage, client review", text: $input)
                .textFieldStyle(.plain)
                .frame(minWidth: 140, idealWidth: 180, maxWidth: 240, alignment: .leading)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(commitInput)
                .onChange(of: input) { _, value in
                    guard value.contains(",") else { return }
                    let parts = value.split(separator: ",", omittingEmptySubsequences: false)
                    tags = normalizedFileLibraryTags(tags + parts.dropLast().map(String.init))
                    input = parts.last.map(String.init) ?? ""
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused { commitInput() }
                }
        }
        .padding(8)
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(.quaternary, lineWidth: 1)
        }
    }

    private func commitInput() {
        tags = normalizedFileLibraryTags(
            tags + input.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        input = ""
    }
}

private struct FileLibraryTagFlowLayout: Layout {
    private let horizontalSpacing: CGFloat = 8
    private let verticalSpacing: CGFloat = 8

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        layout(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layout(subviews, width: bounds.width)
        for (subview, origin) in zip(subviews, result.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }

    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            contentWidth = max(contentWidth, x - horizontalSpacing)
        }

        return (
            CGSize(width: min(contentWidth, width), height: subviews.isEmpty ? 0 : y + rowHeight),
            origins
        )
    }
}

private struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct FileLibraryShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
