import SwiftUI

struct FileLibraryFFmpegProgressPresentation {
    let title: String
    let description: String
    let progress: Int
}

func fileLibraryFFmpegProgressPresentation(
    for ffmpeg: PlannerMediaLibraryFFmpegState?,
    mediaType: String?
) -> FileLibraryFFmpegProgressPresentation? {
    guard let ffmpeg,
          ["pending", "queued", "processing"].contains(ffmpeg.status ?? "") else {
        return nil
    }

    let locale = PlannerApplicationLanguage.currentLocale
    let progress = min(max(ffmpeg.progress ?? (ffmpeg.status == "processing" ? 12 : 4), 0), 100)
    let title: String
    let description: String

    switch ffmpeg.stage {
    case "thumbnail":
        title = String(localized: "Generating thumbnail", locale: locale)
        description = mediaType == "audio"
            ? String(localized: "Creating the artwork thumbnail for this audio file.", locale: locale)
            : String(localized: "Creating the poster image for this file.", locale: locale)
    case "audio_preview", "audio_spectrum":
        title = String(localized: "Generating audio previews", locale: locale)
        description = String(localized: "Creating the playable audio preview and spectrum.", locale: locale)
    case "timeline":
        title = String(localized: "Generating timeline previews", locale: locale)
        description = String(localized: "Building the scrub timeline images.", locale: locale)
    case "preview":
        title = String(localized: "Generating video previews", locale: locale)
        if let currentFileIndex = ffmpeg.currentFileIndex,
           let totalFiles = ffmpeg.totalFiles {
            let rawQuality = ffmpeg.currentFileQuality?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let quality = rawQuality.isEmpty ? "MP4" : rawQuality
            let format = String(localized: "Rendering %@ preview %ld of %ld.", locale: locale)
            description = String(
                format: format,
                quality,
                currentFileIndex,
                totalFiles
            )
        } else {
            description = String(localized: "Rendering the playable MP4 preview files.", locale: locale)
        }
    default:
        if ffmpeg.status == "processing" {
            title = String(localized: "Extracting FFmpeg metadata", locale: locale)
            description = String(localized: "Reading the video and audio information.", locale: locale)
        } else {
            title = String(localized: "Queued for FFmpeg", locale: locale)
            description = String(localized: "Waiting for FFmpeg to start processing this file.", locale: locale)
        }
    }

    return FileLibraryFFmpegProgressPresentation(
        title: title,
        description: description,
        progress: progress
    )
}

struct FileLibraryInfoProgressPanel: View {
    let title: String
    let description: String
    let progress: Double

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ProgressView()
                    .tint(PlannerPalette.mediaLibraryInfoProgressValue(for: colorScheme))
                    .scaleEffect(0.8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title.uppercased(with: PlannerApplicationLanguage.currentLocale))
                        .font(.caption.weight(.semibold))
                        .tracking(1.2)
                        .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressTitle(for: colorScheme))
                    Text(verbatim: description)
                        .font(.caption)
                        .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressDescription(for: colorScheme))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(Int(progress * 100))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PlannerPalette.mediaLibraryInfoProgressValue(for: colorScheme))
            }
            GeometryReader { geometry in
                let fraction = max(0.06, min(progress, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(PlannerPalette.mediaLibraryInfoProgressTrack(for: colorScheme))
                    Capsule()
                        .fill(PlannerPalette.mediaLibraryInfoProgressFill(for: colorScheme))
                        .frame(width: max(4, geometry.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text("\(Int(progress * 100))%"))
        }
        .padding(12)
        .background(
            PlannerPalette.mediaLibraryInfoProgressPanel(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    PlannerPalette.mediaLibraryInfoProgressBorder(for: colorScheme),
                    lineWidth: 1
                )
        }
    }
}

struct FileLibraryUploadProgressCard: View {
    let fileName: String
    let progress: Double
    let error: String?
    let isUploading: Bool
    let isSaving: Bool
    let isCanceling: Bool
    let onAction: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LinearGradient(
                    colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                ProgressView()
                    .tint(PlannerPalette.primary)
                    .scaleEffect(1.35)
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(verbatim: fileName)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: statusLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(1.2)
                        .foregroundStyle(PlannerPalette.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlannerPalette.primary.opacity(colorScheme == .dark ? 0.15 : 0.1),
                            in: Capsule()
                        )
                    if isUploading {
                        Menu {
                            Button(action: onAction) {
                                Text("Cancel upload")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 32, height: 32)
                                .contentShape(Circle())
                        }
                        .accessibilityLabel("Actions")
                        .disabled(isCanceling || isSaving)
                    } else {
                        Button("Done", action: onAction)
                            .disabled(isSaving)
                    }
                }

                FileLibraryInfoProgressPanel(
                    title: statusLabel,
                    description: fileName,
                    progress: progress
                )
                if let error {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(16)
        }
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    PlannerPalette.outline(for: colorScheme),
                    style: StrokeStyle(lineWidth: 1, dash: [6, 4])
                )
        }
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }

    private var statusLabel: String {
        if isSaving {
            return String(localized: "Saving files…", locale: PlannerApplicationLanguage.currentLocale)
        } else if isCanceling {
            return String(localized: "Canceling upload…", locale: PlannerApplicationLanguage.currentLocale)
        } else {
            return String(localized: "Uploading…", locale: PlannerApplicationLanguage.currentLocale)
        }
    }
}
