import AVFoundation
import SwiftUI
import UIKit

func formatVideoScrubTime(_ seconds: Double) -> String {
    let boundedSeconds = seconds.isFinite ? max(0, seconds) : 0
    let totalCentiseconds = Int(boundedSeconds * 100)
    let hours = totalCentiseconds / 360_000
    let minutes = (totalCentiseconds % 360_000) / 6_000
    let wholeSeconds = (totalCentiseconds % 6_000) / 100
    let centiseconds = totalCentiseconds % 100
    if hours > 0 {
        return String(format: "%d:%02d:%02d.%02d", hours, minutes, wholeSeconds, centiseconds)
    }
    return String(format: "%d:%02d.%02d", minutes, wholeSeconds, centiseconds)
}

/// The preview frame, red position line and time label shown over a video while it is scrubbed.
struct VideoScrubOverlay: View {
    let progress: Double
    let seconds: Double
    let image: UIImage?
    var showsPositionLine = true

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
                if showsPositionLine {
                    VideoScrubPositionLine(progress: progress)
                }
                Text(verbatim: formatVideoScrubTime(seconds))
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
}

struct VideoScrubPositionLine: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(Color.red)
                .frame(width: 1, height: geometry.size.height)
                .position(
                    x: geometry.size.width * min(max(progress, 0), 1),
                    y: geometry.size.height / 2
                )
        }
        .allowsHitTesting(false)
    }
}

/// Scrubs by dragging horizontally across the view; vertical drags are ignored so parents can scroll.
private struct VideoSurfaceScrubModifier: ViewModifier {
    let isEnabled: Bool
    let onStart: () -> Void
    let onScrub: (Double) -> Void
    let onEnd: () -> Void
    let onTap: (() -> Void)?

    @State private var width: CGFloat = 0
    @State private var isScrubbing = false
    @State private var isRejected = false

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { width = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, newWidth in width = newWidth }
                }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        guard isEnabled, width > 0, !isRejected else { return }
                        if !isScrubbing {
                            guard abs(value.translation.width) > abs(value.translation.height) else {
                                isRejected = true
                                return
                            }
                            isScrubbing = true
                            onStart()
                        }
                        onScrub(Double(min(max(value.location.x / width, 0), 1)))
                    }
                    .onEnded { _ in
                        isRejected = false
                        guard isScrubbing else { return }
                        isScrubbing = false
                        onEnd()
                    }
            )
            .simultaneousGesture(
                TapGesture().onEnded {
                    guard isEnabled else { return }
                    onTap?()
                }
            )
    }
}

extension View {
    func videoSurfaceScrub(
        isEnabled: Bool = true,
        onStart: @escaping () -> Void,
        onScrub: @escaping (Double) -> Void,
        onEnd: @escaping () -> Void,
        onTap: (() -> Void)? = nil
    ) -> some View {
        modifier(VideoSurfaceScrubModifier(
            isEnabled: isEnabled,
            onStart: onStart,
            onScrub: onScrub,
            onEnd: onEnd,
            onTap: onTap
        ))
    }
}

extension Array where Element == PlannerMediaLibraryTimelinePreviewCue {
    /// Returns the cue covering `seconds`, falling back to the nearest following or last cue.
    func cue(at seconds: Double) -> PlannerMediaLibraryTimelinePreviewCue? {
        first { seconds >= $0.startSeconds && seconds < $0.endSeconds }
            ?? first { seconds <= $0.endSeconds }
            ?? last
    }
}

/// Loads the timeline preview cues and sheets used by every video scrub preview.
enum TimelinePreviewLoader {
    /// Returns the cues for `request`, or an empty track when the server has none (404).
    static func loadTrack(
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

    static func loadSheet(
        for cue: PlannerMediaLibraryTimelinePreviewCue,
        request: PlannerMediaLibraryPreviewRequest
    ) async throws -> UIImage {
        guard isSameOrigin(cue.sheetURL, request.timelinePreviewURL) else {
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
        return decoded
    }

    /// Crops the cue's frame from its sheet, or returns the whole sheet when the cue has no valid bounds.
    static func frame(
        from sheet: UIImage,
        cue: PlannerMediaLibraryTimelinePreviewCue
    ) -> UIImage {
        guard let cgImage = sheet.cgImage,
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
            return sheet
        }
        return UIImage(cgImage: cropped, scale: sheet.scale, orientation: sheet.imageOrientation)
    }

    private static func isSameOrigin(_ first: URL, _ second: URL) -> Bool {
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
}

/// Loads scrub frames for one video and keeps the last sheet so neighbouring cues do not reload it.
final class TimelineScrubFrameLoader {
    private var sheetURL: URL?
    private var sheetImage: UIImage?

    func frame(
        for cue: PlannerMediaLibraryTimelinePreviewCue,
        request: PlannerMediaLibraryPreviewRequest
    ) async throws -> UIImage {
        let sheet: UIImage
        if sheetURL == cue.sheetURL, let sheetImage {
            sheet = sheetImage
        } else {
            sheet = try await TimelinePreviewLoader.loadSheet(for: cue, request: request)
            sheetURL = cue.sheetURL
            sheetImage = sheet
        }
        return TimelinePreviewLoader.frame(from: sheet, cue: cue)
    }
}

/// Limits how often a drag seeks the player. An interval of 0 allows every seek.
struct VideoScrubSeekThrottle {
    private var lastSeekUptime: TimeInterval = 0

    mutating func shouldSeek(minimumInterval: TimeInterval) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSeekUptime >= minimumInterval else { return false }
        lastSeekUptime = now
        return true
    }

    mutating func reset() {
        lastSeekUptime = 0
    }
}

extension AVPlayer {
    /// Seeks while scrubbing; a larger `tolerance` lets the player snap to nearby frames for speed.
    func scrubSeek(to seconds: Double, tolerance: Double = 0) {
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        let toleranceTime = CMTime(seconds: tolerance, preferredTimescale: 600)
        seek(to: time, toleranceBefore: toleranceTime, toleranceAfter: toleranceTime)
    }
}
