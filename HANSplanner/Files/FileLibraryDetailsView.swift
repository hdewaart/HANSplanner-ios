import Combine
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

struct FileLibraryDetailsView: View {
    private enum CommentSortOrder: String, CaseIterable {
        case timecode
        case oldest
        case newest
        case commenter
        case completed

        var title: LocalizedStringKey {
            switch self {
            case .timecode: "Timecode (Default)"
            case .oldest: "Oldest"
            case .newest: "Newest"
            case .commenter: "Commenter"
            case .completed: "Completed"
            }
        }
    }

    private enum DetailsPage: String {
        case versions
        case comments

        var title: LocalizedStringKey {
            switch self {
            case .versions: "Versions"
            case .comments: "Comments"
            }
        }

        var titleAccessibilityIdentifier: String {
            switch self {
            case .versions: "fileLibrary.versions.title"
            case .comments: "fileLibrary.comments.title"
            }
        }

        var closeAccessibilityIdentifier: String {
            switch self {
            case .versions: "fileLibrary.versions.close"
            case .comments: "fileLibrary.comments.close"
            }
        }
    }

    private struct FileLibraryVersionThumbnail: View {
        let item: PlannerMediaLibraryItem
        let api: PlannerAPI
        let session: PlannerSession
        let companyID: Int?

        @State private var image: UIImage?
        @State private var isLoading = true

        private var placeholderSymbol: String {
            switch FileLibraryPreviewKind.resolve(for: item) {
            case .image: "photo"
            case .media: "play.rectangle"
            case .document: "doc.text"
            case .none: "doc"
            }
        }

        var body: some View {
            ZStack(alignment: .bottomTrailing) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel(Text(verbatim: item.downloadFilename))
                } else {
                    Rectangle()
                        .fill(FileLibraryPreviewCard.stageFill)
                    if isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Rectangle()
                            .fill(FileLibraryPreviewCard.stageFill)
                        if isLoading {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: placeholderSymbol)
                                .font(.system(size: 28))
                                .foregroundStyle(.white.opacity(0.75))
                                .accessibilityLabel("Thumbnail unavailable")
                        }
                    }
                }
            }
            .frame(
                width: image.map { 80 * $0.size.width / max($0.size.height, 1) } ?? 60,
                height: 80
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .task(id: "\(companyID ?? 0):\(item.id)") {
                await loadThumbnail()
            }
        }

        @MainActor
        private func loadThumbnail() async {
            image = nil
            guard let companyID else {
                isLoading = false
                return
            }
            isLoading = true
            defer { isLoading = false }
            do {
                let data = try await api.getMediaLibraryThumbnail(
                    session: session,
                    companyID: companyID,
                    itemID: item.id
                )
                guard !Task.isCancelled else { return }
                image = UIImage(data: data)
            } catch is CancellationError {
                return
            } catch {
                image = nil
            }
        }
    }

    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let initialItemID: Int
    let startInEditMode: Bool
    let siblingItemIDs: [Int]
    let canLoadMoreFiles: Bool
    let onLoadNextSibling: (Int) async -> (itemID: Int?, error: String?)
    let versionItemChangeRevision: Int
    let versionItemChanges: [PlannerMediaLibraryItemsChange]
    let onVersionItemChangesProcessed: (Int) -> Void
    let commentsRefreshID: Int
    let commentsRefreshItemIDs: Set<Int>
    let onUpdated: () -> Void
    let onHeaderTitleChanged: (LocalizedStringKey?, Int?) -> Void
    let onUploadVersion: (Int) -> Void
    let uploadProgress: Double
    let uploadFileName: String
    let uploadError: String?
    let isUploadProgressPresented: Bool
    let isUploading: Bool
    let isSavingUpload: Bool
    let isCancelingUpload: Bool
    let onUploadProgressAction: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var currentItemID: Int?
    @State private var hasAppliedInitialEditMode = false
    @State private var shouldReturnToFileLibraryAfterEditing = false
    @State private var isLoadingNextSibling = false
    @State private var nextNavigationError: String?
    @State private var activeDetailsPage: DetailsPage?
    @State private var isEditDetailsPresented = false
    @State private var isFullscreenImagePresented = false
    @State private var isComparePresented = false
    @State private var file: PlannerMediaLibraryItem?
    @State private var previewImage: UIImage?
    @State private var isLoading = true
    @State private var documentPreview: PlannerMediaLibraryDocumentPreview?
    @State private var mediaPreviewRequest: PlannerMediaLibraryPreviewRequest?
    @State private var versions: [PlannerMediaLibraryVersion] = []
    @State private var versionCardRefreshRevisions: [Int: Int] = [:]
    @State private var handledVersionItemChangeKey: String?
    @State private var isLoadingVersions = true
    @State private var versionsError: String?
    @State private var versionActionError: String?
    @State private var settingActiveVersionID: Int?
    @State private var versionPendingDeletion: PlannerMediaLibraryVersion?
    @State private var deletingVersionID: Int?
    @State private var isPreviewLoading = false
    @State private var isDownloading = false
    @State private var errorMessage: String?
    @State private var previewError: String?
    @State private var downloadError: String?
    @State private var sharedFile: SharedFile?
    @State private var editDraft = PlannerMediaLibraryEditData()
    @State private var editError: String?
    @State private var isSavingDetails = false
    @State private var isDeletingEditedFile = false
    @State private var comments: [PlannerMediaLibraryComment] = []
    @State private var selectedPreviewCommentID: Int?
    @State private var commentSearch = ""
    @State private var commentSortOrder = CommentSortOrder.timecode
    @State private var isLoadingComments = true
    @State private var commentsError: String?
    @State private var commentDraft = ""
    @State private var commentTimecodeDraft: String?
    @State private var commentDraftAnnotations: [PlannerMediaLibraryCommentAnnotation] = []
    @State private var annotationDraftRequestToOpen: FileLibraryNewAnnotationRequest?
    @FocusState private var isCommentInputFocused: Bool
    @FocusState private var isEditingCommentFocused: Bool
    @State private var isCommentKeyboardVisible = false
    @State private var commentVisibility = "public"
    @State private var replyToComment: PlannerMediaLibraryComment?
    @State private var editingComment: PlannerMediaLibraryComment?
    @State private var editCommentDraft = ""
    @State private var editCommentVisibility = "public"
    @State private var commentPendingDeletion: PlannerMediaLibraryComment?
    @State private var commentActionError: String?
    @State private var isSavingComment = false
    @State private var isAddCommentPresented = false

    private struct CommentRow: Identifiable {
        let comment: PlannerMediaLibraryComment
        let depth: Int

        var id: Int { comment.id }
    }

    private var orderedCommentRows: [CommentRow] {
        let commentsByID = Dictionary(uniqueKeysWithValues: comments.map { ($0.id, $0) })
        let groupedChildren = Dictionary(
            grouping: comments.compactMap { comment -> (Int, PlannerMediaLibraryComment)? in
                guard let parentID = comment.parentID else { return nil }
                return (parentID, comment)
            },
            by: { $0.0 }
        )
        let childrenByParentID = groupedChildren.mapValues {
            sortComments($0.map { $0.1 }, by: .oldest)
        }
        var rows: [CommentRow] = []
        var visited = Set<Int>()

        func append(_ comment: PlannerMediaLibraryComment, depth: Int) {
            guard visited.insert(comment.id).inserted else { return }
            rows.append(CommentRow(comment: comment, depth: depth))
            for child in childrenByParentID[comment.id] ?? [] {
                append(child, depth: depth + 1)
            }
        }

        let roots = comments.filter {
            $0.parentID.map { commentsByID[$0] == nil } ?? true
        }
        for comment in sortComments(roots, by: commentSortOrder) {
            append(comment, depth: 0)
        }
        for comment in comments where !visited.contains(comment.id) {
            append(comment, depth: 0)
        }
        return rows
    }

    private func sortComments(
        _ comments: [PlannerMediaLibraryComment],
        by order: CommentSortOrder
    ) -> [PlannerMediaLibraryComment] {
        comments.sorted { first, second in
            let comparison: ComparisonResult
            switch order {
            case .timecode:
                comparison = compareCommentTimecode(first, second)
            case .oldest:
                comparison = compareCommentCreationTime(first, second)
            case .newest:
                comparison = compareCommentCreationTime(second, first)
            case .commenter:
                let nameComparison = (first.displayName ?? "").compare(
                    second.displayName ?? "",
                    options: [.caseInsensitive, .diacriticInsensitive],
                    locale: .current
                )
                comparison = nameComparison == .orderedSame
                    ? compareCommentTimecode(first, second)
                    : nameComparison
            case .completed:
                comparison = first.isCompleted == second.isCompleted
                    ? compareCommentTimecode(first, second)
                    : (first.isCompleted ? .orderedAscending : .orderedDescending)
            }
            return comparison == .orderedAscending
        }
    }

    private func compareCommentTimecode(
        _ first: PlannerMediaLibraryComment,
        _ second: PlannerMediaLibraryComment
    ) -> ComparisonResult {
        let firstTime = first.timeSeconds.flatMap { $0.isFinite ? $0 : nil }
        let secondTime = second.timeSeconds.flatMap { $0.isFinite ? $0 : nil }
        switch (firstTime, secondTime) {
        case let (firstTime?, secondTime?) where firstTime != secondTime:
            return firstTime < secondTime ? .orderedAscending : .orderedDescending
        case (_?, nil):
            return .orderedAscending
        case (nil, _?):
            return .orderedDescending
        default:
            return compareCommentID(first, second)
        }
    }

    private func compareCommentCreationTime(
        _ first: PlannerMediaLibraryComment,
        _ second: PlannerMediaLibraryComment
    ) -> ComparisonResult {
        let firstDate = commentCreationDate(first.createdAt)
        let secondDate = commentCreationDate(second.createdAt)
        switch (firstDate, secondDate) {
        case let (firstDate?, secondDate?) where firstDate != secondDate:
            return firstDate < secondDate ? .orderedAscending : .orderedDescending
        case (_?, nil):
            return .orderedAscending
        case (nil, _?):
            return .orderedDescending
        default:
            return compareCommentID(first, second)
        }
    }

    private func compareCommentID(
        _ first: PlannerMediaLibraryComment,
        _ second: PlannerMediaLibraryComment
    ) -> ComparisonResult {
        if first.id == second.id { return .orderedSame }
        return first.id < second.id ? .orderedAscending : .orderedDescending
    }

    private func commentCreationDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractionalFormatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    private var filteredComments: [CommentRow] {
        let query = commentSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return orderedCommentRows }
        return orderedCommentRows.filter { row in
            row.comment.body.localizedCaseInsensitiveContains(query)
                || (row.comment.displayName ?? "").localizedCaseInsensitiveContains(query)
                || row.comment.visibility.localizedCaseInsensitiveContains(query)
        }
    }

    private var commentAuthorColors: [String: Color] {
        let authorKeys = Set(comments.map { commentAuthorKey($0) }).sorted { first, second in
            first.compare(
                second,
                options: [.caseInsensitive, .diacriticInsensitive, .numeric],
                locale: .current
            ) == .orderedAscending
        }
        return Dictionary(uniqueKeysWithValues: authorKeys.enumerated().map { index, key in
            let hue = (Double(index) * 137.508)
                .truncatingRemainder(dividingBy: 360)
                .rounded(.toNearestOrAwayFromZero)
                .truncatingRemainder(dividingBy: 360)
            return (
                key,
                Color(
                    hue: hue / 360,
                    saturation: 17.0 / 36.0,
                    brightness: 0.864
                )
            )
        })
    }

    private var timelineCommentColorsByID: [Int: Color] {
        Dictionary(uniqueKeysWithValues: comments.map { comment in
            (
                comment.id,
                commentAuthorColors[commentAuthorKey(comment)] ?? Color.accentColor
            )
        })
    }

    private var commentNumbersByCreationTime: [Int: Int] {
        let creationOrderedComments = comments.sorted {
            compareCommentCreationTime($0, $1) == .orderedAscending
        }
        return Dictionary(uniqueKeysWithValues: creationOrderedComments.enumerated().map {
            ($0.element.id, $0.offset + 1)
        })
    }

    private func commentAuthorKey(_ comment: PlannerMediaLibraryComment) -> String {
        if let authorID = comment.user?.id {
            return "id:\(authorID)"
        }
        let name = comment.user?.name?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: .current) ?? ""
        return name.isEmpty ? "unknown" : "name:\(name)"
    }

    private var comparableVersions: [PlannerMediaLibraryVersion] {
        versions.filter { FileLibraryPreviewKind.resolve(for: $0.item) != .none }
    }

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
        ZStack {
            if let activeDetailsPage {
                detailsPageScreen(activeDetailsPage)
                    .transition(.move(edge: .leading))
            } else {
                previewScreen
                    .transition(.move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.55), value: activeDetailsPage)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(
            (
                UIDevice.current.userInterfaceIdiom == .phone &&
                    verticalSizeClass == .compact
            ) || (
                (isCommentInputFocused || isEditingCommentFocused)
                    && isCommentKeyboardVisible
            )
                ? .hidden
                : .automatic,
            for: .tabBar
        )
        .onReceive(
            NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)
        ) { _ in
            isCommentKeyboardVisible = true
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
        ) { _ in
            isCommentKeyboardVisible = false
        }
        .fullScreenCover(isPresented: $isFullscreenImagePresented) {
            if let previewImage {
                FileLibraryFullscreenImage(image: previewImage) {
                    isFullscreenImagePresented = false
                }
            }
        }
        .sheet(isPresented: $isAddCommentPresented) {
            addCommentSheet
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
        .task(id: "\(companyID ?? 0):\(itemID)") {
            await loadFile()
        }
        .task(id: "\(companyID ?? 0):\(itemID)") {
            await loadVersions()
        }
        .task(id: "\(companyID ?? 0):\(itemID)") {
            await loadComments()
        }
        .task(
            id: "\(companyID ?? 0):\(itemID):\(versionItemChangeRevision):\(activeDetailsPage?.rawValue ?? ""):\(isLoadingVersions):\(versionsError ?? "")"
        ) {
            await refreshChangedVersionsFromBroadcast()
        }
        .onChange(of: commentsRefreshID) { _, _ in
            guard commentsRefreshItemIDs.contains(itemID) else { return }
            Task { await refreshCommentsFromRealtime() }
        }
        .onChange(of: itemID) { _, _ in
            selectedPreviewCommentID = nil
        }
        .onChange(of: activeDetailsPage) { _, _ in
            updateHeaderTitle()
        }
        .onChange(of: isEditDetailsPresented) { _, _ in
            updateHeaderTitle()
        }
        .onChange(of: comments.count) { _, _ in
            updateHeaderTitle()
        }
        .onChange(of: versions.count) { _, _ in
            updateHeaderTitle()
        }
        .onChange(of: isLoadingVersions) { _, _ in
            updateHeaderTitle()
        }
        .onChange(of: versionsError) { _, _ in
            updateHeaderTitle()
        }
        .onAppear {
            updateHeaderTitle()
        }
        .onDisappear {
            onHeaderTitleChanged(nil, nil)
        }
    }

    private var previewScreen: some View {
        VStack(spacing: 0) {
            previewHeader
            if isUploadProgressPresented {
                uploadProgressCard
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            Group {
                if isLoading && file == nil {
                    ProgressView("Loading file details…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let nextNavigationError {
                    VStack(spacing: 12) {
                        Text(verbatim: nextNavigationError)
                            .foregroundStyle(.red)
                        Button("Try again") {
                            navigateNext()
                        }
                        .buttonStyle(.bordered)
                    }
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
                } else if startInEditMode && !hasAppliedInitialEditMode {
                    ProgressView("Loading file details…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let file {
                    fileDetails(file)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var uploadProgressCard: some View {
        FileLibraryUploadProgressCard(
            fileName: uploadFileName,
            progress: uploadProgress,
            fileIndex: 0,
            fileCount: 0,
            error: uploadError,
            isUploading: isUploading,
            isSaving: isSavingUpload,
            isCanceling: isCancelingUpload,
            onAction: onUploadProgressAction
        )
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
            timelineComments: comments,
            timelineCommentColors: timelineCommentColorsByID,
            selectedCommentID: $selectedPreviewCommentID,
            onAddComment: { seconds in
                replyToComment = nil
                commentDraft = ""
                commentDraftAnnotations = []
                commentTimecodeDraft = fileLibraryVideoTimecode(seconds)
                commentActionError = nil
                isAddCommentPresented = true
            },
            onUpdateCommentAnnotation: { commentID, annotations in
                guard let companyID else {
                    throw PlannerAPIError.requestFailed("Choose an active company to update annotations.")
                }
                let updatedComment = try await api.updateMediaLibraryComment(
                    session: session,
                    companyID: companyID,
                    itemID: file.id,
                    commentID: commentID,
                    annotation: annotations
                )
                if let index = comments.firstIndex(where: { $0.id == commentID }) {
                    comments[index] = updatedComment
                }
            },
            annotationDraftRequest: annotationDraftRequestToOpen,
            onAnnotationDraftRequestConsumed: { requestID in
                if annotationDraftRequestToOpen?.id == requestID {
                    annotationDraftRequestToOpen = nil
                }
            },
            onAnnotationDraftSaved: { seconds, annotations in
                commentDraftAnnotations = annotations
                commentTimecodeDraft = fileLibraryVideoTimecode(seconds)
                isAddCommentPresented = true
            },
            onAnnotationDraftCancelled: { seconds in
                commentTimecodeDraft = fileLibraryVideoTimecode(seconds)
                isAddCommentPresented = true
            },
            onImageTap: { isFullscreenImagePresented = true }
        )
        .padding(.horizontal, FileLibraryPreviewKind.resolve(for: file) == .media ? 0 : 16)
        .padding(
            .bottom,
            FileLibraryPreviewKind.resolve(for: file) == .media && verticalSizeClass == .compact
                ? 0
                : 16
        )
    }

    private var previewHeader: some View {
        let kind: FileLibraryPreviewKind = file.map { FileLibraryPreviewKind.resolve(for: $0) } ?? FileLibraryPreviewKind.none
        let versionCount = versions.isEmpty ? file?.versionsCount : versions.count
        let isLandscape = verticalSizeClass == .compact
        return VStack(spacing: 0) {
            AppDetailsHeader(
                title: Text(verbatim: file?.title ?? String(localized: "File details", locale: locale)),
                onBack: { dismiss() }
            ) {
                if isLandscape {
                    previewButtons(kind: kind, versionCount: versionCount, compact: true)
                }
            }
            if !isLandscape {
                previewButtons(kind: kind, versionCount: versionCount)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
        }
        .background(PlannerPalette.background(for: colorScheme))
        .sheet(isPresented: $isEditDetailsPresented, onDismiss: {
            guard shouldReturnToFileLibraryAfterEditing else { return }
            shouldReturnToFileLibraryAfterEditing = false
            dismiss()
        }) {
            editDetailsSheet
        }
    }

    private var editDetailsSheet: some View {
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

    private var addCommentSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Write a comment…", text: $commentDraft, axis: .vertical)
                        .lineLimit(4...8)
                        .disabled(isSavingComment)
                        .focused($isCommentInputFocused)
                        .onChange(of: commentDraft) { _, value in
                            if value.unicodeScalars.count > 2000 {
                                commentDraft = String(value.unicodeScalars.prefix(2000))
                            }
                        }
                }
                if let commentTimecodeDraft {
                    Section("Timecode") {
                        HStack(spacing: 8) {
                            Button {
                                self.commentTimecodeDraft = stepFileLibraryVideoTimecode(
                                    commentTimecodeDraft,
                                    frames: -1
                                ) ?? commentTimecodeDraft
                            } label: {
                                Image(systemName: "backward.frame")
                            }
                            .accessibilityLabel("Previous frame")
                            .disabled(isSavingComment)
                            TextField(
                                "Timecode",
                                text: Binding(
                                    get: { self.commentTimecodeDraft ?? "" },
                                    set: { self.commentTimecodeDraft = String($0.prefix(11)) }
                                )
                            )
                            .frame(minWidth: 125)
                            .layoutPriority(1)
                            .font(.system(.body, design: .monospaced))
                            .keyboardType(.numbersAndPunctuation)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(isSavingComment)
                            Button {
                                self.commentTimecodeDraft = stepFileLibraryVideoTimecode(
                                    commentTimecodeDraft,
                                    frames: 1
                                ) ?? commentTimecodeDraft
                            } label: {
                                Image(systemName: "forward.frame")
                            }
                            .accessibilityLabel("Next frame")
                            .disabled(isSavingComment)
                            if file?.mediaType?.lowercased() == "video"
                                || file?.mimeType?.lowercased().hasPrefix("video/") == true {
                                Button {
                                    guard let seconds = fileLibraryVideoTimecodeSeconds(
                                        commentTimecodeDraft
                                    ) else { return }
                                    annotationDraftRequestToOpen = FileLibraryNewAnnotationRequest(
                                        timeSeconds: seconds,
                                        annotations: commentDraftAnnotations
                                    )
                                    isAddCommentPresented = false
                                } label: {
                                    Image(systemName: "pencil.tip")
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Draw annotation")
                                .disabled(
                                    isSavingComment ||
                                        fileLibraryVideoTimecodeSeconds(commentTimecodeDraft) == nil
                                )
                            }
                        }
                        if fileLibraryVideoTimecodeSeconds(commentTimecodeDraft) == nil {
                            Text("Enter a valid timecode (HH:MM:SS:FF).")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                    }
                }
                if !commentDraftAnnotations.isEmpty {
                    Section {
                        Label("Annotation attached", systemImage: "pencil.tip")
                    }
                }
                if replyToComment != nil {
                    Section {
                        Label("Replying", systemImage: "arrowshape.turn.up.left")
                    }
                } else {
                    Section {
                        Picker("Visibility", selection: $commentVisibility) {
                            Text("Public").tag("public")
                            Text("Internal").tag("internal")
                        }
                        .disabled(isSavingComment)
                    }
                }
                if let commentActionError {
                    Section {
                        Text(verbatim: commentActionError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(replyToComment == nil ? "Add comment" : "Reply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        isAddCommentPresented = false
                        commentTimecodeDraft = nil
                        commentDraftAnnotations = []
                    }
                    .disabled(isSavingComment)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task { await submitComment() }
                    }
                    .disabled(
                        isSavingComment
                            || commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || (commentTimecodeDraft != nil &&
                                fileLibraryVideoTimecodeSeconds(commentTimecodeDraft ?? "") == nil)
                    )
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isSavingComment)
    }

    private func previewButtons(
        kind: FileLibraryPreviewKind,
        versionCount: Int?,
        compact: Bool = false
    ) -> some View {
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
                isEnabled: nextItemID != nil || canLoadMoreFiles,
                isBusy: isLoadingNextSibling
            ) {
                navigateNext()
            }
            FileLibraryPreviewIconButton(
                systemName: "square.stack.3d.up",
                label: "Versions",
                badge: versionCount
            ) {
                presentDetailsPage(.versions)
            }
            FileLibraryPreviewIconButton(
                systemName: "bubble.left",
                label: "Comments",
                badge: comments.isEmpty ? nil : comments.count
            ) {
                presentDetailsPage(.comments)
            }
            if !compact {
                Spacer(minLength: 0)
            }
            if let file {
                Button {
                    beginEditing(file)
                } label: {
                    PlannerEditIcon(size: 16)
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isSavingDetails || isDeletingEditedFile)
                .opacity(isSavingDetails || isDeletingEditedFile ? 0.4 : 1)
                .accessibilityLabel("Edit file details")
                .accessibilityIdentifier("fileLibrary.editDetails")
            }
        }
    }

    private func navigateNext() {
        if let nextItemID {
            open(nextItemID)
            return
        }
        guard canLoadMoreFiles, !isLoadingNextSibling else { return }
        isLoadingNextSibling = true
        nextNavigationError = nil
        Task {
            let result = await onLoadNextSibling(itemID)
            isLoadingNextSibling = false
            if let nextItemID = result.itemID {
                open(nextItemID)
            } else {
                nextNavigationError = result.error
            }
        }
    }

    private var versionsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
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
        .sheet(item: $sharedFile) { sharedFile in
            FileLibraryShareSheet(url: sharedFile.url)
                .presentationDetents([.medium, .large])
        }
    }

    private var commentsScreen: some View {
        commentsSection
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    private func detailsPageScreen(_ page: DetailsPage) -> some View {
        VStack(spacing: 0) {
            AppDetailsHeader(
                title: nil,
                onBack: dismissDetailsPage,
                backAccessibilityIdentifier: page.closeAccessibilityIdentifier
            ) {
                if page == .comments {
                    PlannerInlineSearchField(
                        prompt: "Search comments",
                        text: $commentSearch,
                        accessibilityIdentifier: "fileLibrary.comments.search"
                    )
                    .frame(maxWidth: .infinity)
                    Menu {
                        Section("Sort thread by...") {
                            ForEach(CommentSortOrder.allCases, id: \.self) { order in
                                Button {
                                    commentSortOrder = order
                                } label: {
                                    HStack {
                                        Text(order.title)
                                        Spacer()
                                        if commentSortOrder == order {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(.primary)
                            .frame(width: 48, height: 48)
                            .offset(x: 12)
                    }
                    .accessibilityLabel(Text("Sort comments"))
                    .accessibilityIdentifier("fileLibrary.comments.sort")
                    Button {
                        commentActionError = nil
                        replyToComment = nil
                        commentTimecodeDraft = nil
                        commentDraftAnnotations = []
                        isAddCommentPresented = true
                    } label: {
                        PlannerAddIcon()
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add comment")
                    .accessibilityIdentifier("fileLibrary.comments.add")
                } else {
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        if !isLoadingVersions && versionsError == nil && comparableVersions.count > 1 {
                            Button {
                                isComparePresented = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.system(size: 16, weight: .semibold))
                                    Text("Compare")
                                        .font(.caption.weight(.medium))
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .frame(height: 40)
                                .background(
                                    PlannerPalette.cardFill(for: colorScheme),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Compare versions")
                        }
                        Button {
                            dismissDetailsPage()
                            onUploadVersion(itemID)
                        } label: {
                            HStack(spacing: 6) {
                                PlannerAddIcon()
                                    .frame(width: 20, height: 20)
                                Text("Add version")
                                    .font(.caption.weight(.medium))
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 10)
                            .frame(height: 40)
                            .background(
                                PlannerPalette.cardFill(for: colorScheme),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isSavingDetails)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(page.titleAccessibilityIdentifier)

            Divider()

            Group {
                switch page {
                case .versions:
                    versionsScreen
                case .comments:
                    commentsScreen
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .sheet(isPresented: $isComparePresented) {
            FileLibraryVersionCompareView(
                versions: comparableVersions,
                api: api,
                session: session,
                companyID: companyID
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var versionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let versionActionError {
                Text(verbatim: versionActionError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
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
                    versionCard(version)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(
            isLoadingVersions
                ? "fileLibrary.versions.loading"
                : "fileLibrary.versions.loaded"
        )
        .confirmationDialog(
            "Delete version",
            isPresented: Binding(
                get: { versionPendingDeletion != nil },
                set: { isPresented in
                    if !isPresented && deletingVersionID == nil {
                        versionPendingDeletion = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                guard let version = versionPendingDeletion else { return }
                Task { await deleteVersion(version) }
            }
            .disabled(deletingVersionID != nil)
            Button("Cancel", role: .cancel) {
                versionPendingDeletion = nil
            }
        } message: {
            if let version = versionPendingDeletion {
                Text(verbatim: versionDeletionConfirmation(for: version.item.title))
            }
        }
    }

    private func versionCard(_ version: PlannerMediaLibraryVersion) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: version.item.title)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.top, 10)

            HStack(alignment: .top, spacing: 12) {
                FileLibraryVersionThumbnail(
                    item: version.item,
                    api: api,
                    session: session,
                    companyID: companyID
                )

                VStack(alignment: .leading, spacing: 4) {
                    if let uploadedAt = relativeUploadDate(version.item.uploadedAt) {
                        Text(verbatim: uploadedAt)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    if let uploadedBy = version.item.uploadedBy, !uploadedBy.isEmpty {
                        HStack(spacing: 4) {
                            Text("Uploaded by")
                                .foregroundStyle(.secondary)
                            Text(verbatim: uploadedBy)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .font(.caption)
                    }

                    let duration = version.item.durationHuman?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    HStack(spacing: 4) {
                        Text("Duration")
                            .foregroundStyle(.secondary)
                        Text(verbatim: duration?.isEmpty == false ? duration ?? "-" : "-")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 10)

            Divider()
                .overlay(PlannerPalette.outline(for: colorScheme))

            HStack(spacing: 8) {
                if version.isLatest {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.bold))
                        Text("Current")
                            .font(.caption.weight(.semibold))
                        Text("v\(version.version)")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(PlannerPalette.confirmedText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(PlannerPalette.confirmedFill, in: Capsule())
                } else {
                    Text("v\(version.version)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await setActiveVersion(version) }
                    } label: {
                        HStack(spacing: 6) {
                            if settingActiveVersionID == version.item.id {
                                ProgressView()
                                    .tint(.white)
                            }
                            Label("Set active", systemImage: "checkmark")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PlannerPalette.primary)
                    .disabled(settingActiveVersionID != nil)
                }

                Spacer(minLength: 4)
                FileLibraryPreviewIconButton(
                    systemName: "arrow.down.to.line",
                    label: "Download version",
                    isEnabled: !isDownloading
                ) {
                    Task { await download(version.item) }
                }
                FileLibraryPreviewIconButton(
                    systemName: "square.and.arrow.up",
                    label: "Share version",
                    isEnabled: !isDownloading
                ) {
                    Task { await download(version.item) }
                }
                FileLibraryPreviewIconButton(
                    systemName: "trash",
                    label: "Delete version",
                    isEnabled: deletingVersionID == nil,
                    tint: .red,
                    isBusy: deletingVersionID == version.item.id
                ) {
                    versionPendingDeletion = version
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
        .id(versionCardRefreshRevisions[version.id, default: 0])
    }

    private func relativeUploadDate(_ value: String?) -> String? {
        guard let value else { return nil }
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = fractionalFormatter.date(from: value)
                ?? ISO8601DateFormatter().date(from: value) else {
            return PlannerDateFormatting.displayDate(value, locale: locale)
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .numeric
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private var commentsSection: some View {
        let commentNumbersByCreationTime = self.commentNumbersByCreationTime
        return VStack(alignment: .leading, spacing: 12) {
            ScrollViewReader { proxy in
                ScrollView {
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
                    } else if filteredComments.isEmpty {
                        Text("No matching comments.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(filteredComments) { row in
                                commentRow(
                                    row.comment,
                                    depth: row.depth,
                                    number: commentNumbersByCreationTime[row.comment.id] ?? 0
                                )
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: commentSortOrder) { _, _ in
                    guard let firstComment = filteredComments.first else { return }
                    withAnimation {
                        proxy.scrollTo(firstComment.id, anchor: .top)
                    }
                }
                .onAppear {
                    scrollToSelectedComment(using: proxy)
                }
                .onChange(of: activeDetailsPage) { _, page in
                    guard page == .comments else { return }
                    scrollToSelectedComment(using: proxy)
                }
                .onChange(of: comments.map(\.id)) { _, _ in
                    scrollToSelectedComment(using: proxy)
                }
            }

            if let commentActionError {
                Text(verbatim: commentActionError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityIdentifier(
            isLoadingComments
                ? "fileLibrary.comments.loading"
                : "fileLibrary.comments.loaded"
        )
    }

    private func scrollToSelectedComment(using proxy: ScrollViewProxy) {
        guard activeDetailsPage == .comments,
              let selectedPreviewCommentID,
              filteredComments.contains(where: { $0.id == selectedPreviewCommentID }) else {
            return
        }
        withAnimation {
            proxy.scrollTo(selectedPreviewCommentID, anchor: .center)
        }
    }

    private func commentRow(
        _ comment: PlannerMediaLibraryComment,
        depth: Int,
        number: Int
    ) -> some View {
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
                HStack(spacing: 6) {
                    Text("#\(number)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Image(
                        systemName: comment.visibility == "internal" ? "person.2" : "globe"
                    )
                    .accessibilityLabel(
                        LocalizedStringKey(
                            comment.visibility == "internal" ? "Internal" : "Public"
                        )
                    )
                    .foregroundStyle(.secondary)
                    if !(comment.annotation ?? []).isEmpty {
                        Image(systemName: "pencil.tip")
                            .accessibilityLabel("Has annotation")
                            .foregroundStyle(PlannerPalette.primary)
                    }
                }
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    PlannerPalette.background(for: colorScheme),
                    in: Capsule()
                )
            }

            if editingComment?.id == comment.id {
                TextField("Write a comment…", text: $editCommentDraft, axis: .vertical)
                    .lineLimit(2...5)
                    .disabled(isSavingComment)
                    .focused($isEditingCommentFocused)
                    .padding(8)
                    .background(
                        PlannerPalette.background(for: colorScheme),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                    }
                    .onChange(of: editCommentDraft) { _, value in
                        if value.unicodeScalars.count > 2000 {
                            editCommentDraft = String(value.unicodeScalars.prefix(2000))
                        }
                    }
                HStack(spacing: 3) {
                        if let marker = commentMarker(comment) {
                            Text(verbatim: marker)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color(red: 15.0 / 255, green: 23.0 / 255, blue: 42.0 / 255))
                            .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                            .background(
                                    commentAuthorColors[commentAuthorKey(comment)]
                                        ?? Color(
                                            hue: 0,
                                            saturation: 17.0 / 36.0,
                                            brightness: 0.864
                                        ),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }
                    Spacer(minLength: 0)
                    if comment.parentID == nil {
                        Menu {
                            Button {
                                editCommentVisibility = "public"
                            } label: {
                                Label("Public", systemImage: "globe")
                            }
                            Button {
                                editCommentVisibility = "internal"
                            } label: {
                                Label("Internal", systemImage: "person.2")
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(
                                    systemName: editCommentVisibility == "internal"
                                        ? "person.2"
                                        : "globe"
                                )
                                Text(
                                    LocalizedStringKey(
                                        editCommentVisibility == "internal" ? "Internal" : "Public"
                                    )
                                )
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                PlannerPalette.background(for: colorScheme),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                            }
                        }
                        .disabled(isSavingComment)
                    }
                    Button {
                        Task { await saveCommentEdit(comment) }
                    } label: {
                        if isSavingComment {
                            ProgressView()
                                .frame(width: 32, height: 32)
                        } else {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(PlannerPalette.primary, in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .accessibilityLabel("Save")
                    .buttonStyle(.plain)
                    .disabled(
                        isSavingComment
                            || editCommentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    Button {
                        editingComment = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel("Cancel")
                    .buttonStyle(.plain)
                    .disabled(isSavingComment)
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    if let marker = commentMarker(comment) {
                        Text(verbatim: marker)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(
                                Color(red: 15.0 / 255, green: 23.0 / 255, blue: 42.0 / 255)
                            )
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                commentAuthorColors[commentAuthorKey(comment)]
                                    ?? Color(
                                        hue: 0,
                                        saturation: 17.0 / 36.0,
                                        brightness: 0.864
                                    ),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                            )
                    }
                    Text(verbatim: comment.body)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedPreviewCommentID = comment.id
                        }
                        .onTapGesture(count: 2) {
                            selectedPreviewCommentID = comment.id
                            dismissDetailsPage()
                        }
                        .accessibilityAddTraits(.isButton)
                }
                HStack(alignment: .center, spacing: 10) {
                    Button {
                        replyToComment = comment
                        commentDraftAnnotations = []
                        commentTimecodeDraft = nil
                        commentActionError = nil
                        isAddCommentPresented = true
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrowshape.turn.up.left")
                                .font(.system(size: 18))
                                .frame(width: 28, height: 28)
                            Text("Reply")
                                .font(.system(size: 13))
                        }
                    }
                    .disabled(isSavingComment)
                    if comment.canEdit {
                        Button {
                            Task { await toggleCommentCompletion(comment) }
                        } label: {
                            HStack(spacing: 3) {
                                Image(
                                    systemName: comment.isCompleted
                                        ? "arrow.uturn.backward"
                                        : "checkmark.circle"
                                )
                                .foregroundColor(
                                    comment.isCompleted
                                        ? PlannerPalette.fileCommentCompletedColor(for: colorScheme)
                                        : nil
                                )
                                .font(.system(size: 18))
                                .frame(width: 28, height: 28)
                                Text(
                                    LocalizedStringKey(
                                        comment.isCompleted ? "Reopen" : "Complete"
                                    )
                                )
                                    .font(.system(size: 13))
                            }
                        }
                        .accessibilityLabel(comment.isCompleted ? "Reopen" : "Complete")
                        .disabled(isSavingComment)
                        Button {
                            editingComment = comment
                            editCommentDraft = comment.body
                            editCommentVisibility = comment.visibility
                            commentActionError = nil
                        } label: {
                            HStack(spacing: 3) {
                                PlannerEditIcon(size: 20)
                                    .frame(width: 28, height: 28)
                            }
                        }
                        .accessibilityLabel("Edit")
                        .disabled(isSavingComment)
                    }
                    if comment.canDelete {
                        Button {
                            commentPendingDeletion = comment
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "trash")
                                    .font(.system(size: 18))
                                    .foregroundStyle(.red)
                                    .frame(width: 28, height: 28)
                            }
                        }
                        .accessibilityLabel("Delete")
                        .disabled(isSavingComment)
                    }
                }
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(.secondary)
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
                    editingComment?.id == comment.id
                        ? PlannerPalette.primary
                        : selectedPreviewCommentID == comment.id
                        ? PlannerPalette.mediaLibraryCommentSelectionAccent(for: colorScheme)
                        : depth == 0
                            ? PlannerPalette.outline(for: colorScheme)
                            : PlannerPalette.primary.opacity(0.6),
                    lineWidth: editingComment?.id == comment.id ||
                        selectedPreviewCommentID == comment.id ? 2 : 1
                )
        }
        .padding(.leading, CGFloat(depth) * 14)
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

    private func updateHeaderTitle() {
        let title: LocalizedStringKey?
        if isEditDetailsPresented {
            title = "Edit media"
        } else {
            title = activeDetailsPage?.title
        }
        var count: Int?
        if !isEditDetailsPresented {
            if activeDetailsPage == .comments {
                count = comments.count
            } else if activeDetailsPage == .versions,
                      !isLoadingVersions,
                      versionsError == nil {
                count = versions.count
            }
        }
        onHeaderTitleChanged(title, count)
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
    private func refreshCommentsFromRealtime() async {
        guard let companyID else { return }
        do {
            let loadedComments = try await api.getMediaLibraryComments(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
            guard !Task.isCancelled else { return }
            comments = loadedComments
            commentActionError = nil
        } catch is CancellationError {
            return
        } catch {
            commentActionError = error.localizedDescription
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
        let timeSeconds = commentTimecodeDraft.flatMap(fileLibraryVideoTimecodeSeconds)
        guard commentTimecodeDraft == nil || timeSeconds != nil else {
            commentActionError = String(
                localized: "Enter a valid timecode (HH:MM:SS:FF).",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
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
                parentID: replyToComment?.id,
                timeSeconds: replyToComment == nil ? timeSeconds : nil,
                annotation: commentDraftAnnotations
            )
            commentDraft = ""
            commentTimecodeDraft = nil
            commentDraftAnnotations = []
            replyToComment = nil
            isAddCommentPresented = false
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
        isEditDetailsPresented = true
    }

    private func presentDetailsPage(_ page: DetailsPage) {
        withAnimation(.easeInOut(duration: 0.55)) {
            activeDetailsPage = page
        }
    }

    private func dismissDetailsPage() {
        withAnimation(.easeInOut(duration: 0.55)) {
            activeDetailsPage = nil
        }
    }

    private func dismissDetailsSheet() {
        isEditDetailsPresented = false
    }

    @MainActor
    private func saveDetails() async {
        guard let companyID, file != nil else {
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
            dismissDetailsSheet()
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
            shouldReturnToFileLibraryAfterEditing = false
            dismissDetailsSheet()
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
            if startInEditMode && !hasAppliedInitialEditMode {
                beginEditing(loadedFile)
                shouldReturnToFileLibraryAfterEditing = true
                hasAppliedInitialEditMode = true
            }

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
        versionActionError = nil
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
    private func refreshChangedVersionsFromBroadcast() async {
        guard activeDetailsPage == .versions,
              !isLoadingVersions,
              versionsError == nil,
              !versionItemChanges.isEmpty,
              versionItemChangeRevision > 0 else {
            return
        }
        let changeKey = "\(itemID):\(versionItemChangeRevision)"
        guard handledVersionItemChangeKey != changeKey else { return }
        handledVersionItemChangeKey = changeKey
        var processed = false
        defer {
            if processed {
                onVersionItemChangesProcessed(versionItemChangeRevision)
            }
        }

        let currentIDs = Set(versions.map(\.id))
        let deletedIDs = versionItemChanges
            .filter { $0.action == "deleted" }
            .reduce(into: Set<Int>()) { $0.formUnion($1.itemIDs) }
        let changedIDs = versionItemChanges
            .filter { $0.action != "deleted" }
            .reduce(into: Set<Int>()) { $0.formUnion($1.itemIDs) }
            .subtracting(deletedIDs)

        if !deletedIDs.isEmpty {
            versions.removeAll { deletedIDs.contains($0.id) }
        }
        guard !changedIDs.isEmpty else {
            processed = true
            return
        }
        let hasCreatedChange = versionItemChanges.contains { $0.action == "created" }
        guard hasCreatedChange
                || changedIDs.contains(where: currentIDs.contains)
                || changedIDs.contains(itemID),
              let companyID,
              let requestItemID = changedIDs.first(where: { currentIDs.contains($0) || $0 == itemID })
                ?? changedIDs.first else {
            processed = true
            return
        }

        do {
            let refreshedVersions = try await api.getMediaLibraryVersions(
                session: session,
                companyID: companyID,
                itemID: requestItemID
            )
            guard !Task.isCancelled else { return }
            guard refreshedVersions.contains(where: { $0.id == itemID })
                    || refreshedVersions.contains(where: { currentIDs.contains($0.id) }) else {
                processed = true
                return
            }

            let refreshedIDs = Set(refreshedVersions.map(\.id))
            versions = mergeChangedMediaLibraryVersions(
                current: versions.filter { !deletedIDs.contains($0.id) },
                refreshed: refreshedVersions,
                changedIDs: changedIDs
            )
            for id in changedIDs where currentIDs.contains(id) || refreshedIDs.contains(id) {
                versionCardRefreshRevisions[id, default: 0] += 1
            }
            processed = true
        } catch is CancellationError {
            return
        } catch {
            versionActionError = error.localizedDescription
            processed = true
        }
    }

    @MainActor
    private func setActiveVersion(_ version: PlannerMediaLibraryVersion) async {
        guard let companyID else {
            versionActionError = String(
                localized: "The version could not be activated.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        guard settingActiveVersionID == nil else { return }
        settingActiveVersionID = version.item.id
        versionActionError = nil
        defer { settingActiveVersionID = nil }
        do {
            try await api.setMediaLibraryVersionActive(
                session: session,
                companyID: companyID,
                itemID: version.item.id
            )
            onUpdated()
            versions = try await api.getMediaLibraryVersions(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
        } catch is CancellationError {
            return
        } catch {
            versionActionError = error.localizedDescription.isEmpty
                ? String(
                    localized: "The version could not be activated.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
                : error.localizedDescription
        }
    }

    private func versionDeletionConfirmation(for title: String) -> String {
        let format = String(
            localized: "Move “%@” to Recently Deleted? You can restore it later.",
            locale: PlannerApplicationLanguage.currentLocale
        )
        return String(
            format: format,
            locale: PlannerApplicationLanguage.currentLocale,
            arguments: [title]
        )
    }

    @MainActor
    private func deleteVersion(_ version: PlannerMediaLibraryVersion) async {
        guard let companyID else {
            versionActionError = String(
                localized: "The version could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        guard deletingVersionID == nil else { return }
        deletingVersionID = version.item.id
        versionActionError = nil
        defer {
            deletingVersionID = nil
            versionPendingDeletion = nil
        }
        do {
            try await api.deleteMediaLibraryItemsBulk(
                session: session,
                companyID: companyID,
                itemIDs: [version.item.id],
                deleteMode: "this"
            )
            onUpdated()
            guard itemID != version.item.id else {
                dismiss()
                return
            }
            let remainingVersions = versions.filter { $0.item.id != version.item.id }
            guard let remainingVersion = remainingVersions.first else {
                versions = []
                dismiss()
                return
            }
            versions = try await api.getMediaLibraryVersions(
                session: session,
                companyID: companyID,
                itemID: remainingVersion.item.id
            )
        } catch is CancellationError {
            return
        } catch {
            versionActionError = error.localizedDescription.isEmpty
                ? String(
                    localized: "The version could not be deleted.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
                : error.localizedDescription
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

