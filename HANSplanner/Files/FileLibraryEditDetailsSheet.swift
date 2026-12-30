import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

private struct FileLibraryEditOption: Identifiable {
    let value: String
    let label: LocalizedStringKey

    var id: String { value }
}

private struct FileLibraryInformationGroup: Identifiable {
    let id: Int
    let title: String?
    let rows: [PlannerMediaLibraryInfoRow]
}

private struct FileLibraryInformationField: Identifiable {
    let id: String
    let label: String
    let value: String
    let meetsTarget: Bool?
}

private struct FileLibrarySpotDeliControls: View {
    @Binding var broadcasters: [String]
    @Binding var exchange: Bool
    @Binding var tagOn: Bool
    let isDisabled: Bool

    private let broadcasterOptions = ["Ster", "Ad Alliance", "Talpa"]

    private var broadcasterSummary: String {
        broadcasters.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Only used in SpotDeli.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    broadcasterSelector
                    toggleControl("Exchange", isOn: $exchange)
                    toggleControl("Tag-on", isOn: $tagOn)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    broadcasterSelector
                    HStack(spacing: 12) {
                        toggleControl("Exchange", isOn: $exchange)
                        toggleControl("Tag-on", isOn: $tagOn)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(uiColor: .separator), lineWidth: 1)
        }
    }

    private var broadcasterSelector: some View {
        HStack(spacing: 8) {
            Text("Broadcasters")
                .font(.body.weight(.semibold))
            Menu {
                ForEach(broadcasterOptions, id: \.self) { broadcaster in
                    Toggle(
                        broadcaster,
                        isOn: Binding(
                            get: { broadcasters.contains(broadcaster) },
                            set: { isSelected in
                                if isSelected && !broadcasters.contains(broadcaster) {
                                    broadcasters.append(broadcaster)
                                } else if !isSelected {
                                    broadcasters.removeAll { $0 == broadcaster }
                                }
                            }
                        )
                    )
                }
            } label: {
                HStack(spacing: 8) {
                    Text(broadcasterSummary.isEmpty ? "Not set" : broadcasterSummary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(width: 220, height: 40)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(uiColor: .separator), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func toggleControl(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 4) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(Text(label))
                .disabled(isDisabled)
            Text(label)
                .fixedSize()
        }
    }
}

struct FileLibraryEditDetailsSheet: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let file: PlannerMediaLibraryItem
    @Binding var draft: PlannerMediaLibraryEditData
    @Binding var error: String?
    @Binding var isSaving: Bool
    @Binding var isDeleting: Bool
    let onSave: () async -> Void
    let onDelete: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var activeTab = 0
    @State private var relationTab = 0
    @State private var projectSearch = ""
    @State private var relationSearch = ""
    @State private var tagInput = ""
    @State private var advertiserOptions: [String] = []
    @State private var isLoadingAdvertisers = false
    @State private var advertiserLookupError: String?
    @State private var projects: [PlannerProject] = []
    @State private var relations: [PlannerMediaLibraryRelation] = []
    @State private var selectorError: String?
    @State private var pendingProjectDetails: PlannerProjectDetails?
    @State private var showProjectCopyConfirmation = false
    @State private var showDeleteConfirmation = false
    @State private var downloadingDerivativeID: String?
    @State private var derivativeDownloadError: String?
    @State private var sharedDerivative: SharedFile?
    @FocusState private var isAdvertiserFocused: Bool

    private let categories: [FileLibraryEditOption] = [
        .init(value: "video_masters", label: "Video masters"),
        .init(value: "video", label: "Videos"),
        .init(value: "image", label: "Images"),
        .init(value: "audio", label: "Audio"),
        .init(value: "document", label: "Documents"),
        .init(value: "archive", label: "Archives"),
        .init(value: "wip", label: "WIP"),
        .init(value: "offline_edit", label: "Offline edit"),
        .init(value: "artwork", label: "Artwork"),
        .init(value: "print", label: "Print"),
        .init(value: "purchase_order", label: "Purchase order (PO)"),
        .init(value: "other", label: "Other")
    ]

    private let contents: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "generic", label: "Generic"),
        .init(value: "master", label: "Master"),
        .init(value: "olv", label: "OLV (online version)"),
        .init(value: "tvc", label: "TVC Content (TV commercial)")
    ]

    private let statuses: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "waiting_for_approval", label: "Waiting for approval"),
        .init(value: "rejected", label: "Rejected"),
        .init(value: "approved", label: "Approved")
    ]

    @ViewBuilder
    private func derivativeValue(
        _ title: LocalizedStringKey,
        value: String,
        monospaced: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if monospaced {
                Text(verbatim: value)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text(verbatim: value)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private func derivativeCreatedLabel(_ value: String?) -> String {
        guard let value else { return "—" }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = fractional.date(from: value) ?? ISO8601DateFormatter().date(from: value) else {
            return value
        }
        let formatter = DateFormatter()
        formatter.locale = PlannerApplicationLanguage.currentLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.setLocalizedDateFormatFromTemplate("ddMMyyyyHHmm")
        return formatter.string(from: date)
    }

    private var relationName: String {
        switch relationTab {
        case 0: draft.accountName
        case 1: draft.agencyName
        default: draft.productionCompanyName
        }
    }

    private var displayedAudioInformation: PlannerMediaLibraryAudioInformation? {
        file.audioInformation
            ?? (file.mediaType?.lowercased() == "audio" ? .empty : nil)
    }

    private var fileInformationGroups: [FileLibraryInformationGroup] {
        var groups: [FileLibraryInformationGroup] = []
        var currentTitle: String?
        var currentRows: [PlannerMediaLibraryInfoRow] = []
        var hasCurrentGroup = false
        for row in file.fileInformation {
            if row.isSection && row.depth == 0 {
                if hasCurrentGroup {
                    groups.append(
                        FileLibraryInformationGroup(
                            id: groups.count,
                            title: currentTitle,
                            rows: currentRows
                        )
                    )
                }
                currentTitle = row.label
                currentRows = []
                hasCurrentGroup = true
            } else if hasCurrentGroup {
                currentRows.append(row)
            }
        }
        if hasCurrentGroup {
            groups.append(
                FileLibraryInformationGroup(
                    id: groups.count,
                    title: currentTitle,
                    rows: currentRows
                )
            )
        }
        return groups
    }

    private func fileInformationValue(
        _ path: String,
        fallback: String = "—"
    ) -> String {
        guard let value = file.fileInformation.first(where: { $0.id == path })?.value
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return fallback
        }
        return value
    }

    private var fileInformationContainer: String {
        fileInformationValue(
            "ffprobe.format.format_long_name",
            fallback: fileInformationValue(
                "ffprobe.format.format_name",
                fallback: fileInformationValue("ffprobe.format_name")
            )
        )
    }

    private var fileInformationDimensions: String {
        let width = fileInformationValue("media.width", fallback: file.width.map { String($0) } ?? "—")
        let height = fileInformationValue("media.height", fallback: file.height.map { String($0) } ?? "—")
        guard width != "—", height != "—" else { return "—" }
        return "\(width) × \(height)"
    }

    private var fileInformationDuration: String {
        fileInformationValue("media.duration_human", fallback: file.durationHuman ?? "—")
    }

    private var fileInformationFrameRate: String {
        let rate = fileInformationValue("media.frame_rate")
        return rate == "—" ? rate : "\(rate) FPS"
    }

    private var primaryInformationTitle: String {
        let locale = PlannerApplicationLanguage.currentLocale
        switch file.mediaType?.lowercased() ?? "" {
        case "video": return String(localized: "Video", locale: locale)
        case "image": return String(localized: "Image", locale: locale)
        case "audio": return String(localized: "Audio", locale: locale)
        default: return String(localized: "File", locale: locale)
        }
    }

    private var primaryInformationSubtitle: String {
        let locale = PlannerApplicationLanguage.currentLocale
        switch file.mediaType?.lowercased() ?? "" {
        case "video":
            return String(localized: "Real video stream information extracted from ffprobe.", locale: locale)
        case "image":
            return String(localized: "Detected image properties and extracted media details.", locale: locale)
        default:
            return String(localized: "Detected media properties extracted from the original file.", locale: locale)
        }
    }

    private var generalInformationFields: [FileLibraryInformationField] {
        let locale = PlannerApplicationLanguage.currentLocale
        let fileName = fileInformationValue(
            "original_file.original_filename",
            fallback: file.originalFilename ?? file.filename ?? "—"
        )
        let bitRate = fileInformationValue(
            "ffprobe.format.bit_rate",
            fallback: fileInformationValue("ffprobe.bit_rate")
        )
        let creationTime = fileInformationValue("ffprobe.format.tags.creation_time")
        return [
            FileLibraryInformationField(
                id: "file_name",
                label: String(localized: "File name", locale: locale),
                value: fileName,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "container",
                label: String(localized: "Container", locale: locale),
                value: fileInformationContainer,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "file_size",
                label: String(localized: "File size", locale: locale),
                value: fileInformationValue("original_file.size_human", fallback: file.sizeHuman ?? "—"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "mime_type",
                label: String(localized: "MIME type", locale: locale),
                value: fileInformationValue("original_file.mime_type", fallback: file.mimeType ?? "—"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "extension",
                label: String(localized: "Extension", locale: locale),
                value: fileInformationValue("original_file.extension", fallback: file.fileExtension ?? "—"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "bit_rate",
                label: String(localized: "Bit rate", locale: locale),
                value: formattedAudioBitRate(bitRate == "—" ? nil : bitRate),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "duration",
                label: String(localized: "Duration", locale: locale),
                value: fileInformationDuration,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "timecode_start",
                label: String(localized: "Timecode start", locale: locale),
                value: fileInformationValue("media.timecode_start"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "creation_time",
                label: String(localized: "Creation time", locale: locale),
                value: creationTime == "—" ? creationTime : derivativeCreatedLabel(creationTime),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "storage_disk",
                label: String(localized: "Storage disk", locale: locale),
                value: fileInformationValue("original_file.disk"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "storage_path",
                label: String(localized: "Full storage path", locale: locale),
                value: fileInformationValue(
                    "original_file.absolute_path",
                    fallback: fileInformationValue("original_file.path")
                ),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "storage_url",
                label: String(localized: "Storage URL", locale: locale),
                value: fileInformationValue("original_file.storage_url"),
                meetsTarget: nil
            ),
        ]
    }

    private var primaryInformationFields: [FileLibraryInformationField] {
        let locale = PlannerApplicationLanguage.currentLocale
        let videoBitRate = fileInformationValue("ffprobe.video.bit_rate")
        return [
            FileLibraryInformationField(
                id: "dimensions",
                label: String(localized: "Dimensions", locale: locale),
                value: fileInformationDimensions,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "frame_rate",
                label: String(localized: "Frame rate", locale: locale),
                value: fileInformationFrameRate,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "video_codec",
                label: String(localized: "Video codec", locale: locale),
                value: fileInformationValue("ffprobe.video.codec_name", fallback: fileInformationValue("ffprobe.video_codec")),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "video_bit_rate",
                label: String(localized: "Video bit rate", locale: locale),
                value: formattedAudioBitRate(videoBitRate == "—" ? nil : videoBitRate),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "pixel_format",
                label: String(localized: "Pixel format", locale: locale),
                value: fileInformationValue("ffprobe.video.pixel_format"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "display_aspect_ratio",
                label: String(localized: "Display aspect ratio", locale: locale),
                value: fileInformationValue("ffprobe.video.display_aspect_ratio"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "sample_aspect_ratio",
                label: String(localized: "Sample aspect ratio", locale: locale),
                value: fileInformationValue("ffprobe.video.sample_aspect_ratio"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "profile",
                label: String(localized: "Profile", locale: locale),
                value: fileInformationValue("ffprobe.video.profile"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "encoder",
                label: String(localized: "Encoder", locale: locale),
                value: fileInformationValue("ffprobe.video.encoder"),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "color_space",
                label: String(localized: "Color space", locale: locale),
                value: fileInformationValue("ffprobe.video.color_space"),
                meetsTarget: nil
            ),
        ]
    }

    private var fileInformationSummaryFields: [FileLibraryInformationField] {
        let locale = PlannerApplicationLanguage.currentLocale
        return [
            FileLibraryInformationField(
                id: "summary_dimensions",
                label: String(localized: "Dimensions", locale: locale),
                value: fileInformationDimensions,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "summary_duration",
                label: String(localized: "Duration", locale: locale),
                value: fileInformationDuration,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "summary_frame_rate",
                label: String(localized: "Frame rate", locale: locale),
                value: fileInformationFrameRate,
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "summary_container",
                label: String(localized: "Container", locale: locale),
                value: fileInformationContainer,
                meetsTarget: nil
            ),
        ]
    }

    private func audioInformationFields(
        _ audio: PlannerMediaLibraryAudioInformation
    ) -> [FileLibraryInformationField] {
        let locale = PlannerApplicationLanguage.currentLocale
        let streamScope = audio.audioStreamNumbers.isEmpty
            ? ""
            : " (\(String(localized: "Audio streams", locale: locale)) \(audio.audioStreamNumbers.joined(separator: " + ")))"
        let r128Compliance: String
        if let meetsTarget = audio.meetsR128Target {
            r128Compliance = meetsTarget
                ? String(localized: "Within target", locale: locale)
                : String(localized: "Outside target", locale: locale)
        } else {
            r128Compliance = String(localized: "Awaiting analysis", locale: locale)
        }
        let truePeakCompliance: String
        if let meetsTarget = audio.meetsTruePeakTarget {
            truePeakCompliance = meetsTarget
                ? String(localized: "Within target", locale: locale)
                : String(localized: "Above target", locale: locale)
        } else {
            truePeakCompliance = String(localized: "Awaiting analysis", locale: locale)
        }
        return [
            FileLibraryInformationField(
                id: "audio_codec",
                label: String(localized: "Audio codec", locale: locale),
                value: audio.codec ?? "—",
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "audio_bit_rate",
                label: String(localized: "Audio bit rate", locale: locale),
                value: formattedAudioBitRate(audio.bitRate),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "channels",
                label: String(localized: "Channels", locale: locale),
                value: audio.channels ?? "—",
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "audio_streams",
                label: String(localized: "Audio streams", locale: locale),
                value: audio.streamCount ?? "—",
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "channel_layout",
                label: String(localized: "Channel layout", locale: locale),
                value: audio.channelLayout ?? "—",
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "sample_rate",
                label: String(localized: "Sample rate", locale: locale),
                value: formattedAudioSampleRate(audio.sampleRate),
                meetsTarget: nil
            ),
            FileLibraryInformationField(
                id: "r128_loudness",
                label: String(localized: "R128 loudness", locale: locale) + streamScope,
                value: formattedAudioMetric(audio.r128Loudness, suffix: "LUFS"),
                meetsTarget: audio.meetsR128Target
            ),
            FileLibraryInformationField(
                id: "r128_compliance",
                label: String(localized: "R128 compliance", locale: locale) + streamScope,
                value: r128Compliance,
                meetsTarget: audio.meetsR128Target
            ),
            FileLibraryInformationField(
                id: "true_peak",
                label: String(localized: "True peak", locale: locale) + streamScope,
                value: formattedAudioMetric(audio.truePeak, suffix: "dB"),
                meetsTarget: audio.meetsTruePeakTarget
            ),
            FileLibraryInformationField(
                id: "true_peak_compliance",
                label: String(localized: "True peak compliance", locale: locale) + streamScope,
                value: truePeakCompliance,
                meetsTarget: audio.meetsTruePeakTarget
            ),
        ]
    }

    private func formattedAudioBitRate(_ value: String?) -> String {
        guard let bitRate = value.flatMap({ Double($0) }), bitRate > 0 else { return "—" }
        if bitRate >= 1_000_000 {
            return "\(compactAudioNumber(bitRate / 1_000_000, decimals: 2)) Mbps"
        }
        if bitRate >= 1_000 {
            return "\(Int((bitRate / 1_000).rounded())) kbps"
        }
        return "\(compactAudioNumber(bitRate, decimals: 0)) bps"
    }

    private func formattedAudioSampleRate(_ value: String?) -> String {
        guard let sampleRate = value.flatMap({ Double($0) }), sampleRate > 0 else { return "—" }
        if sampleRate >= 1_000 {
            return "\(compactAudioNumber(sampleRate / 1_000, decimals: 1)) kHz"
        }
        return "\(compactAudioNumber(sampleRate, decimals: 0)) Hz"
    }

    private func formattedAudioMetric(_ value: String?, suffix: String) -> String {
        guard let value, !value.isEmpty else { return "—" }
        guard let numericValue = Double(value) else { return value }
        return "\(compactAudioNumber(numericValue, decimals: 2)) \(suffix)"
    }

    private func compactAudioNumber(_ value: Double, decimals: Int) -> String {
        var formatted = String(
            format: "%.\(decimals)f",
            locale: Locale(identifier: "en_US_POSIX"),
            value
        )
        if decimals > 0 {
            while formatted.last == "0" {
                formatted.removeLast()
            }
            if formatted.last == "." {
                formatted.removeLast()
            }
        }
        return formatted
    }

    private func fileLibraryInformationSection(
        title: String,
        subtitle: String,
        fields: [FileLibraryInformationField]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(verbatim: subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 165), spacing: 12)],
                spacing: 12
            ) {
                ForEach(fields) { field in
                    let valueColor = field.meetsTarget.map {
                        PlannerPalette.mediaLibraryInformationStatusColor(
                            meetsTarget: $0,
                            colorScheme: colorScheme
                        )
                    } ?? Color.primary
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: field.label.uppercased())
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.4)
                            .foregroundStyle(.secondary)
                        Text(verbatim: field.value)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(valueColor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        PlannerPalette.surface(for: colorScheme),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
    }

    private func fileLibrarySummaryCard(
        _ field: FileLibraryInformationField
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: field.label.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(.secondary)
            Text(verbatim: field.value)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(14)
        .background(
            PlannerPalette.surface(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
    }

    private func fileLibraryStructuredOverview() -> some View {
        let locale = PlannerApplicationLanguage.currentLocale
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: String(localized: "Structured media overview", locale: locale))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(verbatim: String(
                    localized: "Player-facing file, playback, and preview data prepared by the app.",
                    locale: locale
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(fileInformationGroups) { group in
                if let title = group.title {
                    Text(verbatim: title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PlannerPalette.primary)
                        .padding(.top, 4)
                }
                ForEach(group.rows) { row in
                    if row.isSection {
                        Text(verbatim: row.label)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PlannerPalette.primary)
                            .padding(.leading, CGFloat(row.depth) * 12)
                            .padding(.top, 4)
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(verbatim: row.label.uppercased())
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(0.7)
                                .foregroundStyle(.secondary)
                            Text(verbatim: row.value)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            PlannerPalette.surface(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .padding(.leading, CGFloat(row.depth) * 12)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
    }

    private func fileInformationTimestampCard(
        _ title: LocalizedStringKey,
        value: String,
        uploadedBy: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(.secondary)
            Text(verbatim: derivativeCreatedLabel(value))
                .font(.body.weight(.semibold))
            if let uploadedBy, !uploadedBy.isEmpty {
                HStack(spacing: 4) {
                    Text("By")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(verbatim: uploadedBy)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12)
        )
    }

    private var contentOptions: [FileLibraryEditOption] {
        guard !draft.content.isEmpty, !contents.contains(where: { $0.value == draft.content }) else {
            return contents
        }
        return contents + [FileLibraryEditOption(
            value: draft.content,
            label: LocalizedStringKey(draft.content)
        )]
    }

    private var statusOptions: [FileLibraryEditOption] {
        guard !draft.status.isEmpty, !statuses.contains(where: { $0.value == draft.status }) else {
            return statuses
        }
        return statuses + [FileLibraryEditOption(
            value: draft.status,
            label: LocalizedStringKey(draft.status)
        )]
    }

    var body: some View {
        Form {
            Picker("Editor tab", selection: $activeTab) {
                Text("Details").tag(0)
                Text("File information").tag(1)
                Text("Derivatives").tag(2)
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            if activeTab == 0 {
                detailsForm
            } else if activeTab == 1 {
                Section("File information") {
                    VStack(spacing: 12) {
                        if file.uploadedAt != nil || file.updatedAt != nil {
                            HStack(spacing: 12) {
                                if let uploadedAt = file.uploadedAt {
                                    fileInformationTimestampCard(
                                        "Uploaded",
                                        value: uploadedAt,
                                        uploadedBy: file.uploadedBy
                                    )
                                }
                                if let updatedAt = file.updatedAt {
                                    fileInformationTimestampCard(
                                        "Modified",
                                        value: updatedAt
                                    )
                                }
                            }
                        }
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 150), spacing: 12)],
                            spacing: 12
                        ) {
                            ForEach(fileInformationSummaryFields) { field in
                                fileLibrarySummaryCard(field)
                            }
                        }
                        fileLibraryInformationSection(
                            title: String(
                                localized: "General",
                                locale: PlannerApplicationLanguage.currentLocale
                            ),
                            subtitle: String(
                                localized: "Original file identity, storage location, and container details.",
                                locale: PlannerApplicationLanguage.currentLocale
                            ),
                            fields: generalInformationFields
                        )
                        fileLibraryInformationSection(
                            title: primaryInformationTitle,
                            subtitle: primaryInformationSubtitle,
                            fields: primaryInformationFields
                        )
                        if let audio = displayedAudioInformation {
                            fileLibraryInformationSection(
                                title: String(
                                    localized: "Audio",
                                    locale: PlannerApplicationLanguage.currentLocale
                                ),
                                subtitle: String(
                                    localized: "Audio stream and loudness metadata.",
                                    locale: PlannerApplicationLanguage.currentLocale
                                ),
                                fields: audioInformationFields(audio)
                            )
                        }
                        fileLibraryStructuredOverview()
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                }
            } else {
                Section("Derivatives") {
                    if file.derivatives.isEmpty {
                        Text("No generated derivatives are available for this file yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(file.derivatives) { derivative in
                                let badgeColors = PlannerPalette.mediaLibraryDerivativeBadgeColors(
                                    for: derivative.method,
                                    colorScheme: colorScheme
                                )
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(spacing: 10) {
                                        derivativeValue(
                                            "Created",
                                            value: derivativeCreatedLabel(derivative.createdAt)
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("Method")
                                                .font(.system(size: 10, weight: .semibold))
                                                .tracking(0.7)
                                                .foregroundStyle(.secondary)
                                            Text(verbatim: derivative.method.uppercased())
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(badgeColors.content)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(badgeColors.fill, in: Capsule())
                                                .overlay {
                                                    Capsule().stroke(badgeColors.border, lineWidth: 1)
                                                }
                                                .lineLimit(1)
                                        }
                                        Button {
                                            guard let companyID else {
                                                derivativeDownloadError = "The file could not be downloaded."
                                                return
                                            }
                                            downloadingDerivativeID = derivative.id
                                            derivativeDownloadError = nil
                                            Task {
                                                defer { downloadingDerivativeID = nil }
                                                do {
                                                    let url = try await api.downloadMediaLibraryDerivative(
                                                        session: session,
                                                        companyID: companyID,
                                                        itemID: file.id,
                                                        method: derivative.method,
                                                        params: derivative.params,
                                                        type: derivative.type
                                                    )
                                                    sharedDerivative = SharedFile(url: url)
                                                } catch {
                                                    derivativeDownloadError = error.localizedDescription
                                                }
                                            }
                                        } label: {
                                            if downloadingDerivativeID == derivative.id {
                                                ProgressView()
                                                    .controlSize(.small)
                                            } else {
                                                Label("Download", systemImage: "arrow.down.to.line")
                                                    .font(.caption.weight(.medium))
                                                    .lineLimit(1)
                                            }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(PlannerPalette.primary)
                                        .controlSize(.regular)
                                        .disabled(downloadingDerivativeID != nil)
                                        .frame(minWidth: 100)
                                    }
                                    derivativeValue("ID", value: derivative.id, monospaced: true)
                                    HStack(spacing: 10) {
                                        derivativeValue(
                                            "Parameters",
                                            value: derivative.params ?? "—"
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        derivativeValue(
                                            "Type",
                                            value: derivative.type ?? "—",
                                            monospaced: true
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        derivativeValue(
                                            "W × H",
                                            value: derivative.width != nil || derivative.height != nil
                                                ? "\(derivative.width.map(String.init) ?? "—") × \(derivative.height.map(String.init) ?? "—")"
                                                : "—"
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        derivativeValue(
                                            "Size",
                                            value: derivative.sizeHuman ?? "—"
                                        )
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    PlannerPalette.cardFill(for: colorScheme),
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                            }
                            Text("\(file.derivatives.count) derivatives")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }

            if let derivativeDownloadError {
                Section {
                    Text(verbatim: derivativeDownloadError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            if let selectorError {
                Section {
                    Text(verbatim: selectorError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            if let error {
                Section {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Edit media")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sharedDerivative) { sharedFile in
            FileLibraryShareSheet(url: sharedFile.url)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .disabled(isSaving || isDeleting)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    commitPendingTags()
                    Task { await onSave() }
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Save")
                    }
                }
                .disabled(isSaving || isDeleting || draft.filename.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty)
                .accessibilityIdentifier("fileLibrary.saveDetails")
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Delete", role: .destructive) {
                    showDeleteConfirmation = true
                }
                .disabled(isSaving || isDeleting)
            }
        }
        .confirmationDialog(
            "Use project details?",
            isPresented: $showProjectCopyConfirmation,
            titleVisibility: .visible
        ) {
            Button("Use project details") {
                guard let project = pendingProjectDetails else { return }
                copyProjectDetails(project)
                pendingProjectDetails = nil
            }
            Button("Keep current details", role: .cancel) {
                pendingProjectDetails = nil
            }
        } message: {
            Text("Changing the project number can also update the account, agency, production company, product, and title. Continue?")
        }
        .confirmationDialog(
            "Delete this file?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move to Recently Deleted", role: .destructive) {
                Task { await onDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can restore this file later.")
        }
        .task(id: "\(companyID ?? 0):\(projectSearch)") {
            await searchProjects()
        }
        .task(id: "\(companyID ?? 0):\(draft.advertiser)") {
            await searchAdvertisers()
        }
        .task(id: "\(companyID ?? 0):\(relationTab):\(relationSearch)") {
            await searchRelations()
        }
    }

    @ViewBuilder
    private var detailsForm: some View {
        Section {
            Text("Add a filename, description, project relations, product, and title without changing the original file.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField("Filename", text: $draft.filename)
                .textInputAutocapitalization(.sentences)
                .onChange(of: draft.filename) { _, value in
                    draft.filename = clampedTo120(value)
                }
            TextField("Search projects", text: $projectSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            ForEach(projects) { project in
                Button {
                    Task { await selectProject(project) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Project \(project.projectNumber)")
                            .font(.body.weight(.medium))
                        Text([project.product, project.title]
                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(isSaving || isDeleting)
            }
            TextField(
                "Project number",
                text: Binding(
                    get: { draft.projectNumber },
                    set: { value in
                        draft.projectNumber = String(value.filter(\.isNumber).prefix(20))
                        draft.projectID = nil
                    }
                )
            )
            .keyboardType(.numberPad)
            if draft.projectID != nil || !draft.projectNumber.isEmpty {
                Button("Clear project", role: .destructive) {
                    draft.projectID = nil
                    draft.projectNumber = ""
                }
            }
        } header: {
            Text("Project")
        }

        Section("Project relations") {
            Picker("Relation type", selection: $relationTab) {
                Text("Account").tag(0)
                Text("Agency").tag(1)
                Text("Production Company").tag(2)
            }
            .pickerStyle(.segmented)
            TextField("Search relations", text: $relationSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(draft.projectID == nil && draft.projectNumber.isEmpty)
            if !relationName.isEmpty {
                LabeledContent("Selected", value: relationName)
                Button("Clear relation", role: .destructive) {
                    setRelation(nil)
                }
            }
            ForEach(relations) { relation in
                Button {
                    setRelation(relation)
                    relationSearch = ""
                } label: {
                    Text(verbatim: relation.name)
                }
                .disabled(isSaving || isDeleting || (draft.projectID == nil && draft.projectNumber.isEmpty))
            }
        }

        Section("Editorial details") {
            TextField("Product", text: $draft.product)
                .onChange(of: draft.product) { _, value in
                    if value.count > 100 { draft.product = String(value.prefix(100)) }
                }
            TextField("Title", text: $draft.title)
                .onChange(of: draft.title) { _, value in
                    if value.count > 100 { draft.title = String(value.prefix(100)) }
                }
            TextField("Description", text: $draft.description, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: draft.description) { _, value in
                    if value.count > 1000 { draft.description = String(value.prefix(1000)) }
                }
            TextField("Advertiser", text: $draft.advertiser)
                .focused($isAdvertiserFocused)
                .onChange(of: draft.advertiser) { _, value in
                    if value.count > 40 { draft.advertiser = String(value.prefix(40)) }
                }
            if isAdvertiserFocused {
                if isLoadingAdvertisers {
                    ProgressView("Loading advertisers...")
                }
                if let advertiserLookupError {
                    Text(verbatim: advertiserLookupError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                ForEach(advertiserOptions, id: \.self) { advertiser in
                    Button {
                        draft.advertiser = advertiser
                        isAdvertiserFocused = false
                    } label: {
                        Text(verbatim: advertiser)
                    }
                    .disabled(isSaving || isDeleting)
                }
                let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty && !advertiserOptions.contains(where: {
                    $0.caseInsensitiveCompare(query) == .orderedSame
                }) {
                    Button {
                        draft.advertiser = query
                        isAdvertiserFocused = false
                    } label: {
                        Label {
                            Text("Create \"\(query)\"")
                        } icon: {
                            PlannerAddIcon()
                        }
                    }
                    .disabled(isSaving || isDeleting)
                }
            }
            Picker("Category", selection: $draft.displayCategory) {
                Text("Not set").tag("")
                ForEach(categories) { category in
                    Text(category.label).tag(category.value)
                }
            }
            Picker("Content", selection: $draft.content) {
                ForEach(contentOptions) { content in
                    Text(content.label).tag(content.value)
                }
            }
            .onChange(of: draft.content) { _, value in
                if value.isEmpty {
                    draft.status = ""
                    draft.comment = ""
                }
            }
        }

        if !draft.content.isEmpty {
            Section("Approval") {
                Picker("Status", selection: $draft.status) {
                    ForEach(statusOptions) { status in
                        Text(status.label).tag(status.value)
                    }
                }
                TextField("Approved By", text: $draft.approvedBy)
                    .onChange(of: draft.approvedBy) { _, value in
                        draft.approvedBy = clampedTo120(value)
                    }
                FileLibrarySpotDeliControls(
                    broadcasters: $draft.broadcasters,
                    exchange: $draft.exchange,
                    tagOn: $draft.tagOn,
                    isDisabled: isSaving || isDeleting
                )
                TextField("Comment", text: $draft.comment)
                    .onChange(of: draft.comment) { _, value in
                        if value.count > 40 { draft.comment = String(value.prefix(40)) }
                    }
            }
        }

        Section("Tags") {
            FileLibraryTagInput(tags: $draft.tags, input: $tagInput)
        }
    }

    private func commitPendingTags() {
        draft.tags = normalizedFileLibraryTags(
            draft.tags + tagInput.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        tagInput = ""
    }

    private func searchProjects() async {
        guard let companyID else {
            projects = []
            return
        }
        let query = projectSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            projects = try await api.getProjects(
                session: session,
                companyID: companyID,
                search: query,
                page: 1
            ).data
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func searchAdvertisers() async {
        guard let companyID else {
            advertiserOptions = []
            return
        }
        let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoadingAdvertisers = true
        defer { isLoadingAdvertisers = false }
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            advertiserOptions = try await api.getAdvertiserSuggestions(
                session: session,
                companyID: companyID,
                search: query
            )
            advertiserLookupError = nil
        } catch is CancellationError {
            return
        } catch {
            advertiserLookupError = error.localizedDescription
        }
    }

    private func searchRelations() async {
        guard let companyID else {
            relations = []
            return
        }
        let query = relationSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            let results = try await api.getMediaLibraryRelations(
                session: session,
                companyID: companyID,
                search: query
            )
            guard !Task.isCancelled else { return }
            relations = results
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func selectProject(_ project: PlannerProject) async {
        guard let companyID else { return }
        do {
            let details = try await api.getProjectDetails(
                session: session,
                companyID: companyID,
                projectID: project.id
            )
            draft.projectID = details.id
            draft.projectNumber = String(details.projectNumber)
            pendingProjectDetails = details
            showProjectCopyConfirmation = true
            projectSearch = ""
            projects = []
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func copyProjectDetails(_ project: PlannerProjectDetails) {
        draft.title = project.title ?? ""
        draft.product = project.product ?? ""
        draft.accountID = project.accountID
        draft.accountName = project.account?.name ?? ""
        draft.agencyID = project.agencyID
        draft.agencyName = project.agency?.name ?? ""
        draft.productionCompanyID = project.productionCompanyID
        draft.productionCompanyName = project.productionCompany?.name ?? ""
        draft.description = project.description ?? ""
        draft.advertiser = project.advertiser ?? ""
    }

    private func setRelation(_ relation: PlannerMediaLibraryRelation?) {
        switch relationTab {
        case 0:
            draft.accountID = relation?.id
            draft.accountName = relation?.name ?? ""
        case 1:
            draft.agencyID = relation?.id
            draft.agencyName = relation?.name ?? ""
        default:
            draft.productionCompanyID = relation?.id
            draft.productionCompanyName = relation?.name ?? ""
        }
    }
}

private func normalizedFileLibraryTags(_ tags: [String]) -> [String] {
    var seen = Set<String>()
    return tags.compactMap { tag in
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
        return trimmed
    }
}

private struct FileLibraryTagInput: View {
    @Binding var tags: [String]
    @Binding var input: String
    @FocusState private var isFocused: Bool

    var body: some View {
        FileLibraryTagFlowLayout {
            ForEach(Array(tags.enumerated()), id: \.offset) { index, tag in
                HStack(spacing: 5) {
                    Text(tag)
                        .lineLimit(1)
                    Button {
                        tags.remove(at: index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove tag")
                }
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.secondary.opacity(0.14), in: Capsule())
            }

            TextField("For example: promo, homepage, client review", text: $input)
                .textFieldStyle(.plain)
                .frame(minWidth: 140, idealWidth: 180, maxWidth: 240, alignment: .leading)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(commitInput)
                .onChange(of: input) { _, value in
                    guard value.contains(",") else { return }
                    let parts = value.split(separator: ",", omittingEmptySubsequences: false)
                    tags = normalizedFileLibraryTags(tags + parts.dropLast().map(String.init))
                    input = parts.last.map(String.init) ?? ""
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused { commitInput() }
                }
        }
        .padding(8)
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(.quaternary, lineWidth: 1)
        }
    }

    private func commitInput() {
        tags = normalizedFileLibraryTags(
            tags + input.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        input = ""
    }
}

private struct FileLibraryTagFlowLayout: Layout {
    private let horizontalSpacing: CGFloat = 8
    private let verticalSpacing: CGFloat = 8

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        layout(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layout(subviews, width: bounds.width)
        for (subview, origin) in zip(subviews, result.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }

    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            contentWidth = max(contentWidth, x - horizontalSpacing)
        }

        return (
            CGSize(width: min(contentWidth, width), height: subviews.isEmpty ? 0 : y + rowHeight),
            origins
        )
    }
}

