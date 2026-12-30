import SwiftUI
import UIKit

struct FileLibraryFolderTabShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(8, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

struct FileLibraryFolderPreview: View {
    let folder: PlannerMediaLibraryFolder
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    private var previews: [PlannerMediaLibraryPreview] {
        Array(folder.previewImages.prefix(3))
    }

    private let gap: CGFloat = 2

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                previewContent
                folderBadge
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [
                                .clear,
                                PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.55),
                                PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.85)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                .allowsHitTesting(false)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(
            LinearGradient(
                colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipped()
    }

    @ViewBuilder
    private var previewContent: some View {
        if previews.isEmpty {
            Image(systemName: "folder.fill")
                .font(.largeTitle)
                .foregroundStyle(PlannerPalette.primary.opacity(0.9))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            GeometryReader { proxy in
                previewLayout(size: proxy.size)
            }
        }
    }

    @ViewBuilder
    private func previewLayout(size: CGSize) -> some View {
        if previews.count == 1 {
            tile(previews[0])
                .frame(width: size.width, height: size.height)
        } else if previews.count == 2 {
            HStack(spacing: gap) {
                tile(previews[0])
                    .frame(width: (size.width - gap) / 2, height: size.height)
                tile(previews[1])
                    .frame(width: (size.width - gap) / 2, height: size.height)
            }
        } else {
            HStack(spacing: gap) {
                tile(previews[0])
                    .frame(width: (size.width - gap) * 2 / 3, height: size.height)
                VStack(spacing: gap) {
                    tile(previews[1])
                        .frame(height: (size.height - gap) / 2)
                    tile(previews[2])
                        .frame(height: (size.height - gap) / 2)
                }
                .frame(width: (size.width - gap) / 3)
            }
        }
    }

    private func tile(_ preview: PlannerMediaLibraryPreview) -> some View {
        FileLibraryPreviewTile(
            preview: preview,
            api: api,
            session: session,
            companyID: companyID
        )
    }

    private var folderBadge: some View {
        let colors = PlannerPalette.mediaLibraryCategoryBadgeColors(for: "folder")
        return Text("Folders")
            .textCase(.uppercase)
            .font(.caption2.weight(.semibold))
            .tracking(1)
            .foregroundStyle(colors.content)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(colors.fill, in: Capsule())
            .overlay {
                Capsule().stroke(colors.border, lineWidth: 1)
            }
    }
}

struct FileLibraryPreviewTile: View {
    let preview: PlannerMediaLibraryPreview
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.title2)
                    .foregroundStyle(PlannerPalette.primary.opacity(0.75))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: "\(preview.id):\(preview.updatedAt ?? 0):\(companyID ?? 0)") {
            do {
                image = try await FileLibraryImageCache.image(
                    updatedAt: preview.updatedAt.map { String($0) },
                    itemID: preview.id,
                    companyID: companyID,
                    directURL: preview.url,
                    api: api,
                    session: session
                )
            } catch is CancellationError {
                return
            } catch {
                image = nil
            }
        }
    }
}

struct FileLibraryThumbnail: View {
    let file: PlannerMediaLibraryItem
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @Environment(\.colorScheme) private var colorScheme
    @State private var image: UIImage?
    @Binding private var isScrubbing: Bool
    @Binding private var isDragScrubbing: Bool
    @Binding private var scrubProgress: CGFloat
    private let enablesDragScrubbing: Bool
    @State private var previousHoverLocation: CGPoint? = nil
    @State private var dragScrubbingAxisIsHorizontal: Bool?
    @State private var timelinePreviewTrack: [PlannerMediaLibraryTimelinePreviewCue] = []
    @State private var timelinePreviewTrackLoaded = false
    @State private var scrubPreviewImage: UIImage?

    init(
        file: PlannerMediaLibraryItem,
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?,
        isScrubbing: Binding<Bool>,
        isDragScrubbing: Binding<Bool>,
        scrubProgress: Binding<CGFloat>,
        enablesDragScrubbing: Bool = false
    ) {
        self.file = file
        self.api = api
        self.session = session
        self.companyID = companyID
        self._isScrubbing = isScrubbing
        self._isDragScrubbing = isDragScrubbing
        self._scrubProgress = scrubProgress
        self.enablesDragScrubbing = enablesDragScrubbing
    }

    private var taskID: String {
        "\(file.id):\(file.updatedAt ?? ""):\(companyID ?? 0)"
    }

    private var isVideo: Bool {
        file.mediaType?.lowercased() == "video"
            || file.mimeType?.lowercased().hasPrefix("video/") == true
    }

    private var isIcoImage: Bool {
        let fileExtension = (
            file.fileExtension ?? URL(fileURLWithPath: file.downloadFilename).pathExtension
        )
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        let mimeType = file.mimeType?.lowercased()
        return fileExtension == "ico"
            || mimeType == "image/x-icon"
            || mimeType == "image/vnd.microsoft.icon"
    }

    private var scrubDuration: Double {
        timelinePreviewTrack.map(\.endSeconds).max() ?? 0
    }

    private var scrubTime: Double {
        Double(scrubProgress) * scrubDuration
    }

    private var scrubCue: PlannerMediaLibraryTimelinePreviewCue? {
        timelinePreviewTrack.cue(at: scrubTime)
    }

    private func updateScrub(at x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        scrubProgress = min(max(x / width, 0), 1)
        isScrubbing = true
    }

    private func loadTimelinePreviewTrack() async {
        guard !timelinePreviewTrackLoaded,
              isVideo,
              let companyID else { return }
        let cacheKey = FileLibraryTimelinePreviewCache.trackKey(
            companyID: companyID,
            itemID: file.id,
            updatedAt: file.updatedAt
        )
        if let cachedTrack = FileLibraryTimelinePreviewCache.track(for: cacheKey) {
            timelinePreviewTrack = cachedTrack
            timelinePreviewTrackLoaded = true
            return
        }
        do {
            let previewRequest = try api.mediaLibraryPreviewRequest(
                session: session,
                companyID: companyID,
                itemID: file.id
            )
            let cues = try await TimelinePreviewLoader.loadTrack(for: previewRequest)
            FileLibraryTimelinePreviewCache.cacheTrack(cues, for: cacheKey)
            timelinePreviewTrack = cues
            timelinePreviewTrackLoaded = true
        } catch is CancellationError {
            return
        } catch {
            NSLog(
                "Could not load timeline preview cues for item %@: %@",
                String(file.id),
                error.localizedDescription
            )
            timelinePreviewTrackLoaded = true
        }
    }

    private func loadScrubPreview(for cue: PlannerMediaLibraryTimelinePreviewCue) async {
        guard let companyID else { return }
        do {
            let sheetImage: UIImage
            let sheetCacheKey = "\(companyID):\(cue.sheetURL.absoluteString)" as NSString
            if let cachedImage = FileLibraryTimelinePreviewCache.sheet(for: sheetCacheKey) {
                sheetImage = cachedImage
            } else {
                let previewRequest = try api.mediaLibraryPreviewRequest(
                    session: session,
                    companyID: companyID,
                    itemID: file.id
                )
                let decoded = try await TimelinePreviewLoader.loadSheet(
                    for: cue,
                    request: previewRequest
                )
                FileLibraryTimelinePreviewCache.cacheSheet(decoded, for: sheetCacheKey)
                sheetImage = decoded
            }
            scrubPreviewImage = TimelinePreviewLoader.frame(from: sheetImage, cue: cue)
        } catch is CancellationError {
            return
        } catch {
            NSLog(
                "Could not load a timeline preview frame for item %@: %@",
                String(file.id),
                error.localizedDescription
            )
            scrubPreviewImage = nil
        }
    }

    private func countPill(systemImage: String, count: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
            Text(verbatim: count > 99 ? "99+" : "\(count)")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(PlannerPalette.mediaLibraryCountPillFill, in: Capsule())
    }

    private var categoryLabel: String? {
        let category = [file.displayCategory, file.mediaType]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        return category
    }

    private var localizedCategoryLabel: LocalizedStringKey? {
        guard let categoryLabel else { return nil }
        switch categoryLabel.lowercased() {
        case "image": return "Images"
        case "video": return "Videos"
        case "video_masters": return "Video masters"
        case "wip": return "WIP"
        case "offline_edit": return "Offline edit"
        case "artwork": return "Artwork"
        case "print": return "Print"
        case "purchase_order": return "Purchase order (PO)"
        case "audio": return "Audio"
        case "document": return "Documents"
        case "archive": return "Archives"
        case "folder", "folders": return "Folders"
        case "other": return "Other"
        default: return nil
        }
    }

    var body: some View {
        Group {
            if let image {
                if isIcoImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: image.size.width, maxHeight: image.size.height)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            } else {
                Image(systemName: fileLibraryIconName(for: file))
                    .font(.title3)
                    .foregroundStyle(PlannerPalette.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background {
            GeometryReader { geometry in
                if isVideo {
                    Color.clear.preference(
                        key: FileLibraryVideoThumbnailBoundsPreferenceKey.self,
                        value: [
                            file.id: geometry.frame(in: .named("fileLibraryScroll"))
                        ]
                    )
                }
            }
        }
        .background(
            LinearGradient(
                colors: PlannerPalette.mediaLibraryThumbnailFrameColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipped()
        .overlay {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    if isScrubbing, let scrubPreviewImage {
                        Image(uiImage: scrubPreviewImage)
                            .resizable()
                            .scaledToFit()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let location):
                        if let previous = previousHoverLocation {
                            let deltaX = location.x - previous.x
                            let deltaY = location.y - previous.y
                            if abs(deltaX) > 0 && abs(deltaX) > abs(deltaY) {
                                updateScrub(at: location.x, width: geometry.size.width)
                            } else {
                                isScrubbing = false
                            }
                        }
                        previousHoverLocation = location
                    case .ended:
                        previousHoverLocation = nil
                        if !isDragScrubbing {
                            isScrubbing = false
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .local)
                        .onChanged { value in
                            guard enablesDragScrubbing, isVideo else { return }
                            if dragScrubbingAxisIsHorizontal == nil {
                                dragScrubbingAxisIsHorizontal =
                                    abs(value.translation.width) > abs(value.translation.height)
                            }
                            guard dragScrubbingAxisIsHorizontal == true else { return }
                            isDragScrubbing = true
                            updateScrub(at: value.location.x, width: geometry.size.width)
                        }
                        .onEnded { _ in
                            guard enablesDragScrubbing, isVideo else { return }
                            dragScrubbingAxisIsHorizontal = nil
                            isDragScrubbing = false
                            isScrubbing = false
                        },
                    including: enablesDragScrubbing && isVideo ? .all : .none
                )
            }
        }
        .overlay(alignment: .topTrailing) {
            let versionCount = file.versionsCount ?? 0
            let commentCount = file.commentsCount ?? 0
            if versionCount > 1 || commentCount > 0 {
                HStack(spacing: 6) {
                    if versionCount > 1 {
                        countPill(systemImage: "square.stack.3d.up", count: versionCount)
                    }
                    if commentCount > 0 {
                        countPill(systemImage: "bubble.left", count: commentCount)
                    }
                }
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if let publicationColors = PlannerPalette.mediaLibraryPublicationBadgeColors(
                        for: file.publicationStatus
                    ) {
                        Text(
                            file.publicationStatus == "failed"
                                ? LocalizedStringKey("Publish failed")
                                : LocalizedStringKey("Published")
                        )
                        .textCase(.uppercase)
                        .font(.caption2.weight(.semibold))
                        .tracking(1)
                        .foregroundStyle(publicationColors.content)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(publicationColors.fill, in: Capsule())
                        .overlay {
                            Capsule().stroke(publicationColors.border, lineWidth: 1)
                        }
                    }
                    if let categoryLabel {
                        let colors = PlannerPalette.mediaLibraryCategoryBadgeColors(
                            for: file.displayCategory ?? file.mediaType
                        )
                        Group {
                            if let localizedCategoryLabel {
                                Text(localizedCategoryLabel)
                            } else {
                                Text(verbatim: categoryLabel)
                            }
                        }
                        .textCase(.uppercase)
                        .font(.caption2.weight(.semibold))
                        .tracking(1)
                        .foregroundStyle(colors.content)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(colors.fill, in: Capsule())
                        .overlay {
                            Capsule().stroke(colors.border, lineWidth: 1)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let duration = file.durationHuman?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !duration.isEmpty {
                    Text(verbatim: duration)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(PlannerPalette.mediaLibraryDurationPillFill, in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [
                        .clear,
                        PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.55),
                        PlannerPalette.mediaLibraryThumbnailScrim.opacity(0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .overlay {
            GeometryReader { geometry in
                if isScrubbing, scrubCue != nil {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 1, height: geometry.size.height)
                        .position(
                            x: geometry.size.width * scrubProgress,
                            y: geometry.size.height / 2
                        )
                    Text(verbatim: formatVideoScrubTime(scrubTime))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 4))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 8)
                }
            }
            .allowsHitTesting(false)
        }
        .task(id: taskID) {
            image = nil
            timelinePreviewTrack = []
            timelinePreviewTrackLoaded = false
            scrubPreviewImage = nil
            do {
                image = try await FileLibraryImageCache.image(
                    updatedAt: file.updatedAt,
                    itemID: file.id,
                    companyID: companyID,
                    api: api,
                    session: session
                )
            } catch is CancellationError {
                return
            } catch {
                image = nil
            }
        }
        .task(id: isScrubbing) {
            guard isScrubbing, !timelinePreviewTrackLoaded else { return }
            await loadTimelinePreviewTrack()
        }
        .task(id: scrubCue) {
            guard isScrubbing, let scrubCue else {
                scrubPreviewImage = nil
                return
            }
            await loadScrubPreview(for: scrubCue)
        }
    }
}
