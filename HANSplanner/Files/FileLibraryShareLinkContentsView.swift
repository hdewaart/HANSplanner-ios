import SwiftUI

struct FileLibraryShareLinkContentsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let shareLinkID: Int
    @Binding var itemCount: Int
    let onContentChanged: () -> Void

    @State private var contents: PlannerMediaLibraryShareLinkContents?
    @State private var search = ""
    @State private var isLoading = true
    @State private var isRemoving = false
    @State private var error: String?
    @State private var pendingRemoval: ShareLinkContentRemoval?

    private var filteredFolders: [String] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return (contents?.folderPaths ?? []).filter {
            query.isEmpty || $0.localizedCaseInsensitiveContains(query)
        }
    }

    private var filteredFiles: [PlannerMediaLibraryShareLinkContentItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return (contents?.items ?? []).filter {
            query.isEmpty ||
                $0.title.localizedCaseInsensitiveContains(query) ||
                ($0.folderPath ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        List {
            if let error {
                Section {
                    Text(verbatim: error)
                        .foregroundStyle(.red)
                    Button("Try again") { Task { await load() } }
                }
            }

            if isLoading && contents == nil {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else {
                if !filteredFolders.isEmpty {
                    Section("Folders") {
                        ForEach(filteredFolders, id: \.self) { path in
                            folderRow(path)
                        }
                    }
                }
                if !filteredFiles.isEmpty {
                    Section("Files") {
                        ForEach(filteredFiles) { item in
                            fileRow(item)
                        }
                    }
                }
                if filteredFolders.isEmpty && filteredFiles.isEmpty && !isLoading {
                    ContentUnavailableView(
                        "No linked files or folders",
                        systemImage: "folder",
                        description: Text("This share link has no matching content.")
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $search, prompt: "Search linked files and folders")
        .navigationTitle("Files and folders")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .confirmationDialog(
            "Remove from share link?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ),
            presenting: pendingRemoval
        ) { target in
            Button("Remove", role: .destructive) {
                Task { await remove(target) }
            }
            .disabled(isRemoving)
            Button("Cancel", role: .cancel) { pendingRemoval = nil }
        } message: { target in
            Text(target.isFolder
                ? "Remove “\(target.name)” and its contents from this share link?"
                : "Remove “\(target.name)” from this share link?")
        }
    }

    @ViewBuilder
    private func folderRow(_ path: String) -> some View {
        let folderID = contents?.folderIDsByPath[path]
        VStack(alignment: .leading, spacing: 3) {
            Text(path.components(separatedBy: "/").last ?? path)
                .font(.body.weight(.semibold))
            Text(path)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if let folderID {
                Button(role: .destructive) {
                    pendingRemoval = ShareLinkContentRemoval(
                        id: folderID,
                        name: path.components(separatedBy: "/").last ?? path,
                        isFolder: true
                    )
                } label: {
                    Label("Remove", systemImage: "trash")
                }
                .disabled(isRemoving)
            }
        }
    }

    private func fileRow(_ item: PlannerMediaLibraryShareLinkContentItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: item.title)
                .font(.body.weight(.semibold))
            if let folderPath = item.folderPath, !folderPath.isEmpty {
                Text(verbatim: folderPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let size = item.sizeHuman, !size.isEmpty {
                Text(verbatim: size)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingRemoval = ShareLinkContentRemoval(
                    id: item.id,
                    name: item.title,
                    isFolder: false
                )
            } label: {
                Label("Remove", systemImage: "trash")
            }
            .disabled(isRemoving)
        }
    }

    @MainActor
    private func load() async {
        guard let companyID else {
            error = String(localized: "Your account has no available company.")
            isLoading = false
            return
        }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            contents = try await api.getMediaLibraryShareLinkContents(
                session: session,
                companyID: companyID,
                shareLinkID: shareLinkID
            )
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    @MainActor
    private func remove(_ target: ShareLinkContentRemoval) async {
        guard let companyID else { return }
        isRemoving = true
        error = nil
        defer { isRemoving = false }
        do {
            if target.isFolder {
                itemCount = try await api.removeMediaLibraryShareLinkFolder(
                    session: session,
                    companyID: companyID,
                    shareLinkID: shareLinkID,
                    folderID: target.id
                )
            } else {
                itemCount = try await api.removeMediaLibraryShareLinkItem(
                    session: session,
                    companyID: companyID,
                    shareLinkID: shareLinkID,
                    itemID: target.id
                )
            }
            pendingRemoval = nil
            onContentChanged()
            await load()
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
            pendingRemoval = nil
        }
    }
}

private struct ShareLinkContentRemoval {
    let id: Int
    let name: String
    let isFolder: Bool
}
