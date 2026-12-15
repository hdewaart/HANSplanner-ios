import SwiftUI
import UIKit

struct FileLibraryView: View {
    let session: PlannerSession
    let isVisible: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var search = ""
    @State private var submittedSearch = ""
    @State private var folderID: Int?
    @State private var currentFolder: PlannerMediaLibraryFolder?
    @State private var folders: [PlannerMediaLibraryFolder] = []
    @State private var files: [PlannerMediaLibraryItem] = []
    @State private var page = 1
    @State private var lastPage = 1
    @State private var refreshID = 0
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let api = PlannerAPI()

    private var companyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var pageTaskID: String {
        "\(companyID ?? 0):\(submittedSearch):\(folderID ?? 0):\(page):\(refreshID):\(isVisible):\(scenePhase == .active)"
    }

    private var realtimeTaskID: String {
        "\(companyID ?? 0):\(isVisible):\(scenePhase == .active)"
    }

    var body: some View {
        NavigationStack {
            libraryContent
                .navigationTitle("File Library")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $search, prompt: "Search files and folders")
                .toolbar {
                    if let company = session.activeCompany {
                        ToolbarItem(placement: .topBarLeading) {
                            Text(verbatim: company.shortName.isEmpty ? company.name : company.shortName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            page = 1
                            refreshID += 1
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("Refresh files")
                    }
                }
                .navigationDestination(for: Int.self) { itemID in
                    FileLibraryDetailsView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        itemID: itemID,
                        realtimeRefreshID: refreshID
                    )
                }
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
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
        } else if files.isEmpty && folders.isEmpty && !isLoading {
            ContentUnavailableView("No files or folders were found.", systemImage: "folder")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if let currentFolder {
                        HStack(spacing: 12) {
                            Button {
                                folderID = currentFolder.parentID
                                page = 1
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                            }
                            .buttonStyle(.bordered)
                            Text(verbatim: currentFolder.name)
                                .font(.headline)
                                .lineLimit(1)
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

                    ForEach(folders) { folder in
                        folderRow(folder)
                    }
                    ForEach(files) { file in
                        fileRow(file)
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
                    } else if page < lastPage {
                        Button("Load more files") {
                            page += 1
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(16)
            }
            .refreshable {
                await loadPage(requestedPage: 1)
            }
        }
    }

    private func folderRow(_ folder: PlannerMediaLibraryFolder) -> some View {
        Button {
            folderID = folder.id
            search = ""
            submittedSearch = ""
            page = 1
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.title3)
                    .foregroundStyle(PlannerPalette.primary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: folder.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let path = folder.path, !path.isEmpty {
                        Text(verbatim: path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlannerPalette.cardFill(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private func fileRow(_ file: PlannerMediaLibraryItem) -> some View {
        NavigationLink(value: file.id) {
            HStack(spacing: 12) {
                Image(systemName: file.mimeType?.lowercased().hasPrefix("image/") == true
                    ? "photo"
                    : "doc")
                    .font(.title3)
                    .foregroundStyle(PlannerPalette.primary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: file.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(verbatim: file.downloadFilename)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let detail = [file.sizeHuman, file.folderPath]
                        .compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) })
                        .first(where: { !$0.isEmpty }) {
                        Text(verbatim: detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlannerPalette.cardFill(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    @MainActor
    private func loadPage(requestedPage: Int? = nil) async {
        guard isVisible, scenePhase == .active else { return }
        guard let companyID else {
            files = []
            folders = []
            currentFolder = nil
            errorMessage = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }

        let requestedPage = requestedPage ?? page
        isLoading = true
        if requestedPage == 1 {
            errorMessage = nil
        }
        defer { isLoading = false }

        do {
            let response = try await api.getMediaLibraryPage(
                session: session,
                companyID: companyID,
                search: submittedSearch,
                folderID: folderID,
                page: requestedPage
            )
            guard !Task.isCancelled else { return }
            if requestedPage == 1 {
                files = response.items
            } else {
                var existingIDs = Set(files.map(\.id))
                files.append(contentsOf: response.items.filter { existingIDs.insert($0.id).inserted })
            }
            folders = response.folders
            currentFolder = response.currentFolder
            page = response.currentPage
            lastPage = response.lastPage
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct FileLibraryDetailsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let itemID: Int
    let realtimeRefreshID: Int

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var file: PlannerMediaLibraryItem?
    @State private var previewImage: UIImage?
    @State private var isLoading = true
    @State private var isPreviewLoading = false
    @State private var isDownloading = false
    @State private var errorMessage: String?
    @State private var previewError: String?
    @State private var downloadError: String?
    @State private var sharedFile: SharedFile?

    var body: some View {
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
        .navigationTitle(
            Text(verbatim: file?.title ?? String(
                localized: "File details",
                locale: locale
            ))
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let file {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await download(file) }
                    } label: {
                        if isDownloading {
                            ProgressView()
                        } else {
                            Image(systemName: "square.and.arrow.down")
                        }
                    }
                    .accessibilityLabel("Download")
                    .disabled(isDownloading)
                }
            }
        }
        .sheet(item: $sharedFile) { sharedFile in
            FileLibraryShareSheet(url: sharedFile.url)
                .presentationDetents([.medium, .large])
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .task(id: "\(companyID ?? 0):\(itemID):\(realtimeRefreshID)") {
            await loadFile()
        }
    }

    private func fileDetails(_ file: PlannerMediaLibraryItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if file.mimeType?.lowercased().hasPrefix("image/") == true {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Preview")
                            .font(.headline)
                            .foregroundStyle(PlannerPalette.primary)
                        if let previewImage {
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                                .frame(maxHeight: 360)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else if isPreviewLoading {
                            ProgressView()
                                .frame(maxWidth: .infinity, minHeight: 140)
                        } else {
                            Text(verbatim: previewError ?? String(
                                localized: "No image preview is available.",
                                locale: locale
                            ))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlannerPalette.cardFill(for: colorScheme),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                }

                if let downloadError {
                    Text(verbatim: downloadError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("File details")
                        .font(.headline)
                        .foregroundStyle(PlannerPalette.primary)
                    metadataRow("Filename", value: file.downloadFilename)
                    if let fileExtension = file.fileExtension, !fileExtension.isEmpty {
                        metadataRow("Type", value: fileExtension.uppercased())
                    } else if let mimeType = file.mimeType, !mimeType.isEmpty {
                        metadataRow("Type", value: mimeType)
                    }
                    if let size = file.sizeHuman, !size.isEmpty {
                        metadataRow("Size", value: size)
                    } else if let bytes = file.sizeBytes {
                        metadataRow("Size", value: ByteCountFormatter.string(
                            fromByteCount: Int64(bytes),
                            countStyle: .file
                        ))
                    }
                    if let fileDescription = file.fileDescription, !fileDescription.isEmpty {
                        metadataRow("Description", value: fileDescription)
                    }
                    if let folderPath = file.folderPath, !folderPath.isEmpty {
                        metadataRow("Folder path", value: folderPath)
                    }
                    if let projectNumber = file.projectNumber, !projectNumber.isEmpty {
                        metadataRow("Project number", value: projectNumber)
                    }
                    if let uploadedBy = file.uploadedBy, !uploadedBy.isEmpty {
                        metadataRow("Uploaded by", value: uploadedBy)
                    }
                    if let uploadedAt = PlannerDateFormatting.displayDate(file.uploadedAt, locale: locale) {
                        metadataRow("Uploaded at", value: uploadedAt)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlannerPalette.cardFill(for: colorScheme),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
            }
            .padding(16)
        }
    }

    private func metadataRow(_ label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.body)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        do {
            let loadedFile = try await api.getMediaLibraryDetails(
                session: session,
                companyID: companyID,
                itemID: itemID
            )
            guard !Task.isCancelled else { return }
            file = loadedFile
            isLoading = false
            guard loadedFile.mimeType?.lowercased().hasPrefix("image/") == true else { return }

            isPreviewLoading = true
            defer { isPreviewLoading = false }
            do {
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
