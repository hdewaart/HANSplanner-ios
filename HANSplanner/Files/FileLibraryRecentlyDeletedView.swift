import SwiftUI

struct FileLibraryRecentlyDeletedView: View {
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

