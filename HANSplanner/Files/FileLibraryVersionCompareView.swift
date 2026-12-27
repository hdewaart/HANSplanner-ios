import AVFoundation
import SwiftUI
import UIKit

struct FileLibraryVersionCompareView: View {
    private enum ComparisonMode: String, CaseIterable {
        case split
        case slider
    }

    let versions: [PlannerMediaLibraryVersion]
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var leftVersionID: Int
    @State private var rightVersionID: Int
    @State private var leftPreview = VersionComparePreviewState()
    @State private var rightPreview = VersionComparePreviewState()
    @State private var comparisonMode = ComparisonMode.split
    @State private var sliderPosition = 0.5

    init(
        versions: [PlannerMediaLibraryVersion],
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?
    ) {
        self.versions = versions
        self.api = api
        self.session = session
        self.companyID = companyID
        let latest = versions.first(where: \.isLatest) ?? versions.first
        let previous = versions.first(where: { $0.id != latest?.id }) ?? latest
        _leftVersionID = State(initialValue: latest?.id ?? 0)
        _rightVersionID = State(initialValue: previous?.id ?? 0)
    }

    private var leftVersion: PlannerMediaLibraryVersion? {
        versions.first { $0.id == leftVersionID }
    }

    private var rightVersion: PlannerMediaLibraryVersion? {
        versions.first { $0.id == rightVersionID }
    }

    private var canUseSlider: Bool {
        isVideoPair || (
            leftVersion.map { FileLibraryPreviewKind.resolve(for: $0.item) == .image } == true
                && rightVersion.map { FileLibraryPreviewKind.resolve(for: $0.item) == .image } == true
        )
    }

    private var isVideoPair: Bool {
        leftVersion?.item.mediaType?.lowercased() == "video"
            && rightVersion?.item.mediaType?.lowercased() == "video"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            versionPicker(
                                title: "First version",
                                selection: $leftVersionID,
                                excluding: rightVersionID
                            )
                            versionPicker(
                                title: "Second version",
                                selection: $rightVersionID,
                                excluding: leftVersionID
                            )
                        }
                        VStack(spacing: 10) {
                            versionPicker(
                                title: "First version",
                                selection: $leftVersionID,
                                excluding: rightVersionID
                            )
                            versionPicker(
                                title: "Second version",
                                selection: $rightVersionID,
                                excluding: leftVersionID
                            )
                        }
                    }

                    if canUseSlider {
                        Picker("Comparison view", selection: $comparisonMode) {
                            Text("Split view").tag(ComparisonMode.split)
                            Text("Slider").tag(ComparisonMode.slider)
                        }
                        .pickerStyle(.segmented)
                    }

                    if let leftVersion, let rightVersion {
                        if isVideoPair,
                           let leftRequest = leftPreview.mediaRequest,
                           let rightRequest = rightPreview.mediaRequest {
                            VersionCompareVideoComparison(
                                leftRequest: leftRequest,
                                rightRequest: rightRequest,
                                leftLabel: "Version \(leftVersion.version)",
                                rightLabel: "Version \(rightVersion.version)",
                                sliderMode: comparisonMode == .slider,
                                sliderPosition: $sliderPosition
                            )
                        } else if comparisonMode == .slider,
                           canUseSlider,
                           let leftImage = leftPreview.image,
                           let rightImage = rightPreview.image {
                            sliderComparison(leftImage: leftImage, rightImage: rightImage)
                        } else {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .top, spacing: 12) {
                                    previewColumn(version: leftVersion, state: leftPreview)
                                    previewColumn(version: rightVersion, state: rightPreview)
                                }
                                VStack(spacing: 12) {
                                    previewColumn(version: leftVersion, state: leftPreview)
                                    previewColumn(version: rightVersion, state: rightPreview)
                                }
                            }
                        }
                    } else {
                        Text("Two previewable versions are needed to compare.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Compare versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task(id: leftVersionID) {
            guard let item = leftVersion?.item else { return }
            leftPreview = await loadPreview(for: item)
        }
        .task(id: rightVersionID) {
            guard let item = rightVersion?.item else { return }
            rightPreview = await loadPreview(for: item)
        }
        .onChange(of: canUseSlider) { _, canUse in
            if !canUse { comparisonMode = .split }
        }
        .onChange(of: leftVersionID) { _, _ in
            comparisonMode = .split
            sliderPosition = 0.5
        }
        .onChange(of: rightVersionID) { _, _ in
            comparisonMode = .split
            sliderPosition = 0.5
        }
    }

    private func versionPicker(
        title: LocalizedStringKey,
        selection: Binding<Int>,
        excluding versionID: Int
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(versions.filter { $0.id != versionID }) { version in
                Text("Version \(version.version)").tag(version.id)
            }
        }
        .pickerStyle(.menu)
        .frame(minWidth: 145, maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            PlannerPalette.surface(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    @ViewBuilder
    private func previewColumn(
        version: PlannerMediaLibraryVersion,
        state: VersionComparePreviewState
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Version \(version.version)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PlannerPalette.primary)
                .lineLimit(1)
            FileLibraryPreviewCard(
                kind: FileLibraryPreviewKind.resolve(for: version.item),
                title: version.item.title,
                fileName: version.item.downloadFilename,
                image: state.image,
                document: state.document,
                mediaRequest: state.mediaRequest,
                isLoading: state.isLoading,
                error: state.error
            )
            .frame(minHeight: 240, maxHeight: 330)
        }
        .frame(minWidth: 260, maxWidth: .infinity, alignment: .leading)
    }

    private func sliderComparison(leftImage: UIImage, rightImage: UIImage) -> some View {
        VStack(spacing: 12) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Image(uiImage: rightImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    Image(uiImage: leftImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: geometry.size.width * sliderPosition)
                        }
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2)
                        .offset(x: geometry.size.width * sliderPosition)
                    Circle()
                        .fill(PlannerPalette.primary)
                        .frame(width: 28, height: 28)
                        .overlay {
                            Image(systemName: "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .offset(x: geometry.size.width * sliderPosition - 14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(FileLibraryPreviewCard.stageFill)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            sliderPosition = min(max(value.location.x / geometry.size.width, 0), 1)
                        }
                )
            }
            .frame(height: 340)
            Slider(value: $sliderPosition, in: 0...1)
                .accessibilityLabel("Comparison slider")
        }
    }

    @MainActor
    private func loadPreview(for item: PlannerMediaLibraryItem) async -> VersionComparePreviewState {
        let kind = FileLibraryPreviewKind.resolve(for: item)
        guard let companyID else {
            return VersionComparePreviewState(
                isLoading: false,
                error: String(
                    localized: "An active company is required to load this preview.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
        do {
            switch kind {
            case .image:
                let data = try await api.getMediaLibraryPreview(
                    session: session,
                    companyID: companyID,
                    itemID: item.id
                )
                guard let image = UIImage(data: data) else {
                    return VersionComparePreviewState(
                        isLoading: false,
                        error: String(
                            localized: "This version preview could not be loaded.",
                            locale: PlannerApplicationLanguage.currentLocale
                        )
                    )
                }
                return VersionComparePreviewState(image: image, isLoading: false)
            case .document:
                let document = try await api.getMediaLibraryDocumentPreview(
                    session: session,
                    companyID: companyID,
                    itemID: item.id
                )
                return VersionComparePreviewState(document: document, isLoading: false)
            case .media:
                let request = try api.mediaLibraryPreviewRequest(
                    session: session,
                    companyID: companyID,
                    itemID: item.id,
                    previewSources: item.previewSources
                )
                return VersionComparePreviewState(mediaRequest: request, isLoading: false)
            case .none:
                return VersionComparePreviewState(
                    isLoading: false,
                    error: String(
                        localized: "This file does not have an available preview.",
                        locale: PlannerApplicationLanguage.currentLocale
                    )
                )
            }
        } catch is CancellationError {
            return VersionComparePreviewState(isLoading: false)
        } catch {
            return VersionComparePreviewState(
                isLoading: false,
                error: error.localizedDescription
            )
        }
    }
}

private struct VersionCompareVideoComparison: View {
    let leftRequest: PlannerMediaLibraryPreviewRequest
    let rightRequest: PlannerMediaLibraryPreviewRequest
    let leftLabel: String
    let rightLabel: String
    let sliderMode: Bool
    @Binding var sliderPosition: Double

    @State private var leftPlayer: AVPlayer?
    @State private var rightPlayer: AVPlayer?
    @State private var currentTime = 0.0
    @State private var duration = 0.0
    @State private var isPlaying = false
    @State private var isStartingPlayback = false
    @State private var isSeeking = false
    @State private var resumeAfterSeeking = false
    @State private var playbackRate: Float = 1
    @State private var isLooping = false
    @State private var isMuted = false
    @State private var volume: Float = 1
    @State private var timeFormat = "standard"
    @State private var selectedQuality: String?
    @State private var isFullscreen = false
    @State private var playbackError: String?
    @State private var timeObserver: Any?
    @State private var playbackTask: Task<Void, Never>?
    @State private var leftTimelineTrack: [PlannerMediaLibraryTimelinePreviewCue] = []
    @State private var rightTimelineTrack: [PlannerMediaLibraryTimelinePreviewCue] = []
    @State private var leftCachedSheetURL: URL?
    @State private var rightCachedSheetURL: URL?
    @State private var leftCachedSheetImage: UIImage?
    @State private var rightCachedSheetImage: UIImage?
    @State private var leftScrubImage: UIImage?
    @State private var rightScrubImage: UIImage?
    @State private var scrubPreviewError: String?

    var body: some View {
        VStack(spacing: 12) {
            if !isFullscreen {
                comparisonStage
                playbackControls
                if let playbackError {
                    Text(playbackError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .task(id: leftRequest.url.absoluteString + "|" + rightRequest.url.absoluteString) {
            await configurePlayers()
        }
        .task(id: leftRequest.timelinePreviewURL.absoluteString + "|" + rightRequest.timelinePreviewURL.absoluteString) {
            await loadTimelinePreviewTracks()
        }
        .onChange(of: currentTime) { _, newValue in
            if isSeeking {
                seekPlayers(to: newValue)
            }
        }
        .onDisappear {
            if !isFullscreen {
                playbackTask?.cancel()
                releasePlayers()
            }
        }
        .fullScreenCover(isPresented: $isFullscreen) {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack {
                        Spacer()
                        Button("Close") { isFullscreen = false }
                            .buttonStyle(.bordered)
                    }
                    comparisonStage
                        .frame(maxHeight: .infinity)
                    playbackControls
                    if let playbackError {
                        Text(playbackError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .padding(12)
            }
            .preferredColorScheme(.dark)
        }
    }

    @ViewBuilder
    private var comparisonStage: some View {
        if sliderMode {
            VStack(spacing: 6) {
                HStack {
                    Text(leftLabel)
                    Spacer()
                    Text(rightLabel)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PlannerPalette.primary)
                sliderStage
            }
        } else if let leftPlayer, let rightPlayer {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    videoPane(title: leftLabel, player: leftPlayer)
                    videoPane(title: rightLabel, player: rightPlayer)
                }
                VStack(spacing: 12) {
                    videoPane(title: leftLabel, player: leftPlayer)
                    videoPane(title: rightLabel, player: rightPlayer)
                }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 280)
        }
    }

    private var qualitySources: [PlannerMediaLibraryPreviewSource] {
        var sources: [PlannerMediaLibraryPreviewSource] = []
        let rightQualities = Set(rightRequest.previewSources.map(\.quality))
        for source in leftRequest.previewSources where rightQualities.contains(source.quality) {
            if !source.quality.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !sources.contains(where: { $0.quality == source.quality }) {
                sources.append(source)
            }

            private var leftScrubCue: PlannerMediaLibraryTimelinePreviewCue? {
                guard isSeeking else { return nil }
                return leftTimelineTrack.first {
                    currentTime >= $0.startSeconds && currentTime < $0.endSeconds
                } ?? leftTimelineTrack.first {
                    currentTime <= $0.endSeconds
                } ?? leftTimelineTrack.last
            }

            private var rightScrubCue: PlannerMediaLibraryTimelinePreviewCue? {
                guard isSeeking else { return nil }
                return rightTimelineTrack.first {
                    currentTime >= $0.startSeconds && currentTime < $0.endSeconds
                } ?? rightTimelineTrack.first {
                    currentTime <= $0.endSeconds
                } ?? rightTimelineTrack.last
            }
        }
        return sources.sorted { ($0.height ?? 0) < ($1.height ?? 0) }
    }

    private var playbackControls: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    Slider(
                        value: $currentTime,
                        in: 0...max(duration, 0.1),
                        onEditingChanged: { editing in
                            isSeeking = editing
                            if editing {
                                resumeAfterSeeking = isPlaying || isStartingPlayback
                                playbackTask?.cancel()
                                isStartingPlayback = false
                                isPlaying = false
                                leftPlayer?.pause()
                                rightPlayer?.pause()
                            } else {
                                Task { await finishSeeking() }
                            }
                        }
                    )
                    .tint(PlannerPalette.primary)
                    .frame(height: 12)
                    .disabled(duration <= 0)
                    .accessibilityLabel(LocalizedStringKey("Playback position"))

                    if isSeeking,
                       leftScrubCue != nil || rightScrubCue != nil || scrubPreviewError != nil {
                        scrubPreviewCard(
                            position: currentTime,
                            duration: duration
                        )
                        .offset(x: scrubPreviewX(width: geometry.size.width), y: -102)
                        .zIndex(2)
                    }
                }
            }
            .frame(height: 12)
            .task(id: leftScrubCue) {
                guard let cue = leftScrubCue else {
                    leftScrubImage = nil
                    return
                }
                await loadScrubPreview(cue, request: leftRequest, leftSide: true)
            }
            .task(id: rightScrubCue) {
                guard let cue = rightScrubCue else {
                    rightScrubImage = nil
                    return
                }
                await loadScrubPreview(cue, request: rightRequest, leftSide: false)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    Button {
                        isLooping.toggle()
                        if isLooping, currentTime >= duration {
                            seekPlayers(to: 0)
                        }
                    } label: {
                        Image(systemName: "repeat")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(isLooping ? PlannerPalette.primary : .white)
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey("Loop playback"))

                    Menu {
                        ForEach([0.25, 0.5, 1.0, 1.5, 2.0, 4.0], id: \.self) { rate in
                            Button {
                                setPlaybackRate(Float(rate))
                            } label: {
                                if playbackRate == Float(rate) {
                                    Label("\(rate, specifier: "%.2g")×", systemImage: "checkmark")
                                } else {
                                    Text("\(rate, specifier: "%.2g")×")
                                }
                            }
                        }
                    } label: {
                        Text("\(playbackRate.formatted())×")
                            .font(.caption)
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey("Playback speed"))

                    Button(action: toggleMute) {
                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey(isMuted ? "Unmute" : "Mute"))

                    Slider(
                        value: Binding(
                            get: { Double(volume) },
                            set: { setVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 42, height: 18)
                    .scaleEffect(x: 1, y: 0.25)
                    .accessibilityLabel(LocalizedStringKey("Volume"))

                    Spacer(minLength: 8)
                    Button { stepFrames(-1) } label: {
                        Image(systemName: "backward.frame")
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey("Previous frame"))
                    Button(action: togglePlayback) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey(isPlaying ? "Pause" : "Play"))
                    Button { stepFrames(1) } label: {
                        Image(systemName: "forward.frame")
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 28, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey("Next frame"))

                    Spacer(minLength: 8)
                    if qualitySources.count > 1 {
                        Menu {
                            ForEach(qualitySources) { source in
                                Button {
                                    Task { await switchQuality(source) }
                                } label: {
                                    if source.quality == selectedQuality {
                                        Label(source.menuLabel, systemImage: "checkmark")
                                    } else {
                                        Text(source.menuLabel)
                                    }
                                }
                            }
                        } label: {
                            Text(
                                qualitySources.first { $0.quality == selectedQuality }?.controlLabel
                                    ?? qualitySources.last?.controlLabel
                                    ?? "Auto"
                            )
                            .font(.caption2)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .frame(width: 44, height: 28)
                        }
                        .accessibilityLabel(LocalizedStringKey("Video quality"))
                    }

                    Button { isFullscreen = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 24, height: 28)
                    }
                    .accessibilityLabel(LocalizedStringKey("Full screen"))

                    Menu {
                        Button("Standard") { timeFormat = "standard" }
                        Button("Frames") { timeFormat = "frames" }
                        Button("Timecode") { timeFormat = "timecode" }
                    } label: {
                        Text("\(formatTime(currentTime, format: timeFormat)) / \(formatTime(duration, format: timeFormat))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(minWidth: 74)
                    }
                    .accessibilityLabel(LocalizedStringKey("Time format"))
                }
                .frame(minWidth: 368)
                .foregroundStyle(.white)
                .buttonStyle(.plain)
            }
            .frame(height: 30)
            .background(Color.black)
        }
        .background(Color.black)
    }

    @MainActor
    private func loadTimelinePreviewTracks() async {
        do {
            async let leftTrack = loadTimelinePreviewTrack(for: leftRequest)
            async let rightTrack = loadTimelinePreviewTrack(for: rightRequest)
            leftTimelineTrack = try await leftTrack
            rightTimelineTrack = try await rightTrack
            scrubPreviewError = nil
        } catch is CancellationError {
            return
        } catch {
            scrubPreviewError = error.localizedDescription
        }
    }

    private func loadTimelinePreviewTrack(
        for request: PlannerMediaLibraryPreviewRequest
    ) async throws -> [PlannerMediaLibraryTimelinePreviewCue] {
        var urlRequest = URLRequest(url: request.timelinePreviewURL)
        request.headers.forEach { urlRequest.setValue($1, forHTTPHeaderField: $0) }
        urlRequest.setValue("text/vtt", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if httpResponse.statusCode == 404 {
            return []
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw NSError(
                domain: "FileLibraryTimelinePreview",
                code: httpResponse.statusCode,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Timeline preview request failed with HTTP \(httpResponse.statusCode)."
                ]
            )
        }
        return parseMediaLibraryTimelinePreviewVTT(String(decoding: data, as: UTF8.self))
    }

    @MainActor
    private func loadScrubPreview(
        _ cue: PlannerMediaLibraryTimelinePreviewCue,
        request: PlannerMediaLibraryPreviewRequest,
        leftSide: Bool
    ) async {
        do {
            let cachedURL = leftSide ? leftCachedSheetURL : rightCachedSheetURL
            let cachedImage = leftSide ? leftCachedSheetImage : rightCachedSheetImage
            let sheetImage: UIImage
            if cachedURL == cue.sheetURL, let cachedImage {
                sheetImage = cachedImage
            } else {
                guard isSameTimelinePreviewOrigin(cue.sheetURL, request.timelinePreviewURL) else {
                    throw URLError(.badURL)
                }
                var urlRequest = URLRequest(url: cue.sheetURL)
                request.headers.forEach { urlRequest.setValue($1, forHTTPHeaderField: $0) }
                urlRequest.setValue("image/*", forHTTPHeaderField: "Accept")
                let (data, response) = try await URLSession.shared.data(for: urlRequest)
                guard let httpResponse = response as? HTTPURLResponse,
                      (200..<300).contains(httpResponse.statusCode),
                      httpResponse.mimeType?.hasPrefix("image/") == true,
                      let decoded = UIImage(data: data) else {
                    throw URLError(.cannotDecodeContentData)
                }
                sheetImage = decoded
                if leftSide {
                    leftCachedSheetURL = cue.sheetURL
                    leftCachedSheetImage = decoded
                } else {
                    rightCachedSheetURL = cue.sheetURL
                    rightCachedSheetImage = decoded
                }
            }
            let cropped = cropTimelinePreview(sheetImage, cue: cue)
            if leftSide {
                leftScrubImage = cropped
            } else {
                rightScrubImage = cropped
            }
            scrubPreviewError = nil
        } catch is CancellationError {
            return
        } catch {
            if leftSide {
                leftScrubImage = nil
            } else {
                rightScrubImage = nil
            }
            scrubPreviewError = error.localizedDescription
        }
    }

    private func cropTimelinePreview(
        _ image: UIImage,
        cue: PlannerMediaLibraryTimelinePreviewCue
    ) -> UIImage? {
        guard let cgImage = image.cgImage,
              let x = cue.x,
              let y = cue.y,
              let width = cue.width,
              let height = cue.height,
              x >= 0,
              y >= 0,
              width > 0,
              height > 0,
              x + width <= cgImage.width,
              y + height <= cgImage.height,
              let cropped = cgImage.cropping(to: CGRect(x: x, y: y, width: width, height: height)) else {
            return image
        }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }

    private func isSameTimelinePreviewOrigin(_ first: URL, _ second: URL) -> Bool {
        guard let firstComponents = URLComponents(url: first, resolvingAgainstBaseURL: false),
              let secondComponents = URLComponents(url: second, resolvingAgainstBaseURL: false) else {
            return false
        }
        func effectivePort(_ components: URLComponents) -> Int? {
            components.port ?? (components.scheme == "https" ? 443 : 80)
        }
        return firstComponents.scheme?.lowercased() == secondComponents.scheme?.lowercased()
            && firstComponents.host?.lowercased() == secondComponents.host?.lowercased()
            && effectivePort(firstComponents) == effectivePort(secondComponents)
    }

    private func scrubPreviewX(width: CGFloat) -> CGFloat {
        let cardWidth: CGFloat = 156
        let fraction = duration > 0 ? min(max(currentTime / duration, 0), 1) : 0
        let center = fraction * width
        return min(max(center - cardWidth / 2, 0), max(width - cardWidth, 0))
    }

    private func scrubPreviewCard(
        position: Double,
        duration: Double
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(leftLabel)
                Spacer()
                Text(rightLabel)
            }
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(width: 156, height: 18)
            HStack(spacing: 2) {
                scrubFrame(leftScrubImage)
                scrubFrame(rightScrubImage)
            }
            .frame(width: 156, height: 66)
            HStack {
                Text(formatTime(position))
                Spacer()
                Text("#\(Int((position * 25).rounded()) + 1)")
            }
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 4)
            .frame(width: 156, height: 16)
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.22)
                    Color.red.frame(
                        width: geometry.size.width * (duration > 0 ? min(max(position / duration, 0), 1) : 0)
                    )
                }
            }
            .frame(width: 156, height: 3)
        }
        .background(Color.black.opacity(0.95), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func scrubFrame(_ image: UIImage?) -> some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 77, height: 66)
                .clipped()
        } else {
            Color.black
                .frame(width: 77, height: 66)
                .overlay {
                    if scrubPreviewError == nil {
                        ProgressView().tint(.white)
                    }
                }
        }
    }

    @ViewBuilder
    private var sliderStage: some View {
        if let leftPlayer, let rightPlayer {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    VersionComparePlayerSurface(player: rightPlayer)
                    VersionComparePlayerSurface(player: leftPlayer)
                        .mask(alignment: .leading) {
                            Rectangle()
                                .frame(width: geometry.size.width * sliderPosition)
                        }
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2)
                        .offset(x: geometry.size.width * sliderPosition)
                    Circle()
                        .fill(PlannerPalette.primary)
                        .frame(width: 30, height: 30)
                        .overlay {
                            Image(systemName: "arrow.left.and.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .offset(x: geometry.size.width * sliderPosition - 15)
                }
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            sliderPosition = min(max(value.location.x / geometry.size.width, 0), 1)
                        }
                )
            }
            .frame(height: 340)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 280)
        }
    }

    private func videoPane(title: String, player: AVPlayer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PlannerPalette.primary)
                .lineLimit(1)
            VersionComparePlayerSurface(player: player)
                .frame(minHeight: 240, maxHeight: 330)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .frame(minWidth: 260, maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    private func configurePlayers() async {
        releasePlayers()
        playbackError = nil
        let initialQuality = qualitySources.first?.quality
        selectedQuality = initialQuality
        selectedQuality = initialQuality
        let leftItem = AVPlayerItem(asset: AVURLAsset(
            url: qualityURL(initialQuality, request: leftRequest),
            options: ["AVURLAssetHTTPHeaderFieldsKey": leftRequest.headers]
        ))
        let rightItem = AVPlayerItem(asset: AVURLAsset(
            url: qualityURL(initialQuality, request: rightRequest),
            options: ["AVURLAssetHTTPHeaderFieldsKey": rightRequest.headers]
        ))
        let left = AVPlayer(playerItem: leftItem)
        let right = AVPlayer(playerItem: rightItem)
        left.defaultRate = playbackRate
        left.volume = volume
        right.defaultRate = playbackRate
        right.isMuted = true
        leftPlayer = left
        rightPlayer = right
        do {
            let leftDurationTime = try await leftItem.asset.load(.duration)
            let rightDurationTime = try await rightItem.asset.load(.duration)
            let leftDuration = leftDurationTime.seconds
            let rightDuration = rightDurationTime.seconds
            let availableDurations = [leftDuration, rightDuration].filter { $0.isFinite && $0 > 0 }
            duration = availableDurations.min() ?? 0
        } catch {
            playbackError = error.localizedDescription
        }
        guard !Task.isCancelled else { return }
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = left.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak left, weak right] time in
            guard let left, let right else { return }
            let seconds = time.seconds
            guard seconds.isFinite else { return }
            if self.duration > 0, seconds >= self.duration {
                if self.isLooping {
                    left.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                        left.playImmediately(atRate: self.playbackRate)
                    }
                    right.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                        right.playImmediately(atRate: self.playbackRate)
                    }
                    self.currentTime = 0
                    return
                }
                left.pause()
                right.pause()
                let end = CMTime(seconds: self.duration, preferredTimescale: 600)
                left.seek(to: end, toleranceBefore: .zero, toleranceAfter: .zero)
                right.seek(to: end, toleranceBefore: .zero, toleranceAfter: .zero)
                self.currentTime = self.duration
                self.isPlaying = false
                return
            }
            if !self.isSeeking {
                self.currentTime = max(seconds, 0)
            }
            self.isPlaying = left.rate != 0
            if left.rate == 0 {
                if right.rate != 0 { right.pause() }
                self.isPlaying = false
            } else {
                let rightSeconds = right.currentTime().seconds
                let drift = seconds - rightSeconds
                if right.rate == 0 {
                    right.playImmediately(atRate: self.playbackRate)
                } else if abs(drift) > 0.2 {
                    right.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                        if left.rate != 0 {
                            right.playImmediately(atRate: self.playbackRate)
                        }
                    }
                } else if abs(drift) > 0.04 {
                    right.rate = self.playbackRate * (drift > 0 ? 1.03 : 0.97)
                } else {
                    right.rate = self.playbackRate
                }
            }
        }
    }

    private func togglePlayback() {
        guard let leftPlayer, let rightPlayer else { return }
        if isPlaying {
            playbackTask?.cancel()
            isStartingPlayback = false
            leftPlayer.pause()
            rightPlayer.pause()
            isPlaying = false
        } else {
            if duration > 0, currentTime >= duration {
                beginSynchronizedPlayback(from: 0)
            } else {
                beginSynchronizedPlayback(from: currentTime)
            }
        }
    }

    private func beginSynchronizedPlayback(from seconds: Double) {
        playbackTask?.cancel()
        isStartingPlayback = true
        playbackTask = Task { await playSynchronized(from: seconds) }
    }

    @MainActor
    private func playSynchronized(from seconds: Double) async {
        guard let leftPlayer, let rightPlayer else { return }
        leftPlayer.pause()
        rightPlayer.pause()
        while leftPlayer.currentItem?.status == .unknown || rightPlayer.currentItem?.status == .unknown {
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard
            leftPlayer.currentItem?.status == .readyToPlay,
            rightPlayer.currentItem?.status == .readyToPlay
        else {
            isStartingPlayback = false
            playbackError = String(
                localized: "This media could not be played.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        let target = CMTime(seconds: max(seconds, 0), preferredTimescale: 600)
        _ = await leftPlayer.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        _ = await rightPlayer.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        guard !Task.isCancelled else { return }
        leftPlayer.playImmediately(atRate: playbackRate)
        rightPlayer.playImmediately(atRate: playbackRate)
        isStartingPlayback = false
        isPlaying = true
    }

    @MainActor
    private func finishSeeking() async {
        seekPlayers(to: currentTime)
        isSeeking = false
        if resumeAfterSeeking {
            beginSynchronizedPlayback(from: currentTime)
        }
        resumeAfterSeeking = false
    }

    private func setPlaybackRate(_ rate: Float) {
        playbackRate = rate
        leftPlayer?.defaultRate = rate
        rightPlayer?.defaultRate = rate
        if isPlaying {
            leftPlayer?.rate = rate
            rightPlayer?.rate = rate
        }
    }

    private func toggleMute() {
        if isMuted {
            let restoredVolume = max(volume, 0.5)
            setVolume(restoredVolume)
        } else {
            if let leftPlayer, leftPlayer.volume > 0 {
                volume = leftPlayer.volume
            }
            leftPlayer?.volume = 0
            isMuted = true
        }
    }

    private func setVolume(_ value: Float) {
        volume = min(max(value, 0), 1)
        leftPlayer?.volume = volume
        isMuted = volume == 0
    }

    private func stepFrames(_ count: Int32) {
        guard let leftPlayer, let rightPlayer else { return }
        playbackTask?.cancel()
        isStartingPlayback = false
        leftPlayer.pause()
        rightPlayer.pause()
        leftPlayer.currentItem?.step(byCount: count)
        rightPlayer.currentItem?.step(byCount: count)
        let seconds = leftPlayer.currentTime().seconds
        if seconds.isFinite {
            currentTime = max(seconds, 0)
        }
        isPlaying = false
    }

    @MainActor
    private func switchQuality(_ source: PlannerMediaLibraryPreviewSource) async {
        guard source.quality != selectedQuality,
              let leftPlayer,
              let rightPlayer else { return }
        let resumePlayback = isPlaying || isStartingPlayback
        playbackTask?.cancel()
        isStartingPlayback = false
        let resumeTime = CMTime(seconds: max(currentTime, 0), preferredTimescale: 600)
        leftPlayer.pause()
        rightPlayer.pause()
        let leftAsset = AVURLAsset(
            url: qualityURL(source.quality, request: leftRequest),
            options: ["AVURLAssetHTTPHeaderFieldsKey": leftRequest.headers]
        )
        let rightAsset = AVURLAsset(
            url: qualityURL(source.quality, request: rightRequest),
            options: ["AVURLAssetHTTPHeaderFieldsKey": rightRequest.headers]
        )
        let leftItem = AVPlayerItem(asset: leftAsset)
        let rightItem = AVPlayerItem(asset: rightAsset)
        leftPlayer.replaceCurrentItem(with: leftItem)
        rightPlayer.replaceCurrentItem(with: rightItem)
        selectedQuality = source.quality
        playbackError = nil
        do {
            let leftDurationTime = try await leftAsset.load(.duration)
            let rightDurationTime = try await rightAsset.load(.duration)
            let durations = [leftDurationTime.seconds, rightDurationTime.seconds]
                .filter { $0.isFinite && $0 > 0 }
            duration = durations.min() ?? duration
            let resumeSeconds = resumeTime.seconds
            if resumePlayback {
                beginSynchronizedPlayback(from: resumeSeconds)
            } else {
                seekPlayers(to: resumeSeconds)
            }
        } catch {
            playbackError = error.localizedDescription
        }
    }

    private func qualityURL(
        _ quality: String?,
        request: PlannerMediaLibraryPreviewRequest
    ) -> URL {
        guard let quality,
              var components = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        else {
            return request.url
        }
        var items = components.queryItems ?? []
        items.removeAll { $0.name == "quality" }
        items.append(URLQueryItem(name: "quality", value: quality))
        components.queryItems = items
        return components.url ?? request.url
    }

    private func seekPlayers(to seconds: Double) {
        let nonnegativeSeconds = max(seconds, 0)
        let target = duration > 0 ? min(nonnegativeSeconds, duration) : nonnegativeSeconds
        currentTime = target
        let time = CMTime(seconds: target, preferredTimescale: 600)
        leftPlayer?.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        rightPlayer?.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func releasePlayers() {
        playbackTask?.cancel()
        playbackTask = nil
        if let timeObserver, let leftPlayer {
            leftPlayer.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        leftPlayer?.pause()
        rightPlayer?.pause()
        leftPlayer = nil
        rightPlayer = nil
        currentTime = 0
        duration = 0
        isPlaying = false
        isStartingPlayback = false
        isSeeking = false
    }

    private func formatTime(_ seconds: Double) -> String {
        formatTime(seconds, format: "standard")
    }

    private func formatTime(_ seconds: Double, format: String) -> String {
        let totalFrames = Int(max(seconds.isFinite ? seconds : 0, 0) * 25)
        if format == "frames" {
            return String(format: "%05d", totalFrames)
        }
        if format == "timecode" {
            let totalSeconds = totalFrames / 25
            let frame = totalFrames % 25
            let hours = totalSeconds / 3600
            let minutes = (totalSeconds % 3600) / 60
            let remainingSeconds = totalSeconds % 60
            return [hours, minutes, remainingSeconds, frame]
                .map { String(format: "%02d", $0) }
                .joined(separator: ":")
        }
        let totalSeconds = Int(max(seconds.isFinite ? seconds : 0, 0))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let remainingSeconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
}

private struct VersionComparePlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> VersionComparePlayerLayerView {
        let view = VersionComparePlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: VersionComparePlayerLayerView, context: Context) {
        view.playerLayer.player = player
    }
}

private final class VersionComparePlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private struct VersionComparePreviewState {
    var image: UIImage?
    var document: PlannerMediaLibraryDocumentPreview?
    var mediaRequest: PlannerMediaLibraryPreviewRequest?
    var isLoading: Bool
    var error: String?

    init(
        image: UIImage? = nil,
        document: PlannerMediaLibraryDocumentPreview? = nil,
        mediaRequest: PlannerMediaLibraryPreviewRequest? = nil,
        isLoading: Bool = true,
        error: String? = nil
    ) {
        self.image = image
        self.document = document
        self.mediaRequest = mediaRequest
        self.isLoading = isLoading
        self.error = error
    }
}
