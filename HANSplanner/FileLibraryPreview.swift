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
    @State private var playbackRate: Float = 1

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
                VStack(spacing: 0) {
                    FileLibraryPlayerSurface(player: player)
                        .accessibilityIdentifier("fileLibrary.videoPlayer")
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .background(Color.black)
                    playbackControls(player)
                }
                .background(Color.black)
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
            player?.pause()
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
            VStack(spacing: 2) {
                Slider(
                    value: Binding(
                        get: { isSeeking ? seekPosition : playbackPosition(player) },
                        set: { seekPosition = $0 }
                    ),
                    in: 0...duration,
                    onEditingChanged: { editing in
                        if editing {
                            seekPosition = position
                            isSeeking = true
                        } else {
                            isSeeking = false
                            player.seek(
                                to: CMTime(seconds: seekPosition, preferredTimescale: 600)
                            )
                        }
                    }
                )
                .tint(.white)
                .accessibilityLabel(LocalizedStringKey("Playback position"))

                HStack {
                    Text(verbatim: formattedPlaybackTime(position))
                    Spacer()
                    Text(verbatim: formattedPlaybackTime(duration))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))

                HStack(spacing: 28) {
                    Button {
                        seek(player, by: -15)
                    } label: {
                        Image(systemName: "gobackward.15")
                            .font(.system(size: 22, weight: .medium))
                    }
                    .accessibilityLabel(LocalizedStringKey("Skip back 15 seconds"))

                    Button {
                        if player.timeControlStatus == .playing {
                            player.pause()
                        } else {
                            player.play()
                        }
                    } label: {
                        Image(systemName: player.timeControlStatus == .playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 23, weight: .semibold))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(
                        LocalizedStringKey(
                            player.timeControlStatus == .playing ? "Pause" : "Play"
                        )
                    )

                    Button {
                        seek(player, by: 15)
                    } label: {
                        Image(systemName: "goforward.15")
                            .font(.system(size: 22, weight: .medium))
                    }
                    .accessibilityLabel(LocalizedStringKey("Skip forward 15 seconds"))

                    Menu {
                        ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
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
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 20, weight: .medium))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(LocalizedStringKey("Playback speed"))

                    Button {
                        isFullscreenPresented = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 18, weight: .medium))
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(LocalizedStringKey("Full screen"))
                }
                .foregroundStyle(.white)
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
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

    private func formattedPlaybackTime(_ seconds: Double) -> String {
        let totalSeconds = max(Int(seconds), 0)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private func seek(_ player: AVPlayer, by offset: Double) {
        let position = min(
            max(playbackPosition(player) + offset, 0),
            playbackDuration(player)
        )
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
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
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        let asset = AVURLAsset(
            url: request.url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": request.headers]
        )
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.defaultRate = playbackRate
        player = newPlayer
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
