import SwiftUI

@MainActor
struct FileLibraryTransferRequest: Identifiable {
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

struct FileLibraryDestinationPicker: View {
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

