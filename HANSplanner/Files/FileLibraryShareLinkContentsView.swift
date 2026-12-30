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
    @State private var currentFolderPath = ""
    @State private var isLoading = true
    @State private var isRemoving = false
    @State private var error: String?
    @State private var pendingRemoval: ShareLinkContentRemoval?

    private var filteredFolders: [PlannerMediaLibraryFolder] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let allPaths = Set(contents?.folderPaths ?? [])
        let rootPaths: Set<String>
        if let explicitRootPaths = contents?.rootFolderPaths, !explicitRootPaths.isEmpty {
            rootPaths = Set(explicitRootPaths)
        } else {
            rootPaths = Set(allPaths.filter { path in
                let parent = parentFolderPath(path)
                return parent.isEmpty || !allPaths.contains(parent)
            })
        }
        return (contents?.folders ?? []).filter { folder in
            let path = folder.path ?? ""
            let parent = parentFolderPath(path)
            let isAtCurrentLevel = currentFolderPath.isEmpty
                ? rootPaths.contains(path)
                : parent == currentFolderPath
            return isAtCurrentLevel && (
                query.isEmpty
                    || folder.name.localizedCaseInsensitiveContains(query)
                    || path.localizedCaseInsensitiveContains(query)
            )
        }
    }

    private var filteredFiles: [PlannerMediaLibraryItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return (contents?.items ?? []).filter {
            ($0.folderPath ?? "") == currentFolderPath && (
                query.isEmpty ||
                    $0.title.localizedCaseInsensitiveContains(query) ||
                    ($0.folderPath ?? "").localizedCaseInsensitiveContains(query)
            )
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: error)
                            .foregroundStyle(.red)
                        Button("Try again") { Task { await load() } }
                    }
                }

                if isLoading && contents == nil {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else {
                    Text(String.localizedStringWithFormat(
                        String(localized: "%d files", locale: PlannerApplicationLanguage.currentLocale),
                        itemCount
                    ))
                    .font(.headline)

                    if !currentFolderPath.isEmpty {
                        let pathComponents = currentFolderPath.split(separator: "/").map(String.init)
                        HStack(spacing: 4) {
                            Button("Files") { currentFolderPath = "" }
                            ForEach(pathComponents.indices, id: \.self) { index in
                                Text("›").foregroundStyle(.secondary)
                                let path = pathComponents.prefix(index + 1).joined(separator: "/")
                                Button(pathComponents[index]) { currentFolderPath = path }
                                    .lineLimit(1)
                            }
                        }
                        .font(.subheadline)
                    }

                    if !filteredFolders.isEmpty {
                        Text("Folders")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                            ForEach(filteredFolders) { folder in
                                ShareLinkFolderCard(
                                    folder: folder,
                                    api: api,
                                    session: session,
                                    companyID: companyID,
                                    onOpen: { currentFolderPath = folder.path ?? "" }
                                ) {
                                    pendingRemoval = ShareLinkContentRemoval(
                                        id: folder.id,
                                        name: folder.name,
                                        isFolder: true
                                    )
                                }
                            }
                        }
                    }

                    if !filteredFiles.isEmpty {
                        Text("Files")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                            ForEach(filteredFiles) { item in
                                ShareLinkFileCard(
                                    item: item,
                                    api: api,
                                    session: session,
                                    companyID: companyID
                                ) {
                                    pendingRemoval = ShareLinkContentRemoval(
                                        id: item.id,
                                        name: item.title,
                                        isFolder: false
                                    )
                                }
                            }
                        }
                    }

                    if filteredFolders.isEmpty && filteredFiles.isEmpty && !isLoading {
                        ContentUnavailableView(
                            "No linked files or folders",
                            systemImage: "folder",
                            description: Text("This share link has no matching content.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
        }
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
            let result = try await api.getMediaLibraryShareLinkContents(
                session: session,
                companyID: companyID,
                shareLinkID: shareLinkID
            )
            contents = result
            while !currentFolderPath.isEmpty && !result.folderPaths.contains(currentFolderPath) {
                currentFolderPath = parentFolderPath(currentFolderPath)
            }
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

private func parentFolderPath(_ path: String) -> String {
    guard let separator = path.lastIndex(of: "/") else { return "" }
    return String(path[..<separator])
}

private struct ShareLinkContentRemoval {
    let id: Int
    let name: String
    let isFolder: Bool
}

private struct ShareLinkFolderCard: View {
    let folder: PlannerMediaLibraryFolder
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let onOpen: () -> Void
    let onRemove: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var fileCount: String {
        folder.itemCount == 1 ? "1 file" : "\(folder.itemCount) files"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FileLibraryFolderPreview(
                folder: folder,
                api: api,
                session: session,
                companyID: companyID
            )
            Text(verbatim: folder.name)
                .font(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Text(verbatim: fileCount)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                removeMenu
            }
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                if let uploadedBy = folder.uploadedBy, !uploadedBy.isEmpty {
                    Text("Uploader: \(uploadedBy)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let uploadedAt = fileLibraryDateTime(folder.uploadedAt) {
                    Text("\(Text("Uploaded")): \(uploadedAt)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(8)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        .padding(.top, 18)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .accessibilityAddTraits(.isButton)
        .overlay(alignment: .topLeading) {
            FileLibraryFolderTabShape()
                .fill(PlannerPalette.primary.opacity(0.22))
                .overlay {
                    FileLibraryFolderTabShape()
                        .stroke(PlannerPalette.primary.opacity(0.55), lineWidth: 1)
                }
                .frame(width: 96, height: 18)
                .padding(.leading, 16)
        }
    }

    private var removeMenu: some View {
        Menu {
            Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
        } label: {
            Image(systemName: "ellipsis.vertical")
                .font(.title3)
                .foregroundStyle(.primary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More actions")
    }
}

private struct ShareLinkFileCard: View {
    let item: PlannerMediaLibraryItem
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let onRemove: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isScrubbing = false
    @State private var isDragScrubbing = false
    @State private var scrubProgress: CGFloat = 0

    private var metadata: String {
        [
            item.width.flatMap { width in item.height.map { "\(width)×\($0)" } },
            item.sizeHuman
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 0) {
            FileLibraryThumbnail(
                file: item,
                api: api,
                session: session,
                companyID: companyID,
                isScrubbing: $isScrubbing,
                isDragScrubbing: $isDragScrubbing,
                scrubProgress: $scrubProgress
            )
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: item.title)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(verbatim: metadata.isEmpty ? (item.folderPath ?? "") : metadata)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    removeMenu
                }
                Divider()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Uploader: \(item.uploadedBy ?? "Unknown")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let uploadedAt = fileLibraryDateTime(item.uploadedAt) {
                        Text("\(Text("Uploaded")): \(uploadedAt)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }

    private var removeMenu: some View {
        Menu {
            Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
        } label: {
            Image(systemName: "ellipsis.vertical")
                .font(.title3)
                .foregroundStyle(.primary)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More actions")
    }
}
