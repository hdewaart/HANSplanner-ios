import Combine
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

struct FileLibraryDetailsView: View {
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

    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let initialItemID: Int
    let siblingItemIDs: [Int]
    let realtimeRefreshID: Int
    let commentsRefreshID: Int
    let commentsRefreshItemIDs: Set<Int>
    let onUpdated: () -> Void
    let onUploadVersion: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var currentItemID: Int?
    @State private var activeDetailsPage: DetailsPage?
    @State private var isEditDetailsPresented = false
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
    @State private var editDraft = PlannerMediaLibraryEditData()
    @State private var editError: String?
    @State private var isSavingDetails = false
    @State private var isDeletingEditedFile = false
    @State private var comments: [PlannerMediaLibraryComment] = []
    @State private var isLoadingComments = true
    @State private var commentsError: String?
    @State private var commentDraft = ""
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
        .onChange(of: commentsRefreshID) { _, _ in
            guard commentsRefreshItemIDs.contains(itemID) else { return }
            Task { await refreshCommentsFromRealtime() }
        }
    }

    private var previewScreen: some View {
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
        let versionCount = versions.isEmpty ? file?.versionsCount : versions.count
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                previewTitle
                previewButtons(kind: kind, versionCount: versionCount)
            }
            VStack(alignment: .leading, spacing: 8) {
                previewTitle
                previewButtons(kind: kind, versionCount: versionCount)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .sheet(isPresented: $isEditDetailsPresented) {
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
                presentDetailsPage(.versions)
            }
            FileLibraryPreviewIconButton(
                systemName: "bubble.left",
                label: "Comments",
                badge: comments.isEmpty ? nil : comments.count
            ) {
                presentDetailsPage(.comments)
            }
            Spacer(minLength: 0)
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
            FileLibraryPreviewIconButton(systemName: "xmark", label: "Close") {
                dismiss()
            }
        }
    }

    private var versionsScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    dismissDetailsPage()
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
        .sheet(item: $sharedFile) { sharedFile in
            FileLibraryShareSheet(url: sharedFile.url)
                .presentationDetents([.medium, .large])
        }
    }

    private var commentsScreen: some View {
        commentsSection
            .padding(.top, 16)
            .padding(
                .bottom,
                (isCommentInputFocused || isEditingCommentFocused)
                    && isCommentKeyboardVisible
                    ? 0
                    : 16
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    private func detailsPageScreen(_ page: DetailsPage) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    dismissDetailsPage()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .accessibilityIdentifier(page.closeAccessibilityIdentifier)
                Text(page.title)
                    .font(.headline)
                    .accessibilityIdentifier(page.titleAccessibilityIdentifier)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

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
                .accessibilityIdentifier(
                    isLoadingVersions
                        ? "fileLibrary.versions.loading"
                        : "fileLibrary.versions.loaded"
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
                } else {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(comments) { comment in
                            commentRow(comment)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .scrollDismissesKeyboard(.interactively)

            Rectangle()
                .fill(PlannerPalette.primary.opacity(0.6))
                .frame(height: 2)
                .padding(.horizontal, -16)
                .offset(y: 4)

            TextField("Write a comment…", text: $commentDraft, axis: .vertical)
                .lineLimit(2...5)
                .disabled(isSavingComment)
                .focused($isCommentInputFocused)
                .onChange(of: commentDraft) { _, value in
                    if value.unicodeScalars.count > 2000 {
                        commentDraft = String(value.unicodeScalars.prefix(2000))
                    }
                }
                .padding(8)
                .background(
                    PlannerPalette.commentInputFill(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            PlannerPalette.fileCommentsPanelFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .accessibilityIdentifier(
            isLoadingComments
                ? "fileLibrary.comments.loading"
                : "fileLibrary.comments.loaded"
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
                    .focused($isEditingCommentFocused)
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
                HStack(alignment: .center, spacing: 10) {
                    Button {
                        replyToComment = comment
                        commentActionError = nil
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
                                Text("Edit")
                                    .font(.system(size: 13))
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
                                Text("Delete")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.red)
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

