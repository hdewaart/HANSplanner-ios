import Foundation

private struct MediaLibraryItemEnvelope: Decodable {
    let mediaLibraryItem: PlannerMediaLibraryItem
}

private struct MediaLibraryItemUpdateEnvelope: Decodable {
    let success: Bool
    let mediaLibraryItem: PlannerMediaLibraryItem
}

private struct MediaLibraryRelationsEnvelope: Decodable {
    let data: [PlannerMediaLibraryRelation]
    let currentPage: Int
    let lastPage: Int

    private enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerMediaLibraryRelation].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct AdvertiserSuggestionsEnvelope: Decodable {
    struct Option: Decodable {
        let value: String
    }

    let data: [Option]
}

private struct MediaLibraryFolderEnvelope: Decodable {
    let folder: PlannerMediaLibraryFolder
}

struct PlannerMediaLibraryExport: Decodable {
    let id: Int
    let status: String
    let downloadURL: String?
    let errorMessage: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case status
        case downloadURL = "download_url"
        case errorMessage = "error_message"
    }
}

private struct MediaLibraryExportEnvelope: Decodable {
    let data: PlannerMediaLibraryExport
}

private struct MediaLibraryFolderTreeReply: Decodable {
    let folders: [PlannerMediaLibraryFolder]
}

private struct MediaLibraryShareLinkCreateReply: Decodable {
    let shareLinkID: Int

    private enum CodingKeys: String, CodingKey {
        case shareLinkID = "share_link_id"
    }
}

struct PlannerMediaLibraryShareLink: Decodable, Identifiable {
    let id: Int
    let title: String
    let itemCount: Int
    let url: String?
    let visibility: String
    let isEnabled: Bool
    let isExpired: Bool
    let allowedEmails: [String]
    let notifyDownload: Bool
    let notifyRead: Bool
    let notifyComment: Bool
    let allowComments: Bool
    let allowDownloads: Bool
    let allowVersions: Bool
    let expiresAt: String?
    let lastViewedAt: String?
    let viewCount: Int
    let downloadCount: Int?
    let createdBy: String?
    let createdAt: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case itemCount = "item_count"
        case url
        case visibility
        case isEnabled = "is_enabled"
        case isExpired = "is_expired"
        case allowedEmails = "allowed_emails"
        case notifyDownload = "notify_download"
        case notifyRead = "notify_read"
        case notifyComment = "notify_comment"
        case allowComments = "allow_comments"
        case allowDownloads = "allow_downloads"
        case allowVersions = "allow_versions"
        case expiresAt = "expires_at"
        case lastViewedAt = "last_viewed_at"
        case viewCount = "view_count"
        case downloadCount = "download_count"
        case createdBy = "created_by"
        case createdAt = "created_at"
    }
}

struct PlannerMediaLibraryShareLinkContents: Decodable {
    let folderPaths: [String]
    let rootFolderPaths: [String]
    let folderIDsByPath: [String: Int]
    let folders: [PlannerMediaLibraryFolder]
    let items: [PlannerMediaLibraryItem]

    private enum CodingKeys: String, CodingKey {
        case folderPaths = "folder_paths"
        case rootFolderPaths = "root_folder_paths"
        case folderIDsByPath = "folder_ids_by_path"
        case folders
        case items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folderPaths = try container.decodeIfPresent([String].self, forKey: .folderPaths) ?? []
        rootFolderPaths = try container.decodeIfPresent([String].self, forKey: .rootFolderPaths) ?? []
        folderIDsByPath = try container.decodeIfPresent([String: Int].self, forKey: .folderIDsByPath) ?? [:]
        folders = try container.decodeIfPresent([PlannerMediaLibraryFolder].self, forKey: .folders) ?? []
        items = try container.decodeIfPresent([PlannerMediaLibraryItem].self, forKey: .items) ?? []
    }
}

struct PlannerMediaLibraryShareLinksPage: Decodable {
    let items: [PlannerMediaLibraryShareLink]
    let total: Int
    let pagination: Pagination

    struct Pagination: Decodable {
        let currentPage: Int
        let lastPage: Int

        private enum CodingKeys: String, CodingKey {
            case currentPage = "current_page"
            case lastPage = "last_page"
        }
    }
}

private struct MediaLibraryShareLinkAddReply: Decodable {
    let itemCount: Int

    private enum CodingKeys: String, CodingKey {
        case itemCount = "item_count"
    }
}

private struct MediaLibraryShareLinkRemovalReply: Decodable {
    let itemCount: Int

    private enum CodingKeys: String, CodingKey {
        case itemCount = "item_count"
    }
}

private struct MediaLibraryQueuedReply: Decodable {
    let queued: Bool
    let message: String?
}

private struct MediaLibraryMutationReply: Decodable {
    let success: Bool
    let message: String?
}

private struct MediaLibraryMessageEnvelope: Decodable {
    let message: String?
}

private struct MediaLibraryBulkDeleteReply: Decodable {
    let count: Int?
    let message: String?
}

private struct MediaLibraryUploadReply: Decodable {
    let success: Bool
    let fileUUID: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case success
        case fileUUID = "file_uuid"
        case message
    }
}

extension PlannerAPI {
    func getMediaLibraryPage(
        session: PlannerSession,
        companyID: Int,
        search: String,
        folderID: Int?,
        page: Int = 1,
        perPage: Int = 30,
        sortOverride: String? = nil,
        sortByOverride: String? = nil,
        sortDirectionOverride: String? = nil,
        foldersInItemOrderOverride: Bool? = nil
    ) async throws -> PlannerMediaLibraryPage {
        var queryItems = [
            URLQueryItem(name: "page", value: String(max(1, page))),
            URLQueryItem(name: "per_page", value: String(max(1, perPage)))
        ]
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "q", value: search))
        }
        if let folderID {
            queryItems.append(URLQueryItem(name: "folder_id", value: String(folderID)))
        }
        if let sortOverride {
            queryItems.append(URLQueryItem(name: "sort", value: sortOverride))
        }
        if let sortByOverride {
            queryItems.append(URLQueryItem(name: "sort_by", value: sortByOverride))
        }
        if let sortDirectionOverride {
            queryItems.append(URLQueryItem(name: "sort_dir", value: sortDirectionOverride))
        }
        if let foldersInItemOrderOverride {
            queryItems.append(
                URLQueryItem(name: "folders_in_item_order", value: foldersInItemOrderOverride ? "1" : "0")
            )
        }
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library",
            queryItems: queryItems,
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func getMediaLibraryShareLinks(
        session: PlannerSession,
        companyID: Int,
        search: String = ""
    ) async throws -> [PlannerMediaLibraryShareLink] {
        let page = try await getMediaLibraryShareLinksPage(
            session: session,
            companyID: companyID,
            search: search
        )
        return page.items
    }

    func createMediaLibraryShareLink(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        folderIDs: [Int],
        title: String,
        isEnabled: Bool,
        visibility: String,
        allowedEmails: [String],
        notifyDownload: Bool,
        notifyRead: Bool,
        notifyComment: Bool,
        allowComments: Bool,
        allowDownloads: Bool,
        allowVersions: Bool,
        expiresAt: String?
    ) async throws -> Int {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-link",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [:]
        if !itemIDs.isEmpty {
            payload["item_ids"] = itemIDs
        }
        if !folderIDs.isEmpty {
            payload["folder_ids"] = folderIDs
        }
        payload["title"] = title.trimmingCharacters(in: .whitespacesAndNewlines)
        payload["is_enabled"] = isEnabled
        payload["visibility"] = visibility
        payload["allowed_emails"] = allowedEmails
        payload["notify_download"] = notifyDownload
        payload["notify_read"] = notifyRead
        payload["notify_comment"] = notifyComment
        payload["allow_comments"] = allowComments
        payload["allow_downloads"] = allowDownloads
        payload["allow_versions"] = allowVersions
        payload["expires_at"] = expiresAt.map { $0 as Any } ?? NSNull()
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let reply: MediaLibraryShareLinkCreateReply = try await perform(request)
        guard reply.shareLinkID > 0 else {
            throw PlannerAPIError.invalidResponse("The new share-link response did not contain a valid link ID.")
        }
        return reply.shareLinkID
    }

    func getMediaLibraryShareLinksPage(
        session: PlannerSession,
        companyID: Int,
        search: String = "",
        page: Int = 1,
        titleFilter: String = "",
        visibilityFilter: String = "",
        statusFilter: String = ""
    ) async throws -> PlannerMediaLibraryShareLinksPage {
        var queryItems = [
            URLQueryItem(name: "page", value: String(max(1, page))),
            URLQueryItem(name: "sortBy", value: "created_at"),
            URLQueryItem(name: "sortDir", value: "desc")
        ]
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: search))
        }
        if !titleFilter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "filters[title]", value: titleFilter))
        }
        if !visibilityFilter.isEmpty {
            queryItems.append(URLQueryItem(name: "filters[visibility]", value: visibilityFilter))
        }
        if !statusFilter.isEmpty {
            queryItems.append(URLQueryItem(name: "filters[is_expired]", value: statusFilter))
        }
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links",
            queryItems: queryItems,
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func updateMediaLibraryShareLink(
        session: PlannerSession,
        companyID: Int,
        link: PlannerMediaLibraryShareLink,
        title: String,
        isEnabled: Bool,
        visibility: String,
        allowedEmails: [String],
        notifyDownload: Bool,
        notifyRead: Bool,
        notifyComment: Bool,
        allowComments: Bool,
        allowDownloads: Bool,
        allowVersions: Bool,
        expiresAt: String?
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(link.id)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "is_enabled": isEnabled,
            "visibility": visibility,
            "allowed_emails": allowedEmails,
            "notify_download": notifyDownload,
            "notify_read": notifyRead,
            "notify_comment": notifyComment,
            "allow_comments": allowComments,
            "allow_downloads": allowDownloads,
            "allow_versions": allowVersions
        ]
        body["expires_at"] = expiresAt.map { $0 as Any } ?? NSNull()
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func deleteMediaLibraryShareLink(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func duplicateMediaLibraryShareLink(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/duplicate",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func addMediaLibraryItemsToShareLink(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int,
        itemIDs: [Int],
        folderIDs: [Int] = []
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/items",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "item_ids": itemIDs,
            "folder_ids": folderIDs
        ])
        let _: MediaLibraryShareLinkAddReply = try await perform(request)
    }

    func getMediaLibraryShareLinkContents(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int
    ) async throws -> PlannerMediaLibraryShareLinkContents {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/items",
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func removeMediaLibraryShareLinkItem(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int,
        itemID: Int
    ) async throws -> Int {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/items/\(itemID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let reply: MediaLibraryShareLinkRemovalReply = try await perform(request)
        return reply.itemCount
    }

    func removeMediaLibraryShareLinkFolder(
        session: PlannerSession,
        companyID: Int,
        shareLinkID: Int,
        folderID: Int
    ) async throws -> Int {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/share-links/\(shareLinkID)/folders/\(folderID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let reply: MediaLibraryShareLinkRemovalReply = try await perform(request)
        return reply.itemCount
    }

    func getRecentlyDeletedMediaLibraryPage(
        session: PlannerSession,
        companyID: Int,
        page: Int = 1
    ) async throws -> PlannerMediaLibraryRecentlyDeletedPage {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/recently-deleted",
            queryItems: [URLQueryItem(name: "page", value: String(max(1, page)))],
            session: session,
            companyID: companyID
        )
        return try await perform(request)
    }

    func restoreMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/restore",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func restoreMediaLibraryItem(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/restore",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func permanentlyDeleteMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/permanently",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func permanentlyDeleteMediaLibraryItem(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/permanently",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: MediaLibraryMessageEnvelope = try await perform(request)
    }

    func createMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        name: String,
        parentFolderID: Int?
    ) async throws -> PlannerMediaLibraryFolder {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["name": name.trimmingCharacters(in: .whitespacesAndNewlines)]
        if let parentFolderID {
            body["parent_id"] = parentFolderID
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: MediaLibraryFolderEnvelope = try await perform(request)
        return envelope.folder
    }

    func renameMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        name: String
    ) async throws -> PlannerMediaLibraryFolder {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "name": name.trimmingCharacters(in: .whitespacesAndNewlines)
        ])
        let envelope: MediaLibraryFolderEnvelope = try await perform(request)
        return envelope.folder
    }

    func deleteMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let reply: MediaLibraryMutationReply = try await perform(request)
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    /// Moves the selected items, and the version groups they belong to, to Recently Deleted.
    func deleteMediaLibraryItemsBulk(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        deleteMode: String? = nil
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/bulk-delete",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["item_ids": itemIDs]
        if let deleteMode {
            payload["delete_mode"] = deleteMode
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let reply: MediaLibraryBulkDeleteReply = try await perform(request)
        guard reply.count != nil else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The selected files could not be deleted.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func getMediaLibraryFolderTree(
        session: PlannerSession,
        companyID: Int
    ) async throws -> [PlannerMediaLibraryFolder] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folder-tree",
            session: session,
            companyID: companyID
        )
        let reply: MediaLibraryFolderTreeReply = try await perform(request)
        return reply.folders
    }

    func moveMediaLibraryItems(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        destinationFolderID: Int?
    ) async throws {
        let reply: MediaLibraryMutationReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/move",
            body: [
                "item_ids": itemIDs,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull()
            ],
            session: session,
            companyID: companyID
        )
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The file could not be moved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func moveMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        destinationFolderID: Int?
    ) async throws {
        let reply: MediaLibraryMutationReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/move",
            body: [
                "folder_id": folderID,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull()
            ],
            session: session,
            companyID: companyID
        )
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be moved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    /// Copies run asynchronously on the server; a successful call only means the copy was queued.
    func copyMediaLibraryItems(
        session: PlannerSession,
        companyID: Int,
        itemIDs: [Int],
        destinationFolderID: Int?,
        copyComments: Bool
    ) async throws {
        let reply: MediaLibraryQueuedReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/copy",
            body: [
                "item_ids": itemIDs,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull(),
                "copy_comments": copyComments
            ],
            session: session,
            companyID: companyID
        )
        guard reply.queued else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The file could not be copied.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    func copyMediaLibraryFolder(
        session: PlannerSession,
        companyID: Int,
        folderID: Int,
        destinationFolderID: Int?,
        copyComments: Bool
    ) async throws {
        let reply: MediaLibraryQueuedReply = try await postMediaLibraryTransfer(
            path: "api/v1/media-library/copy",
            body: [
                "folder_id": folderID,
                "destination_folder_id": destinationFolderID.map { $0 as Any } ?? NSNull(),
                "copy_comments": copyComments
            ],
            session: session,
            companyID: companyID
        )
        guard reply.queued else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The folder could not be copied.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
    }

    private func postMediaLibraryTransfer<Reply: Decodable>(
        path: String,
        body: [String: Any],
        session: PlannerSession,
        companyID: Int
    ) async throws -> Reply {
        var request = try authenticatedMediaLibraryRequest(
            path: path,
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func startMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        folderID: Int?
    ) async throws {
        var body: [String: Any] = [
            "fileUuid": fileUUID,
            "fileName": fileName,
            "fileSize": fileSize
        ]
        if let folderID {
            body["folderId"] = folderID
        }
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/upload-start",
            session: session,
            companyID: companyID,
            body: body
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not start this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func uploadMediaLibraryChunk(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        chunkIndex: Int,
        totalChunks: Int,
        mimeType: String,
        chunk: Data
    ) async throws {
        let boundary = "HANSplanner-\(UUID().uuidString)"
        var body = Data()
        for (name, value) in [
            ("chunkIndex", String(chunkIndex)),
            ("totalChunks", String(totalChunks)),
            ("fileUuid", fileUUID),
            ("fileName", fileName),
            ("fileSize", String(fileSize)),
            ("mimeType", mimeType)
        ] {
            body.append(Data(
                "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8
            ))
        }
        body.append(Data(
            "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"chunk\"\r\nContent-Type: \(safeMediaLibraryMimeType(mimeType))\r\n\r\n".utf8
        ))
        body.append(chunk)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/upload-chunk",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = body
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not receive a file-upload chunk.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func completeMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String,
        fileName: String,
        fileSize: Int64,
        totalChunks: Int,
        mimeType: String
    ) async throws {
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/complete-chunked-upload",
            session: session,
            companyID: companyID,
            body: [
                "fileUuid": fileUUID,
                "fileName": fileName,
                "fileSize": fileSize,
                "totalChunks": totalChunks,
                "mimeType": mimeType
            ]
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success, reply.fileUUID == fileUUID else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not finish this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func saveMediaLibraryUploads(
        session: PlannerSession,
        companyID: Int,
        fileUUIDs: [String],
        folderID: Int?,
        folderPaths: [String] = [],
        versionOf: Int? = nil
    ) async throws -> String {
        var body: [String: Any] = [
            "staged_files": fileUUIDs,
            "tags": ""
        ]
        if let folderID {
            body["folder_id"] = folderID
        }
        if let versionOf {
            body["version_of"] = versionOf
            body["version_source"] = versionOf
        }
        if folderPaths.contains(where: { !$0.isEmpty }) {
            body["folder_paths"] = folderPaths
        }
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library",
            session: session,
            companyID: companyID,
            body: body
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not save the uploaded files.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
        return reply.message ?? String(
            localized: "Files uploaded successfully.",
            locale: PlannerApplicationLanguage.currentLocale
        )
    }

    func cancelMediaLibraryUpload(
        session: PlannerSession,
        companyID: Int,
        fileUUID: String
    ) async throws {
        let request = try authenticatedMediaLibraryUploadRequest(
            path: "api/v1/media-library/cancel-upload",
            session: session,
            companyID: companyID,
            body: ["fileUuid": fileUUID]
        )
        let reply: MediaLibraryUploadReply = try await withMediaLibraryUploadRetry {
            try await perform(request)
        }
        guard reply.success else {
            throw PlannerAPIError.invalidResponse(
                reply.message ?? String(
                    localized: "The server could not cancel this file upload.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
    }

    func getMediaLibraryDetails(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> PlannerMediaLibraryItem {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)",
            session: session,
            companyID: companyID
        )
        let envelope: MediaLibraryItemEnvelope = try await perform(request)
        return envelope.mediaLibraryItem
    }

    func getMediaLibraryRelations(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> [PlannerMediaLibraryRelation] {
        var currentPage = max(1, page)
        var lastPage = currentPage
        var relations: [PlannerMediaLibraryRelation] = []
        repeat {
            try Task.checkCancellation()
            var request = URLRequest(
                url: try makeURL(
                    path: "api/v1/relations",
                    queryItems: [
                        URLQueryItem(name: "q", value: search),
                        URLQueryItem(name: "page", value: String(currentPage)),
                        URLQueryItem(name: "per_page", value: "100")
                    ]
                )
            )
            request.httpMethod = "GET"
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(
                "\(session.tokenType) \(session.token)",
                forHTTPHeaderField: "Authorization"
            )
            request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
            let response: MediaLibraryRelationsEnvelope = try await perform(request)
            relations.append(contentsOf: response.data)
            lastPage = response.lastPage
            currentPage = response.currentPage + 1
        } while currentPage <= lastPage
        return relations
    }

    func getMediaLibraryVersions(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> [PlannerMediaLibraryVersion] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/versions",
            session: session,
            companyID: companyID
        )
        let envelope: PlannerMediaLibraryVersionsEnvelope = try await perform(request)
        return envelope.versions
    }

    func setMediaLibraryVersionActive(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/set-active",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        let _: [String: Bool] = try await perform(request)
    }

    func getMediaLibraryComments(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> [PlannerMediaLibraryComment] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments",
            session: session,
            companyID: companyID
        )
        let envelope: PlannerMediaLibraryCommentsEnvelope = try await perform(request)
        return envelope.comments
    }

    func createMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        body: String,
        visibility: String,
        parentID: Int?,
        timeSeconds: Double? = nil,
        annotation: [PlannerMediaLibraryCommentAnnotation] = []
    ) async throws -> PlannerMediaLibraryComment {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "body": body,
            "visibility": visibility
        ]
        if let parentID {
            payload["parent_id"] = parentID
        } else if let timeSeconds {
            payload["time_seconds"] = timeSeconds
        }
        if !annotation.isEmpty {
            payload["annotation"] = annotation.map { shape in
                [
                    "type": shape.type,
                    "color": shape.color,
                    "filled": shape.filled,
                    "points": shape.points.map { ["x": $0.x, "y": $0.y] as [String: Double] }
                ] as [String: Any]
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let envelope: PlannerMediaLibraryCommentEnvelope = try await perform(request)
        return envelope.comment
    }

    func updateMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        commentID: Int,
        body: String? = nil,
        visibility: String? = nil,
        isCompleted: Bool? = nil,
        annotation: [PlannerMediaLibraryCommentAnnotation]? = nil
    ) async throws -> PlannerMediaLibraryComment {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments/\(commentID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [:]
        if let body {
            payload["body"] = body
        }
        if let visibility {
            payload["visibility"] = visibility
        }
        if let isCompleted {
            payload["is_completed"] = isCompleted
        }
        if let annotation {
            payload["annotation"] = annotation.map { shape in
                [
                    "type": shape.type,
                    "color": shape.color,
                    "filled": shape.filled,
                    "points": shape.points.map { ["x": $0.x, "y": $0.y] as [String: Double] }
                ] as [String: Any]
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let envelope: PlannerMediaLibraryCommentEnvelope = try await perform(request)
        return envelope.comment
    }

    func deleteMediaLibraryComment(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        commentID: Int
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/comments/\(commentID)",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        let _: [String: Int] = try await perform(request)
    }

    func updateMediaLibraryDetails(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        edit: PlannerMediaLibraryEditData
    ) async throws -> PlannerMediaLibraryItem {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/details",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "filename": edit.filename,
            "description": edit.description,
            "title": edit.title,
            "product": edit.product,
            "advertiser": edit.advertiser,
            "project_id": edit.projectID.map { $0 as Any } ?? NSNull(),
            "project_nr": Int(edit.projectNumber).map { $0 as Any } ?? NSNull(),
            "account_id": edit.accountID.map { $0 as Any } ?? NSNull(),
            "agency_id": edit.agencyID.map { $0 as Any } ?? NSNull(),
            "production_company_id": edit.productionCompanyID.map { $0 as Any } ?? NSNull(),
            "display_category": edit.displayCategory.isEmpty ? NSNull() : edit.displayCategory as Any,
            "content": edit.content.isEmpty ? NSNull() : edit.content as Any,
            "status": edit.status.isEmpty ? NSNull() : edit.status as Any,
            "approved_by": edit.approvedBy,
            "broadcasters": edit.broadcasters,
            "exchange": edit.exchange,
            "tag_on": edit.tagOn,
            "comment": edit.comment,
            "tags": edit.tags
        ])

        let envelope: MediaLibraryItemUpdateEnvelope = try await perform(request)
        guard envelope.success else {
            throw PlannerAPIError.invalidResponse(String(
                localized: "The file details could not be saved.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
        return envelope.mediaLibraryItem
    }

    func getMediaLibraryPreviewURLBytes(
        _ urlString: String,
        session: PlannerSession,
        companyID: Int?
    ) async -> Data? {
        guard let url = URL(string: urlString, relativeTo: baseURL)?.absoluteURL,
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        if let companyID {
            request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        }
        guard let result = try? await self.session.data(for: request),
              let httpResponse = result.1 as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            return nil
        }
        return result.0
    }

    func getMediaLibraryPreview(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> Data {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "image/*",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file preview response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        return data
    }

    func mediaLibraryPreviewRequest(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        previewSources: [PlannerMediaLibraryPreviewSource] = []
    ) throws -> PlannerMediaLibraryPreviewRequest {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "*/*",
            session: session,
            companyID: companyID
        )
        guard let url = request.url else {
            throw PlannerAPIError.invalidResponse("The file preview URL was invalid.")
        }
        let timelineRequest = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/timeline-preview.vtt",
            accept: "text/vtt",
            session: session,
            companyID: companyID
        )
        guard let timelinePreviewURL = timelineRequest.url else {
            throw PlannerAPIError.invalidResponse("The video timeline preview URL was invalid.")
        }
        return PlannerMediaLibraryPreviewRequest(
            url: url,
            headers: request.allHTTPHeaderFields ?? [:],
            timelinePreviewURL: timelinePreviewURL,
            previewSources: previewSources
        )
    }

    func getMediaLibraryDocumentPreview(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> PlannerMediaLibraryDocumentPreview {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/preview",
            accept: "application/pdf, text/html",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file preview response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if contentType.contains("application/pdf") {
            return .pdf(data)
        }
        if contentType.contains("text/html"), let html = String(data: data, encoding: .utf8) {
            return .html(html)
        }
        throw PlannerAPIError.invalidResponse("The file preview format is not supported.")
    }

    func getMediaLibraryThumbnail(
        session: PlannerSession,
        companyID: Int,
        itemID: Int
    ) async throws -> Data {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/thumbnail",
            accept: "image/*",
            session: session,
            companyID: companyID
        )
        let (data, response) = try await self.session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file thumbnail response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }
        return data
    }

    func downloadMediaLibraryFile(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        filename: String
    ) async throws -> URL {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/download",
            queryItems: [URLQueryItem(name: "download", value: "1")],
            session: session,
            companyID: companyID
        )
        return try await downloadMediaLibraryAsset(
            request,
            fallbackFilename: filename,
            emptyFilenameFallback: "file-\(itemID)"
        )
    }

    func downloadMediaLibraryDerivative(
        session: PlannerSession,
        companyID: Int,
        itemID: Int,
        method: String,
        params: String?,
        type: String?
    ) async throws -> URL {
        var queryItems = [URLQueryItem(name: "method", value: method)]
        if let params {
            queryItems.append(URLQueryItem(name: "params", value: params))
        }
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/\(itemID)/derivative-download",
            queryItems: queryItems,
            accept: "*/*",
            session: session,
            companyID: companyID
        )
        let extensionName = type.flatMap { $0.isEmpty ? nil : $0 } ?? "bin"
        return try await downloadMediaLibraryAsset(
            request,
            fallbackFilename: "file-\(itemID)-\(method)-\(params ?? "derivative").\(extensionName)",
            emptyFilenameFallback: "file-\(itemID)-\(method).\(extensionName)"
        )
    }

    private func downloadMediaLibraryAsset(
        _ request: URLRequest,
        fallbackFilename: String,
        emptyFilenameFallback: String
    ) async throws -> URL {
        let (temporaryURL, response) = try await self.session.download(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file download response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let data = (try? Data(contentsOf: temporaryURL)) ?? Data()
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }

        let suggestedFilename = httpResponse.suggestedFilename ?? fallbackFilename
        let safeFilename = URL(fileURLWithPath: suggestedFilename).lastPathComponent
        let downloadDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HANSplannerDownloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: downloadDirectory,
            withIntermediateDirectories: true
        )
        let destination = downloadDirectory.appendingPathComponent(
            safeFilename.isEmpty ? emptyFilenameFallback : safeFilename
        )
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    /// Queues a server-side zip of the folder tree. Poll `getMediaLibraryExport` until it is ready.
    func queueMediaLibraryFolderExport(
        session: PlannerSession,
        companyID: Int,
        folderID: Int
    ) async throws -> PlannerMediaLibraryExport {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/folders/\(folderID)/exports",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        let envelope: MediaLibraryExportEnvelope = try await perform(request)
        return envelope.data
    }

    func getMediaLibraryExport(
        session: PlannerSession,
        companyID: Int,
        exportID: Int
    ) async throws -> PlannerMediaLibraryExport {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/exports/\(exportID)",
            session: session,
            companyID: companyID
        )
        let envelope: MediaLibraryExportEnvelope = try await perform(request)
        return envelope.data
    }

    func downloadMediaLibraryExport(
        session: PlannerSession,
        companyID: Int,
        downloadURL: String,
        filename: String
    ) async throws -> URL {
        guard let url = URL(string: downloadURL) else {
            throw PlannerAPIError.invalidResponse("The export download link is invalid.")
        }
        var request = URLRequest(url: url)
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let (temporaryURL, response) = try await self.session.download(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The export download response was not HTTP.")
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            let data = (try? Data(contentsOf: temporaryURL)) ?? Data()
            throw mediaLibraryRequestFailure(statusCode: httpResponse.statusCode, data: data)
        }

        let suggestedFilename = httpResponse.suggestedFilename ?? filename
        let safeFilename = URL(fileURLWithPath: suggestedFilename).lastPathComponent
        let downloadDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HANSplannerDownloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: downloadDirectory,
            withIntermediateDirectories: true
        )
        let destination = downloadDirectory.appendingPathComponent(
            safeFilename.isEmpty ? "folder.zip" : safeFilename
        )
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }

    func authenticatedMediaLibraryRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        accept: String = "application/json",
        session: PlannerSession,
        companyID: Int
    ) throws -> URLRequest {
        var request = URLRequest(
            url: try makeURL(path: path, queryItems: queryItems)
        )
        request.httpMethod = "GET"
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return request
    }

    private func authenticatedMediaLibraryUploadRequest(
        path: String,
        session: PlannerSession,
        companyID: Int,
        body: [String: Any]
    ) throws -> URLRequest {
        var request = try authenticatedMediaLibraryRequest(
            path: path,
            session: session,
            companyID: companyID
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func withMediaLibraryUploadRetry<Response>(
        _ operation: () async throws -> Response
    ) async throws -> Response {
        var retries = 0
        while true {
            do {
                return try await operation()
            } catch {
                if error is CancellationError {
                    throw error
                }
                let retryable: Bool
                if let apiError = error as? PlannerAPIError,
                   case .retryableRequestFailed = apiError {
                    retryable = true
                } else if let urlError = error as? URLError {
                    retryable = urlError.code != .cancelled
                } else {
                    retryable = false
                }
                guard retryable, retries < 4 else {
                    throw error
                }
                try await Task.sleep(
                    nanoseconds: UInt64(1_000_000_000 * (1 << retries))
                )
                retries += 1
            }
        }
    }

    private func safeMediaLibraryMimeType(_ mimeType: String) -> String {
        let validMimeType = mimeType.range(
            of: #"^[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+$"#,
            options: .regularExpression
        ) != nil
        return validMimeType ? mimeType : "application/octet-stream"
    }

    private func mediaLibraryRequestFailure(statusCode: Int, data: Data) -> PlannerAPIError {
        let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let message = payload?["message"] as? String
            ?? String(
                localized: "Request failed (HTTP \(statusCode)).",
                locale: PlannerApplicationLanguage.currentLocale
            )
        return .requestFailed(message)
    }
}
