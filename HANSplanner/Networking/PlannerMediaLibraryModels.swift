import Foundation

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
    let audioInformation: PlannerMediaLibraryAudioInformation?
    let derivatives: [PlannerMediaLibraryDerivative]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: PlannerDynamicCodingKey.self)
        let ffprobe = try container.decodeIfPresent(
            PlannerMediaLibraryJSONValue.self,
            forKey: PlannerDynamicCodingKey(stringValue: "ffprobe")!
        )
        let loudness = try container.decodeIfPresent(
            PlannerMediaLibraryJSONValue.self,
            forKey: PlannerDynamicCodingKey(stringValue: "loudness")!
        )
        audioInformation = Self.parseAudioInformation(ffprobe: ffprobe, loudness: loudness)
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

    private static func parseAudioInformation(
        ffprobe: PlannerMediaLibraryJSONValue?,
        loudness: PlannerMediaLibraryJSONValue?
    ) -> PlannerMediaLibraryAudioInformation? {
        let ffprobeValues: [String: PlannerMediaLibraryJSONValue]
        if case let .object(values)? = ffprobe {
            ffprobeValues = values
        } else {
            ffprobeValues = [:]
        }
        let audioValues: [String: PlannerMediaLibraryJSONValue]?
        if case let .object(values)? = ffprobeValues["audio"] {
            audioValues = values
        } else {
            audioValues = nil
        }
        let loudnessValue = loudness ?? audioValues?["loudness"]
        let loudnessValues: [String: PlannerMediaLibraryJSONValue]?
        if case let .object(values)? = loudnessValue {
            loudnessValues = values
        } else {
            loudnessValues = nil
        }
        let hasReadyLoudness = loudnessValues?["status"]?.displayValue == "ready"
        guard audioValues != nil || hasReadyLoudness else { return nil }
        let audioStreamNumbers: [String]
        if case let .array(values)? = loudnessValues?["audio_stream_numbers"] {
            audioStreamNumbers = values.map(\.displayValue).filter { !$0.isEmpty }
        } else {
            audioStreamNumbers = []
        }
        return PlannerMediaLibraryAudioInformation(
            codec: Self.displayValue("codec_name", in: audioValues)
                ?? Self.displayValue("audio_codec", in: ffprobeValues),
            bitRate: Self.displayValue("bit_rate", in: audioValues),
            channels: Self.displayValue("channels", in: audioValues),
            streamCount: Self.displayValue("stream_count", in: audioValues),
            channelLayout: Self.displayValue("channel_layout", in: audioValues),
            sampleRate: Self.displayValue("sample_rate", in: audioValues)
                ?? Self.displayValue("sample_rate", in: ffprobeValues),
            r128Loudness: Self.displayValue("input_i", in: loudnessValues),
            meetsR128Target: Self.booleanValue("meets_target", in: loudnessValues),
            truePeak: Self.displayValue("input_tp", in: loudnessValues),
            meetsTruePeakTarget: Self.booleanValue("meets_true_peak_target", in: loudnessValues),
            audioStreamNumbers: audioStreamNumbers
        )
    }

    private static func displayValue(
        _ key: String,
        in values: [String: PlannerMediaLibraryJSONValue]?
    ) -> String? {
        guard let value = values?[key]?.displayValue, !value.isEmpty else { return nil }
        return value
    }

    private static func booleanValue(
        _ key: String,
        in values: [String: PlannerMediaLibraryJSONValue]?
    ) -> Bool? {
        guard case let .bool(value)? = values?[key] else { return nil }
        return value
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

struct PlannerMediaLibraryAudioInformation {
    let codec: String?
    let bitRate: String?
    let channels: String?
    let streamCount: String?
    let channelLayout: String?
    let sampleRate: String?
    let r128Loudness: String?
    let meetsR128Target: Bool?
    let truePeak: String?
    let meetsTruePeakTarget: Bool?
    let audioStreamNumbers: [String]

    static let empty = PlannerMediaLibraryAudioInformation(
        codec: nil,
        bitRate: nil,
        channels: nil,
        streamCount: nil,
        channelLayout: nil,
        sampleRate: nil,
        r128Loudness: nil,
        meetsR128Target: nil,
        truePeak: nil,
        meetsTruePeakTarget: nil,
        audioStreamNumbers: []
    )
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

struct PlannerMediaLibraryFFmpegState: Decodable {
    let status: String?
    let stage: String?
    let progress: Int?
    let currentFileQuality: String?
    let currentFileIndex: Int?
    let totalFiles: Int?

    private enum CodingKeys: String, CodingKey {
        case status
        case stage
        case progress
        case currentFileQuality = "current_file_quality"
        case currentFileIndex = "current_file_index"
        case totalFiles = "total_files"
    }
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
    let ffmpeg: PlannerMediaLibraryFFmpegState?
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
    let audioInformation: PlannerMediaLibraryAudioInformation?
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
        case ffmpeg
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
        ffmpeg = try container.decodeIfPresent(
            PlannerMediaLibraryFFmpegState.self,
            forKey: .ffmpeg
        )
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
        audioInformation = information?.audioInformation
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
        let id: Int?
        let name: String?
    }

    let id: Int
    let parentID: Int?
    let body: String
    let visibility: String
    let timeSeconds: Double?
    let pageNumber: Int?
    let annotation: [PlannerMediaLibraryCommentAnnotation]?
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
        case annotation
        case isCompleted = "is_completed"
        case user
        case authorName = "author_name"
        case createdAt = "created_at"
        case isEdited = "is_edited"
        case canEdit = "can_edit"
        case canDelete = "can_delete"
    }
}

struct PlannerMediaLibraryCommentAnnotation: Decodable {
    struct Point: Decodable {
        let x: Double
        let y: Double
    }

    let type: String
    let color: String
    let filled: Bool
    let points: [Point]
}

struct PlannerMediaLibraryCommentsEnvelope: Decodable {
    let comments: [PlannerMediaLibraryComment]
}

struct PlannerMediaLibraryCommentEnvelope: Decodable {
    let comment: PlannerMediaLibraryComment
}

struct PlannerMediaLibraryVersionsEnvelope: Decodable {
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

