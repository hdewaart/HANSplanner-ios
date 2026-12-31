import SwiftUI
import UIKit
import UniformTypeIdentifiers

private struct AddToShareLinksIcon: View {
    var body: some View {
        Image(systemName: "arrow.up.right.square")
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "plus")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.primary)
                    .frame(width: 13, height: 13)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(Circle().strokeBorder(Color(uiColor: .separator), lineWidth: 0.75))
                    .offset(x: 3, y: 3)
            }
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
    @State private var uploadFileIndex = 0
    @State private var uploadFileCount = 0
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

    private var selectedFolderCount: Int {
        let visibleSelectedFolderIDs = Set(selectedFolders.map(\.id))
        return selectedFolders.count + selectedEmptyFolderIDs.subtracting(visibleSelectedFolderIDs).count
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
    @State private var shareLinkPickerFolderIDs: [Int] = []
    @State private var shareLinkPickerInitialTitle = ""
    @State private var createShareLinkImmediately = false
    @State private var isShareLinksPickerPresented = false
    @State private var isShareLinksBrowserPresented = false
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
                                    Button("Share Links", systemImage: "link") {
                                        isShareLinksBrowserPresented = true
                                    }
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
            fileIndex: uploadFileIndex,
            fileCount: uploadFileCount,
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
                        folderIDs: shareLinkPickerFolderIDs,
                        initialTitle: shareLinkPickerInitialTitle,
                        createImmediately: createShareLinkImmediately,
                        onAdded: {
                            page = 1
                            refreshID += 1
                        }
                    )
                }
                .sheet(isPresented: $isShareLinksBrowserPresented) {
                    FileLibraryShareLinksView(
                        api: api,
                        session: session,
                        companyID: companyID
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
            .safeAreaInset(edge: .top, spacing: 8) {
                if isUploadProgressPresented {
                    uploadProgressCard
                        .padding(.horizontal, 16)
                }
            }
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
        let selectedFilesForComparison = selectedItemIDs.sorted().compactMap { selectedID in
            files.first { $0.id == selectedID }
        }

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
                    FileLibraryFolderCardTitle(name: folder.name)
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
            FileLibraryCardMetadataRow(text: countText) {
                Menu {
                    Button {} label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(
                                selectedFolderCount > 1
                                    ? String.localizedStringWithFormat(
                                        String(
                                            localized: "%d folders selected",
                                            locale: PlannerApplicationLanguage.currentLocale
                                        ),
                                        selectedFolderCount
                                    )
                                    : String(
                                        localized: "1 selection",
                                        locale: PlannerApplicationLanguage.currentLocale
                                    )
                            )
                            .foregroundStyle(PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme))
                            if selectedFolderCount > 1 {
                                Text(folder.name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .disabled(true)
                    Divider()
                    Button("E-Mail / Share", systemImage: "envelope") {
                        Task { await downloadFolder(folder) }
                    }
                    Button {
                        shareLinkPickerFiles = []
                        shareLinkPickerFolderIDs = [folder.id]
                        shareLinkPickerInitialTitle = folder.name
                        createShareLinkImmediately = true
                        isShareLinksPickerPresented = true
                    } label: {
                        Label("Create Share Link", systemImage: "arrow.up.right.square")
                    }
                    Button {
                        shareLinkPickerFiles = []
                        shareLinkPickerFolderIDs = [folder.id]
                        shareLinkPickerInitialTitle = folder.name
                        createShareLinkImmediately = false
                        isShareLinksPickerPresented = true
                    } label: {
                        Label("Add to Share Links", icon: { AddToShareLinksIcon() })
                            .imageScale(.large)
                    }
                    Divider()
                    if selectedFilesForComparison.count > 1 {
                        Button("Compare Assets", systemImage: "rectangle.split.2x1") {
                            comparisonFiles = selectedFilesForComparison
                        }
                    }
                    Button("Copy Asset URL", systemImage: "link") {
                        copyFolderAssetURL(folder)
                    }
                    Divider()
                    Button("Rename folder", systemImage: "pencil") {
                        folderRenameName = folder.name
                        folderRenameError = nil
                        renamingFolder = folder
                    }
                    Button("Download", systemImage: "square.and.arrow.down") {
                        Task { await downloadFolder(folder) }
                    }
                    Button("Duplicate", systemImage: "doc.on.doc") {
                        Task { await duplicateFolder(folder) }
                    }
                    Button("Copy to…", systemImage: "doc.on.doc") {
                        transferRequest = FileLibraryTransferRequest(
                            name: folder.name,
                            subject: .folder(folder.id),
                            isCopy: true
                        )
                    }
                    Button("Move to…", systemImage: "arrow.right.doc.on.clipboard") {
                        transferRequest = FileLibraryTransferRequest(
                            name: folder.name,
                            subject: .folder(folder.id),
                            isCopy: false
                        )
                    }
                    Divider()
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
                .controlSize(.mini)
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
        .fileLibraryFolderCardSurface(
            isSelected: isSelected,
            isPartiallySelected: isPartiallySelected
        )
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
                    FileLibraryItemCardTitle(
                        title: file.title,
                        processingLabel: file.processingLabel,
                        processingStatus: file.processingStatus,
                        accessibilityIdentifier: "fileLibrary.fileTitle"
                    )
                    FileLibraryCardMetadataRow(text: metadata) {
                        EmptyView()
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
            Button {} label: {
                Text(
                    itemIDs.count == 1
                        ? String(localized: "1 selection", locale: PlannerApplicationLanguage.currentLocale)
                        : String(
                            format: String(localized: "%d selections", locale: PlannerApplicationLanguage.currentLocale),
                            itemIDs.count
                        )
                )
                .foregroundStyle(PlannerPalette.mediaLibrarySelectionAccent(for: colorScheme))
            }
            .disabled(true)
            Button("E-Mail / Share", systemImage: "envelope") {
                Task { await shareFilesFromCard(menuFiles) }
            }
            Button {
                shareLinkPickerFiles = menuFiles
                shareLinkPickerFolderIDs = []
                shareLinkPickerInitialTitle = menuFiles.count == 1
                    ? (menuFiles.first?.title ?? "")
                    : ""
                createShareLinkImmediately = true
                isShareLinksPickerPresented = true
            } label: {
                Label("Create Share Link", systemImage: "arrow.up.right.square")
            }
            Button {
                shareLinkPickerFiles = menuFiles
                shareLinkPickerFolderIDs = []
                shareLinkPickerInitialTitle = menuFiles.count == 1
                    ? (menuFiles.first?.title ?? "")
                    : ""
                createShareLinkImmediately = false
                isShareLinksPickerPresented = true
            } label: {
                Label("Add to Share Links", icon: { AddToShareLinksIcon() })
                    .imageScale(.large)
            }
            if selectedItemIDs.contains(file.id) && selectedItemIDs.count > 1 {
                Divider()
                Button("Compare Assets", systemImage: "rectangle.split.2x1") {
                    comparisonFiles = menuFiles
                }
                Divider()
            } else {
                Divider()
            }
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
        .controlSize(.mini)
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

    @ViewBuilder
    private func fileRowContainer<Label: View, Footer: View>(
        _ file: PlannerMediaLibraryItem,
        @ViewBuilder label: () -> Label,
        @ViewBuilder footer: () -> Footer
    ) -> some View {
        let isSelected = selectedItemIDs.contains(file.id)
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
        .fileLibraryItemCardSurface(isSelected: isSelected)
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
    private func duplicateFolder(_ folder: PlannerMediaLibraryFolder) async {
        guard let companyID else {
            folderExportToast = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        do {
            try await api.copyMediaLibraryFolder(
                session: session,
                companyID: companyID,
                folderID: folder.id,
                destinationFolderID: folder.parentID,
                copyComments: false
            )
            page = 1
            refreshID += 1
            folderExportToast = String(
                localized: "The duplicate has been queued.",
                locale: PlannerApplicationLanguage.currentLocale
            )
        } catch is CancellationError {
            return
        } catch {
            folderExportToast = error.localizedDescription
        }
    }

    private func folderAssetURL(_ folder: PlannerMediaLibraryFolder) -> URL? {
        guard var components = URLComponents(
            url: api.baseURL.appendingPathComponent("media-library"),
            resolvingAgainstBaseURL: false
        ) else { return nil }
        components.queryItems = [URLQueryItem(name: "folder_id", value: String(folder.id))]
        return components.url
    }

    private func copyFolderAssetURL(_ folder: PlannerMediaLibraryFolder) {
        guard let url = folderAssetURL(folder) else {
            folderExportToast = String(
                localized: "Could not copy the link.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        UIPasteboard.general.url = url
        folderExportToast = String(
            localized: "Link copied.",
            locale: PlannerApplicationLanguage.currentLocale
        )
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
        uploadFileIndex = 0
        uploadFileCount = 0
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
            uploadFileCount = files.count

            for (fileIndex, file) in files.enumerated() {
                if uploadCancellationRequested {
                    throw FileLibraryUploadError.cancelled
                }
                uploadFileIndex = fileIndex + 1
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
