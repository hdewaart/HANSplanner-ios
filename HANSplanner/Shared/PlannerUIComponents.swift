import SwiftUI
import UIKit

struct PlannerAddIcon: View {
    var color: Color = .primary

    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 20, weight: .regular))
            .foregroundStyle(color)
    }
}

enum PlannerPalette {
    static let primary = Color(red: 0.145, green: 0.388, blue: 0.922)
    static let calendarCreateButtonFill = Color(
        red: 59.0 / 255.0,
        green: 130.0 / 255.0,
        blue: 246.0 / 255.0
    )
    static let calendarOperatorBar = Color.red.opacity(0.5)
    static let calendarNowIndicator = Color.red
    static let calendarResourceEditingDisallowed = Color(
        red: 240.0 / 255.0,
        green: 26.0 / 255.0,
        blue: 0,
        opacity: 51.0 / 255.0
    )
    static let calendarResourceAvailabilityUnchecked = Color(
        red: 214.0 / 255.0,
        green: 200.0 / 255.0,
        blue: 0,
        opacity: 77.0 / 255.0
    )
    static let confirmedFill = Color(red: 0.004, green: 0.400, blue: 0.188)
    static let confirmedText = Color(red: 0.863, green: 0.988, blue: 0.906)
    static let unconfirmedFill = Color(red: 0.537, green: 0.294, blue: 0)
    static let unconfirmedText = Color(red: 0.996, green: 0.976, blue: 0.761)

    static func background(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.067, green: 0.094, blue: 0.153)
            : Color(red: 0.953, green: 0.957, blue: 0.965)
    }

    static func surface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.122, green: 0.161, blue: 0.216)
            : .white
    }

    static func calendarTimelineHeaderBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 39.0 / 255.0, green: 53.0 / 255.0, blue: 72.0 / 255.0)
            : Color(red: 229.0 / 255.0, green: 231.0 / 255.0, blue: 235.0 / 255.0)
    }

    static func calendarPeriodBoundary(for colorScheme: ColorScheme) -> Color {
        color(hex: colorScheme == .dark ? 0xFFD740 : 0xB88A00)
    }

    static func calendarGroupHeaderBackground(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(
                red: 91.0 / 255.0,
                green: 112.0 / 255.0,
                blue: 136.0 / 255.0,
                opacity: 64.0 / 255.0
            )
            : Color(
                red: 216.0 / 255.0,
                green: 222.0 / 255.0,
                blue: 232.0 / 255.0,
                opacity: 64.0 / 255.0
            )
    }

    static func cardFill(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.125, green: 0.173, blue: 0.231)
            : Color(red: 0.875, green: 0.898, blue: 0.929)
    }

    static func mediaLibraryInformationStatusColor(
        meetsTarget: Bool,
        colorScheme: ColorScheme
    ) -> Color {
        if meetsTarget {
            return colorScheme == .dark
                ? Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0)
                : Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        }
        return colorScheme == .dark
            ? Color(red: 248.0 / 255.0, green: 113.0 / 255.0, blue: 113.0 / 255.0)
            : Color(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
    }

    static func fileCommentCompletedColor(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 74.0 / 255.0, green: 222.0 / 255.0, blue: 128.0 / 255.0)
            : Color(red: 21.0 / 255.0, green: 128.0 / 255.0, blue: 61.0 / 255.0)
    }

    static func shareLinkActiveBadgeColors(
        for colorScheme: ColorScheme
    ) -> (fill: Color, content: Color) {
        colorScheme == .dark
            ? (
                Color(red: 22.0 / 255.0, green: 101.0 / 255.0, blue: 52.0 / 255.0),
                Color(red: 220.0 / 255.0, green: 252.0 / 255.0, blue: 231.0 / 255.0)
            )
            : (
                Color(red: 220.0 / 255.0, green: 252.0 / 255.0, blue: 231.0 / 255.0),
                Color(red: 22.0 / 255.0, green: 101.0 / 255.0, blue: 52.0 / 255.0)
            )
    }

    static func shareLinkActionIconColor(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .white : primary
    }

    static func commentInputFill(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 15.0 / 255.0, green: 23.0 / 255.0, blue: 42.0 / 255.0)
            : .white
    }

    static let mediaLibraryThumbnailFrameColors = [
        color(hex: 0x0F172A),
        color(hex: 0x1E293B),
        color(hex: 0x334155),
    ]
    static let mediaLibraryThumbnailScrim = color(hex: 0x020617)
    static func mediaLibraryInfoProgressPanel(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? color(hex: 0xF59E0B).opacity(0.1)
            : color(hex: 0xFFFBEB).opacity(0.8)
    }
    static func mediaLibraryInfoProgressBorder(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? color(hex: 0xF59E0B).opacity(0.25)
            : color(hex: 0xFDE68A).opacity(0.8)
    }
    static func mediaLibraryInfoProgressTitle(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0xFEF3C7) : color(hex: 0x78350F)
    }
    static func mediaLibraryInfoProgressDescription(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? color(hex: 0xFCD34D).opacity(0.8)
            : color(hex: 0xB45309).opacity(0.8)
    }
    static func mediaLibraryInfoProgressTrack(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0x0F172A).opacity(0.7) : color(hex: 0xFEF3C7)
    }
    static func mediaLibraryInfoProgressFill(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0xFCD34D) : color(hex: 0xF59E0B)
    }
    static func mediaLibraryInfoProgressValue(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0xFCD34D) : color(hex: 0xB45309)
    }

    static let mediaLibraryPreviewBadgeFill = color(hex: 0xFBBF24)
    static let mediaLibraryPreviewBadgeContent = color(hex: 0x020617)
    static let mediaLibraryCountPillFill = color(hex: 0xF59E0B).opacity(0.8)
    static let mediaLibraryDurationPillFill = Color.black.opacity(0.55)

    static func mediaLibraryCommentSelectionAccent(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0xFCD34D) : color(hex: 0xFBBF24)
    }
    static func mediaLibrarySelectionAccent(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0xFBBF24) : color(hex: 0xF59E0B)
    }

    static func mediaLibrarySelectionAccentContent(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? color(hex: 0x020617) : .white
    }

    static func mediaLibrarySelectionCardBorder(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? color(hex: 0xFCD34D).opacity(0.8)
            : color(hex: 0xFBBF24).opacity(0.9)
    }

    static func mediaLibrarySelectionPartialBorder(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? color(hex: 0xFCD34D).opacity(0.7)
            : color(hex: 0xFBBF24).opacity(0.8)
    }

    static func mediaLibrarySelectionCardFill(for colorScheme: ColorScheme) -> Color {
        color(hex: 0xFCD34D).opacity(colorScheme == .dark ? 0.18 : 0.24)
    }

    static let mediaLibrarySelectionThumbnailOverlay = color(hex: 0x2563EB).opacity(0.1)
    static let mediaLibrarySelectionCheckboxIdleFill = Color.white.opacity(0.1)

    static func mediaLibraryPublicationBadgeColors(for status: String?) -> MediaLibraryCategoryBadgeColors? {
        switch status {
        case "published":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x10B981).opacity(0.15),
                content: color(hex: 0xD1FAE5),
                border: color(hex: 0x6EE7B7).opacity(0.3)
            )
        case "failed":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xEF4444).opacity(0.15),
                content: color(hex: 0xFEE2E2),
                border: color(hex: 0xFCA5A5).opacity(0.3)
            )
        default:
            return nil
        }
    }

    static func mediaLibraryProcessingBadgeColors(for status: String?) -> MediaLibraryCategoryBadgeColors {
        switch status {
        case "failed_ffmpeg", "preview_failed":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xEF4444).opacity(0.15),
                content: color(hex: 0xFEE2E2),
                border: color(hex: 0xFCA5A5).opacity(0.3)
            )
        case "processing_ffmpeg", "preview_processing":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x3B82F6).opacity(0.15),
                content: color(hex: 0xDBEAFE),
                border: color(hex: 0x93C5FD).opacity(0.3)
            )
        case "pending_ffmpeg", "preview_queued":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xF59E0B).opacity(0.15),
                content: color(hex: 0xFEF3C7),
                border: color(hex: 0xFCD34D).opacity(0.3)
            )
        default:
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x10B981).opacity(0.15),
                content: color(hex: 0xD1FAE5),
                border: color(hex: 0x6EE7B7).opacity(0.3)
            )
        }
    }

    static func mediaLibraryDerivativeBadgeColors(
        for method: String,
        colorScheme: ColorScheme
    ) -> MediaLibraryCategoryBadgeColors {
        let dark = colorScheme == .dark
        let lightFill: UInt32
        let lightContent: UInt32
        let accent: UInt32
        let darkContent: UInt32
        let darkFillOpacity: Double
        switch method.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "audio_preview":
            lightFill = 0xCFFAFE
            lightContent = 0x0E7490
            accent = 0x06B6D4
            darkContent = 0x67E8F9
            darkFillOpacity = 0.15
        case "thumbnail":
            lightFill = 0xE0F2FE
            lightContent = 0x0369A1
            accent = 0x0EA5E9
            darkContent = 0x7DD3FC
            darkFillOpacity = 0.15
        case "preview":
            lightFill = 0xEDE9FE
            lightContent = 0x6D28D9
            accent = 0x8B5CF6
            darkContent = 0xC4B5FD
            darkFillOpacity = 0.15
        case "timeline":
            lightFill = 0xFEF3C7
            lightContent = 0xB45309
            accent = 0xF59E0B
            darkContent = 0xFCD34D
            darkFillOpacity = 0.15
        case "document_preview":
            lightFill = 0xD1FAE5
            lightContent = 0x047857
            accent = 0x10B981
            darkContent = 0x6EE7B7
            darkFillOpacity = 0.15
        default:
            lightFill = 0xF1F5F9
            lightContent = 0x334155
            accent = 0x64748B
            darkContent = 0xE2E8F0
            darkFillOpacity = 0.6
        }
        return MediaLibraryCategoryBadgeColors(
            fill: dark
                ? color(hex: accent).opacity(darkFillOpacity)
                : color(hex: lightFill),
            content: dark ? color(hex: darkContent) : color(hex: lightContent),
            border: color(hex: accent).opacity(0.2)
        )
    }

    static func mediaLibraryCategoryBadgeColors(for category: String?) -> MediaLibraryCategoryBadgeColors {
        switch category?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: "_") {
        case "video", "video_masters":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xF43F5E).opacity(0.15),
                content: color(hex: 0xFECDD3),
                border: color(hex: 0xFB7185).opacity(0.3)
            )
        case "document":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x0EA5E9).opacity(0.15),
                content: color(hex: 0xE0F2FE),
                border: color(hex: 0x7DD3FC).opacity(0.3)
            )
        case "image":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x10B981).opacity(0.15),
                content: color(hex: 0xA7F3D0),
                border: color(hex: 0x34D399).opacity(0.3)
            )
        case "audio":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x8B5CF6).opacity(0.15),
                content: color(hex: 0xDDD6FE),
                border: color(hex: 0xA78BFA).opacity(0.3)
            )
        case "archive":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xF59E0B).opacity(0.15),
                content: color(hex: 0xFEF3C7),
                border: color(hex: 0xFCD34D).opacity(0.3)
            )
        case "wip":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xF97316).opacity(0.15),
                content: color(hex: 0xFFEDD5),
                border: color(hex: 0xFDBA74).opacity(0.3)
            )
        case "offline_edit":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x06B6D4).opacity(0.15),
                content: color(hex: 0xCFFAFE),
                border: color(hex: 0x67E8F9).opacity(0.3)
            )
        case "artwork":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0xD946EF).opacity(0.15),
                content: color(hex: 0xFAE8FF),
                border: color(hex: 0xF0ABFC).opacity(0.3)
            )
        case "print":
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x6366F1).opacity(0.15),
                content: color(hex: 0xE0E7FF),
                border: color(hex: 0xA5B4FC).opacity(0.3)
            )
        case "folder":
            return MediaLibraryCategoryBadgeColors(
                fill: primary.opacity(0.2),
                content: .white.opacity(0.8),
                border: primary.opacity(0.4)
            )
        default:
            return MediaLibraryCategoryBadgeColors(
                fill: color(hex: 0x64748B).opacity(0.15),
                content: color(hex: 0xF1F5F9),
                border: color(hex: 0xCBD5E1).opacity(0.3)
            )
        }
    }

    static func outline(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.294, green: 0.337, blue: 0.392)
            : Color(red: 0.820, green: 0.843, blue: 0.882)
    }

    static func calendarTypeBadgeColors(for colorScheme: ColorScheme) -> PlannerCalendarEventColors {
        let fill = colorScheme == .dark ? color(hex: 0x3B82F6) : primary
        let content = colorScheme == .dark ? color(hex: 0x111827) : Color.white
        return PlannerCalendarEventColors(fill: fill, border: fill, content: content)
    }

    static func calendarEventColors(
        for appearance: PlannerCalendarEventAppearance
    ) -> PlannerCalendarEventColors {
        switch appearance {
        case .invoiced:
            return PlannerCalendarEventColors(fill: color(hex: 0x6E6E6E), border: color(hex: 0x484848), content: .white)
        case .option:
            return PlannerCalendarEventColors(fill: color(hex: 0x3A743A), border: color(hex: 0x244E24), content: .white)
        case .completed:
            return PlannerCalendarEventColors(fill: color(hex: 0xC7C7C7), border: color(hex: 0x999999), content: .black)
        case .createdToday:
            return PlannerCalendarEventColors(fill: color(hex: 0x578BAE), border: color(hex: 0x285A73), content: .white)
        case .scheduled:
            return PlannerCalendarEventColors(fill: color(hex: 0xC8C271), border: color(hex: 0x797500), content: .black)
        case .agenda:
            return PlannerCalendarEventColors(fill: color(hex: 0x939393), border: color(hex: 0x3A3A3A), content: .white)
        case .sharedAgenda:
            return PlannerCalendarEventColors(fill: color(hex: 0xAA5590), border: color(hex: 0x773350), content: .white)
        case .maintenance:
            return PlannerCalendarEventColors(fill: color(hex: 0xAE4947), border: color(hex: 0x7F1B19), content: .white)
        case .employee:
            return PlannerCalendarEventColors(fill: color(hex: 0xB6C7AF), border: color(hex: 0x809D81), content: .black)
        case .employeeAbsence:
            return PlannerCalendarEventColors(fill: color(hex: 0xC35C5D), border: color(hex: 0xA94B4B), content: .black)
        case .employeeBirthday:
            return PlannerCalendarEventColors(fill: color(hex: 0xFCF6D2), border: color(hex: 0xC9A900), content: .black)
        case .deleted:
            return PlannerCalendarEventColors(fill: color(hex: 0xFFE6E6), border: color(hex: 0xDC2626), content: .black)
        }
    }

    private static func color(hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

struct MediaLibraryCategoryBadgeColors {
    let fill: Color
    let content: Color
    let border: Color
}

struct PlannerCalendarEventColors {
    let fill: Color
    let border: Color
    let content: Color
}

struct PlannerFormSectionTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(PlannerPalette.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}

struct PlannerOutlinedTextField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization? = .sentences
    var autocorrectionDisabled = false
    var axis: Axis = .horizontal
    var lineLimit: ClosedRange<Int>? = nil
    var contentType: UITextContentType? = nil
    var accessibilityIdentifier: String? = nil
    var isSecure = false

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool

    @ViewBuilder
    var body: some View {
        if let accessibilityIdentifier {
            field.accessibilityIdentifier(accessibilityIdentifier)
        } else {
            field
        }
    }

    private var field: some View {
        input
            .font(.body)
            .keyboardType(keyboardType)
            .textContentType(contentType)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(autocorrectionDisabled)
            .padding(.horizontal, 12)
            .padding(.vertical, axis == .horizontal ? 0 : 12)
            .frame(minHeight: axis == .horizontal ? 56 : 88)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isFocused ? PlannerPalette.primary : PlannerPalette.outline(for: colorScheme),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .focused($isFocused)
    }

    @ViewBuilder
    private var input: some View {
        if isSecure {
            SecureField(title, text: $text)
        } else if let lineLimit {
            TextField(title, text: $text, axis: axis)
                .lineLimit(lineLimit)
        } else {
            TextField(title, text: $text, axis: axis)
        }
    }
}

struct PlannerDropdownField<MenuContent: View>: View {
    let title: LocalizedStringKey
    let selection: String
    var emptySelectionLabel: LocalizedStringKey = "Select"
    @ViewBuilder let content: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Menu(content: content) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if selection.isEmpty {
                        Text(emptySelectionLabel)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(selection)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

struct PlannerStaticField: View {
    let title: LocalizedStringKey
    let value: String
    var localizedValue: LocalizedStringKey? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let localizedValue {
                Text(localizedValue)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            } else {
                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(PlannerPalette.surface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
    }
}

struct PlannerSearchablePicker<Item: Identifiable>: View where Item.ID: Hashable {
    let title: LocalizedStringKey
    var searchPrompt: LocalizedStringKey = "Search"
    let items: [Item]
    @Binding var selection: Item.ID?
    let itemName: (Item) -> String

    @Environment(\.colorScheme) private var colorScheme
    @State private var isPresented = false
    @State private var search = ""

    private var selectedName: String {
        guard let selection,
              let item = items.first(where: { $0.id == selection }) else {
            return ""
        }
        return itemName(item)
    }

    private var filteredItems: [Item] {
        guard !search.isEmpty else { return items }
        return items.filter { itemName($0).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Button {
            search = ""
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if selectedName.isEmpty {
                        Text("Select")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text(selectedName)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                VStack(spacing: 0) {
                    TextField(searchPrompt, text: $search)
                        .padding(12)
                        .background(
                            PlannerPalette.background(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .padding(16)
                    List(filteredItems) { item in
                        Button {
                            selection = item.id
                            isPresented = false
                        } label: {
                            HStack {
                                Text(itemName(item))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if selection == item.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(PlannerPalette.primary)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isPresented = false }
                    }
                    if selection != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Clear") { selection = nil }
                        }
                    }
                }
            }
        }
    }
}

struct PlannerPhoneField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    @Binding var countryCode: String?
    let countries: [PlannerCountry]

    @Environment(\.colorScheme) private var colorScheme
    @State private var isCountryPickerPresented = false
    @State private var countrySearch = ""

    private var selectedCountry: PlannerCountry? {
        countries.first { $0.code.caseInsensitiveCompare(countryCode ?? "") == .orderedSame }
    }

    private var filteredCountries: [PlannerCountry] {
        guard !countrySearch.isEmpty else { return countries }
        return countries.filter {
            $0.name.localizedCaseInsensitiveContains(countrySearch)
                || $0.code.localizedCaseInsensitiveContains(countrySearch)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                countrySearch = ""
                isCountryPickerPresented = true
            } label: {
                HStack(spacing: 5) {
                    Text(selectedCountry.map { flag(for: $0.code) } ?? "🌐")
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 42, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Phone country")

            TextField(title, text: $text)
                .keyboardType(.phonePad)
                .textInputAutocapitalization(.never)
                .font(.body)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
        .background(PlannerPalette.surface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
        .sheet(isPresented: $isCountryPickerPresented) {
            NavigationStack {
                VStack(spacing: 0) {
                    TextField("Search countries", text: $countrySearch)
                        .padding(12)
                        .background(
                            PlannerPalette.background(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .padding(16)
                    List(filteredCountries) { country in
                        Button {
                            countryCode = country.code
                            isCountryPickerPresented = false
                        } label: {
                            HStack {
                                Text("\(flag(for: country.code))  \(country.name)")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if countryCode == country.code {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(PlannerPalette.primary)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .navigationTitle("Phone country")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isCountryPickerPresented = false }
                    }
                }
            }
        }
    }

    private func flag(for countryCode: String) -> String {
        let scalars = countryCode.uppercased().unicodeScalars.compactMap {
            UnicodeScalar(127_397 + $0.value)
        }
        return String(String.UnicodeScalarView(scalars))
    }
}

struct PlannerDetailCard<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PlannerPalette.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlannerPalette.cardFill(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct PlannerDetailRow: View {
    let label: LocalizedStringKey
    let value: String
    var localizedValue: LocalizedStringKey? = nil
    var valueText: Text? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let valueText {
                valueText
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            } else if let localizedValue {
                Text(localizedValue)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if value.isEmpty {
                Text("Not set")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(value)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

func plannerCalendarLocalizedDetailsTitle(_ event: PlannerCalendarEvent) -> Text {
    let titleParts = [event.title, event.product, event.advertiser]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

    switch event.eventType ?? -1 {
    case 1, 5:
        let bookingReference = event.bookingNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "B#\(number)"
        }
        let projectReference = event.projectNumber.flatMap { value -> String? in
            guard let number = Int(value), number > 0 else { return nil }
            return "P#\(number)"
        }
        if !titleParts.isEmpty {
            let parts = [
                titleParts.joined(separator: " / "),
                bookingReference,
                projectReference
            ].compactMap { $0 }
            return Text(verbatim: parts.joined(separator: " "))
        }
        let title = bookingReference.map { Text(verbatim: $0) } ?? Text("Calendar item")
        if let projectReference {
            return title + Text(verbatim: " \(projectReference)")
        }
        return title
    case 2:
        return titleParts.first.map { Text(verbatim: $0) } ?? Text("Calendar item")
    case 3:
        if let resourceName = event.resourceName {
            return Text(verbatim: resourceName)
        }
        return titleParts.first.map { Text(verbatim: $0) } ?? Text("Calendar item")
    default:
        return titleParts.first.map { Text(verbatim: $0) } ?? Text("Calendar item")
    }
}

func plannerClientNameText(_ client: PlannerClient) -> Text {
    client.nameIsFallback
        ? Text("Client \(String(client.id))")
        : Text(verbatim: client.name)
}

func plannerClientNameText(_ client: PlannerClientDetails) -> Text {
    client.nameIsFallback
        ? Text("Client \(String(client.id))")
        : Text(verbatim: client.name)
}

func plannerContactNameText(_ contact: PlannerContactSummary) -> Text {
    contact.nameIsFallback
        ? Text("Contact \(String(contact.id))")
        : Text(verbatim: contact.name)
}

func plannerCalendarResourceNameText(_ resource: PlannerCalendarResource) -> Text {
    resource.nameIsFallback
        ? Text("Resource \(String(resource.id))")
        : Text(verbatim: resource.name)
}
