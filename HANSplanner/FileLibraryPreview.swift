import AVFoundation
import AVKit
import Combine
import PDFKit
import SwiftUI
import WebKit

enum FileLibraryPreviewKind {
    case image
    case media
    case document
    case none

    // Mirrors the Laravel inspector's previewable document extensions.
    private static let documentExtensions: Set<String> = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp",
        "csv", "tsv", "txt", "ics", "eml", "vcf", "rtf", "md", "msg"
    ]

    static func resolve(for file: PlannerMediaLibraryItem) -> FileLibraryPreviewKind {
        let type = file.mediaType?.lowercased() ?? ""
        let mime = file.mimeType?.lowercased() ?? ""
        if type == "image" || mime.hasPrefix("image/") {
            return .image
        }
        if type == "video" || type == "audio" || mime.hasPrefix("video/") || mime.hasPrefix("audio/") {
            return .media
        }
        if type == "document",
           documentExtensions.contains(file.fileExtension?.lowercased() ?? "") {
            return .document
        }
        return .none
    }
}

struct FileLibraryPreviewIconButton: View {
    let systemName: String
    let label: LocalizedStringKey
    var badge: Int?
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 40)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                }
                .overlay(alignment: .topTrailing) {
                    if let badge, badge > 0 {
                        Text(verbatim: badge > 99 ? "99+" : String(badge))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color(red: 0.008, green: 0.023, blue: 0.09))
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color(red: 0.984, green: 0.749, blue: 0.141), in: Capsule())
                            .offset(x: 6, y: -6)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

struct FileLibraryFullscreenImage: View {
    let image: UIImage
    let onClose: () -> Void

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .offset(offset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = min(max(lastScale * value, 1), 6)
                        }
                        .onEnded { _ in
                            lastScale = scale
                            if scale == 1 {
                                offset = .zero
                                lastOffset = .zero
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            guard scale > 1 else { return }
                            offset = CGSize(
                                width: lastOffset.width + value.translation.width,
                                height: lastOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in lastOffset = offset }
                )
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.18), in: Circle())
            }
            .padding(16)
            .accessibilityLabel("Close")
        }
    }
}

struct FileLibraryPreviewCard: View {
    let kind: FileLibraryPreviewKind
    let title: String
    let fileName: String
    let image: UIImage?
    let document: PlannerMediaLibraryDocumentPreview?
    let mediaRequest: PlannerMediaLibraryPreviewRequest?
    let isLoading: Bool
    let error: String?
    var onImageTap: () -> Void = {}

    @Environment(\.locale) private var locale

    private static let stageFill = Color(red: 0.059, green: 0.09, blue: 0.165)
    private static let stageContent = Color(red: 0.886, green: 0.91, blue: 0.941)

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Self.stageFill)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            }
    }

    @ViewBuilder
    private var content: some View {
        if kind == .none {
            VStack(spacing: 10) {
                Image(systemName: "doc")
                    .font(.system(size: 28))
                    .foregroundStyle(Self.stageContent)
                    .frame(width: 64, height: 64)
                    .background(Color.white.opacity(0.1), in: Circle())
                Text(verbatim: title)
                    .font(.headline)
                    .foregroundStyle(Self.stageContent)
                    .multilineTextAlignment(.center)
                Text(verbatim: fileName)
                    .font(.caption)
                    .foregroundStyle(Self.stageContent.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        } else if kind == .media, let mediaRequest {
            FileLibraryMediaPlayer(request: mediaRequest)
                .padding(8)
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(8)
                .contentShape(Rectangle())
                .onTapGesture(perform: onImageTap)
        } else if let document {
            documentContent(document)
        } else if isLoading {
            ProgressView()
                .tint(Self.stageContent)
        } else {
            Text(verbatim: error ?? String(
                localized: "This file does not have an available preview.",
                locale: locale
            ))
            .font(.subheadline)
            .foregroundStyle(Self.stageContent.opacity(0.7))
            .multilineTextAlignment(.center)
            .padding(24)
        }
    }

    @ViewBuilder
    private func documentContent(_ document: PlannerMediaLibraryDocumentPreview) -> some View {
        switch document {
        case .pdf(let data):
            FileLibraryPDFPreview(data: data)
        case .html(let html):
            FileLibraryHTMLPreview(html: html)
        }
    }
}

private struct FileLibraryMediaPlayer: View {
    let request: PlannerMediaLibraryPreviewRequest

    @Environment(\.locale) private var locale
    @State private var player: AVPlayer?
    @State private var isPreparing = true
    @State private var playbackFailed = false
    @State private var isFullscreenPresented = false
    @State private var isSeeking = false
    @State private var seekPosition = 0.0
    @State private var resumeAfterSeeking = false
    @State private var playbackRate: Float = 1
    @State private var isLooping = false
    @State private var isMuted = false
    @State private var volume: Float = 1
    @State private var timeFormat = "standard"
    @State private var loopObserver: NSObjectProtocol?
    @State private var presentationSizeObserver: AnyCancellable?
    @State private var videoAspectRatio: CGFloat = 16 / 9

    var body: some View {
        Group {
            if playbackFailed {
                Text(verbatim: String(
                    localized: "This file does not have an available preview.",
                    locale: locale
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            } else if isPreparing {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if let player {
                GeometryReader { geometry in
                    let controlsHeight: CGFloat = 44
                    let availableVideoHeight = max(geometry.size.height - controlsHeight, 0)
                    let videoWidth = min(
                        geometry.size.width,
                        availableVideoHeight * videoAspectRatio
                    )
                    let videoHeight = videoAspectRatio > 0
                        ? videoWidth / videoAspectRatio
                        : 0
                    VStack(spacing: 0) {
                        FileLibraryPlayerSurface(player: player)
                            .accessibilityIdentifier("fileLibrary.videoPlayer")
                            .frame(width: videoWidth, height: videoHeight)
                            .background(Color.black)
                        playbackControls(player)
                            .frame(width: videoWidth)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        }
        .task(id: request.url) {
            await preparePlayer()
        }
        .onDisappear {
            if !isFullscreenPresented {
                player?.pause()
                if let loopObserver {
                    NotificationCenter.default.removeObserver(loopObserver)
                    self.loopObserver = nil
                }
                presentationSizeObserver?.cancel()
                presentationSizeObserver = nil
            }
        }
        .fullScreenCover(isPresented: $isFullscreenPresented) {
            if let player {
                FileLibraryFullscreenMediaPlayer(player: player)
            }
        }
    }

    private func playbackControls(_ player: AVPlayer) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let duration = playbackDuration(player)
            let position = isSeeking ? seekPosition : playbackPosition(player)
            let isAtEnd = duration > 1 && position >= duration - 0.05
            VStack(spacing: 0) {
                Slider(
                    value: Binding(
                        get: { isSeeking ? seekPosition : playbackPosition(player) },
                        set: { seekPosition = $0 }
                    ),
                    in: 0...duration,
                    onEditingChanged: { editing in
                        if editing {
                            seekPosition = position
                            resumeAfterSeeking = player.timeControlStatus == .playing
                            if resumeAfterSeeking {
                                player.pause()
                            }
                            isSeeking = true
                        } else {
                            isSeeking = false
                            player.seek(
                                to: CMTime(seconds: seekPosition, preferredTimescale: 600)
                            ) { _ in
                                if self.resumeAfterSeeking {
                                    player.play()
                                }
                                self.resumeAfterSeeking = false
                            }
                        }
                    }
                )
                .tint(Color.accentColor)
                .accessibilityLabel(LocalizedStringKey("Playback position"))
                .frame(height: 12)
                .scaleEffect(x: 1, y: 0.25, anchor: .center)

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                    HStack(spacing: 2) {
                        Button {
                            isLooping.toggle()
                        } label: {
                            Image(systemName: "repeat")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(isLooping ? Color.accentColor : .white)
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(LocalizedStringKey("Loop playback"))

                        Menu {
                            ForEach([0.25, 0.5, 1.0, 1.5, 2.0, 4.0], id: \.self) { rate in
                                Button {
                                    setPlaybackRate(Float(rate), on: player)
                                } label: {
                                    if playbackRate == Float(rate) {
                                        Label(
                                            "\(rate, specifier: "%.2g")×",
                                            systemImage: "checkmark"
                                        )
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

                        Button {
                            if player.isMuted {
                                player.isMuted = false
                                if player.volume == 0 {
                                    player.volume = max(volume, 0.5)
                                }
                            } else {
                                volume = player.volume
                                player.volume = 0
                                player.isMuted = true
                            }
                            isMuted = player.isMuted
                        } label: {
                            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(
                            LocalizedStringKey(isMuted ? "Unmute" : "Mute")
                        )

                        Slider(
                            value: Binding(
                                get: { Double(player.isMuted ? 0 : player.volume) },
                                set: { newValue in
                                    volume = Float(newValue)
                                    player.volume = Float(newValue)
                                    player.isMuted = newValue == 0
                                    isMuted = player.isMuted
                                }
                            ),
                            in: 0...1
                        )
                        .frame(width: 42, height: 18)
                        .scaleEffect(x: 1, y: 0.25, anchor: .center)
                        .accessibilityLabel(LocalizedStringKey("Volume"))
                    }

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            player.pause()
                            player.currentItem?.step(byCount: -1)
                        } label: {
                            Image(systemName: "backward.frame")
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(LocalizedStringKey("Previous frame"))

                        Button {
                            if player.timeControlStatus == .playing {
                                player.pause()
                            } else if isAtEnd {
                                player.seek(to: .zero) { _ in player.play() }
                            } else {
                                player.play()
                            }
                        } label: {
                            Image(
                                systemName: player.timeControlStatus == .playing
                                    ? "pause.fill"
                                    : (isAtEnd ? "arrow.counterclockwise" : "play.fill")
                            )
                                .font(.system(size: 18, weight: .semibold))
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(
                            LocalizedStringKey(
                                player.timeControlStatus == .playing
                                    ? "Pause"
                                    : (isAtEnd ? "Replay" : "Play")
                            )
                        )

                        Button {
                            player.pause()
                            player.currentItem?.step(byCount: 1)
                        } label: {
                            Image(systemName: "forward.frame")
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(LocalizedStringKey("Next frame"))
                    }
                    .id("playerTransportControls")

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            isFullscreenPresented = true
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel(LocalizedStringKey("Full screen"))

                        Menu {
                            Button("Standard") { timeFormat = "standard" }
                            Button("Frames") { timeFormat = "frames" }
                            Button("Timecode") { timeFormat = "timecode" }
                        } label: {
                            Text(
                                "\(formattedPlaybackTime(position, format: timeFormat)) / \(formattedPlaybackTime(duration, format: timeFormat))"
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(minWidth: 76)
                        }
                        .accessibilityLabel(LocalizedStringKey("Time format"))
                    }
                        }
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                    }
                    .frame(height: 28)
                    .onAppear {
                        proxy.scrollTo("playerTransportControls", anchor: .center)
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Color.black)
        }
    }

    private func playbackPosition(_ player: AVPlayer) -> Double {
        let seconds = player.currentTime().seconds
        return seconds.isFinite ? max(seconds, 0) : 0
    }

    private func playbackDuration(_ player: AVPlayer) -> Double {
        let seconds = player.currentItem?.duration.seconds ?? 0
        return seconds.isFinite && seconds > 0 ? seconds : 1
    }

    private func formattedPlaybackTime(_ seconds: Double, format: String) -> String {
        let boundedSeconds = max(seconds.isFinite ? seconds : 0, 0)
        let totalFrames = Int((boundedSeconds * 25).rounded())
        if format == "frames" {
            return leftPadded(totalFrames, to: 5)
        }
        if format == "timecode" {
            let frame = totalFrames % 25
            let totalSeconds = totalFrames / 25
            let hours = totalSeconds / 3600
            let minutes = (totalSeconds % 3600) / 60
            let remainingSeconds = totalSeconds % 60
            return [hours, minutes, remainingSeconds, frame]
                .map { leftPadded($0, to: 2) }
                .joined(separator: ":")
        }

        let totalSeconds = Int(boundedSeconds)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let remainingSeconds = totalSeconds % 60
        let minuteSegment = hours > 0 ? leftPadded(minutes, to: 2) : String(minutes)
        let secondSegment = leftPadded(remainingSeconds, to: 2)
        return hours > 0
            ? "\(hours):\(minuteSegment):\(secondSegment)"
            : "\(minuteSegment):\(secondSegment)"
    }

    private func leftPadded(_ value: Int, to length: Int) -> String {
        let string = String(value)
        return String(repeating: "0", count: max(0, length - string.count)) + string
    }

    private func setPlaybackRate(_ rate: Float, on player: AVPlayer) {
        playbackRate = rate
        player.defaultRate = rate
        if player.timeControlStatus == .playing {
            player.rate = rate
        }
    }

    @MainActor
    private func preparePlayer() async {
        isPreparing = true
        playbackFailed = false
        defer { isPreparing = false }
        presentationSizeObserver?.cancel()
        presentationSizeObserver = nil
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let asset = AVURLAsset(
            url: request.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": request.headers]
        )
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.defaultRate = playbackRate
        newPlayer.volume = volume
        newPlayer.isMuted = isMuted
        player = newPlayer
        presentationSizeObserver = item.publisher(
            for: \.presentationSize,
            options: [.initial, .new]
        )
            .receive(on: DispatchQueue.main)
            .sink { size in
                guard size.width > 0, size.height > 0 else { return }
                let aspectRatio = size.width / size.height
                if aspectRatio.isFinite, aspectRatio > 0 {
                    self.videoAspectRatio = aspectRatio
                }
            }
        if let loopObserver {
            NotificationCenter.default.removeObserver(loopObserver)
        }
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak newPlayer] _ in
            guard self.isLooping, let newPlayer else { return }
            newPlayer.seek(to: .zero) { _ in
                if self.isLooping {
                    newPlayer.play()
                }
            }
        }
        for await status in item.publisher(for: \.status).values {
            if status == .failed {
                playbackFailed = true
                return
            }
            if status == .readyToPlay {
                return
            }
        }
    }
}

private struct FileLibraryPlayerSurface: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> FileLibraryPlayerLayerView {
        let view = FileLibraryPlayerLayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: FileLibraryPlayerLayerView, context: Context) {
        view.playerLayer.player = player
    }
}

private final class FileLibraryPlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private struct FileLibraryFullscreenMediaPlayer: View {
    let player: AVPlayer

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            VideoPlayer(player: player)
                .ignoresSafeArea()
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.black.opacity(0.55), in: Circle())
            }
            .padding(16)
            .accessibilityLabel(LocalizedStringKey("Close"))
        }
        .preferredColorScheme(.dark)
    }
}

private struct FileLibraryPDFPreview: UIViewRepresentable {
    let data: Data

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = PDFDocument(data: data)
        context.coordinator.loadedData = data
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard context.coordinator.loadedData != data else { return }
        context.coordinator.loadedData = data
        view.document = PDFDocument(data: data)
    }

    final class Coordinator {
        var loadedData = Data()
    }
}

private struct FileLibraryHTMLPreview: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor
        view.loadHTMLString(html, baseURL: nil)
        context.coordinator.loadedHTML = html
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loadedHTML != html else { return }
        context.coordinator.loadedHTML = html
        view.loadHTMLString(html, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedHTML = ""

        // The preview is static text; never navigate away from it.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(navigationAction.navigationType == .other ? .allow : .cancel)
        }
    }
}
