import SwiftUI
import UIKit

struct FileLibraryShareLinksView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var links: [PlannerMediaLibraryShareLink] = []
    @State private var isLoading = true
    @State private var isLoadingMore = false
    @State private var loadError: String?
    @State private var loadMoreError: String?
    @State private var actionMessage: String?
    @State private var titleFilter = ""
    @State private var visibilityFilter = ""
    @State private var statusFilter = ""
    @State private var page = 1
    @State private var lastPage = 1
    @State private var total = 0
    @State private var editingLink: PlannerMediaLibraryShareLink?
    @State private var deletingLink: PlannerMediaLibraryShareLink?
    @State private var activeActionID: Int?

    private var loadTaskID: String {
        "\(companyID ?? 0):\(titleFilter):\(visibilityFilter):\(statusFilter)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filters
                if let actionMessage {
                    Text(actionMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.top, 8)
                }
                Group {
                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let loadError {
                        ContentUnavailableView {
                            Label("Share links unavailable", systemImage: "link")
                        } description: {
                            Text(verbatim: loadError)
                        } actions: {
                            Button("Try again") { Task { await loadLinks() } }
                        }
                    } else if links.isEmpty {
                        ContentUnavailableView(
                            "No share links",
                            systemImage: "link",
                            description: Text("There are no available share links.")
                        )
                    } else {
                        List {
                            ForEach(links) { link in
                                shareLinkRow(link)
                                    .onAppear {
                                        if link.id == links.last?.id {
                                            Task { await loadNextPage() }
                                        }
                                    }
                            }
                            if isLoadingMore {
                                HStack {
                                    Spacer()
                                    ProgressView()
                                    Spacer()
                                }
                            } else if let loadMoreError {
                                Button("Try again") {
                                    Task { await loadNextPage() }
                                }
                                .foregroundStyle(.red)
                                Text(verbatim: loadMoreError)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .listStyle(.insetGrouped)
                    }
                }
            }
            .navigationTitle("All Share Links")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        actionMessage = nil
                        dismiss()
                    }
                }
            }
            .task(id: loadTaskID) { await loadLinks() }
            .navigationDestination(
                isPresented: Binding(
                    get: { editingLink != nil },
                    set: { if !$0 { editingLink = nil } }
                )
            ) {
                if let link = editingLink {
                    FileLibraryShareLinkEditor(
                        link: link,
                        api: api,
                        session: session,
                        companyID: companyID,
                        onContentChanged: { Task { await loadLinks() } },
                        onSaved: {
                            editingLink = nil
                            actionMessage = nil
                            Task { await loadLinks() }
                        }
                    )
                }
            }
            .confirmationDialog(
                "Delete share link?",
                isPresented: Binding(
                    get: { deletingLink != nil },
                    set: { if !$0 { deletingLink = nil } }
                ),
                presenting: deletingLink
            ) { link in
                Button("Delete", role: .destructive) {
                    Task { await delete(link) }
                }
                Button("Cancel", role: .cancel) { deletingLink = nil }
            } message: { link in
                Text("Permanently delete “\(link.title)”? Its short URL will stop working.")
            }
        }
    }

    private var filters: some View {
        VStack(spacing: 8) {
            TextField("Filter title…", text: $titleFilter)
                .textFieldStyle(.roundedBorder)
            HStack {
                Picker("Who can access", selection: $visibilityFilter) {
                    Text("All").tag("")
                    Text("Anyone with the link").tag("public")
                    Text("Selected people").tag("restricted")
                }
                Picker("Status", selection: $statusFilter) {
                    Text("All").tag("")
                    Text("Active").tag("active")
                    Text("Disabled").tag("disabled")
                    Text("Expired").tag("expired")
                }
            }
            .pickerStyle(.menu)
            Text(String.localizedStringWithFormat(
                String(localized: "%d shares", locale: PlannerApplicationLanguage.currentLocale),
                total
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func shareLinkRow(_ link: PlannerMediaLibraryShareLink) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: link.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(String.localizedStringWithFormat(
                        String(localized: "%d files", locale: PlannerApplicationLanguage.currentLocale),
                        link.itemCount
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                let isActive = link.isEnabled && !link.isExpired
                let activeBadgeColors = PlannerPalette.shareLinkActiveBadgeColors(for: colorScheme)
                HStack(spacing: 8) {
                    Text(link.visibility == "public" ? "Anyone with the link" : "Selected people")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.secondary.opacity(0.12), in: Capsule())
                    Text(statusTitle(for: link))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isActive ? activeBadgeColors.content : Color.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isActive ? activeBadgeColors.fill : Color.secondary.opacity(0.12),
                            in: Capsule()
                        )
                }
            }
            HStack(spacing: 12) {
                Text("Last viewed: \(link.lastViewedAt.map(shortDate) ?? "Never viewed")")
                Text("Views: \(link.viewCount)")
                Text("Downloads: \(link.downloadCount.map { String($0) } ?? "—")")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            Text("Created by: \(link.createdBy ?? "—") · Created on: \(link.createdAt.map(shortDate) ?? "—")")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack {
                if let url = link.url.flatMap(URL.init(string:)) {
                    HStack(spacing: 8) {
                        shareLinkFooterButton(
                            title: "Open",
                            accessibilityLabel: "Open share link",
                            systemImage: "arrow.up.right.square",
                            tint: PlannerPalette.primary
                        ) {
                            openURL(url)
                        }
                        shareLinkFooterButton(
                            title: "Copy link",
                            accessibilityLabel: "Copy share link",
                            systemImage: "doc.on.doc",
                            tint: PlannerPalette.primary
                        ) {
                            copyShareLink(url)
                        }
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    shareLinkFooterButton(
                        title: "Edit",
                        accessibilityLabel: "Edit share",
                        systemImage: "pencil",
                        tint: PlannerPalette.shareLinkActionIconColor(for: colorScheme)
                    ) {
                        editingLink = link
                    }
                    shareLinkFooterButton(
                        title: "Duplicate",
                        accessibilityLabel: "Duplicate share link",
                        systemImage: "doc.on.doc",
                        tint: PlannerPalette.shareLinkActionIconColor(for: colorScheme)
                    ) {
                        Task { await duplicate(link) }
                    }
                    shareLinkFooterButton(
                        title: "Delete",
                        accessibilityLabel: "Delete share link",
                        systemImage: "trash",
                        tint: .red
                    ) {
                        deletingLink = link
                    }
                }
                .disabled(activeActionID != nil)
            }
        }
        .padding(.vertical, 4)
    }

    @MainActor
    private func loadLinks() async {
        guard let companyID else {
            isLoading = false
            loadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isLoading = true
        loadError = nil
        isLoadingMore = false
        loadMoreError = nil
        page = 1
        lastPage = 1
        links = []
        defer { isLoading = false }
        do {
            let result = try await api.getMediaLibraryShareLinksPage(
                session: session,
                companyID: companyID,
                page: page,
                titleFilter: titleFilter,
                visibilityFilter: visibilityFilter,
                statusFilter: statusFilter
            )
            links = result.items
            total = result.total
            lastPage = max(1, result.pagination.lastPage)
            if page != result.pagination.currentPage {
                page = result.pagination.currentPage
            }
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    @MainActor
    private func loadNextPage() async {
        guard let companyID,
              !isLoading,
              !isLoadingMore,
              page < lastPage else {
            return
        }
        isLoadingMore = true
        loadMoreError = nil
        defer { isLoadingMore = false }
        do {
            let result = try await api.getMediaLibraryShareLinksPage(
                session: session,
                companyID: companyID,
                page: page + 1,
                titleFilter: titleFilter,
                visibilityFilter: visibilityFilter,
                statusFilter: statusFilter
            )
            var loadedIDs = Set(links.map(\.id))
            links.append(contentsOf: result.items.filter { loadedIDs.insert($0.id).inserted })
            page = result.pagination.currentPage
            lastPage = max(1, result.pagination.lastPage)
            total = result.total
        } catch is CancellationError {
            return
        } catch {
            loadMoreError = error.localizedDescription
        }
    }

    @MainActor
    private func duplicate(_ link: PlannerMediaLibraryShareLink) async {
        guard let companyID, activeActionID == nil else { return }
        activeActionID = link.id
        defer { activeActionID = nil }
        do {
            try await api.duplicateMediaLibraryShareLink(
                session: session,
                companyID: companyID,
                shareLinkID: link.id
            )
            actionMessage = String(localized: "Share link duplicated.")
            await loadLinks()
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    @MainActor
    private func delete(_ link: PlannerMediaLibraryShareLink) async {
        guard let companyID, activeActionID == nil else { return }
        activeActionID = link.id
        actionMessage = nil
        defer { activeActionID = nil }
        do {
            try await api.deleteMediaLibraryShareLink(
                session: session,
                companyID: companyID,
                shareLinkID: link.id
            )
            deletingLink = nil
            await loadLinks()
        } catch {
            actionMessage = error.localizedDescription
        }
    }

    private func statusTitle(for link: PlannerMediaLibraryShareLink) -> String {
        if !link.isEnabled { return String(localized: "Disabled") }
        if link.isExpired { return String(localized: "Expired") }
        return String(localized: "Active")
    }

    private func shortDate(_ value: String) -> String {
        String(value.prefix(10))
    }

    private func copyShareLink(_ url: URL) {
        UIPasteboard.general.string = url.absoluteString
        actionMessage = String(localized: "Link copied.")
    }

    private func shareLinkFooterButton(
        title: String,
        accessibilityLabel: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct FileLibraryShareLinkEditor: View {
    let link: PlannerMediaLibraryShareLink?
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let isNewShare: Bool
    let creationItemIDs: [Int]
    let creationFolderIDs: [Int]
    let onContentChanged: () -> Void
    let onSaved: () -> Void

    @State private var title: String
    @State private var isEnabled: Bool
    @State private var visibility: String
    @State private var allowedEmails: String
    @State private var notifyDownload: Bool
    @State private var notifyRead: Bool
    @State private var notifyComment: Bool
    @State private var allowComments: Bool
    @State private var allowDownloads: Bool
    @State private var allowVersions: Bool
    @State private var hasExpiration: Bool
    @State private var expirationDate: Date
    @State private var itemCount: Int
    @State private var isSaving = false
    @State private var error: String?

    @Environment(\.openURL) private var openURL

    init(
        link: PlannerMediaLibraryShareLink?,
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?,
        isNewShare: Bool = false,
        creationItemIDs: [Int] = [],
        creationFolderIDs: [Int] = [],
        initialTitle: String = "",
        onContentChanged: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.link = link
        self.api = api
        self.session = session
        self.companyID = companyID
        self.isNewShare = isNewShare
        self.creationItemIDs = creationItemIDs
        self.creationFolderIDs = creationFolderIDs
        self.onContentChanged = onContentChanged
        self.onSaved = onSaved
        _title = State(initialValue: initialTitle.isEmpty ? (link?.title ?? "") : initialTitle)
        _isEnabled = State(initialValue: link?.isEnabled ?? true)
        _visibility = State(initialValue: link?.visibility ?? "public")
        _allowedEmails = State(initialValue: link?.allowedEmails.joined(separator: "\n") ?? "")
        _notifyDownload = State(initialValue: link?.notifyDownload ?? false)
        _notifyRead = State(initialValue: link?.notifyRead ?? false)
        _notifyComment = State(initialValue: link?.notifyComment ?? false)
        _allowComments = State(initialValue: link?.allowComments ?? true)
        _allowDownloads = State(initialValue: link?.allowDownloads ?? true)
        _allowVersions = State(initialValue: link?.allowVersions ?? true)
        let expiration = link?.expiresAt.flatMap(Self.date(from:))
        _hasExpiration = State(initialValue: expiration != nil)
        _expirationDate = State(initialValue: expiration ?? Date())
        _itemCount = State(initialValue: link?.itemCount ?? creationItemIDs.count)
    }

    var body: some View {
        Form {
                Section("Link") {
                    TextField("Title", text: $title)
                    Toggle("Enabled", isOn: $isEnabled)
                    if let url = link?.url, !url.isEmpty {
                        TextField("Share URL", text: .constant(url))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textSelection(.enabled)
                    }
                }

                Section("Visibility") {
                    Picker("Who can access", selection: $visibility) {
                        Text("Anyone with the link").tag("public")
                        Text("Selected people").tag("restricted")
                    }
                    if visibility == "restricted" {
                        TextField("Allowed email addresses", text: $allowedEmails, axis: .vertical)
                            .lineLimit(3...8)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Text("Enter one address per line or separate addresses with commas.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Notifications") {
                    Toggle("Notify on download", isOn: $notifyDownload)
                    Toggle("Notify when recipient opens email or link", isOn: $notifyRead)
                    Toggle("Notify on comment", isOn: $notifyComment)
                }

                Section("Permissions") {
                    Toggle("Allow comments", isOn: $allowComments)
                    Toggle("Allow downloads", isOn: $allowDownloads)
                    Toggle("Allow new versions", isOn: $allowVersions)
                }

                Section("Expiration") {
                    Toggle("Set expiration", isOn: $hasExpiration)
                    if hasExpiration {
                        DatePicker(
                            "Expires at",
                            selection: $expirationDate,
                            displayedComponents: [.date, .hourAndMinute]
                        )
                    }
                }
                if let error {
                    Section {
                        Text(verbatim: error)
                            .foregroundStyle(.red)
                    }
                }
        }
        .navigationTitle(isNewShare ? "Create share" : "Edit share")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .confirmationAction) {
                if !isNewShare, let link {
                    NavigationLink {
                        FileLibraryShareLinkContentsView(
                            api: api,
                            session: session,
                            companyID: companyID,
                            shareLinkID: link.id,
                            itemCount: $itemCount,
                            onContentChanged: onContentChanged
                        )
                    } label: {
                        Image(systemName: "eye")
                    }
                    .accessibilityLabel("Files and folders")
                }
                if let url = link?.url, !url.isEmpty {
                    Button("Copy Link") {
                        UIPasteboard.general.string = url
                    }
                    .disabled(isSaving)
                }
                Button(isSaving ? "Saving…" : "Save") { Task { await save() } }
                    .disabled(isSaving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @MainActor
    private func save() async {
        guard let companyID else {
            error = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            if isNewShare {
                _ = try await api.createMediaLibraryShareLink(
                    session: session,
                    companyID: companyID,
                    itemIDs: creationItemIDs,
                    folderIDs: creationFolderIDs,
                    title: title,
                    isEnabled: isEnabled,
                    visibility: visibility,
                    allowedEmails: parsedAllowedEmails,
                    notifyDownload: notifyDownload,
                    notifyRead: notifyRead,
                    notifyComment: notifyComment,
                    allowComments: allowComments,
                    allowDownloads: allowDownloads,
                    allowVersions: allowVersions,
                    expiresAt: hasExpiration ? Self.string(from: expirationDate) : nil
                )
            } else {
                guard let link else {
                    throw PlannerAPIError.invalidResponse("The share-link draft is unavailable.")
                }
                try await api.updateMediaLibraryShareLink(
                    session: session,
                    companyID: companyID,
                    link: link,
                    title: title,
                    isEnabled: isEnabled,
                    visibility: visibility,
                    allowedEmails: parsedAllowedEmails,
                    notifyDownload: notifyDownload,
                    notifyRead: notifyRead,
                    notifyComment: notifyComment,
                    allowComments: allowComments,
                    allowDownloads: allowDownloads,
                    allowVersions: allowVersions,
                    expiresAt: hasExpiration ? Self.string(from: expirationDate) : nil
                )
            }
            onSaved()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var parsedAllowedEmails: [String] {
        allowedEmails
            .components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func date(from value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }

    private static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}
