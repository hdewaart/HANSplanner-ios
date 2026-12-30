import SwiftUI

struct FileLibraryFolderCardTitle: View {
    let name: String

    var body: some View {
        Text(verbatim: name)
            .font(.headline)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FileLibraryItemCardTitle: View {
    let title: String
    let processingLabel: String?
    let processingStatus: String?
    let accessibilityIdentifier: String?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let accessibilityIdentifier {
                    Text(verbatim: title)
                        .accessibilityIdentifier(accessibilityIdentifier)
                } else {
                    Text(verbatim: title)
                }
            }
            .font(.headline)
            .foregroundStyle(.primary)
            .lineLimit(1)
            Spacer(minLength: 0)
            if let processingLabel = processingLabel?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !processingLabel.isEmpty {
                let colors = PlannerPalette.mediaLibraryProcessingBadgeColors(for: processingStatus)
                Text(verbatim: processingLabel)
                    .textCase(.uppercase)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(colors.content)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(colors.fill, in: Capsule())
                    .overlay {
                        Capsule().stroke(colors.border, lineWidth: 1)
                    }
            }
        }
    }
}

struct FileLibraryCardMetadataRow<Actions: View>: View {
    let text: String
    let actions: Actions

    init(text: String, @ViewBuilder actions: () -> Actions) {
        self.text = text
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 8) {
            if !text.isEmpty {
                Text(verbatim: text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            actions
        }
    }
}
