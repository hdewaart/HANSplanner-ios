import SwiftUI

struct FileLibraryShareLinksPicker: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let itemIDs: [Int]
    let folderIDs: [Int]
    let initialTitle: String
    let createImmediately: Bool
    let onAdded: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var links: [PlannerMediaLibraryShareLink] = []
    @State private var searchQuery = ""
    @State private var isLoading = true
    @State private var isAdding = false
    @State private var errorMessage: String?
    @State private var addErrorMessage: String?
    @State private var creationDraft: ShareLinkCreationDraft?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Button {
                    beginCreateLink()
                } label: {
                    HStack {
                        PlannerAddIcon(color: .white)
                        Text("Create Share Link")
                    }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(PlannerPalette.primary)
                .padding(.horizontal)
                .padding(.top, 8)
                .disabled(isAdding)

                List {
                    Section("Existing Share Links") {
                        if isLoading {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                        } else if let errorMessage {
                            ContentUnavailableView {
                                Label("Share links unavailable", systemImage: "link")
                            } description: {
                                Text(verbatim: errorMessage)
                            } actions: {
                                Button("Try again") {
                                    Task { await loadLinks() }
                                }
                            }
                        } else if links.isEmpty {
                            Text("There are no available share links.")
                                .foregroundStyle(.secondary)
                        } else if filteredLinks.isEmpty {
                            ContentUnavailableView(
                                "No share links match your search.",
                                systemImage: "magnifyingglass"
                            )
                        } else {
                            ForEach(filteredLinks) { link in
                                Button {
                                    Task { await addItems(to: link) }
                                } label: {
                                    HStack {
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.secondary)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(verbatim: link.title)
                                                .foregroundStyle(.primary)
                                            Text(String.localizedStringWithFormat(
                                                String(
                                                    localized: "%d files",
                                                    locale: PlannerApplicationLanguage.currentLocale
                                                ),
                                                link.itemCount
                                            ))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        if isAdding {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "chevron.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .disabled(isAdding)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .searchable(text: $searchQuery, prompt: "Search share links…")
            }
            .navigationTitle("Add to Share Links")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isAdding)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isAdding)
                }
            }
            .task {
                if createImmediately {
                    beginCreateLink()
                }
                await loadLinks()
            }
            .navigationDestination(
                isPresented: Binding(
                    get: { creationDraft != nil },
                    set: { if !$0 { creationDraft = nil } }
                )
            ) {
                if let creationDraft {
                    FileLibraryShareLinkEditor(
                        link: nil,
                        api: api,
                        session: session,
                        companyID: companyID,
                        isNewShare: true,
                        creationItemIDs: creationDraft.itemIDs,
                        creationFolderIDs: creationDraft.folderIDs,
                        initialTitle: creationDraft.title,
                        onContentChanged: { Task { await loadLinks() } },
                        onSaved: {
                            onAdded()
                            self.creationDraft = nil
                            dismiss()
                        }
                    )
                }
            }
            .alert(
                "Share Link Error",
                isPresented: Binding(
                    get: { addErrorMessage != nil },
                    set: {
                        if !$0 {
                            addErrorMessage = nil
                        }
                    }
                )
            ) {
                Button("OK", role: .cancel) {
                    addErrorMessage = nil
                }
            } message: {
                Text(verbatim: addErrorMessage ?? "")
            }
        }
    }

    private var filteredLinks: [PlannerMediaLibraryShareLink] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return links }
        return links.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    @MainActor
    private func loadLinks() async {
        guard let companyID else {
            isLoading = false
            errorMessage = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            links = try await api.getMediaLibraryShareLinks(
                session: session,
                companyID: companyID
            )
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func addItems(to link: PlannerMediaLibraryShareLink) async {
        guard let companyID else {
            errorMessage = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isAdding = true
        addErrorMessage = nil
        defer { isAdding = false }
        do {
            try await api.addMediaLibraryItemsToShareLink(
                session: session,
                companyID: companyID,
                shareLinkID: link.id,
                itemIDs: itemIDs,
                folderIDs: folderIDs
            )
            onAdded()
            dismiss()
        } catch is CancellationError {
            return
        } catch {
            addErrorMessage = error.localizedDescription
        }
    }

    private func beginCreateLink() {
        let trimmedTitle = initialTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        creationDraft = ShareLinkCreationDraft(
            itemIDs: itemIDs,
            folderIDs: folderIDs,
            title: trimmedTitle.isEmpty ? String(localized: "Share link") : trimmedTitle
        )
    }
}

private struct ShareLinkCreationDraft: Identifiable {
    let id = UUID()
    let itemIDs: [Int]
    let folderIDs: [Int]
    let title: String
}
