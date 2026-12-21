import Foundation

struct PlannerSession: Codable {
    let token: String
    let tokenType: String
    let user: PlannerUser?
    let companies: [PlannerCompany]
    let activeCompany: PlannerCompany?

    enum CodingKeys: String, CodingKey {
        case token
        case tokenType = "token_type"
        case user
        case companies
        case activeCompany = "active_company"
    }
}

struct PlannerUser: Codable {
    let id: Int
    let name: String
    let email: String
    let emailVerified: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case email
        case emailVerified = "email_verified"
    }
}

struct PlannerCompany: Codable, Identifiable, Hashable {
    let id: Int
    let name: String
    let shortName: String
    let imageFilename: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortName = "short_name"
        case imageFilename = "company_image_filename"
    }
}

struct PlannerProjectPage: Decodable {
    let data: [PlannerProject]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerProject].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerMediaLibraryPreview: Decodable, Identifiable {
    let id: Int
    let url: String?
    let updatedAt: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case url
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        updatedAt = try container.decodeFlexibleIntIfPresent(forKey: .updatedAt)
    }
}

struct PlannerMediaLibraryFolder: Decodable, Identifiable {
    let id: Int
    let name: String
    let parentID: Int?
    let path: String?
    let uploadedBy: String?
    let uploadedAt: String?
    let latestItemID: Int?
    let itemCount: Int
    let previewImages: [PlannerMediaLibraryPreview]
    let sizeBytes: Int?
    let sizeHuman: String?
    let descendantItemIDs: [Int]

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case parentID = "parent_id"
        case path
        case uploadedBy = "uploaded_by"
        case uploadedAt = "uploaded_at"
        case latestItemID = "latest_item_id"
        case itemCount = "item_count"
        case previewImages = "preview_images"
        case sizeBytes = "size"
        case sizeHuman = "size_human"
        case descendantItemIDs = "descendant_item_ids"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        parentID = try container.decodeFlexibleIntIfPresent(forKey: .parentID)
        path = try container.decodeIfPresent(String.self, forKey: .path)
        uploadedBy = try container.decodeIfPresent(String.self, forKey: .uploadedBy)
        uploadedAt = try container.decodeIfPresent(String.self, forKey: .uploadedAt)
        latestItemID = try container.decodeFlexibleIntIfPresent(forKey: .latestItemID)
        itemCount = max(0, try container.decodeFlexibleIntIfPresent(forKey: .itemCount) ?? 0)
        previewImages = Array((try container.decodeIfPresent(
            [PlannerMediaLibraryPreview].self,
            forKey: .previewImages
        ) ?? []).prefix(3))
        sizeBytes = try container.decodeFlexibleIntIfPresent(forKey: .sizeBytes)
        sizeHuman = try container.decodeIfPresent(String.self, forKey: .sizeHuman)
        descendantItemIDs = try container.decodeIfPresent([Int].self, forKey: .descendantItemIDs) ?? []
    }
}

struct PlannerMediaLibraryRelation: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let relationNumber: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case displayName = "display_name"
        case relationNumber = "relation_nr"
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            id = try container.decodeFlexibleInt(forKey: .id)
            name = try container.decodeIfPresent(String.self, forKey: .displayName)
                ?? container.decode(String.self, forKey: .name)
            relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
            return
        }
        let container = try decoder.singleValueContainer()
        id = try container.decode(Int.self)
        name = "Relation \(id)"
        relationNumber = nil
    }
}

struct PlannerMediaLibraryInfoRow: Identifiable {
    let id: String
    let label: String
    let value: String
    let depth: Int
    let isSection: Bool
}

struct PlannerMediaLibraryDerivative: Decodable, Identifiable {
    let id: String
    let method: String
    let params: String?
    let type: String?
    let width: Int?
    let height: Int?
    let sizeHuman: String?
    let createdAt: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case method
        case params
        case type
        case width
        case height
        case sizeHuman = "size_human"
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKey: .id)
            ?? "Derivative"
        method = try container.decodeIfPresent(String.self, forKey: .method) ?? "file"
        params = try container.decodeIfPresent(String.self, forKey: .params)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        width = try container.decodeFlexibleIntIfPresent(forKey: .width)
        height = try container.decodeFlexibleIntIfPresent(forKey: .height)
        sizeHuman = try container.decodeIfPresent(String.self, forKey: .sizeHuman)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct PlannerMediaLibraryEditData {
    var filename = ""
    var description = ""
    var projectID: Int?
    var projectNumber = ""
    var title = ""
    var product = ""
    var accountID: Int?
    var accountName = ""
    var agencyID: Int?
    var agencyName = ""
    var productionCompanyID: Int?
    var productionCompanyName = ""
    var advertiser = ""
    var displayCategory = ""
    var content = ""
    var status = ""
    var approvedBy = ""
    var broadcasters: [String] = []
    var exchange = false
    var tagOn = false
    var comment = ""
    var tags: [String] = []

    init() {}

    init(file: PlannerMediaLibraryItem) {
        filename = file.filename ?? file.downloadFilename
        description = file.fileDescription ?? ""
        projectID = file.projectID
        projectNumber = file.projectNumber ?? ""
        title = file.editorialTitle ?? file.title
        product = file.product ?? ""
        accountID = file.accountID
        accountName = file.accountName ?? ""
        agencyID = file.agencyID
        agencyName = file.agencyName ?? ""
        productionCompanyID = file.productionCompanyID
        productionCompanyName = file.productionCompanyName ?? ""
        advertiser = file.advertiser ?? ""
        displayCategory = file.displayCategory ?? ""
        content = file.content ?? ""
        status = file.status ?? ""
        approvedBy = file.approvedBy ?? ""
        broadcasters = file.broadcasters
        exchange = file.exchange
        tagOn = file.tagOn
        comment = file.comment ?? ""
        tags = file.tags
    }
}

private struct PlannerMediaLibraryFileInformation: Decodable {
    let rows: [PlannerMediaLibraryInfoRow]
    let derivatives: [PlannerMediaLibraryDerivative]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: PlannerDynamicCodingKey.self)
        derivatives = try container.decodeIfPresent(
            [PlannerMediaLibraryDerivative].self,
            forKey: PlannerDynamicCodingKey(stringValue: "derivatives")!
        ) ?? []
        var parsedRows: [PlannerMediaLibraryInfoRow] = []
        let preferredOrder = [
            "source",
            "original_file",
            "media",
            "ffprobe",
            "loudness",
            "preview_sources",
        ]
        for key in container.allKeys
            .filter({ $0.stringValue != "derivatives" })
            .sorted(by: { lhs, rhs in
                let lhsIndex = preferredOrder.firstIndex(of: lhs.stringValue) ?? preferredOrder.count
                let rhsIndex = preferredOrder.firstIndex(of: rhs.stringValue) ?? preferredOrder.count
                return lhsIndex == rhsIndex
                    ? lhs.stringValue < rhs.stringValue
                    : lhsIndex < rhsIndex
            }) {
            let value = try container.decode(PlannerMediaLibraryJSONValue.self, forKey: key)
            Self.appendRows(
                value,
                key: key.stringValue,
                depth: 0,
                path: key.stringValue,
                into: &parsedRows
            )
        }
        rows = parsedRows
    }

    private static func appendRows(
        _ value: PlannerMediaLibraryJSONValue,
        key: String,
        depth: Int,
        path: String,
        into rows: inout [PlannerMediaLibraryInfoRow]
    ) {
        switch value {
        case let .object(children):
            let keys = children.keys.sorted()
            guard !keys.isEmpty else { return }
            rows.append(
                PlannerMediaLibraryInfoRow(
                    id: path,
                    label: informationLabel(key),
                    value: "",
                    depth: depth,
                    isSection: true
                )
            )
            for childKey in keys {
                guard let childValue = children[childKey] else { continue }
                appendRows(
                    childValue,
                    key: childKey,
                    depth: depth + 1,
                    path: "\(path).\(childKey)",
                    into: &rows
                )
            }
        case let .array(values):
            guard !values.isEmpty else { return }
            if values.allSatisfy({ !$0.isContainer }) {
                rows.append(
                    PlannerMediaLibraryInfoRow(
                        id: path,
                        label: informationLabel(key),
                        value: values.map(\.displayValue).filter { !$0.isEmpty }.joined(separator: ", "),
                        depth: depth,
                        isSection: false
                    )
                )
                return
            }
            rows.append(
                PlannerMediaLibraryInfoRow(
                    id: path,
                    label: informationLabel(key),
                    value: "",
                    depth: depth,
                    isSection: true
                )
            )
            for (index, childValue) in values.enumerated() {
                appendRows(
                    childValue,
                    key: String(index + 1),
                    depth: depth + 1,
                    path: "\(path)[\(index)]",
                    into: &rows
                )
            }
        case .null:
            return
        default:
            rows.append(
                PlannerMediaLibraryInfoRow(
                    id: path,
                    label: informationLabel(key),
                    value: value.displayValue,
                    depth: depth,
                    isSection: false
                )
            )
        }
    }

    private static func informationLabel(_ key: String) -> String {
        switch key {
        case "ffprobe": "FFprobe"
        case "mime_type": "MIME type"
        case "url": "URL"
        case "id": "ID"
        default: key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

private indirect enum PlannerMediaLibraryJSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: PlannerMediaLibraryJSONValue])
    case array([PlannerMediaLibraryJSONValue])
    case null

    var isContainer: Bool {
        switch self {
        case .object, .array: true
        default: false
        }
    }

    var displayValue: String {
        switch self {
        case let .string(value): value
        case let .number(value): value.rounded() == value ? String(Int(value)) : String(value)
        case let .bool(value): String(value)
        case let .object(value):
            value.keys.sorted().map { "\($0): \(value[$0]!.displayValue)" }.joined(separator: ", ")
        case let .array(value): value.map(\.displayValue).joined(separator: ", ")
        case .null: ""
        }
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: PlannerDynamicCodingKey.self) {
            var value: [String: PlannerMediaLibraryJSONValue] = [:]
            for key in container.allKeys {
                value[key.stringValue] = try container.decode(
                    PlannerMediaLibraryJSONValue.self,
                    forKey: key
                )
            }
            self = .object(value)
            return
        }
        if var container = try? decoder.unkeyedContainer() {
            var value: [PlannerMediaLibraryJSONValue] = []
            while !container.isAtEnd {
                value.append(try container.decode(PlannerMediaLibraryJSONValue.self))
            }
            self = .array(value)
            return
        }
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported media-library information value."
            )
        }
    }
}

private struct PlannerDynamicCodingKey: CodingKey, Hashable {
    let stringValue: String
    let intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init?(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }
}

struct PlannerMediaLibraryPreviewRequest {
    let url: URL
    let headers: [String: String]
    let timelinePreviewURL: URL
    let previewSources: [PlannerMediaLibraryPreviewSource]
}

struct PlannerMediaLibraryPreviewSource: Decodable, Equatable, Identifiable {
    let quality: String
    let label: String?
    let height: Int?
    let mimeType: String?

    var id: String { quality }

    var menuLabel: String {
        guard let label else { return quality }
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedLabel.isEmpty ? quality : trimmedLabel
    }

    var controlLabel: String {
        if let height, height > 0 {
            return "\(height)p"
        }
        return menuLabel
    }

    private enum CodingKeys: String, CodingKey {
        case quality
        case label
        case height
        case mimeType = "mime_type"
    }
}

struct PlannerMediaLibraryTimelinePreviewCue: Equatable {
    let startSeconds: Double
    let endSeconds: Double
    let sheetURL: URL
    let x: Int?
    let y: Int?
    let width: Int?
    let height: Int?
}

func parseMediaLibraryTimelinePreviewVTT(_ contents: String) -> [PlannerMediaLibraryTimelinePreviewCue] {
    let lines = contents.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    var cues: [PlannerMediaLibraryTimelinePreviewCue] = []
    var index = 0
    while index < lines.count {
        let timing = lines[index]
        guard let separator = timing.range(of: " --> ") else {
            index += 1
            continue
        }
        let start = parseMediaLibraryVTTTimestamp(String(timing[..<separator.lowerBound]))
        let endText = String(timing[separator.upperBound...]).components(separatedBy: " ").first ?? ""
        let end = parseMediaLibraryVTTTimestamp(endText)
        index += 1
        while index < lines.count && lines[index].isEmpty {
            index += 1
        }
        if index < lines.count,
           let start,
           let end,
           end > start,
           let referenceURL = URL(string: lines[index]),
           var components = URLComponents(url: referenceURL, resolvingAgainstBaseURL: false) {
            let crop = components.fragment?
                .replacingOccurrences(of: "xywh=", with: "")
                .split(separator: ",")
                .compactMap { Int($0) } ?? []
            components.fragment = nil
            if let sheetURL = components.url {
                cues.append(
                    PlannerMediaLibraryTimelinePreviewCue(
                        startSeconds: start,
                        endSeconds: end,
                        sheetURL: sheetURL,
                        x: crop.count == 4 ? crop[0] : nil,
                        y: crop.count == 4 ? crop[1] : nil,
                        width: crop.count == 4 ? crop[2] : nil,
                        height: crop.count == 4 ? crop[3] : nil
                    )
                )
            }
        }
        index += 1
    }
    return cues
}

private func parseMediaLibraryVTTTimestamp(_ value: String) -> Double? {
    let parts = value.replacingOccurrences(of: ",", with: ".").split(separator: ":")
    guard parts.count == 2 || parts.count == 3,
          let seconds = Double(String(parts[parts.count - 1])),
          let minutes = Double(String(parts[parts.count - 2])) else {
        return nil
    }
    let hours = parts.count == 3 ? Double(String(parts[0])) ?? .nan : 0
    let result = hours * 3600 + minutes * 60 + seconds
    return result.isFinite && result >= 0 ? result : nil
}

enum PlannerMediaLibraryDocumentPreview {
    case pdf(Data)
    case html(String)
}

struct PlannerMediaLibraryItem: Decodable, Identifiable {
    let id: Int
    let displayTitle: String?
    let filename: String?
    let originalFilename: String?
    let fileExtension: String?
    let mimeType: String?
    let mediaType: String?
    let sizeBytes: Int?
    let sizeHuman: String?
    let folderPath: String?
    let fileDescription: String?
    let projectNumber: String?
    let uploadedBy: String?
    let uploadedAt: String?
    let updatedAt: String?
    let displayCategory: String?
    let width: Int?
    let height: Int?
    let processingStatus: String?
    let processingLabel: String?
    let publicationStatus: String?
    let versionsCount: Int?
    let commentsCount: Int?
    let durationHuman: String?
    let projectID: Int?
    let editorialTitle: String?
    let product: String?
    let advertiser: String?
    let accountID: Int?
    let accountName: String?
    let agencyID: Int?
    let agencyName: String?
    let productionCompanyID: Int?
    let productionCompanyName: String?
    let content: String?
    let status: String?
    let approvedBy: String?
    let broadcasters: [String]
    let exchange: Bool
    let tagOn: Bool
    let comment: String?
    let tags: [String]
    let fileInformation: [PlannerMediaLibraryInfoRow]
    let derivatives: [PlannerMediaLibraryDerivative]
    let previewSources: [PlannerMediaLibraryPreviewSource]

    var title: String {
        [displayTitle, filename, originalFilename]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
            ?? "\(String(localized: "File", locale: PlannerApplicationLanguage.currentLocale)) \(id)"
    }

    var downloadFilename: String {
        [originalFilename, filename]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
            ?? "file-\(id)"
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case displayTitle = "display_title"
        case filename
        case originalFilename = "original_filename"
        case fileExtension = "extension"
        case mimeType = "mime_type"
        case mediaType = "media_type"
        case sizeBytes = "size"
        case sizeHuman = "size_human"
        case folderPath = "folder_path"
        case fileDescription = "description"
        case projectNumber = "project_nr"
        case uploadedBy = "uploaded_by"
        case uploadedAt = "uploaded_at"
        case updatedAt = "updated_at"
        case displayCategory = "display_category"
        case width
        case height
        case processingStatus = "processing_status"
        case processingLabel = "processing_label"
        case publicationStatus = "publication_status"
        case versionsCount = "versions_count"
        case commentsCount = "comments_count"
        case durationHuman = "duration_human"
        case projectID = "project_id"
        case editorialTitle = "title"
        case product
        case advertiser
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case content
        case status
        case approvedBy = "approved_by"
        case broadcasters
        case exchange
        case tagOn = "tag_on"
        case comment
        case tags
        case fileInformation = "file_information"
        case previewSources = "preview_sources"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        displayTitle = try container.decodeIfPresent(String.self, forKey: .displayTitle)
        filename = try container.decodeIfPresent(String.self, forKey: .filename)
        originalFilename = try container.decodeIfPresent(String.self, forKey: .originalFilename)
        fileExtension = try container.decodeIfPresent(String.self, forKey: .fileExtension)
        mimeType = try container.decodeIfPresent(String.self, forKey: .mimeType)
        mediaType = try container.decodeIfPresent(String.self, forKey: .mediaType)
        sizeBytes = try container.decodeFlexibleIntIfPresent(forKey: .sizeBytes)
        sizeHuman = try container.decodeIfPresent(String.self, forKey: .sizeHuman)
        folderPath = try container.decodeIfPresent(String.self, forKey: .folderPath)
        fileDescription = try container.decodeIfPresent(String.self, forKey: .fileDescription)
        projectNumber = try container.decodeFlexibleStringIfPresent(forKey: .projectNumber)
        uploadedBy = try container.decodeIfPresent(String.self, forKey: .uploadedBy)
        uploadedAt = try container.decodeIfPresent(String.self, forKey: .uploadedAt)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        displayCategory = try container.decodeIfPresent(String.self, forKey: .displayCategory)
        width = try container.decodeFlexibleIntIfPresent(forKey: .width)
        height = try container.decodeFlexibleIntIfPresent(forKey: .height)
        processingStatus = try container.decodeIfPresent(String.self, forKey: .processingStatus)
        processingLabel = try container.decodeIfPresent(String.self, forKey: .processingLabel)
        publicationStatus = try container.decodeIfPresent(String.self, forKey: .publicationStatus)
        versionsCount = try container.decodeFlexibleIntIfPresent(forKey: .versionsCount)
        commentsCount = try container.decodeFlexibleIntIfPresent(forKey: .commentsCount)
        durationHuman = try container.decodeIfPresent(String.self, forKey: .durationHuman)
        projectID = try container.decodeFlexibleIntIfPresent(forKey: .projectID)
        editorialTitle = try container.decodeIfPresent(String.self, forKey: .editorialTitle)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        advertiser = try container.decodeIfPresent(String.self, forKey: .advertiser)
        let account = try container.decodeIfPresent(
            PlannerMediaLibraryRelation.self,
            forKey: .accountID
        )
        accountID = try account?.id ?? container.decodeFlexibleIntIfPresent(forKey: .accountID)
        accountName = account?.name
        let agency = try container.decodeIfPresent(
            PlannerMediaLibraryRelation.self,
            forKey: .agencyID
        )
        agencyID = try agency?.id ?? container.decodeFlexibleIntIfPresent(forKey: .agencyID)
        agencyName = agency?.name
        let productionCompany = try container.decodeIfPresent(
            PlannerMediaLibraryRelation.self,
            forKey: .productionCompanyID
        )
        productionCompanyID = try productionCompany?.id
            ?? container.decodeFlexibleIntIfPresent(forKey: .productionCompanyID)
        productionCompanyName = productionCompany?.name
        content = try container.decodeIfPresent(String.self, forKey: .content)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        approvedBy = try container.decodeIfPresent(String.self, forKey: .approvedBy)
        broadcasters = try container.decodeIfPresent([String].self, forKey: .broadcasters) ?? []
        exchange = try container.decodeFlexibleBoolIfPresent(forKey: .exchange) ?? false
        tagOn = try container.decodeFlexibleBoolIfPresent(forKey: .tagOn) ?? false
        comment = try container.decodeIfPresent(String.self, forKey: .comment)
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        let information = try container.decodeIfPresent(
            PlannerMediaLibraryFileInformation.self,
            forKey: .fileInformation
        )
        fileInformation = information?.rows ?? []
        derivatives = information?.derivatives ?? []
        previewSources = try container.decodeIfPresent(
            [PlannerMediaLibraryPreviewSource].self,
            forKey: .previewSources
        ) ?? []
    }
}

struct PlannerMediaLibraryOrdering: Decodable, Equatable {
    let sort: String
    let sortBy: String?
    let sortDir: String
    let foldersInItemOrder: Bool

    static let `default` = PlannerMediaLibraryOrdering(
        sort: "newest",
        sortBy: nil,
        sortDir: "asc",
        foldersInItemOrder: false
    )

    private enum CodingKeys: String, CodingKey {
        case sort
        case sortBy = "sort_by"
        case sortDir = "sort_dir"
        case foldersInItemOrder = "folders_in_item_order"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sort = try container.decodeIfPresent(String.self, forKey: .sort) ?? "newest"
        sortBy = try container.decodeIfPresent(String.self, forKey: .sortBy)
        sortDir = try container.decodeIfPresent(String.self, forKey: .sortDir) ?? "asc"
        foldersInItemOrder = try container.decodeFlexibleBoolIfPresent(
            forKey: .foldersInItemOrder
        ) ?? false
    }

    private init(sort: String, sortBy: String?, sortDir: String, foldersInItemOrder: Bool) {
        self.sort = sort
        self.sortBy = sortBy
        self.sortDir = sortDir
        self.foldersInItemOrder = foldersInItemOrder
    }
}

struct PlannerMediaLibraryVersion: Decodable, Identifiable {
    let item: PlannerMediaLibraryItem
    let version: Int
    let isLatest: Bool

    var id: Int { item.id }

    private enum CodingKeys: String, CodingKey {
        case version
        case isLatest = "is_latest"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        item = try PlannerMediaLibraryItem(from: decoder)
        version = max(1, try container.decodeFlexibleIntIfPresent(forKey: .version) ?? 1)
        isLatest = try container.decodeFlexibleBoolIfPresent(forKey: .isLatest) ?? false
    }
}

struct PlannerMediaLibraryComment: Decodable, Identifiable {
    struct Author: Decodable {
        let name: String?
    }

    let id: Int
    let parentID: Int?
    let body: String
    let visibility: String
    let timeSeconds: Double?
    let pageNumber: Int?
    let isCompleted: Bool
    let user: Author?
    let authorName: String?
    let createdAt: String?
    let isEdited: Bool
    let canEdit: Bool
    let canDelete: Bool

    var displayName: String? {
        user?.name ?? authorName
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case parentID = "parent_id"
        case body
        case visibility
        case timeSeconds = "time_seconds"
        case pageNumber = "page_number"
        case isCompleted = "is_completed"
        case user
        case authorName = "author_name"
        case createdAt = "created_at"
        case isEdited = "is_edited"
        case canEdit = "can_edit"
        case canDelete = "can_delete"
    }
}

private struct PlannerMediaLibraryCommentsEnvelope: Decodable {
    let comments: [PlannerMediaLibraryComment]
}

private struct PlannerMediaLibraryCommentEnvelope: Decodable {
    let comment: PlannerMediaLibraryComment
}

private struct PlannerMediaLibraryVersionsEnvelope: Decodable {
    let versions: [PlannerMediaLibraryVersion]
}

struct PlannerMediaLibraryPage: Decodable {
    let items: [PlannerMediaLibraryItem]
    let folders: [PlannerMediaLibraryFolder]
    let currentFolder: PlannerMediaLibraryFolder?
    let folderBreadcrumbs: [PlannerMediaLibraryFolder]
    let currentPage: Int
    let lastPage: Int
    let filesTotal: Int
    let filesTotalBytes: Int
    let ordering: PlannerMediaLibraryOrdering

    private enum CodingKeys: String, CodingKey {
        case items
        case folders
        case currentFolder = "current_folder"
        case folderBreadcrumbs = "folder_breadcrumbs"
        case pagination
        case totals
        case ordering
    }

    private struct Totals: Decodable {
        let files: Int
        let fileBytes: Int

        private enum CodingKeys: String, CodingKey {
            case files
            case fileBytes = "file_bytes"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            files = max(0, try container.decodeFlexibleIntIfPresent(forKey: .files) ?? 0)
            fileBytes = max(0, try container.decodeFlexibleIntIfPresent(forKey: .fileBytes) ?? 0)
        }
    }

    private struct Pagination: Decodable {
        let currentPage: Int
        let lastPage: Int

        private enum CodingKeys: String, CodingKey {
            case currentPage = "current_page"
            case lastPage = "last_page"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            currentPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
            )
            lastPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
            )
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = try container.decode([PlannerMediaLibraryItem].self, forKey: .items)
        folders = try container.decode([PlannerMediaLibraryFolder].self, forKey: .folders)
        currentFolder = try container.decodeIfPresent(
            PlannerMediaLibraryFolder.self,
            forKey: .currentFolder
        )
        folderBreadcrumbs = try container.decodeIfPresent(
            [PlannerMediaLibraryFolder].self,
            forKey: .folderBreadcrumbs
        ) ?? []
        let pagination = try container.decode(Pagination.self, forKey: .pagination)
        currentPage = pagination.currentPage
        lastPage = pagination.lastPage
        let totals = try container.decodeIfPresent(Totals.self, forKey: .totals)
        filesTotal = totals?.files ?? 0
        filesTotalBytes = totals?.fileBytes ?? 0
        ordering = try container.decodeIfPresent(
            PlannerMediaLibraryOrdering.self,
            forKey: .ordering
        ) ?? .default
    }
}

struct PlannerMediaLibraryDeletedFolder: Decodable, Identifiable {
    let id: Int
    let name: String
    let path: String?
    let deletedAt: String?
    let folderCount: Int
    let itemCount: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case path
        case deletedAt = "deleted_at"
        case folderCount = "folder_count"
        case itemCount = "item_count"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        path = try container.decodeIfPresent(String.self, forKey: .path)
        deletedAt = try container.decodeIfPresent(String.self, forKey: .deletedAt)
        folderCount = max(0, try container.decodeFlexibleIntIfPresent(forKey: .folderCount) ?? 0)
        itemCount = max(0, try container.decodeFlexibleIntIfPresent(forKey: .itemCount) ?? 0)
    }
}

struct PlannerMediaLibraryDeletedItem: Decodable, Identifiable {
    let id: Int
    let filename: String
    let mediaType: String?
    let sizeBytes: Int
    let version: Int
    let deletedAt: String?
    let isProtected: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case filename
        case mediaType = "media_type"
        case sizeBytes = "size"
        case version
        case deletedAt = "deleted_at"
        case isProtected = "is_protected"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        filename = try container.decode(String.self, forKey: .filename)
        mediaType = try container.decodeIfPresent(String.self, forKey: .mediaType)
        sizeBytes = max(0, try container.decodeFlexibleIntIfPresent(forKey: .sizeBytes) ?? 0)
        version = max(1, try container.decodeFlexibleIntIfPresent(forKey: .version) ?? 1)
        deletedAt = try container.decodeIfPresent(String.self, forKey: .deletedAt)
        isProtected = try container.decodeFlexibleBoolIfPresent(forKey: .isProtected) ?? false
    }
}

private struct PlannerMediaLibraryDeletedItemGroup: Decodable {
    let versions: [PlannerMediaLibraryDeletedItem]
}

struct PlannerMediaLibraryRecentlyDeletedPage: Decodable {
    let folders: [PlannerMediaLibraryDeletedFolder]
    private let groups: [PlannerMediaLibraryDeletedItemGroup]
    let nextPageURL: String?

    var items: [PlannerMediaLibraryDeletedItem] {
        groups.flatMap(\.versions)
    }

    private enum CodingKeys: String, CodingKey {
        case folders
        case groups = "items"
        case nextPageURL = "next_page_url"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folders = try container.decode([PlannerMediaLibraryDeletedFolder].self, forKey: .folders)
        groups = try container.decode([PlannerMediaLibraryDeletedItemGroup].self, forKey: .groups)
        nextPageURL = try container.decodeIfPresent(String.self, forKey: .nextPageURL)
    }
}

struct PlannerProjectDeadline: Decodable, Identifiable {
    let id: Int
    let projectNumber: Int
    let product: String?
    let title: String?
    let dueDate: String
    let deadlineStatus: String
    let daysUntilDue: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case product
        case title
        case dueDate = "due_date"
        case deadlineStatus = "deadline_status"
        case daysUntilDue = "days_until_due"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        let decodedDueDate = try container.decode(String.self, forKey: .dueDate)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.calendar = Calendar(identifier: .gregorian)
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormatter.dateFormat = "yyyy-MM-dd"
        dateFormatter.isLenient = false
        guard let parsedDueDate = dateFormatter.date(from: decodedDueDate),
              dateFormatter.string(from: parsedDueDate) == decodedDueDate else {
            throw DecodingError.dataCorruptedError(
                forKey: .dueDate,
                in: container,
                debugDescription: "A project deadline contained an invalid due date."
            )
        }
        dueDate = decodedDueDate
        deadlineStatus = try container.decode(String.self, forKey: .deadlineStatus)
        daysUntilDue = try container.decodeFlexibleIntIfPresent(forKey: .daysUntilDue) ?? 0
        guard id > 0, projectNumber > 0 else {
            throw DecodingError.dataCorruptedError(
                forKey: .id,
                in: container,
                debugDescription: "A project deadline contained an invalid project identifier."
            )
        }
        guard deadlineStatus == "overdue" || deadlineStatus == "due_soon" else {
            throw DecodingError.dataCorruptedError(
                forKey: .deadlineStatus,
                in: container,
                debugDescription: "A project deadline contained an invalid status."
            )
        }
    }
}

struct PlannerProjectDeadlinesPage: Decodable {
    let data: [PlannerProjectDeadline]
    let currentPage: Int
    let lastPage: Int
    let total: Int
    let from: Int
    let to: Int

    private struct Pagination: Decodable {
        let currentPage: Int
        let lastPage: Int
        let total: Int
        let from: Int
        let to: Int

        private enum CodingKeys: String, CodingKey {
            case currentPage = "current_page"
            case lastPage = "last_page"
            case total
            case from
            case to
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            currentPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
            )
            lastPage = max(
                1,
                try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
            )
            total = max(0, try container.decodeFlexibleIntIfPresent(forKey: .total) ?? 0)
            from = max(0, try container.decodeFlexibleIntIfPresent(forKey: .from) ?? 0)
            to = max(0, try container.decodeFlexibleIntIfPresent(forKey: .to) ?? 0)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case data
        case pagination
    }

    static let empty = PlannerProjectDeadlinesPage(
        data: [],
        currentPage: 1,
        lastPage: 1,
        total: 0,
        from: 0,
        to: 0
    )

    private init(
        data: [PlannerProjectDeadline],
        currentPage: Int,
        lastPage: Int,
        total: Int,
        from: Int,
        to: Int
    ) {
        self.data = data
        self.currentPage = currentPage
        self.lastPage = lastPage
        self.total = total
        self.from = from
        self.to = to
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pagination = try container.decode(Pagination.self, forKey: .pagination)
        data = try container.decode([PlannerProjectDeadline].self, forKey: .data)
        currentPage = pagination.currentPage
        lastPage = pagination.lastPage
        total = pagination.total
        from = pagination.from
        to = pagination.to
    }
}

struct PlannerProject: Decodable, Identifiable {
    struct Account: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
                return
            }
            if (try? decoder.unkeyedContainer()) != nil {
                name = nil
                return
            }
            throw DecodingError.typeMismatch(
                Account.self,
                DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Expected an account object or array."
                )
            )
        }

        init(name: String?) {
            self.name = name
        }
    }

    let id: Int
    let projectNumber: Int
    let created: String?
    let dueDate: String?
    let product: String?
    let title: String?
    let account: Account?
    let status: Int?

    var accountName: String? { account?.name }
    var displayTitle: String { title ?? product ?? "Untitled project" }
    var isConfirmed: Bool { status == 1 }

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case created
        case dueDate = "due_date"
        case product
        case title
        case account
        case status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        created = try container.decodeIfPresent(String.self, forKey: .created)
        dueDate = try container.decodeIfPresent(String.self, forKey: .dueDate)
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        account = try container.decodeIfPresent(Account.self, forKey: .account)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }

    init(details: PlannerProjectDetails) {
        id = details.id
        projectNumber = details.projectNumber
        created = details.created
        dueDate = details.dueDate
        product = details.product
        title = details.title
        account = details.account.map { Account(name: $0.name) }
        status = details.status
    }
}

struct PlannerBookingChoice: Decodable, Identifiable {
    private struct NamedRelation: Decodable {
        let id: Int?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeFlexibleStringIfPresent(forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let number: Int
    let product: String?
    let title: String?
    let created: String?
    let projectNumber: Int?
    let projectID: Int?
    let facilityID: Int?
    let description: String?
    let advertiser: String?
    let rateID: Int?
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let accountName: String?
    let agencyName: String?
    let productionCompanyName: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case number = "book_nr"
        case product
        case title
        case created
        case projectNumber = "project_nr"
        case projectID = "project_id"
        case facilityID = "facility_id"
        case description
        case advertiser
        case rateID = "rate_id"
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case account
        case agency
        case productionCompany = "production_company"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        number = try container.decodeFlexibleInt(forKey: .number)
        product = try container.decodeFlexibleStringIfPresent(forKey: .product)
        title = try container.decodeFlexibleStringIfPresent(forKey: .title)
        created = try container.decodeFlexibleStringIfPresent(forKey: .created)
        projectNumber = try container.decodeFlexibleIntIfPresent(forKey: .projectNumber)
        projectID = try container.decodeFlexibleIntIfPresent(forKey: .projectID)
        facilityID = try container.decodeFlexibleIntIfPresent(forKey: .facilityID)
        description = try container.decodeFlexibleStringIfPresent(forKey: .description)
        advertiser = try container.decodeFlexibleStringIfPresent(forKey: .advertiser)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        let account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        let agency = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)
        let productionCompany = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID) ?? account?.id
        agencyID = try container.decodeFlexibleIntIfPresent(forKey: .agencyID) ?? agency?.id
        productionCompanyID = try container.decodeFlexibleIntIfPresent(
            forKey: .productionCompanyID
        ) ?? productionCompany?.id
        accountName = account?.name
        agencyName = agency?.name
        productionCompanyName = productionCompany?.name
    }

    var displayTitle: String {
        [product, title, accountName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Booking #\(number)"
    }
}

struct PlannerBookingChoices: Decodable {
    let data: [PlannerBookingChoice]
    let hasMore: Bool
}

struct PlannerProjectDetails: Decodable, Identifiable {
    struct NamedRelation: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let projectNumber: Int
    let status: Int?
    let rateID: Int?
    let fixedPrice: String?
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let account: NamedRelation?
    let agency: NamedRelation?
    let productionCompany: NamedRelation?
    let product: String?
    let title: String?
    let description: String?
    let advertiser: String?
    let instructions: String?
    let created: String?
    let dueDate: String?
    let createdBy: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case projectNumber = "project_nr"
        case status
        case rateID = "rate_id"
        case fixedPrice = "fixed_price"
        case accountID = "account_id"
        case agencyID = "agency_id"
        case productionCompanyID = "production_company_id"
        case account
        case agency
        case productionCompany = "production_company"
        case product
        case title
        case description
        case advertiser
        case instructions
        case created
        case dueDate = "due_date"
        case createdBy = "created_by"
        case updatedAt = "updated_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        projectNumber = try container.decodeFlexibleInt(forKey: .projectNumber)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        fixedPrice = try container.decodeFlexibleStringIfPresent(forKey: .fixedPrice)
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID)
        agencyID = try container.decodeFlexibleIntIfPresent(forKey: .agencyID)
        productionCompanyID = try container.decodeFlexibleIntIfPresent(
            forKey: .productionCompanyID
        )
        account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        agency = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)
        productionCompany = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )
        product = try container.decodeIfPresent(String.self, forKey: .product)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        advertiser = try container.decodeIfPresent(String.self, forKey: .advertiser)
        instructions = try container.decodeIfPresent(String.self, forKey: .instructions)
        created = try container.decodeFlexibleStringIfPresent(forKey: .created)
        dueDate = try container.decodeFlexibleStringIfPresent(forKey: .dueDate)
        createdBy = try container.decodeIfPresent(String.self, forKey: .createdBy)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
    }
}

struct PlannerRate: Decodable, Identifiable {
    let id: Int
    let name: String
    let isDefault: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case isDefault = "selected"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        isDefault = try container.decodeFlexibleBoolIfPresent(forKey: .isDefault) ?? false
    }
}

struct PlannerFacility: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String

    private enum CodingKeys: String, CodingKey {
        case id
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        name = try container.decode(String.self, forKey: .name)
    }
}

struct PlannerClientPage: Decodable {
    let data: [PlannerClient]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerClient].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClient: Decodable, Identifiable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let relationNumber: Int?
    let address: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let email: String?
    let status: Int?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case email
        case status = "enabled"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Client \(id)"
        nameIsFallback = decodedName == nil
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
    }
}

struct PlannerContactSummary: Decodable, Identifiable {
    struct Relation: Decodable {
        let name: String?
    }

    let id: Int
    let name: String
    let nameIsFallback: Bool
    let function: String?
    let firstName: String?
    let lastName: String?
    let email: String?
    let phone: String?
    let fax: String?
    let mobile: String?
    let privatePhone: String?
    let remarks: String?
    let relationID: Int?
    let status: Int?
    let updatedAt: String?
    let clientName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name = "display_name"
        case firstName = "first_name"
        case lastName = "last_name"
        case function
        case email
        case phone = "phone_nr"
        case fax = "fax_nr"
        case mobile = "mobile_nr"
        case privatePhone = "private_nr"
        case remarks
        case relationID = "relation_id"
        case status = "enabled"
        case updatedAt = "updated_at"
        case relation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Contact \(id)"
        nameIsFallback = decodedName == nil
        firstName = try container.decodeIfPresent(String.self, forKey: .firstName)
        lastName = try container.decodeIfPresent(String.self, forKey: .lastName)
        function = try container.decodeIfPresent(String.self, forKey: .function)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        fax = try container.decodeIfPresent(String.self, forKey: .fax)
        mobile = try container.decodeIfPresent(String.self, forKey: .mobile)
        privatePhone = try container.decodeIfPresent(String.self, forKey: .privatePhone)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        relationID = try container.decodeFlexibleIntIfPresent(forKey: .relationID)
        status = try container.decodeFlexibleIntIfPresent(forKey: .status)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        clientName = try container.decodeIfPresent(Relation.self, forKey: .relation)?.name
    }
}

struct PlannerCountry: Decodable, Identifiable {
    let code: String
    let name: String
    let currencyCode: String?
    let currencySymbol: String?

    var id: String { code }

    enum CodingKeys: String, CodingKey {
        case code
        case name
        case currencyCode = "currency_code"
        case currencySymbol = "symbol"
    }
}

struct PlannerContactPage: Decodable {
    let data: [PlannerContactSummary]
    let currentPage: Int
    let lastPage: Int

    enum CodingKeys: String, CodingKey {
        case data
        case currentPage = "current_page"
        case lastPage = "last_page"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        data = try container.decode([PlannerContactSummary].self, forKey: .data)
        currentPage = try container.decodeFlexibleIntIfPresent(forKey: .currentPage) ?? 1
        lastPage = try container.decodeFlexibleIntIfPresent(forKey: .lastPage) ?? 1
    }
}

struct PlannerClientDetails: Decodable, Identifiable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let relationNumber: Int?
    let address: String?
    let addressExt: String?
    let postalCode: String?
    let city: String?
    let countryCode: String?
    let phone: String?
    let secondPhone: String?
    let email: String?
    let website: String?
    let remarks: String?
    let invoiceAttention: String?
    let iban: String?
    let taxNumber: String?
    let invoiceEmail: String?
    let postAddress: String?
    let postPostalCode: String?
    let postCity: String?
    let postCountryCode: String?
    let alternateCountryCode: String?
    let alternateCurrencyCode: String?
    let rateID: Int?
    let internalAccount: Bool
    let enabled: Int?
    let updatedAt: String?
    let contacts: [PlannerContactSummary]

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case relationNumber = "relation_nr"
        case address
        case addressExt = "address_ext"
        case postalCode = "pcode"
        case city
        case countryCode = "country_code"
        case phone = "phone_nr1"
        case secondPhone = "phone_nr2"
        case email
        case website = "url"
        case remarks
        case invoiceAttention = "invoice_attention"
        case iban
        case taxNumber = "tax_nr"
        case invoiceEmail = "invoice_email"
        case postAddress = "post_address"
        case postPostalCode = "post_pcode"
        case postCity = "post_city"
        case postCountryCode = "post_country_code"
        case alternateCountryCode = "alternate_country_code"
        case alternateCurrencyCode = "alternate_currency_code"
        case rateID = "rate_id"
        case internalAccount = "internal_account"
        case enabled
        case updatedAt = "updated_at"
        case contacts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        name = decodedName ?? "Client \(id)"
        nameIsFallback = decodedName == nil
        relationNumber = try container.decodeFlexibleIntIfPresent(forKey: .relationNumber)
        address = try container.decodeIfPresent(String.self, forKey: .address)
        addressExt = try container.decodeIfPresent(String.self, forKey: .addressExt)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        phone = try container.decodeIfPresent(String.self, forKey: .phone)
        secondPhone = try container.decodeIfPresent(String.self, forKey: .secondPhone)
        email = try container.decodeIfPresent(String.self, forKey: .email)
        website = try container.decodeIfPresent(String.self, forKey: .website)
        remarks = try container.decodeIfPresent(String.self, forKey: .remarks)
        invoiceAttention = try container.decodeIfPresent(String.self, forKey: .invoiceAttention)
        iban = try container.decodeIfPresent(String.self, forKey: .iban)
        taxNumber = try container.decodeIfPresent(String.self, forKey: .taxNumber)
        invoiceEmail = try container.decodeIfPresent(String.self, forKey: .invoiceEmail)
        postAddress = try container.decodeIfPresent(String.self, forKey: .postAddress)
        postPostalCode = try container.decodeIfPresent(String.self, forKey: .postPostalCode)
        postCity = try container.decodeIfPresent(String.self, forKey: .postCity)
        postCountryCode = try container.decodeIfPresent(String.self, forKey: .postCountryCode)
        alternateCountryCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCountryCode
        )
        alternateCurrencyCode = try container.decodeIfPresent(
            String.self,
            forKey: .alternateCurrencyCode
        )
        rateID = try container.decodeFlexibleIntIfPresent(forKey: .rateID)
        internalAccount = try container.decodeFlexibleBoolIfPresent(forKey: .internalAccount) ?? false
        enabled = try container.decodeFlexibleIntIfPresent(forKey: .enabled)
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        contacts = try container.decodeIfPresent([PlannerContactSummary].self, forKey: .contacts) ?? []
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleInt(forKey key: Key) throws -> Int {
        if let integer = try? decode(Int.self, forKey: key) {
            return integer
        }
        if let string = try? decode(String.self, forKey: key),
           let integer = Int(string) {
            return integer
        }
        throw DecodingError.typeMismatch(
            Int.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected an integer or a numeric string."
            )
        )
    }

    func decodeCalendarEventID(forKey key: Key, isOperatorDuplicate: Bool) throws -> Int {
        if isOperatorDuplicate,
           let number = try? decode(Double.self, forKey: key),
           number.isFinite,
           let integer = Int(exactly: number.rounded(.towardZero)) {
            return integer
        }
        return try decodeFlexibleInt(forKey: key)
    }

    func decodeFlexibleIntIfPresent(forKey key: Key) throws -> Int? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        return try decodeFlexibleInt(forKey: key)
    }

    func decodeFlexibleStringIfPresent(forKey key: Key) throws -> String? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        if let string = try? decode(String.self, forKey: key) {
            return string
        }
        if let number = try? decode(Int.self, forKey: key) {
            return String(number)
        }
        if let number = try? decode(Double.self, forKey: key) {
            return String(number)
        }
        throw DecodingError.typeMismatch(
            String.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected a string or number."
            )
        )
    }

    func decodeFlexibleBoolIfPresent(forKey key: Key) throws -> Bool? {
        guard contains(key), try !decodeNil(forKey: key) else {
            return nil
        }
        if let value = try? decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? decode(Int.self, forKey: key) {
            return value != 0
        }
        if let value = try? decode(String.self, forKey: key) {
            switch value.lowercased() {
            case "1", "true", "yes":
                return true
            case "0", "false", "no":
                return false
            default:
                break
            }
        }
        throw DecodingError.typeMismatch(
            Bool.self,
            DecodingError.Context(
                codingPath: codingPath + [key],
                debugDescription: "Expected a boolean or boolean-like value."
            )
        )
    }
}

enum PlannerCalendarEventAppearance: Equatable {
    case invoiced
    case option
    case completed
    case createdToday
    case scheduled
    case agenda
    case sharedAgenda
    case maintenance
    case employee
    case employeeAbsence
    case employeeBirthday
    case deleted
}

private func plannerCalendarDurationMinutes(_ value: String?) -> Int {
    guard let value else { return 0 }
    let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = trimmedValue.split(separator: ":")
    let minutes: Double?
    if parts.count == 2 || parts.count == 3 {
        guard let hours = Double(parts[0]), let minutePart = Double(parts[1]) else { return 0 }
        minutes = hours * 60 + minutePart
    } else {
        minutes = Double(trimmedValue)
    }
    guard let minutes,
          minutes.isFinite,
          minutes >= 0,
          minutes < Double(Int.max) else {
        return 0
    }
    return Int(minutes)
}

struct PlannerCalendarOperatorChoice: Decodable, Identifiable, Hashable {
    let value: String
    let label: String

    var id: String { value }
}

struct PlannerCalendarOperatorChoicesReply: Decodable {
    let operators: [PlannerCalendarOperatorChoice]
}

struct PlannerCalendarProjectMediaItem: Decodable, Identifiable, Hashable {
    let id: Int
    let title: String
    let extensionName: String?
    let sizeBytes: Int?

    private enum CodingKeys: String, CodingKey {
        case id
        case displayTitle = "display_title"
        case filename
        case originalFilename = "original_filename"
        case extensionName = "extension"
        case size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleIntIfPresent(forKey: .id) ?? 0
        let names = [
            try container.decodeFlexibleStringIfPresent(forKey: .displayTitle),
            try container.decodeFlexibleStringIfPresent(forKey: .filename),
            try container.decodeFlexibleStringIfPresent(forKey: .originalFilename)
        ]
        title = names.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "File \(id)"
        extensionName = try container.decodeFlexibleStringIfPresent(forKey: .extensionName)
        sizeBytes = try container.decodeFlexibleIntIfPresent(forKey: .size).flatMap { $0 > 0 ? $0 : nil }
    }
}

struct PlannerCalendarProjectMediaReply: Decodable {
    let items: [PlannerCalendarProjectMediaItem]
}

struct PlannerCalendarEmailReply: Decodable {
    let success: Bool?
    let message: String?
}

struct PlannerCalendarEvent: Decodable, Identifiable {
    private struct ResourceSummary: Decodable {
        let id: Int?
        let name: String?
        let category: Int?
        let birthday: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
            case category
            case birthday
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name)
                category = try container.decodeFlexibleIntIfPresent(forKey: .category)
                birthday = try container.decodeFlexibleStringIfPresent(forKey: .birthday)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
                category = nil
                birthday = nil
            } else {
                throw DecodingError.typeMismatch(
                    ResourceSummary.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a resource object or array."
                    )
                )
            }
        }
    }

    private struct NamedRelation: Decodable {
        let id: Int?
        let name: String?

        enum CodingKeys: String, CodingKey {
            case id
            case name
        }

        init(from decoder: Decoder) throws {
            if let container = try? decoder.container(keyedBy: CodingKeys.self) {
                id = try container.decodeFlexibleIntIfPresent(forKey: .id)
                name = try container.decodeIfPresent(String.self, forKey: .name)
            } else if (try? decoder.unkeyedContainer()) != nil {
                id = nil
                name = nil
            } else {
                throw DecodingError.typeMismatch(
                    NamedRelation.self,
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "Expected a relation object or array."
                    )
                )
            }
        }
    }

    let id: Int
    let title: String?
    let product: String?
    let advertiser: String?
    let bookingNumber: String?
    let projectNumber: String?
    let start: Date
    let end: Date
    let resourceID: Int?
    let assignedResources: String?
    let resourceName: String?
    let resourceCategory: Int?
    let accountID: Int?
    let accountName: String?
    let agencyName: String?
    let productionCompanyName: String?
    let descriptionText: String?
    let instructions: String?
    let trafficInfo: String?
    let invoiceInfo: String?
    let bookedBy: String?
    let clientPresent: String?
    let bookedOperator: String?
    let createdBy: String?
    let eventType: Int?
    let completed: Bool
    let maintenance: Bool
    let bookingOption: Bool
    let blockOperator: Bool
    let hideRemarks: Bool
    let invoiceStatus: String?
    let created: Date?
    let worktype: Int
    let resourceBirthday: Date?
    let bookedOperatorID: Int?
    let enabled: Bool
    let updatedAt: String?
    let leadTimeMinutes: Int
    let bumperTimeMinutes: Int
    let cleanupTimeMinutes: Int
    let projectID: Int?
    let mailTo: String?
    let mailCc: String?
    let mailBcc: String?
    let mailInfo: String?

    var displayTitle: String {
        [title, product, advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Calendar item"
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case product
        case advertiser
        case bookingNumber = "book_nr"
        case projectNumber = "project_nr"
        case start
        case end
        case resourceID = "resource_id"
        case assignedResources = "resources"
        case resource
        case accountID = "account_id"
        case account
        case agency
        case productionCompany = "production_company"
        case descriptionText = "description"
        case instructions
        case trafficInfo = "traffic_info"
        case invoiceInfo = "invoice_info"
        case bookedBy = "booked_by"
        case clientPresent = "client_present"
        case bookedOperator = "booked_operator"
        case createdBy = "created_by"
        case eventType = "type"
        case completed
        case maintenance
        case bookingOption = "option"
        case blockOperator = "block_operator"
        case hideRemarks = "hide"
        case invoiceStatus = "invoice_status"
        case created
        case worktype
        case bookedOperatorID = "booked_operator_id"
        case enabled
        case updatedAt = "updated_at"
        case leadtime
        case bumpertime
        case cleanuptime
        case projectID = "project_id"
        case mailTo = "mail_to"
        case mailCc = "mail_cc"
        case mailBcc = "mail_bcc"
        case mailInfo = "mail_info"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        eventType = try container.decodeFlexibleIntIfPresent(forKey: .eventType)
        id = try container.decodeCalendarEventID(
            forKey: .id,
            isOperatorDuplicate: eventType == 0
        )
        title = try container.decodeFlexibleStringIfPresent(forKey: .title)
        product = try container.decodeFlexibleStringIfPresent(forKey: .product)
        advertiser = try container.decodeFlexibleStringIfPresent(forKey: .advertiser)
        bookingNumber = try container.decodeFlexibleStringIfPresent(forKey: .bookingNumber)
        projectNumber = try container.decodeFlexibleStringIfPresent(forKey: .projectNumber)
        start = try decodePlannerCalendarDate(container, forKey: .start)
        end = try decodePlannerCalendarDate(container, forKey: .end)
        let resource = try container.decodeIfPresent(ResourceSummary.self, forKey: .resource)
        resourceID = try container.decodeFlexibleIntIfPresent(forKey: .resourceID) ?? resource?.id
        assignedResources = try container.decodeFlexibleStringIfPresent(forKey: .assignedResources)
        resourceName = resource?.name
        resourceCategory = resource?.category
        let account = try container.decodeIfPresent(NamedRelation.self, forKey: .account)
        accountID = try container.decodeFlexibleIntIfPresent(forKey: .accountID) ?? account?.id
        accountName = account?.name
        agencyName = try container.decodeIfPresent(NamedRelation.self, forKey: .agency)?.name
        productionCompanyName = try container.decodeIfPresent(
            NamedRelation.self,
            forKey: .productionCompany
        )?.name
        descriptionText = try container.decodeFlexibleStringIfPresent(forKey: .descriptionText)
        instructions = try container.decodeFlexibleStringIfPresent(forKey: .instructions)
        trafficInfo = try container.decodeFlexibleStringIfPresent(forKey: .trafficInfo)
        invoiceInfo = try container.decodeFlexibleStringIfPresent(forKey: .invoiceInfo)
        bookedBy = try container.decodeFlexibleStringIfPresent(forKey: .bookedBy)
        clientPresent = try container.decodeFlexibleStringIfPresent(forKey: .clientPresent)
        bookedOperator = try container.decodeFlexibleStringIfPresent(forKey: .bookedOperator)
        createdBy = try container.decodeFlexibleStringIfPresent(forKey: .createdBy)
        completed = try container.decodeFlexibleBoolIfPresent(forKey: .completed) ?? false
        maintenance = try container.decodeFlexibleBoolIfPresent(forKey: .maintenance) ?? false
        bookingOption = try container.decodeFlexibleBoolIfPresent(forKey: .bookingOption) ?? false
        blockOperator = try container.decodeFlexibleBoolIfPresent(forKey: .blockOperator) ?? false
        hideRemarks = try container.decodeFlexibleBoolIfPresent(forKey: .hideRemarks) ?? false
        invoiceStatus = try container.decodeFlexibleStringIfPresent(forKey: .invoiceStatus)
        created = try decodeOptionalPlannerCalendarDate(container, forKey: .created)
        worktype = try container.decodeFlexibleIntIfPresent(forKey: .worktype) ?? 0
        resourceBirthday = resource?.birthday.flatMap(plannerCalendarDate)
        bookedOperatorID = try container.decodeFlexibleIntIfPresent(forKey: .bookedOperatorID)
        enabled = try container.decodeFlexibleBoolIfPresent(forKey: .enabled) ?? true
        updatedAt = try container.decodeFlexibleStringIfPresent(forKey: .updatedAt)
        leadTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .leadtime)
        )
        bumperTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .bumpertime)
        )
        cleanupTimeMinutes = plannerCalendarDurationMinutes(
            try container.decodeFlexibleStringIfPresent(forKey: .cleanuptime)
        )
        projectID = try container.decodeFlexibleIntIfPresent(forKey: .projectID)
        mailTo = Self.decodeMailText(container, forKey: .mailTo)
        mailCc = Self.decodeMailText(container, forKey: .mailCc)
        mailBcc = Self.decodeMailText(container, forKey: .mailBcc)
        mailInfo = Self.decodeMailText(container, forKey: .mailInfo)
    }

    /// Mail fields may arrive as a plain string, a string array, or a JSON-array string.
    private static func decodeMailText(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let text = try? container.decodeIfPresent(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("["),
               let data = trimmed.data(using: .utf8),
               let values = try? JSONSerialization.jsonObject(with: data) as? [String] {
                return values.joined(separator: ", ")
            }
            return text
        }
        if let values = try? container.decodeIfPresent([String].self, forKey: key) {
            return values.joined(separator: ", ")
        }
        return nil
    }

    var assignedResourceIDs: Set<Int> {
        var ids = Set([resourceID].compactMap { $0 })
        let additionalIDs = (assignedResources ?? "")
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        ids.formUnion(additionalIDs)
        return ids
    }

    var plainInstructions: String? {
        plainText(instructions)
    }

    var plainTrafficInfo: String? {
        plainText(trafficInfo)
    }

    var plainInvoiceInfo: String? {
        plainText(invoiceInfo)
    }

    private func plainText(_ value: String?) -> String? {
        guard let value else { return nil }
        let text = plannerPlainCalendarText(value)
        return text.isEmpty ? nil : text
    }

    var displayBookingTitle: String {
        let eventTitle = [title, product, advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " / ")
        let bookingReference = bookingNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "B#\(number)"
        }
        let projectReference = projectNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "P#\(number)"
        }
        let mainTitle = eventTitle.isEmpty ? (bookingReference ?? "Calendar item") : eventTitle
        let additionalBookingReference = eventTitle.isEmpty ? nil : bookingReference
        return ([mainTitle, additionalBookingReference, projectReference]
            .compactMap { $0 })
            .joined(separator: " ")
    }

    var timelineTitle: String? {
        switch eventType ?? -1 {
        case 1:
            return displayBookingTitle
        case 2, 3, 5:
            return nil
        default:
            return displayTitle
        }
    }

    var timelineDetail: String? {
        switch eventType ?? -1 {
        case 1:
            return accountName
        case 2:
            return plainInstructions ?? "Calendar item"
        case 3:
            let name = resourceName ?? "Calendar item"
            let status: String?
            if let resourceBirthday, plannerCalendarDatesShareMonthAndDay(resourceBirthday, start) {
                status = "Birthday"
            } else {
                switch worktype {
                case 0: status = nil
                case 1: status = "Vacation"
                case 2: status = "Ill"
                default: status = "Other"
                }
            }
            return status.map { "\(name) · \($0)" } ?? name
        case 5:
            return displayBookingTitle
        default:
            return descriptionText
        }
    }

    var detailsTitle: String {
        switch eventType ?? -1 {
        case 1, 5:
            return displayBookingTitle
        case 3:
            return resourceName ?? displayTitle
        default:
            return displayTitle
        }
    }

    func calendarAppearance(today: Date) -> PlannerCalendarEventAppearance? {
        guard enabled else { return .deleted }
        switch eventType ?? -1 {
        case 1, 5:
            if let invoiceStatus, invoiceStatus != "not_invoiced" { return .invoiced }
            if bookingOption && !completed { return .option }
            if completed { return .completed }
            if let created, Calendar.current.isDate(created, inSameDayAs: today) { return .createdToday }
            return .scheduled
        case 2:
            if maintenance { return .maintenance }
            if (assignedResources ?? "").contains(",") { return .sharedAgenda }
            return .agenda
        case 3:
            if let resourceBirthday, plannerCalendarDatesShareMonthAndDay(resourceBirthday, start) {
                return .employeeBirthday
            }
            return worktype == 0 ? .employee : .employeeAbsence
        default:
            return nil
        }
    }

    func calendarStatusText(today: Date) -> String {
        guard let appearance = calendarAppearance(today: today) else {
            return "Scheduled"
        }
        switch appearance {
        case .invoiced:
            return "Invoiced"
        case .option:
            return "Option"
        case .completed:
            return "Completed"
        case .createdToday:
            return "Created today"
        case .scheduled:
            return "Scheduled"
        case .agenda:
            return "Agenda"
        case .sharedAgenda:
            return "Shared agenda"
        case .maintenance:
            return "Maintenance"
        case .employee:
            return "Employee"
        case .employeeAbsence:
            return "Employee absence"
        case .employeeBirthday:
            return "Birthday"
        case .deleted:
            return "Deleted"
        }
    }
}

struct PlannerCalendarResource: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    let nameIsFallback: Bool
    let category: Int?
    let allowEditing: Bool?
    let checkAvailability: Bool?
    let position: Int?
    let groupKey: String?
    let groupSortKey: String?
    let groupLabel: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case category
        case allowEditing = "allow_editing"
        case checkAvailability = "check_availability"
        case position
        case groupKey = "group_key"
        case groupSortKey = "group_sort_key"
        case groupLabel = "group_label"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleInt(forKey: .id)
        let decodedName = try container.decodeFlexibleStringIfPresent(forKey: .name)
        name = decodedName ?? "Resource \(id)"
        nameIsFallback = decodedName == nil
        category = try container.decodeFlexibleIntIfPresent(forKey: .category)
        allowEditing = try container.decodeFlexibleBoolIfPresent(forKey: .allowEditing)
        checkAvailability = try container.decodeFlexibleBoolIfPresent(forKey: .checkAvailability)
        position = try container.decodeFlexibleIntIfPresent(forKey: .position)
        groupKey = try container.decodeFlexibleStringIfPresent(forKey: .groupKey)
        groupSortKey = try container.decodeFlexibleStringIfPresent(forKey: .groupSortKey)
        groupLabel = try container.decodeFlexibleStringIfPresent(forKey: .groupLabel)
    }
}

func plannerCalendarEmployeeEventRequestFields(
    event: PlannerCalendarEvent?,
    start: Date,
    end: Date,
    resourceID: Int,
    worktype: Int
) -> [String: Any] {
    let startText = PlannerAPI.apiDateString(start)
    let endText = PlannerAPI.apiDateString(end)
    return [
        "type": 3,
        "resource_id": resourceID,
        "resources": String(resourceID),
        "booked_start": startText,
        "booked_end": endText,
        "org_booked_start": event.map { PlannerAPI.apiDateString($0.start) } ?? startText,
        "org_booked_end": event.map { PlannerAPI.apiDateString($0.end) } ?? endText,
        "worktype": worktype
    ]
}

struct PlannerCalendarEventsEnvelope: Decodable {
    let events: [PlannerCalendarEvent]

    private enum CodingKeys: String, CodingKey {
        case data
        case events
    }

    init(from decoder: Decoder) throws {
        if (try? decoder.unkeyedContainer()) != nil {
            let container = try decoder.singleValueContainer()
            events = try container.decode([PlannerCalendarEvent].self)
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let events = try? container.decode([PlannerCalendarEvent].self, forKey: .data) {
            self.events = events
            return
        }
        if let events = try? container.decode([PlannerCalendarEvent].self, forKey: .events) {
            self.events = events
            return
        }
        if let nested = try? container.decode(Self.self, forKey: .data) {
            self.events = nested.events
            return
        }
        throw DecodingError.typeMismatch(
            [PlannerCalendarEvent].self,
            DecodingError.Context(
                codingPath: decoder.codingPath,
                debugDescription: "Expected a Calendar event array or data/events envelope."
            )
        )
    }
}

private func decodePlannerCalendarDate<Key: CodingKey>(
    _ container: KeyedDecodingContainer<Key>,
    forKey key: Key
) throws -> Date {
    guard let value = try container.decodeFlexibleStringIfPresent(forKey: key) else {
        throw DecodingError.valueNotFound(
            Date.self,
            DecodingError.Context(
                codingPath: container.codingPath + [key],
                debugDescription: "Expected an ISO-8601 date string."
            )
        )
    }

    let pattern = #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?(?:Z|[+-]\d{2}:\d{2})$"#
    guard value.range(of: pattern, options: .regularExpression) != nil else {
        throw DecodingError.dataCorruptedError(
            forKey: key,
            in: container,
            debugDescription: "Expected an ISO-8601 datetime with milliseconds or seconds and an explicit offset."
        )
    }

    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "yyyy-MM-dd'T'HH:mm:ssXXX"] {
        formatter.dateFormat = format
        if let date = formatter.date(from: value) {
            return date
        }
    }

    throw DecodingError.dataCorruptedError(
        forKey: key,
        in: container,
        debugDescription: "Expected an ISO-8601 date string."
    )
}

private func decodeOptionalPlannerCalendarDate<Key: CodingKey>(
    _ container: KeyedDecodingContainer<Key>,
    forKey key: Key
) throws -> Date? {
    guard let value = try container.decodeFlexibleStringIfPresent(forKey: key) else {
        return nil
    }
    return plannerCalendarDate(value)
}

private func plannerCalendarDate(_ value: String) -> Date? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.isLenient = false
    if value.range(
        of: #"^\d{4}-\d{2}-\d{2}(?: \d{2}:\d{2}:\d{2})?$"#,
        options: .regularExpression
    ) != nil {
        formatter.timeZone = .current
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) {
                return date
            }
        }
        return nil
    }
    guard value.range(
        of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?(?:Z|[+-]\d{2}:\d{2})$"#,
        options: .regularExpression
    ) != nil else {
        return nil
    }
    for format in ["yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "yyyy-MM-dd'T'HH:mm:ssXXX"] {
        formatter.dateFormat = format
        if let date = formatter.date(from: value) {
            return date
        }
    }
    return nil
}

private func plannerPlainCalendarText(_ value: String) -> String {
    let breaks = value.replacingOccurrences(
        of: #"(?i)<br\s*/?>|</(?:p|div|li)\s*>"#,
        with: "\n",
        options: .regularExpression
    )
    let withoutTags = breaks.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
    let decoded = withoutTags
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .replacingOccurrences(of: "&amp;", with: "&")
        .replacingOccurrences(of: "&lt;", with: "<")
        .replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&quot;", with: "\"")
        .replacingOccurrences(of: "&#39;", with: "'")
    return decoded
        .components(separatedBy: .newlines)
        .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        .joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func plannerCalendarDatesShareMonthAndDay(_ lhs: Date, _ rhs: Date) -> Bool {
    let calendar = Calendar.current
    return calendar.component(.month, from: lhs) == calendar.component(.month, from: rhs)
        && calendar.component(.day, from: lhs) == calendar.component(.day, from: rhs)
}

enum PlannerAPIError: LocalizedError {
    case invalidResponse(String)
    case requestFailed(String)
    case retryableRequestFailed(String)
    case twoFactorRequired(String)
    case conflict(String)

    var errorDescription: String? {
        switch self {
        case let .invalidResponse(details):
            return "Could not read the server response: \(details)"
        case let .requestFailed(message),
             let .retryableRequestFailed(message),
             let .twoFactorRequired(message),
             let .conflict(message):
            return message
        }
    }
}

private struct ClientDetailsEnvelope: Decodable {
    let data: PlannerClientDetails
}

private struct ProjectDetailsEnvelope: Decodable {
    let data: PlannerProjectDetails
}

private struct ContactDetailsEnvelope: Decodable {
    let data: PlannerContactSummary
}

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

private struct AdvertiserSuggestionsEnvelope: Decodable {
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

private struct MediaLibraryQueuedReply: Decodable {
    let queued: Bool
    let message: String?
}

private struct MediaLibraryMutationReply: Decodable {
    let success: Bool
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

private struct BroadcastChannelAuthorizationEnvelope: Decodable {
    let auth: String
}

private struct CountriesEnvelope: Decodable {
    let data: [PlannerCountry]
}

private struct MessageEnvelope: Decodable {
    let message: String
}

private struct VerificationStatusEnvelope: Decodable {
    let status: String
}

private struct PlannerUserEnvelope: Decodable {
    let user: PlannerUser
}

private struct PlannerEventValidationEnvelope: Decodable {
    let status: String
}

private struct ContactMutationEnvelope: Decodable {
    let status: String
    let message: String
}

private struct SavedRecordEnvelope: Decodable {
    struct Data: Decodable {
        let id: Int

        enum CodingKeys: String, CodingKey {
            case id
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decodeFlexibleInt(forKey: .id)
        }
    }

    let data: Data
}

struct PlannerAPI {
    static var baseURL: URL {
        resolveBaseURL(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        )
    }

    static func resolveBaseURL(arguments: [String], environment: [String: String]) -> URL {
#if DEBUG
        let useRelease = arguments.contains("--release")
            || environment["HANSPLANNER_USE_RELEASE"] == "true"
        let url = useRelease ? "https://hansplanner.com" : "https://dev.hansplanner.com"
#else
        let url = "https://hansplanner.com"
#endif
        return URL(string: url)!
    }

    private var baseURL: URL { Self.baseURL }
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    static func companyImageURL(filename: String) -> URL {
        baseURL
            .appendingPathComponent("images")
            .appendingPathComponent("company")
            .appendingPathComponent(filename)
    }

    func login(
        email: String,
        password: String,
        code: String?,
        recoveryCode: String? = nil
    ) async throws -> PlannerSession {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/login"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var body: [String: String] = [
            "email": email,
            "password": password,
            "device_name": "iOS"
        ]
        if let code, !code.isEmpty {
            body["code"] = code
        }
        if let recoveryCode, !recoveryCode.isEmpty {
            body["recovery_code"] = recoveryCode
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await perform(request)
    }

    func registerAccount(
        name: String,
        email: String,
        password: String,
        passwordConfirmation: String
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/register"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let language = Locale.current.identifier.replacingOccurrences(of: "_", with: "-")
        let body = [
            "name": name,
            "email": email,
            "password": password,
            "password_confirmation": passwordConfirmation,
            "browser_timezone": TimeZone.current.identifier,
            "browser_language": language,
            "browser_regional_format": language
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let response: MessageEnvelope = try await perform(request)
        return response.message
    }

    func resendVerificationEmail(for session: PlannerSession) async throws -> String {
        var request = URLRequest(
            url: try makeURL(path: "api/v1/auth/email/verification-notification")
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        let response: VerificationStatusEnvelope = try await perform(request)
        guard response.status == "verification-link-sent" ||
            response.status == "already_verified" else {
            throw PlannerAPIError.invalidResponse(
                "The server returned an unexpected email verification status."
            )
        }
        return response.status
    }

    func logout(for session: PlannerSession) async throws {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/logout"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        let (_, response) = try await self.session.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw PlannerAPIError.requestFailed("The server could not revoke the session.")
        }
    }

    func getCurrentUser(for session: PlannerSession) async throws -> PlannerUser {
        var request = URLRequest(url: try makeURL(path: "api/v1/auth/user"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(session.token)", forHTTPHeaderField: "Authorization")
        if let companyID = session.activeCompany?.id {
            request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        }
        let response: PlannerUserEnvelope = try await perform(request)
        return response.user
    }

    func getCalendarEvents(
        session: PlannerSession,
        companyID: Int,
        start: Date,
        end: Date,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "start", value: Self.apiDateString(start)),
                    URLQueryItem(name: "end", value: Self.apiDateString(end)),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func getCalendarEventsByBookingNumber(
        session: PlannerSession,
        companyID: Int,
        bookingNumber: Int,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        guard bookingNumber > 0 else {
            throw PlannerAPIError.requestFailed("Enter a valid booking number.")
        }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "book_nr", value: String(bookingNumber)),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func getCalendarEventsBySearch(
        session: PlannerSession,
        companyID: Int,
        query: String,
        showDeletedEvents: Bool = false
    ) async throws -> [PlannerCalendarEvent] {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            throw PlannerAPIError.requestFailed("Enter a calendar search term.")
        }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events",
                queryItems: [
                    URLQueryItem(name: "search", value: normalizedQuery),
                    URLQueryItem(
                        name: "show_deleted_events",
                        value: showDeletedEvents ? "true" : "false"
                    )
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
        let envelope: PlannerCalendarEventsEnvelope = try await perform(request)
        return envelope.events.filter { $0.eventType != 0 }
    }

    func saveCalendarAgendaEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent?,
        title: String,
        description: String,
        start: Date,
        end: Date,
        resourceIDs: [Int],
        maintenance: Bool,
        blockOperator: Bool,
        hideRemarks: Bool
    ) async throws {
        if let event, event.eventType != 2 {
            throw PlannerAPIError.requestFailed("Only agenda events can be edited here.")
        }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PlannerAPIError.requestFailed("Enter a title for the Calendar agenda event.")
        }

        var selectedResourceIDs: [Int] = []
        for resourceID in resourceIDs where resourceID > 0 {
            if !selectedResourceIDs.contains(resourceID) {
                selectedResourceIDs.append(resourceID)
            }
        }
        guard let resourceID = selectedResourceIDs.first else {
            throw PlannerAPIError.requestFailed("Select at least one Calendar resource.")
        }

        let payload: [String: Any] = [
            "title": title,
            "description": description,
            "type": 2,
            "resource_id": resourceID,
            "resources": selectedResourceIDs.map(String.init).joined(separator: ","),
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "maintenance": maintenance,
            "block_operator": blockOperator,
            "hide": hideRemarks
        ]
        let requestPayload = try event.map {
            try versionedMutationPayload(
                payload,
                updatedAt: $0.updatedAt,
                recordName: "Calendar agenda event"
            )
        } ?? payload
        let body = try JSONSerialization.data(withJSONObject: requestPayload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event?.id ?? 0)/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The agenda event could not be validated.")
        }

        var saveRequest = URLRequest(
            url: try makeURL(
                path: event.map { "api/v1/planner/events/\($0.id)" } ?? "api/v1/planner/events"
            )
        )
        saveRequest.httpMethod = event == nil ? "POST" : "PUT"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func saveCalendarEmployeeEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent?,
        start: Date,
        end: Date,
        resourceID: Int,
        worktype: Int
    ) async throws {
        if let event, event.eventType != 3 {
            throw PlannerAPIError.requestFailed("Only employee events can be edited here.")
        }
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Select an employee resource.")
        }
        guard (0...3).contains(worktype) else {
            throw PlannerAPIError.requestFailed("Select a valid employee event type.")
        }
        guard end > start else {
            throw PlannerAPIError.requestFailed("The employee event end must be after its start.")
        }

        let payload = plannerCalendarEmployeeEventRequestFields(
            event: event,
            start: start,
            end: end,
            resourceID: resourceID,
            worktype: worktype
        )
        let requestPayload = try event.map {
            try versionedMutationPayload(
                payload,
                updatedAt: $0.updatedAt,
                recordName: "Calendar employee event"
            )
        } ?? payload
        let body = try JSONSerialization.data(withJSONObject: requestPayload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event?.id ?? 0)/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The employee event could not be validated.")
        }

        var saveRequest = URLRequest(
            url: try makeURL(
                path: event.map { "api/v1/planner/events/\($0.id)" } ?? "api/v1/planner/events"
            )
        )
        saveRequest.httpMethod = event == nil ? "POST" : "PUT"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func saveCalendarBookingEvent(
        session: PlannerSession,
        companyID: Int,
        eventType: Int,
        bookingNumber: Int,
        projectNumber: Int,
        projectID: Int?,
        facilityID: Int?,
        resourceID: Int,
        start: Date,
        end: Date,
        title: String,
        product: String,
        advertiser: String,
        description: String,
        option: Bool,
        maintenance: Bool,
        leadTimeMinutes: Int,
        bumperTimeMinutes: Int,
        cleanupTimeMinutes: Int,
        incrementBookingNumber: Bool,
        accountID: Int?,
        agencyID: Int?,
        productionCompanyID: Int?,
        rateID: Int?
    ) async throws {
        guard eventType == 1 || eventType == 5 else {
            throw PlannerAPIError.requestFailed("Choose a room booking or equipment event.")
        }
        guard bookingNumber > 0, projectNumber > 0 else {
            throw PlannerAPIError.requestFailed("Enter valid booking and project numbers.")
        }
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Select a Calendar resource.")
        }
        guard end > start else {
            throw PlannerAPIError.requestFailed("The event end must be after its start.")
        }

        func nullableText(_ value: String) -> Any {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? NSNull() : trimmed
        }

        var payload: [String: Any] = [
            "type": eventType,
            "book_nr": bookingNumber,
            "project_nr": projectNumber,
            "resource_id": resourceID,
            "resources": String(resourceID),
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "title": nullableText(title),
            "product": nullableText(product),
            "advertiser": nullableText(advertiser),
            "description": nullableText(description),
            "option": option,
            "maintenance": maintenance,
            "leadtime": Self.apiDurationString(leadTimeMinutes),
            "bumpertime": Self.apiDurationString(bumperTimeMinutes),
            "cleanuptime": Self.apiDurationString(cleanupTimeMinutes)
        ]
        if let projectID, projectID > 0 {
            payload["project_id"] = projectID
        }
        if let facilityID, facilityID > 0 {
            payload["facility_id"] = facilityID
        }
        if let accountID, accountID > 0 {
            payload["account_id"] = accountID
        }
        if let agencyID, agencyID > 0 {
            payload["agency_id"] = agencyID
        }
        if let productionCompanyID, productionCompanyID > 0 {
            payload["production_company_id"] = productionCompanyID
        }
        if let rateID, rateID > 0 {
            payload["rate_id"] = rateID
        }
        if incrementBookingNumber {
            payload["incrementLastNr"] = true
        }
        let body = try JSONSerialization.data(withJSONObject: payload)

        var validationRequest = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/0/validate")
        )
        validationRequest.httpMethod = "POST"
        validationRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        validationRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        validationRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        validationRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        validationRequest.httpBody = body
        let validation: PlannerEventValidationEnvelope = try await perform(validationRequest)
        guard validation.status == "success" else {
            throw PlannerAPIError.requestFailed("The booking event could not be validated.")
        }

        var saveRequest = URLRequest(url: try makeURL(path: "api/v1/planner/events"))
        saveRequest.httpMethod = "POST"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        saveRequest.setValue(
            "application/json; charset=utf-8",
            forHTTPHeaderField: "Content-Type"
        )
        saveRequest.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        saveRequest.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        saveRequest.httpBody = body
        let _: MessageEnvelope = try await perform(saveRequest)
    }

    func updateCalendarEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent,
        start: Date,
        end: Date,
        resourceID: Int? = nil,
        assignedResources: String? = nil
    ) async throws {
        guard let resourceID = resourceID ?? event.resourceID else {
            throw PlannerAPIError.requestFailed("This Calendar item has no resource assignment; reload before changing it.")
        }

        var payload: [String: Any] = [
            "booked_start": Self.apiDateString(start),
            "booked_end": Self.apiDateString(end),
            "type": event.eventType ?? 0,
            "resource_id": resourceID,
            "resources": assignedResources
                ?? event.assignedResources.flatMap { $0.isEmpty ? nil : $0 }
                ?? String(resourceID),
            "leadtime": Self.apiDurationString(event.leadTimeMinutes),
            "bumpertime": Self.apiDurationString(event.bumperTimeMinutes),
            "cleanuptime": Self.apiDurationString(event.cleanupTimeMinutes)
        ]
        if event.eventType == 3 {
            payload["worktype"] = event.worktype
        }
        if (event.eventType ?? -1) == 1 || (event.eventType ?? -1) == 5 {
            guard let bookingNumber = event.bookingNumber.flatMap({ Int($0) }),
                  bookingNumber > 0,
                  let projectNumber = event.projectNumber.flatMap({ Int($0) }),
                  projectNumber > 0 else {
                throw PlannerAPIError.requestFailed(
                    "This booking is missing a required reference number; reload before changing it."
                )
            }
            payload["book_nr"] = bookingNumber
            payload["project_nr"] = projectNumber
        }
        let body = try versionedMutationPayload(
            payload,
            updatedAt: event.updatedAt,
            recordName: "Calendar item"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/events/\(event.id)"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func deleteCalendarEvent(
        session: PlannerSession,
        companyID: Int,
        event: PlannerCalendarEvent
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: event.updatedAt,
            recordName: "Calendar item"
        )
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/\(event.id)")
        )
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func getCalendarResources(
        session: PlannerSession,
        companyID: Int
    ) async throws -> [PlannerCalendarResource] {
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/resources"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func getCalendarSubFacilities(
        session: PlannerSession,
        companyID: Int,
        resourceID: Int
    ) async throws -> [PlannerFacility] {
        guard resourceID > 0 else {
            throw PlannerAPIError.requestFailed("Choose a room before loading facilities.")
        }
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/resources/\(resourceID)/sub-facilities")
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func getCalendarBookingChoices(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerBookingChoices {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events/bookings",
                queryItems: [
                    URLQueryItem(name: "search", value: search),
                    URLQueryItem(name: "page", value: String(max(1, page)))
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
        return try await perform(request)
    }

    func getCalendarOperatorChoices(
        session: PlannerSession,
        companyID: Int,
        eventID: Int,
        startDate: String?,
        endDate: String?
    ) async throws -> [PlannerCalendarOperatorChoice] {
        var queryItems: [URLQueryItem] = []
        if let startDate { queryItems.append(URLQueryItem(name: "startDate", value: startDate)) }
        if let endDate { queryItems.append(URLQueryItem(name: "endDate", value: endDate)) }
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/planner/events/\(eventID)/jobs-for-operator/operators",
                queryItems: queryItems
            )
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let reply: PlannerCalendarOperatorChoicesReply = try await perform(request)
        return reply.operators
    }

    func getCalendarProjectMedia(
        session: PlannerSession,
        companyID: Int,
        projectID: Int
    ) async throws -> [PlannerCalendarProjectMediaItem] {
        let request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/projects/\(projectID)",
            session: session,
            companyID: companyID
        )
        let reply: PlannerCalendarProjectMediaReply = try await perform(request)
        return reply.items
    }

    func sendCalendarEventEmail(
        session: PlannerSession,
        companyID: Int,
        payload: [String: Any]
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/planner/events/send-email"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        let reply: PlannerCalendarEmailReply = try await perform(request)
        guard reply.success == true else {
            throw PlannerAPIError.invalidResponse(reply.message ?? String(
                localized: "The calendar email could not be sent.",
                locale: PlannerApplicationLanguage.currentLocale
            ))
        }
        return reply.message ?? String(
            localized: "The calendar email was sent.",
            locale: PlannerApplicationLanguage.currentLocale
        )
    }

    func getCalendarNextBookingNumber(
        session: PlannerSession,
        companyID: Int
    ) async throws -> Int {
        var request = URLRequest(
            url: try makeURL(path: "api/v1/planner/events/bookings/next-number")
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let response: [String: Int] = try await perform(request)
        guard let number = response["book_nr"], number > 0 else {
            throw PlannerAPIError.invalidResponse("The next booking number preview was invalid.")
        }
        return number
    }

    func getProjects(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerProjectPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/projects",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(max(1, page)))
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
        return try await perform(request)
    }

    func getProjectDeadlines(
        session: PlannerSession,
        companyID: Int,
        page: Int = 1,
        perPage: Int = 20
    ) async throws -> PlannerProjectDeadlinesPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/projects/deadlines",
                queryItems: [
                    URLQueryItem(name: "page", value: String(max(1, page))),
                    URLQueryItem(name: "per_page", value: String(min(100, max(1, perPage))))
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
        return try await perform(request)
    }

    func getProjectDetails(
        session: PlannerSession,
        companyID: Int,
        projectID: Int
    ) async throws -> PlannerProjectDetails {
        var request = URLRequest(url: try makeURL(path: "api/v1/projects/\(projectID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ProjectDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func getRates(session: PlannerSession, companyID: Int) async throws -> [PlannerRate] {
        var request = URLRequest(url: try makeURL(path: "api/v1/rates"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func saveProject(
        session: PlannerSession,
        companyID: Int,
        projectID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws -> Int {
        var body = payload
        if projectID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "project"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: projectID.map { "api/v1/projects/\($0)" } ?? "api/v1/projects"
            )
        )
        request.httpMethod = projectID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: SavedRecordEnvelope = try await perform(request)
        return envelope.data.id
    }

    func deleteProject(
        session: PlannerSession,
        companyID: Int,
        projectID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "project"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/projects/\(projectID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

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
        let _: MessageEnvelope = try await perform(request)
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
        let _: MessageEnvelope = try await perform(request)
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
        let _: MessageEnvelope = try await perform(request)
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
        let _: MessageEnvelope = try await perform(request)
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
        itemIDs: [Int]
    ) async throws {
        var request = try authenticatedMediaLibraryRequest(
            path: "api/v1/media-library/bulk-delete",
            session: session,
            companyID: companyID
        )
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["item_ids": itemIDs])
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
        parentID: Int?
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
        isCompleted: Bool? = nil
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
        let (temporaryURL, response) = try await self.session.download(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The file download response was not HTTP.")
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
            safeFilename.isEmpty ? "file-\(itemID)" : safeFilename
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

    func authorizeBroadcastChannel(
        session: PlannerSession,
        companyID: Int,
        channelName: String,
        socketID: String
    ) async throws -> String {
        var request = URLRequest(url: try makeURL(path: "api/v1/broadcasting/auth"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "channel_name": channelName,
            "socket_id": socketID
        ])
        let envelope: BroadcastChannelAuthorizationEnvelope = try await perform(request)
        return envelope.auth
    }

    private func authenticatedMediaLibraryRequest(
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

    func getClients(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1,
        perPage: Int = 20
    ) async throws -> PlannerClientPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/relations",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "per_page", value: String(perPage))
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
        return try await perform(request)
    }

    func getAdvertiserSuggestions(
        session: PlannerSession,
        companyID: Int,
        search: String,
        limit: Int = 20
    ) async throws -> [String] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/advertisers/find",
                queryItems: [
                    URLQueryItem(name: "search", value: search),
                    URLQueryItem(name: "limit", value: String(min(50, max(1, limit))))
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
        let response: AdvertiserSuggestionsEnvelope = try await perform(request)
        return response.data.map(\.value)
    }

    func getClientDetails(
        session: PlannerSession,
        companyID: Int,
        clientID: Int
    ) async throws -> PlannerClientDetails {
        var request = URLRequest(url: try makeURL(path: "api/v1/relations/\(clientID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ClientDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func getCountries(session: PlannerSession, companyID: Int) async throws -> [PlannerCountry] {
        var request = URLRequest(url: try makeURL(path: "api/v1/countries"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: CountriesEnvelope = try await perform(request)
        return envelope.data
    }

    func getContactFunctionSuggestions(
        session: PlannerSession,
        companyID: Int,
        query: String
    ) async throws -> [String] {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/contact-functions",
                queryItems: [URLQueryItem(name: "q", value: query)]
            )
        )
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        return try await perform(request)
    }

    func saveClient(
        session: PlannerSession,
        companyID: Int,
        clientID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws -> Int {
        var body = payload
        if clientID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "client"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: clientID.map { "api/v1/relations/\($0)" } ?? "api/v1/relations"
            )
        )
        request.httpMethod = clientID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: SavedRecordEnvelope = try await perform(request)
        return envelope.data.id
    }

    func deleteClient(
        session: PlannerSession,
        companyID: Int,
        clientID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "client"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/relations/\(clientID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func getContacts(
        session: PlannerSession,
        companyID: Int,
        search: String,
        page: Int = 1
    ) async throws -> PlannerContactPage {
        var request = URLRequest(
            url: try makeURL(
                path: "api/v1/contacts",
                queryItems: [
                    URLQueryItem(name: "q", value: search),
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "per_page", value: "20")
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
        return try await perform(request)
    }

    func getContactDetails(
        session: PlannerSession,
        companyID: Int,
        contactID: Int
    ) async throws -> PlannerContactSummary {
        var request = URLRequest(url: try makeURL(path: "api/v1/contacts/\(contactID)"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        let envelope: ContactDetailsEnvelope = try await perform(request)
        return envelope.data
    }

    func saveContact(
        session: PlannerSession,
        companyID: Int,
        contactID: Int?,
        updatedAt: String?,
        payload: [String: Any]
    ) async throws {
        var body = payload
        if contactID != nil {
            body = try versionedMutationPayload(
                payload,
                updatedAt: updatedAt,
                recordName: "contact"
            )
        }
        var request = URLRequest(
            url: try makeURL(
                path: contactID.map { "api/v1/contacts/\($0)" } ?? "api/v1/contacts"
            )
        )
        request.httpMethod = contactID == nil ? "POST" : "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let envelope: ContactMutationEnvelope = try await perform(request)
        guard envelope.status == "success" else {
            throw PlannerAPIError.requestFailed(envelope.message)
        }
    }

    func deleteContact(
        session: PlannerSession,
        companyID: Int,
        contactID: Int,
        updatedAt: String?
    ) async throws {
        let body = try versionedMutationPayload(
            [:],
            updatedAt: updatedAt,
            recordName: "contact"
        )
        var request = URLRequest(url: try makeURL(path: "api/v1/contacts/\(contactID)"))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "\(session.tokenType) \(session.token)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(String(companyID), forHTTPHeaderField: "X-Company-ID")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let _: MessageEnvelope = try await perform(request)
    }

    func versionedMutationPayload(
        _ payload: [String: Any],
        updatedAt: String?,
        recordName: String
    ) throws -> [String: Any] {
        guard let updatedAt else {
            throw PlannerAPIError.requestFailed(
                "The \(recordName) version is missing; reload before mutating it."
            )
        }
        var body = payload
        body["updated_at"] = updatedAt
        return body
    }

    private func makeURL(
        path: String,
        queryItems: [URLQueryItem] = []
    ) throws -> URL {
        guard var components = URLComponents(
            url: baseURL,
            resolvingAgainstBaseURL: false
        ) else {
            throw PlannerAPIError.invalidResponse("The API URL is invalid.")
        }
        components.path += "/" + path
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else {
            throw PlannerAPIError.invalidResponse("The API URL is invalid.")
        }
        return url
    }

    static func apiDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        return formatter.string(from: date)
    }

    private static func apiDurationString(_ minutes: Int) -> String {
        let duration = max(0, minutes)
        return String(format: "%02d:%02d", duration / 60, duration % 60)
    }

    private func perform<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw PlannerAPIError.invalidResponse("The server response was not HTTP.")
        }
        guard (200..<300).contains(response.statusCode) else {
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let errors = payload?["errors"] as? [String: Any]
            let message = payload?["message"] as? String
                ?? validationMessage(errors)
                ?? String(
                    localized: "Request failed (HTTP \(String(response.statusCode))).",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            if isConflict(statusCode: response.statusCode, payload: payload) {
                throw PlannerAPIError.conflict(formatBackendMessage(message))
            }
            let messageLowercased = message.lowercased()
            let needsTwoFactor = errors?["code"] != nil
                || errors?["recovery_code"] != nil
                || payload?["requires_two_factor"] as? Bool == true
                || payload?["two_factor_required"] as? Bool == true
                || messageLowercased.contains("two-factor")
                || messageLowercased.contains("two factor")
            if needsTwoFactor {
                throw PlannerAPIError.twoFactorRequired(message)
            }
            if response.statusCode == 408
                || response.statusCode == 429
                || response.statusCode >= 500 {
                throw PlannerAPIError.retryableRequestFailed(message)
            }
            throw PlannerAPIError.requestFailed(message)
        }
        let responsePayload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if isConflict(statusCode: response.statusCode, payload: responsePayload) {
            let message = responsePayload?["message"] as? String
                ?? "This record was changed elsewhere."
            throw PlannerAPIError.conflict(formatBackendMessage(message))
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch let error as DecodingError {
            throw PlannerAPIError.invalidResponse(describeDecodingError(error))
        } catch {
            throw PlannerAPIError.invalidResponse(error.localizedDescription)
        }
    }

    func isConflict(statusCode: Int, payload: [String: Any]?) -> Bool {
        let errors = payload?["errors"] as? [String: Any]
        return payload?["status"] as? String == "conflict"
            || errors?["optimistic_lock"] != nil
            || (statusCode == 409 && errors?["updated_at"] != nil)
    }

    func formatBackendMessage(_ message: String) -> String {
        message.replacingOccurrences(
            of: "<br\\s*/?>",
            with: "\n",
            options: .regularExpression
        )
    }

    private func validationMessage(_ errors: [String: Any]?) -> String? {
        guard let errors else { return nil }
        let messages = errors.keys.sorted().flatMap { key -> [String] in
            guard let value = errors[key] else { return [] }
            if let values = value as? [String] {
                return values
            }
            if let value = value as? String {
                return [value]
            }
            return []
        }
        return messages.isEmpty ? nil : messages.joined(separator: "\n")
    }

    private func describeDecodingError(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case let .dataCorrupted(value),
             let .keyNotFound(_, value),
             let .typeMismatch(_, value),
             let .valueNotFound(_, value):
            context = value
        @unknown default:
            return error.localizedDescription
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        let location = path.isEmpty ? "response" : path
        return "\(location): \(context.debugDescription)"
    }
}
