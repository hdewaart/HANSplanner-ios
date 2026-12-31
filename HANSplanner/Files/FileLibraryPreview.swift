import AVFoundation
import AVKit
import Combine
import PDFKit
import SwiftUI
import WebKit

enum FileLibraryPreviewKind: Equatable {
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

func fileLibraryVideoTimecode(_ seconds: Double) -> String {
    let totalFrames = Int64((max(seconds.isFinite ? seconds : 0, 0) * 25).rounded())
    let hours = totalFrames / (25 * 3600)
    let minutes = totalFrames / (25 * 60) % 60
    let remainingSeconds = totalFrames / 25 % 60
    let frames = totalFrames % 25
    return String(
        format: "%02lld:%02lld:%02lld:%02lld",
        hours,
        minutes,
        remainingSeconds,
        frames
    )
}

func fileLibraryVideoTimecodeSeconds(_ value: String) -> Double? {
    let parts = value.split(separator: ":")
    guard value.count <= 11, parts.count == 4 else { return nil }
    let values = parts.compactMap { Int64($0) }
    guard values.count == 4,
          values.allSatisfy({ $0 >= 0 }),
          values[1] <= 59,
          values[2] <= 59,
          values[3] < 25 else { return nil }
    return Double(values[0] * 3600 + values[1] * 60 + values[2]) +
        Double(values[3]) / 25
}

func stepFileLibraryVideoTimecode(_ value: String, frames: Int) -> String? {
    guard let seconds = fileLibraryVideoTimecodeSeconds(value) else { return nil }
    let totalFrames = max(Int64((seconds * 25).rounded()) + Int64(frames), 0)
    return fileLibraryVideoTimecode(Double(totalFrames) / 25)
}

struct FileLibraryPreviewIconButton: View {
    let systemName: String?
    let label: LocalizedStringKey
    var badge: Int?
    var isEnabled = true
    var tint: Color = .primary
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isBusy {
                    ProgressView()
                        .tint(tint)
                } else if let systemName {
                    if systemName == "plus" {
                        PlannerAddIcon()
                    } else {
                        Image(systemName: systemName)
                            .font(.system(size: 16, weight: .semibold))
                    }
                } else {
                    PlannerEditIcon(size: 16)
                }
            }
            .foregroundStyle(tint)
            .frame(width: 40, height: 40)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                }
                .overlay(alignment: .topTrailing) {
                    if let badge, badge > 0 {
                        Text(verbatim: badge > 99 ? "99+" : String(badge))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(PlannerPalette.mediaLibraryPreviewBadgeContent)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(PlannerPalette.mediaLibraryPreviewBadgeFill, in: Capsule())
                            .offset(x: 6, y: -6)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled || isBusy ? 1 : 0.4)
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
    var timelineComments: [PlannerMediaLibraryComment] = []
    var timelineCommentColors: [Int: Color] = [:]
    @Binding var selectedCommentID: Int?
    var onAddComment: (Double) -> Void = { _ in }
    var onUpdateCommentAnnotation: (Int, [PlannerMediaLibraryCommentAnnotation]) async throws -> Void = { _, _ in }
    var annotationDraftRequest: FileLibraryNewAnnotationRequest? = nil
    var onAnnotationDraftRequestConsumed: (UUID) -> Void = { _ in }
    var onAnnotationDraftSaved: (Double, [PlannerMediaLibraryCommentAnnotation]) -> Void = { _, _ in }
    var onAnnotationDraftCancelled: (Double) -> Void = { _ in }
    var onImageTap: () -> Void = {}
    var showsCommentControls = true

    @Environment(\.locale) private var locale

    static let stageFill = Color(red: 0.059, green: 0.09, blue: 0.165)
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
            .accessibilityIdentifier("fileLibrary.preview.ready")
        } else if kind == .media, let mediaRequest {
            FileLibraryMediaPlayer(
                request: mediaRequest,
                comments: timelineComments,
                commentColors: timelineCommentColors,
                selectedTimelineCommentID: $selectedCommentID,
                onAddComment: onAddComment,
                onUpdateCommentAnnotation: onUpdateCommentAnnotation,
                annotationDraftRequest: annotationDraftRequest,
                onAnnotationDraftRequestConsumed: onAnnotationDraftRequestConsumed,
                onAnnotationDraftSaved: onAnnotationDraftSaved,
                onAnnotationDraftCancelled: onAnnotationDraftCancelled,
                showsCommentControls: showsCommentControls
            )
                .accessibilityIdentifier("fileLibrary.preview.ready")
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(8)
                .contentShape(Rectangle())
                .onTapGesture(perform: onImageTap)
                .accessibilityIdentifier("fileLibrary.preview.ready")
        } else if let document {
            documentContent(document)
                .accessibilityIdentifier("fileLibrary.preview.ready")
        } else if isLoading {
            ProgressView()
                .tint(Self.stageContent)
                .accessibilityIdentifier("fileLibrary.preview.loading")
        } else {
            Text(verbatim: error ?? String(
                localized: "This file does not have an available preview.",
                locale: locale
            ))
            .font(.subheadline)
            .foregroundStyle(Self.stageContent.opacity(0.7))
            .multilineTextAlignment(.center)
            .padding(24)
            .accessibilityIdentifier("fileLibrary.preview.ready")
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

func fileLibraryCommentThreadTime(
    _ comment: PlannerMediaLibraryComment,
    comments: [PlannerMediaLibraryComment]
) -> Double? {
    var threadComment = comment
    var visited = Set<Int>()
    while threadComment.timeSeconds == nil,
          let parentID = threadComment.parentID,
          visited.insert(threadComment.id).inserted,
          let parent = comments.first(where: { $0.id == parentID }) {
        threadComment = parent
    }
    guard let time = threadComment.timeSeconds, time.isFinite, time >= 0 else { return nil }
    return time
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
