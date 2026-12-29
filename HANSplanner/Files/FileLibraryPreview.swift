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
                onAnnotationDraftCancelled: onAnnotationDraftCancelled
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

private func fileLibraryTimelineNavigationComments(
    _ comments: [PlannerMediaLibraryComment],
    duration: Double
) -> [PlannerMediaLibraryComment] {
    comments.enumerated()
        .compactMap { entry -> (
            comment: PlannerMediaLibraryComment,
            time: Double,
            order: Int
        )? in
            guard let time = fileLibraryCommentThreadTime(
                entry.element,
                comments: comments
            ), time <= duration else {
                return nil
            }
            return (entry.element, time, entry.offset)
        }
        .sorted { first, second in
            first.time == second.time
                ? first.order < second.order
                : first.time < second.time
        }
        .map { $0.comment }
}

private struct FileLibraryCommentAnnotationOverlay: View {
    let player: AVPlayer
    let comments: [PlannerMediaLibraryComment]
    let selectedCommentID: Int?
    let isSeeking: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let currentTime = player.currentTime().seconds
            let isPlaying = player.timeControlStatus == .playing
            Canvas { context, size in
                guard !isPlaying, !isSeeking, currentTime.isFinite else { return }
                let selectedComment = comments.first { $0.id == selectedCommentID }
                let selectedTime = selectedComment.flatMap {
                    fileLibraryCommentThreadTime($0, comments: comments)
                }
                let selectedCommentMatchesFrame = selectedTime.map {
                    abs($0 - currentTime) <= 0.04
                } ?? true
                let matchingComments: [PlannerMediaLibraryComment]
                if let selectedComment, selectedCommentMatchesFrame {
                    matchingComments = [selectedComment]
                } else {
                    matchingComments = comments.filter { comment in
                        guard let time = comment.timeSeconds, time.isFinite else { return false }
                        return abs(time - currentTime) <= 0.04
                    }
                }
                let strokeStyle = StrokeStyle(
                    lineWidth: size.width * 0.004,
                    lineCap: .round,
                    lineJoin: .round
                )
                for annotation in matchingComments.flatMap({ $0.annotation ?? [] }) {
                    guard annotation.points.count >= 2,
                          let color = fileLibraryAnnotationColor(annotation.color) else { continue }
                    let points = annotation.points.map {
                        CGPoint(x: size.width * CGFloat($0.x), y: size.height * CGFloat($0.y))
                    }
                    guard points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { continue }
                    let first = points[0]
                    let last = points[points.count - 1]
                    var path = Path()
                    switch annotation.type {
                    case "arrow":
                        path.move(to: first)
                        path.addLine(to: last)
                        context.stroke(path, with: .color(color), style: strokeStyle)
                        let angle = atan2(last.y - first.y, last.x - first.x)
                        let headLength = size.width * 0.018
                        var arrow = Path()
                        arrow.move(to: last)
                        arrow.addLine(to: CGPoint(
                            x: last.x - headLength * cos(angle - .pi / 6),
                            y: last.y - headLength * sin(angle - .pi / 6)
                        ))
                        arrow.addLine(to: CGPoint(
                            x: last.x - headLength * cos(angle + .pi / 6),
                            y: last.y - headLength * sin(angle + .pi / 6)
                        ))
                        arrow.closeSubpath()
                        context.fill(arrow, with: .color(color))
                    case "line":
                        path.move(to: first)
                        path.addLine(to: last)
                        context.stroke(path, with: .color(color), style: strokeStyle)
                    case "box":
                        let rect = CGRect(
                            x: min(first.x, last.x),
                            y: min(first.y, last.y),
                            width: abs(last.x - first.x),
                            height: abs(last.y - first.y)
                        )
                        path.addRect(rect)
                        if annotation.filled {
                            context.fill(path, with: .color(color.opacity(0.25)))
                        }
                        context.stroke(path, with: .color(color), style: strokeStyle)
                    case "circle":
                        let rect = CGRect(
                            x: min(first.x, last.x),
                            y: min(first.y, last.y),
                            width: abs(last.x - first.x),
                            height: abs(last.y - first.y)
                        )
                        path.addEllipse(in: rect)
                        if annotation.filled {
                            context.fill(path, with: .color(color.opacity(0.25)))
                        }
                        context.stroke(path, with: .color(color), style: strokeStyle)
                    case "freehand":
                        path.move(to: first)
                        for point in points.dropFirst() {
                            path.addLine(to: point)
                        }
                        if annotation.filled {
                            path.closeSubpath()
                            context.fill(path, with: .color(color.opacity(0.25)))
                        }
                        context.stroke(path, with: .color(color), style: strokeStyle)
                    default:
                        continue
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }
}

private func fileLibraryAnnotationColor(_ value: String) -> Color? {
    guard value.count == 7, value.first == "#",
          let rgb = UInt64(value.dropFirst(), radix: 16) else { return nil }
    return Color(
        red: Double((rgb >> 16) & 0xFF) / 255,
        green: Double((rgb >> 8) & 0xFF) / 255,
        blue: Double(rgb & 0xFF) / 255
    )
}

func fileLibraryCommentAnnotationsForEditing(
    comments: [PlannerMediaLibraryComment],
    commentID: Int
) -> [PlannerMediaLibraryCommentAnnotation] {
    guard var comment = comments.first(where: { $0.id == commentID }) else { return [] }
    var annotations = comment.annotation ?? []
    var visited = Set<Int>()
    while annotations.isEmpty,
          let parentID = comment.parentID,
          visited.insert(comment.id).inserted,
          let parent = comments.first(where: { $0.id == parentID }) {
        comment = parent
        annotations = comment.annotation ?? []
    }
    return annotations
}

struct FileLibraryNewAnnotationRequest: Identifiable {
    let id = UUID()
    let timeSeconds: Double
    let annotations: [PlannerMediaLibraryCommentAnnotation]
}

private struct FileLibraryAnnotationEditRequest {
    let id = UUID()
    let commentID: Int?
    let timeSeconds: Double
    let annotations: [PlannerMediaLibraryCommentAnnotation]
}

struct FileLibraryCommentAnnotationEditor: View {
    let initialAnnotations: [PlannerMediaLibraryCommentAnnotation]
    let isSaving: Bool
    let error: String?
    let onSave: ([PlannerMediaLibraryCommentAnnotation]) -> Void
    let onCancel: () -> Void

    @State private var past: [[PlannerMediaLibraryCommentAnnotation]]
    @State private var present: [PlannerMediaLibraryCommentAnnotation]
    @State private var future: [[PlannerMediaLibraryCommentAnnotation]] = []
    @State private var selectedTool = "arrow"
    @State private var selectedColor = "#ef4444"
    @State private var fillEnabled = false
    @State private var activeShape: PlannerMediaLibraryCommentAnnotation?
    @State private var toolbarOffset = CGSize.zero
    @State private var toolbarDragStart = CGSize.zero
    @State private var shapeLimitReached = false

    private let colors = [
        "#ef4444", "#f97316", "#eab308", "#22c55e", "#3b82f6", "#ffffff"
    ]

    init(
        initialAnnotations: [PlannerMediaLibraryCommentAnnotation],
        isSaving: Bool,
        error: String?,
        onSave: @escaping ([PlannerMediaLibraryCommentAnnotation]) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initialAnnotations = initialAnnotations
        self.isSaving = isSaving
        self.error = error
        self.onSave = onSave
        self.onCancel = onCancel
        _past = State(initialValue: [])
        _present = State(initialValue: initialAnnotations)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Canvas { context, size in
                    for annotation in present + (activeShape.map { [$0] } ?? []) {
                        draw(annotation, in: &context, size: size)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            updateActiveShape(at: value.location, size: geometry.size)
                        }
                        .onEnded { value in
                            finishActiveShape(at: value.location, size: geometry.size)
                        }
                )

                toolbar
                    .offset(toolbarOffset)
                    .padding(.top, 8)

                if shapeLimitReached || error != nil {
                    Text(error ?? String(
                        localized: "Maximum 25 annotations reached.",
                        locale: PlannerApplicationLanguage.currentLocale
                    ))
                    .font(.footnote)
                    .foregroundStyle(error == nil ? .yellow : .red)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(12)
                }
            }
        }
    }

    private var toolbar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal")
                    Text("Move")
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color(red: 0.88, green: 0.91, blue: 1))
                .padding(.horizontal, 9)
                .frame(height: 32)
                .background(Color.indigo.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                .gesture(
                    DragGesture()
                        .onChanged {
                            toolbarOffset = CGSize(
                                width: toolbarDragStart.width + $0.translation.width,
                                height: toolbarDragStart.height + $0.translation.height
                            )
                        }
                        .onEnded { _ in toolbarDragStart = toolbarOffset }
                )
                .accessibilityLabel(LocalizedStringKey("Move annotation toolbar"))

                separator
                ForEach(["arrow", "line", "circle", "box", "freehand"], id: \.self) { tool in
                    Button {
                        selectedTool = tool
                    } label: {
                        Image(systemName: toolSymbol(tool))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(
                                selectedTool == tool ? Color.indigo : .clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizedStringKey(toolLabel(tool)))
                }
                Button {
                    fillEnabled.toggle()
                } label: {
                    Image(systemName: "paintbrush.pointed")
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(fillEnabled ? Color.indigo : .clear, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LocalizedStringKey("Fill shape"))
                .disabled(!["circle", "box", "freehand"].contains(selectedTool) || isSaving)
                .opacity(["circle", "box", "freehand"].contains(selectedTool) ? 1 : 0.4)
                separator

                ForEach(colors, id: \.self) { hex in
                    Button {
                        selectedColor = hex
                    } label: {
                        Circle()
                            .fill(fileLibraryAnnotationColor(hex) ?? .white)
                            .frame(width: 19, height: 19)
                            .overlay {
                                Circle().stroke(
                                    selectedColor == hex ? .white : Color.gray,
                                    lineWidth: selectedColor == hex ? 2 : 1
                                )
                            }
                            .frame(width: 25, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizedStringKey(colorLabel(hex)))
                }
                separator
                Button {
                    guard let previous = past.popLast() else { return }
                    future.insert(present, at: 0)
                    present = previous
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .foregroundStyle(past.isEmpty ? .gray : .white)
                        .frame(width: 30, height: 32)
                }
                .accessibilityLabel(LocalizedStringKey("Undo"))
                .disabled(past.isEmpty || isSaving)
                Button {
                    guard !future.isEmpty else { return }
                    past.append(present)
                    present = future.removeFirst()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .foregroundStyle(future.isEmpty ? .gray : .white)
                        .frame(width: 30, height: 32)
                }
                .accessibilityLabel(LocalizedStringKey("Redo"))
                .disabled(future.isEmpty || isSaving)
                separator
                Button {
                    past.append(present)
                    present = []
                    future = []
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(present.isEmpty ? .gray : .white)
                        .frame(width: 30, height: 32)
                }
                .accessibilityLabel(LocalizedStringKey("Clear annotations"))
                .disabled(present.isEmpty || isSaving)
                Button {
                    onSave(present)
                } label: {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.green, in: RoundedRectangle(cornerRadius: 6))
                }
                .accessibilityLabel(LocalizedStringKey("Save annotations"))
                .disabled(isSaving)
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 32)
                }
                .accessibilityLabel(LocalizedStringKey("Cancel annotation editing"))
                .disabled(isSaving)
            }
            .padding(7)
        }
        .scrollIndicators(.hidden)
        .background(Color(red: 0.03, green: 0.06, blue: 0.12).opacity(0.96), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(radius: 12)
        .padding(.horizontal, 8)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.2))
            .frame(width: 1, height: 24)
            .padding(.horizontal, 2)
    }

    private func toolSymbol(_ tool: String) -> String {
        switch tool {
        case "arrow": "arrow.down.right"
        case "line": "minus"
        case "circle": "circle"
        case "box": "square"
        default: "scribble"
        }
    }

    private func toolLabel(_ tool: String) -> String {
        switch tool {
        case "arrow": "Arrow"
        case "line": "Line"
        case "circle": "Circle"
        case "box": "Rectangle"
        default: "Freehand"
        }
    }

    private func colorLabel(_ hex: String) -> String {
        switch hex {
        case "#ef4444": "Red"
        case "#f97316": "Orange"
        case "#eab308": "Yellow"
        case "#22c55e": "Green"
        case "#3b82f6": "Blue"
        default: "White"
        }
    }

    private func updateActiveShape(at location: CGPoint, size: CGSize) {
        let point = normalizedPoint(location, size: size)
        if activeShape == nil {
            guard present.count < 25 else {
                shapeLimitReached = true
                return
            }
            shapeLimitReached = false
            activeShape = PlannerMediaLibraryCommentAnnotation(
                type: selectedTool,
                color: selectedColor,
                filled: fillEnabled && ["circle", "box", "freehand"].contains(selectedTool),
                points: [point, point]
            )
        } else if let shape = activeShape {
            activeShape = PlannerMediaLibraryCommentAnnotation(
                type: shape.type,
                color: shape.color,
                filled: shape.filled,
                points: shape.type == "freehand" ? shape.points + [point] : [shape.points[0], point]
            )
        }
    }

    private func finishActiveShape(at location: CGPoint, size: CGSize) {
        guard let shape = activeShape else { return }
        let end = normalizedPoint(location, size: size)
        let points = shape.type == "freehand" ? shape.points + [end] : [shape.points[0], end]
        activeShape = nil
        guard points.count > 1,
              abs(points[0].x - points[points.count - 1].x) +
                abs(points[0].y - points[points.count - 1].y) > 0.002 else { return }
        past.append(present)
        present.append(
            PlannerMediaLibraryCommentAnnotation(
                type: shape.type,
                color: shape.color,
                filled: shape.filled,
                points: points
            )
        )
        future = []
    }

    private func normalizedPoint(_ point: CGPoint, size: CGSize) -> PlannerMediaLibraryCommentAnnotation.Point {
        PlannerMediaLibraryCommentAnnotation.Point(
            x: Double(min(max(point.x / max(size.width, 1), 0), 1)),
            y: Double(min(max(point.y / max(size.height, 1), 0), 1))
        )
    }

    private func draw(
        _ annotation: PlannerMediaLibraryCommentAnnotation,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        guard annotation.points.count >= 2,
              let color = fileLibraryAnnotationColor(annotation.color) else { return }
        let points = annotation.points.map {
            CGPoint(x: CGFloat($0.x) * size.width, y: CGFloat($0.y) * size.height)
        }
        let first = points[0]
        let last = points[points.count - 1]
        var path = Path()
        switch annotation.type {
        case "arrow", "line":
            path.move(to: first)
            path.addLine(to: last)
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            if annotation.type == "arrow" {
                let angle = atan2(last.y - first.y, last.x - first.x)
                let headLength: CGFloat = 18
                let left = CGPoint(
                    x: last.x - headLength * cos(angle - .pi / 6),
                    y: last.y - headLength * sin(angle - .pi / 6)
                )
                let right = CGPoint(
                    x: last.x - headLength * cos(angle + .pi / 6),
                    y: last.y - headLength * sin(angle + .pi / 6)
                )
                var head = Path()
                head.move(to: last)
                head.addLine(to: left)
                head.addLine(to: right)
                head.closeSubpath()
                context.fill(head, with: .color(color))
            }
        case "box":
            let rect = CGRect(
                x: min(first.x, last.x),
                y: min(first.y, last.y),
                width: abs(last.x - first.x),
                height: abs(last.y - first.y)
            )
            path.addRect(rect)
            if annotation.filled {
                context.fill(path, with: .color(color.opacity(0.25)))
            }
            context.stroke(path, with: .color(color), lineWidth: 4)
        case "circle":
            let rect = CGRect(
                x: min(first.x, last.x),
                y: min(first.y, last.y),
                width: abs(last.x - first.x),
                height: abs(last.y - first.y)
            )
            path.addEllipse(in: rect)
            if annotation.filled {
                context.fill(path, with: .color(color.opacity(0.25)))
            }
            context.stroke(path, with: .color(color), lineWidth: 4)
        case "freehand":
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            if annotation.filled {
                path.closeSubpath()
                context.fill(path, with: .color(color.opacity(0.25)))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        default:
            break
        }
    }
}

private struct FileLibraryMediaPlayer: View {
    let request: PlannerMediaLibraryPreviewRequest
    let comments: [PlannerMediaLibraryComment]
    let commentColors: [Int: Color]
    @Binding var selectedTimelineCommentID: Int?
    let onAddComment: (Double) -> Void
    let onUpdateCommentAnnotation: (Int, [PlannerMediaLibraryCommentAnnotation]) async throws -> Void
    let annotationDraftRequest: FileLibraryNewAnnotationRequest?
    let onAnnotationDraftRequestConsumed: (UUID) -> Void
    let onAnnotationDraftSaved: (Double, [PlannerMediaLibraryCommentAnnotation]) -> Void
    let onAnnotationDraftCancelled: (Double) -> Void

    @Environment(\.locale) private var locale
    @State private var player: AVPlayer?
    @State private var isPreparing = true
    @State private var playbackFailed = false
    @State private var isFullscreenPresented = false
    @State private var playbackControlsVisible = true
    @State private var isPlaybackControlsInteracting = false
    @State private var playbackControlsHideTask: Task<Void, Never>?
    @State private var isSeeking = false
    @State private var isSurfaceScrub = false
    @State private var seekPosition = 0.0
    @State private var isTimelineCommentPopoverDismissed = false
    @State private var scrubSeekThrottle = VideoScrubSeekThrottle()
    @State private var resumeAfterSeeking = false
    @State private var timelinePreviewTrack: [PlannerMediaLibraryTimelinePreviewCue] = []
    @State private var timelinePreviewError: String?
    @State private var scrubFrameLoader = TimelineScrubFrameLoader()
    @State private var scrubPreviewImage: UIImage?
    @State private var playbackRate: Float = 1
    @State private var isLooping = false
    @State private var isMuted = false
    @State private var volume: Float = 1
    @State private var timeFormat = "standard"
    @State private var annotationEditRequest: FileLibraryAnnotationEditRequest?
    @State private var annotationSaveError: String?
    @State private var isSavingAnnotation = false
    @State private var selectedQuality: String?
    @State private var qualitySwitchTask: Task<Void, Never>?
    @State private var loopObserver: NSObjectProtocol?

    private func annotationEditorOverlay(_ player: AVPlayer) -> some View {
        Group {
            if let request = annotationEditRequest {
                FileLibraryCommentAnnotationEditor(
                    initialAnnotations: request.annotations,
                    isSaving: isSavingAnnotation,
                    error: annotationSaveError,
                    onSave: { annotations in
                        saveAnnotations(annotations, request: request)
                    },
                    onCancel: {
                        cancelAnnotationEditor(request)
                    }
                )
                .id(request.id)
            }
        }
    }

    private func startEditingSelectedAnnotation(player: AVPlayer) {
        if annotationEditRequest != nil {
            guard !isSavingAnnotation else { return }
            annotationEditRequest = nil
            annotationSaveError = nil
            return
        }
        guard let commentID = selectedTimelineCommentID,
              let comment = comments.first(where: { $0.id == commentID }),
              comment.canEdit else { return }
        var sourceComment = comment
        var annotations = comment.annotation ?? []
        var visited = Set<Int>()
        while annotations.isEmpty,
              let parentID = sourceComment.parentID,
              visited.insert(sourceComment.id).inserted,
              let parent = comments.first(where: { $0.id == parentID }) {
            sourceComment = parent
            annotations = parent.annotation ?? []
        }
        let timeSeconds = comment.timeSeconds
            ?? sourceComment.timeSeconds
            ?? playbackPosition(player)
        player.pause()
        player.seek(to: CMTime(seconds: max(0, timeSeconds), preferredTimescale: 600))
        annotationSaveError = nil
        annotationEditRequest = FileLibraryAnnotationEditRequest(
            commentID: commentID,
            timeSeconds: timeSeconds,
            annotations: annotations
        )
    }

    private func openAnnotationDraftRequest() {
        guard let request = annotationDraftRequest,
              let player,
              annotationEditRequest == nil else { return }
        player.pause()
        player.seek(to: CMTime(seconds: max(0, request.timeSeconds), preferredTimescale: 600))
        annotationSaveError = nil
        annotationEditRequest = FileLibraryAnnotationEditRequest(
            commentID: nil,
            timeSeconds: request.timeSeconds,
            annotations: request.annotations
        )
        onAnnotationDraftRequestConsumed(request.id)
    }

    private func cancelAnnotationEditor(_ request: FileLibraryAnnotationEditRequest) {
        guard !isSavingAnnotation else { return }
        annotationEditRequest = nil
        annotationSaveError = nil
        if request.commentID == nil {
            onAnnotationDraftCancelled(request.timeSeconds)
        }
    }

    private func saveAnnotations(
        _ annotations: [PlannerMediaLibraryCommentAnnotation],
        request: FileLibraryAnnotationEditRequest
    ) {
        guard !isSavingAnnotation else { return }
        guard let commentID = request.commentID else {
            annotationEditRequest = nil
            onAnnotationDraftSaved(request.timeSeconds, annotations)
            return
        }
        isSavingAnnotation = true
        annotationSaveError = nil
        Task { @MainActor in
            do {
                try await onUpdateCommentAnnotation(commentID, annotations)
                annotationEditRequest = nil
            } catch {
                annotationSaveError = error.localizedDescription
            }
            isSavingAnnotation = false
        }
    }

    private func timelineCommentPopover(
        comment: PlannerMediaLibraryComment,
        markerName: String,
        markerColor: Color,
        time: Double,
        width: CGFloat,
        pointerOffset: CGFloat,
        previousComment: PlannerMediaLibraryComment?,
        nextComment: PlannerMediaLibraryComment?,
        onEditAnnotation: @escaping () -> Void,
        onSelectComment: @escaping (PlannerMediaLibraryComment) -> Void
    ) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(verbatim: markerName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    Button {
                        isTimelineCommentPopoverDismissed = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.8))
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LocalizedStringKey("Close"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 12)
                .padding(.vertical, 6)
                .background(Color(red: 0.16, green: 0.21, blue: 0.28))
                HStack(alignment: .top, spacing: 8) {
                    Text(verbatim: formattedPlaybackTime(time, format: timeFormat))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.06, green: 0.09, blue: 0.17))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(markerColor, in: RoundedRectangle(cornerRadius: 3))
                    ScrollView(.vertical) {
                        Text(verbatim: comment.body)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(red: 0.95, green: 0.96, blue: 0.98))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 120, alignment: .top)
                    .scrollIndicators(.visible)
                }
                .padding(.horizontal, 12)
                HStack(spacing: 4) {
                    Button {
                        if let previousComment {
                            onSelectComment(previousComment)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(
                                previousComment.map { _ in Color.white }
                                    ?? Color.white.opacity(0.35)
                            )
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(previousComment.map { _ in false } ?? true)
                    .accessibilityLabel(Text("Previous comment"))

                    Spacer(minLength: 0)

                    if comment.canEdit {
                        Button(action: onEditAnnotation) {
                            Image(systemName: "pencil.tip")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(LocalizedStringKey("Draw annotation"))
                    }

                    Spacer(minLength: 0)

                    Button {
                        if let nextComment {
                            onSelectComment(nextComment)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(
                                nextComment.map { _ in Color.white }
                                    ?? Color.white.opacity(0.35)
                            )
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(nextComment.map { _ in false } ?? true)
                    .accessibilityLabel(Text("Next comment"))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Color(red: 0.16, green: 0.21, blue: 0.28))
            }
            .frame(width: width, alignment: .leading)
            .background(Color(red: 0.12, green: 0.16, blue: 0.22))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color(red: 0.2, green: 0.25, blue: 0.33), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            Rectangle()
                .fill(Color(red: 0.12, green: 0.16, blue: 0.22))
                .frame(width: 8, height: 8)
                .rotationEffect(.degrees(45))
                .offset(x: pointerOffset - width / 2, y: -4)
        }
        .frame(width: width)
        .accessibilityElement(children: .contain)
    }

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
                    let controlsHeight: CGFloat = 78
                    let isLandscape = geometry.size.width > geometry.size.height
                    let availableVideoHeight = max(
                        geometry.size.height - (isLandscape ? 0 : controlsHeight),
                        0
                    )
                    let previewAspectRatio: CGFloat = 16.0 / 9.0
                    let videoWidth = min(
                        geometry.size.width,
                        availableVideoHeight * previewAspectRatio
                    )
                    let videoHeight = videoWidth / previewAspectRatio
                    let videoSurface = FileLibraryPlayerSurface(player: player)
                        .accessibilityIdentifier("fileLibrary.videoPlayer")
                        .frame(width: videoWidth, height: videoHeight)
                        .background(Color.black)
                        .overlay {
                            if annotationEditRequest == nil {
                                FileLibraryCommentAnnotationOverlay(
                                    player: player,
                                    comments: comments,
                                    selectedCommentID: selectedTimelineCommentID,
                                    isSeeking: isSeeking
                                )
                            }
                        }
                        .overlay {
                            if isSeeking && isSurfaceScrub {
                                VideoScrubOverlay(
                                    progress: Double(progress(seekPosition, playbackDuration(player))),
                                    seconds: seekPosition,
                                    image: scrubPreviewImage,
                                    showsPositionLine: false
                                )
                            }
                        }
                        .videoSurfaceScrub(
                            onStart: {
                                beginScrubbing(
                                    player,
                                    from: playbackPosition(player),
                                    fromSurface: true
                                )
                            },
                            onScrub: { scrubVideoSurface(player, progress: $0) },
                            onEnd: { endScrubbing(player) },
                            onTap: { handleVideoSurfaceTap(player) }
                        )
                    let videoSurfaceWithFullscreenButton = videoSurface
                        .overlay(alignment: .topTrailing) {
                            if playbackControlsVisible {
                                fullscreenToggleButton(isFullscreen: false)
                                    .padding(8)
                                    .background(Color.black.opacity(0.45), in: Circle())
                                    .transition(.opacity)
                            }
                        }
                        .overlay {
                            if playbackControlsVisible {
                                centerPlaybackButton(player)
                                    .transition(.opacity)
                            }
                        }
                        .overlay {
                            annotationEditorOverlay(player)
                        }
                    Group {
                        if isLandscape {
                            ZStack(alignment: .bottom) {
                                videoSurfaceWithFullscreenButton
                                if playbackControlsVisible {
                                        playbackControls(
                                            player,
                                            isOverlay: true,
                                            showsFullscreenButton: false
                                        )
                                        .frame(width: videoWidth)
                                        .transition(.opacity)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .animation(.easeInOut(duration: 0.25), value: playbackControlsVisible)
                        } else {
                            VStack(spacing: 0) {
                                videoSurfaceWithFullscreenButton
                                ZStack {
                                        if playbackControlsVisible {
                                            playbackControls(
                                                player,
                                                showsFullscreenButton: false
                                            )
                                            .frame(width: videoWidth)
                                            .transition(.opacity)
                                        }
                                }
                                .frame(width: videoWidth)
                                .frame(height: controlsHeight)
                                .animation(
                                        .easeInOut(duration: 0.25),
                                        value: playbackControlsVisible
                                )
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                        }
                    }
                    .background(Color.black)
                    .overlay {
                        if isSeeking && isSurfaceScrub {
                            VideoScrubPositionLine(
                                progress: Double(progress(seekPosition, playbackDuration(player)))
                            )
                            .frame(width: videoWidth, height: videoHeight)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        }
        .task(id: request.url) {
            await preparePlayer()
            seekToSelectedComment()
        }
        .onAppear {
            openAnnotationDraftRequest()
        }
        .onChange(of: annotationDraftRequest?.id) { _, _ in
            openAnnotationDraftRequest()
        }
        .onChange(of: annotationEditRequest?.id) { _, _ in
            openAnnotationDraftRequest()
        }
        .onChange(of: player != nil) { _, _ in
            openAnnotationDraftRequest()
        }
        .onChange(of: selectedTimelineCommentID) { _, _ in
            isTimelineCommentPopoverDismissed = false
            seekToSelectedComment()
        }
        .task(id: request.timelinePreviewURL) {
            await loadTimelinePreviewTrack()
        }
        .onDisappear {
            if !isFullscreenPresented {
                playbackControlsHideTask?.cancel()
                qualitySwitchTask?.cancel()
                player?.pause()
                if let loopObserver {
                    NotificationCenter.default.removeObserver(loopObserver)
                    self.loopObserver = nil
                }
            }
        }
        .fullScreenCover(isPresented: $isFullscreenPresented) {
            if let player {
                FileLibraryFullscreenMediaPlayer(
                    player: player,
                    comments: comments,
                    selectedCommentID: selectedTimelineCommentID,
                    annotationEditorVisible: annotationEditRequest != nil,
                    controlsVisible: playbackControlsVisible,
                    onDismiss: {
                        showPlaybackControls()
                        isFullscreenPresented = false
                    },
                    onSurfaceTap: { handleVideoSurfaceTap(player) },
                    centerPlaybackButton: { centerPlaybackButton(player) }
                ) {
                    Group {
                        if playbackControlsVisible {
                            playbackControls(
                                player,
                                isFullscreen: true,
                                showsFullscreenButton: false
                            )
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: playbackControlsVisible)
                }
                .overlay {
                    annotationEditorOverlay(player)
                }
            }
        }
    }

    private var selectedTimelinePreviewCue: PlannerMediaLibraryTimelinePreviewCue? {
        guard isSeeking else { return nil }
        return timelinePreviewTrack.cue(at: seekPosition)
    }

    private func showPlaybackControls() {
        withAnimation(.easeInOut(duration: 0.25)) {
            playbackControlsVisible = true
        }
        playbackControlsHideTask?.cancel()
        guard !isPlaybackControlsInteracting, player != nil else { return }
        playbackControlsHideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard
                !Task.isCancelled,
                !isPlaybackControlsInteracting,
                player?.timeControlStatus == .playing
            else {
                return
            }
            withAnimation(.easeInOut(duration: 0.3)) {
                playbackControlsVisible = false
            }
        }
    }

    private func hidePlaybackControlsImmediately() {
        playbackControlsHideTask?.cancel()
        playbackControlsHideTask = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            playbackControlsVisible = false
        }
    }

    private func handleVideoSurfaceTap(_ player: AVPlayer) {
        if player.timeControlStatus == .playing {
            player.pause()
            showPlaybackControls()
        } else {
            hidePlaybackControlsImmediately()
            if playbackDuration(player) > 1 &&
                playbackPosition(player) >= playbackDuration(player) - 0.05 {
                player.seek(to: .zero) { _ in player.play() }
            } else {
                player.play()
            }
        }
    }

    private func addComment(at seconds: Double) {
        guard isFullscreenPresented else {
            onAddComment(seconds)
            return
        }
        isFullscreenPresented = false
        Task { @MainActor in
            await Task.yield()
            onAddComment(seconds)
        }
    }

    private func seekToSelectedComment() {
        guard let player,
              let comment = comments.first(where: { $0.id == selectedTimelineCommentID }),
              let time = fileLibraryCommentThreadTime(comment, comments: comments) else {
            return
        }
        player.pause()
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600))
    }

    private func beginScrubbing(_ player: AVPlayer, from position: Double, fromSurface: Bool) {
        selectedTimelineCommentID = nil
        showPlaybackControls()
        seekPosition = position
        scrubSeekThrottle.reset()
        resumeAfterSeeking = player.timeControlStatus == .playing
        if resumeAfterSeeking {
            player.pause()
        }
        isSurfaceScrub = fromSurface
        isSeeking = true
    }

    private func endScrubbing(_ player: AVPlayer) {
        isSeeking = false
        isSurfaceScrub = false
        player.seek(to: CMTime(seconds: seekPosition, preferredTimescale: 600)) { _ in
            if self.resumeAfterSeeking {
                player.play()
            }
            self.resumeAfterSeeking = false
        }
        scrubSeekThrottle.reset()
        showPlaybackControls()
    }

    private func scrubVideoSurface(_ player: AVPlayer, progress: Double) {
        let duration = playbackDuration(player)
        guard duration > 0 else { return }
        seekPosition = progress * duration
        if scrubSeekThrottle.shouldSeek(minimumInterval: 0.1) {
            player.scrubSeek(to: seekPosition)
        }
    }

    private var qualitySources: [PlannerMediaLibraryPreviewSource] {
        request.previewSources.filter {
            !$0.quality.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func qualityPreviewURL(_ quality: String?) -> URL {
        guard let quality,
              var components = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        else {
            return request.url
        }
        var queryItems = components.queryItems ?? []
        queryItems.removeAll { $0.name == "quality" }
        queryItems.append(URLQueryItem(name: "quality", value: quality))
        components.queryItems = queryItems
        return components.url ?? request.url
    }

    private func loadTimelinePreviewTrack() async {
        timelinePreviewTrack = []
        timelinePreviewError = nil
        do {
            timelinePreviewTrack = try await TimelinePreviewLoader.loadTrack(for: request)
        } catch is CancellationError {
            return
        } catch {
            timelinePreviewError = error.localizedDescription
        }
    }

    private func loadScrubPreview(for cue: PlannerMediaLibraryTimelinePreviewCue) async {
        do {
            scrubPreviewImage = try await scrubFrameLoader.frame(for: cue, request: request)
            timelinePreviewError = nil
        } catch is CancellationError {
            return
        } catch {
            scrubPreviewImage = nil
            timelinePreviewError = error.localizedDescription
        }
    }

    private func scrubPreviewCard(
        position: Double,
        duration: Double,
        left: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if let scrubPreviewImage {
                    Image(uiImage: scrubPreviewImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 156, height: 88)
                        .clipped()
                } else {
                    Color.black
                        .frame(width: 156, height: 88)
                        .overlay {
                            if timelinePreviewError == nil {
                                ProgressView().tint(.white)
                            } else {
                                Text(timelinePreviewError ?? "")
                                    .font(.caption2)
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .padding(8)
                            }
                        }
                }
                HStack {
                    Text(formattedPlaybackTime(position, format: "standard"))
                    Spacer()
                    Text("#\(Int((position * 25).rounded()) + 1)")
                }
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(4)
                .background(Color.black.opacity(0.78))
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.22)
                    Color.accentColor.frame(width: geometry.size.width * progress(position, duration))
                }
            }
            .frame(height: 3)
        }
        .frame(width: 156)
        .background(Color.black.opacity(0.95), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
        .offset(x: left, y: -112)
        .allowsHitTesting(false)
    }

    private func progress(_ position: Double, _ duration: Double) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(position / duration, 0), 1))
    }

    private func playbackControls(
        _ player: AVPlayer,
        isFullscreen: Bool = false,
        isOverlay: Bool = false,
        showsFullscreenButton: Bool = true
    ) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let duration = playbackDuration(player)
            let position = isSeeking ? seekPosition : playbackPosition(player)
            VStack(spacing: 0) {
                GeometryReader { geometry in
                    ZStack(alignment: .topLeading) {
                        Slider(
                            value: Binding(
                                get: { isSeeking ? seekPosition : playbackPosition(player) },
                                set: { newValue in
                                    seekPosition = newValue
                                    guard isSeeking else { return }
                                    if scrubSeekThrottle.shouldSeek(minimumInterval: 0.3) {
                                        player.scrubSeek(to: newValue, tolerance: 0.5)
                                    }
                                }
                            ),
                            in: 0...duration,
                            onEditingChanged: { editing in
                                if editing {
                                    beginScrubbing(player, from: position, fromSurface: false)
                                } else {
                                    endScrubbing(player)
                                }
                            }
                        )
                        .tint(Color.accentColor)
                        .accessibilityLabel(LocalizedStringKey("Playback position"))
                        .frame(height: 12)
                        .scaleEffect(x: 1, y: 0.25, anchor: .center)
                        .padding(.horizontal, -9)
                        .zIndex(1)

                        if isSeeking,
                           !isSurfaceScrub,
                           selectedTimelinePreviewCue != nil || timelinePreviewError != nil {
                            let cardWidth: CGFloat = 156
                            let sliderPosition = progress(position, duration) * geometry.size.width
                            let left = min(
                                max(sliderPosition - cardWidth / 2, 0),
                                max(geometry.size.width - cardWidth, 0)
                            )
                            scrubPreviewCard(
                                position: position,
                                duration: duration,
                                left: left
                            )
                            .zIndex(2)
                        }
                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(height: 1)
                            .position(x: geometry.size.width / 2, y: geometry.size.height - 2.5)
                        if duration > 0 {
                            ForEach(comments) { comment in
                                if let time = comment.timeSeconds,
                                   time.isFinite,
                                   time >= 0,
                                   time <= duration {
                                    let authorName = comment.displayName?.trimmingCharacters(
                                        in: .whitespacesAndNewlines
                                    ) ?? ""
                                    let markerName = authorName.isEmpty
                                        ? String(localized: "Unknown", locale: locale)
                                        : authorName
                                    let markerColor = commentColors[comment.id] ?? Color.accentColor
                                    let x = min(
                                        max(progress(time, duration) * geometry.size.width, 9),
                                        max(geometry.size.width - 9, 9)
                                    )
                                    Rectangle()
                                        .fill(markerColor)
                                        .frame(width: 1, height: 10)
                                        .position(x: x, y: 12)
                                        .zIndex(3)
                                    Button {
                                        isTimelineCommentPopoverDismissed = false
                                        selectedTimelineCommentID = selectedTimelineCommentID == comment.id
                                            ? nil
                                            : comment.id
                                        player.seek(
                                            to: CMTime(seconds: time, preferredTimescale: 600)
                                        )
                                    } label: {
                                        Text(verbatim: fileLibraryTimelineCommentInitials(markerName))
                                            .font(.system(size: 7, weight: .bold))
                                            .foregroundStyle(Color(red: 0.06, green: 0.09, blue: 0.17))
                                            .frame(width: 18, height: 18)
                                            .background(markerColor, in: Circle())
                                            .overlay {
                                                Circle().stroke(Color.black.opacity(0.55), lineWidth: 1)
                                            }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(Text(verbatim: "\(markerName), \(comment.body)"))
                                    .position(x: x, y: 26)
                                    .zIndex(4)
                                }
                            }
                            if let comment = comments.first(where: {
                                $0.id == selectedTimelineCommentID
                            }),
                               let time = fileLibraryCommentThreadTime(
                                   comment,
                                   comments: comments
                               ),
                               time.isFinite,
                               time >= 0,
                               time <= duration {
                                let authorName = comment.displayName?
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                let markerName = authorName.flatMap {
                                    $0.isEmpty ? nil : $0
                                } ?? String(localized: "Unknown", locale: locale)
                                let markerColor = commentColors[comment.id] ?? Color.accentColor
                                let cardWidth = min(280, max(geometry.size.width - 16, 0))
                                let x = min(
                                    max(progress(time, duration) * geometry.size.width, 9),
                                    max(geometry.size.width - 9, 9)
                                )
                                let left = min(
                                    max(x - cardWidth / 2, 8),
                                    max(geometry.size.width - cardWidth - 8, 8)
                                )
                                let pointerOffset = min(
                                    max(x - left, 8),
                                    max(cardWidth - 8, 8)
                                )
                                let navigableTimelineComments =
                                    fileLibraryTimelineNavigationComments(
                                        comments,
                                        duration: duration
                                    )
                                let selectedCommentIndex = navigableTimelineComments.firstIndex {
                                    $0.id == comment.id
                                }
                                let previousTimelineComment = selectedCommentIndex.flatMap { index in
                                    index > 0 ? navigableTimelineComments[index - 1] : nil
                                }
                                let nextTimelineComment = selectedCommentIndex.flatMap { index in
                                    index + 1 < navigableTimelineComments.count
                                        ? navigableTimelineComments[index + 1]
                                        : nil
                                }
                                timelineCommentPopover(
                                    comment: comment,
                                    markerName: markerName,
                                    markerColor: markerColor,
                                    time: time,
                                    width: cardWidth,
                                    pointerOffset: pointerOffset,
                                    previousComment: previousTimelineComment,
                                    nextComment: nextTimelineComment,
                                    onEditAnnotation: {
                                        startEditingSelectedAnnotation(player: player)
                                    },
                                    onSelectComment: { selectedTimelineCommentID = $0.id }
                                )
                                .alignmentGuide(.top) { dimensions in
                                    dimensions.height - 26
                                }
                                .offset(x: left)
                                .zIndex(5)
                            }
                        }
                    }
                }
                .frame(height: 36)
                .task(id: isSeeking ? selectedTimelinePreviewCue : nil) {
                    guard isSeeking, let cue = selectedTimelinePreviewCue else {
                        scrubPreviewImage = nil
                        return
                    }

                    await loadScrubPreview(for: cue)
                }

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
                    .frame(width: 142, alignment: .leading)

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            player.pause()
                            addComment(at: isSeeking ? seekPosition : playbackPosition(player))
                        } label: {
                            ZStack(alignment: .bottomTrailing) {
                                Image(systemName: "text.bubble")
                                    .font(.system(size: 18, weight: .regular))
                                    .foregroundStyle(.white)
                                Image(systemName: "plus")
                                    .font(.system(size: 7, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 10, height: 10)
                                    .background(.white, in: Circle())
                                    .offset(x: 2, y: 1)
                            }
                                .frame(width: 32, height: 32)
                        }
                        .accessibilityLabel(LocalizedStringKey("Add comment"))

                        Button {
                            player.pause()
                            player.currentItem?.step(byCount: -1)
                        } label: {
                            HStack(spacing: 1) {
                                Text(verbatim: "-1")
                                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.65))
                                Image(systemName: "backward.frame")
                                    .font(.system(size: 20, weight: .medium))
                            }
                            .padding(.horizontal, 1)
                            .frame(width: 48, height: 40, alignment: .trailing)
                        }
                        .accessibilityLabel(LocalizedStringKey("Previous frame"))

                        Button {
                            player.pause()
                            player.currentItem?.step(byCount: 1)
                        } label: {
                            HStack(spacing: 1) {
                                Image(systemName: "forward.frame")
                                    .font(.system(size: 20, weight: .medium))
                                Text(verbatim: "+1")
                                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.65))
                            }
                            .padding(.horizontal, 1)
                            .frame(width: 48, height: 40, alignment: .leading)
                        }
                        .accessibilityLabel(LocalizedStringKey("Next frame"))
                    }
                    .id("playerTransportControls")

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        if qualitySources.count > 1 {
                            Menu {
                                ForEach(qualitySources) { source in
                                    Button {
                                        qualitySwitchTask?.cancel()
                                        qualitySwitchTask = Task {
                                            await switchQuality(source, on: player)
                                        }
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
                                    qualitySources.first {
                                        $0.quality == selectedQuality
                                    }?.controlLabel ?? qualitySources[0].controlLabel
                                )
                                .font(.caption2)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(width: 44, height: 28)
                            }
                            .accessibilityLabel(LocalizedStringKey("Video quality"))
                        }

                        if showsFullscreenButton {
                            fullscreenToggleButton(isFullscreen: isFullscreen)
                        }

                        Menu {
                            Button {
                                timeFormat = "standard"
                            } label: {
                                if timeFormat == "standard" {
                                    Label("Standard", systemImage: "checkmark")
                                } else {
                                    Text("Standard")
                                }
                            }
                            Button {
                                timeFormat = "frames"
                            } label: {
                                if timeFormat == "frames" {
                                    Label("Frames", systemImage: "checkmark")
                                } else {
                                    Text("Frames")
                                }
                            }
                            Button {
                                timeFormat = "timecode"
                            } label: {
                                if timeFormat == "timecode" {
                                    Label("Timecode", systemImage: "checkmark")
                                } else {
                                    Text("Timecode")
                                }
                            }
                        } label: {
                            Text(
                                timeFormat == "timecode"
                                    ? formattedPlaybackTime(position, format: timeFormat)
                                    : "\(formattedPlaybackTime(position, format: timeFormat)) / \(formattedPlaybackTime(duration, format: timeFormat))"
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(width: timeFormat == "timecode" ? 96 : 74)
                        }
                        .accessibilityLabel(LocalizedStringKey("Time format"))
                    }
                    .frame(width: timeFormat == "timecode" ? 168 : 142, alignment: .trailing)
                        }
                        .frame(minWidth: 368)
                        .foregroundStyle(.white)
                        .buttonStyle(.plain)
                        .frame(height: 40)
                        .onAppear {
                            proxy.scrollTo("playerTransportControls", anchor: .center)
                        }
                    }
                    .frame(height: 40)
            }
            .padding(.top, 2)
            .background {
                if isFullscreen || isOverlay {
                    GeometryReader { geometry in
                        Color.clear.overlay(alignment: .bottom) {
                            Color.black.opacity(0.45)
                                .frame(height: max(geometry.size.height - 8, 0))
                        }
                    }
                } else {
                    Color.black
                }
            }
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPlaybackControlsInteracting {
                        isPlaybackControlsInteracting = true
                        showPlaybackControls()
                    }
                }
                .onEnded { _ in
                    isPlaybackControlsInteracting = false
                    showPlaybackControls()
                }
        )
    }

    private func fullscreenToggleButton(isFullscreen: Bool) -> some View {
        Button {
            isFullscreenPresented = !isFullscreen
        } label: {
            Image(
                systemName: isFullscreen
                    ? "xmark"
                    : "arrow.up.left.and.arrow.down.right"
            )
                .font(.system(size: 13, weight: .medium))
                .frame(width: 28, height: 28)
        }
        .accessibilityLabel(LocalizedStringKey(isFullscreen ? "Close" : "Full screen"))
    }

    private func centerPlaybackButton(_ player: AVPlayer) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let isPlaying = player.timeControlStatus == .playing
            let isAtEnd = playbackDuration(player) > 1 &&
                playbackPosition(player) >= playbackDuration(player) - 0.05
            Button {
                if isPlaying {
                    showPlaybackControls()
                    player.pause()
                } else {
                    hidePlaybackControlsImmediately()
                    if isAtEnd {
                        player.seek(to: .zero) { _ in player.play() }
                    } else {
                        player.play()
                    }
                }
            } label: {
                Image(
                    systemName: isPlaying
                        ? "pause.fill"
                        : (isAtEnd ? "arrow.counterclockwise" : "play.fill")
                )
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 68, height: 68)
                .background(Color.black.opacity(0.55), in: Circle())
                .overlay {
                    Circle().stroke(Color.white.opacity(0.35), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                LocalizedStringKey(isPlaying ? "Pause" : (isAtEnd ? "Replay" : "Play"))
            )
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
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        selectedQuality = qualitySources.first?.quality
        let asset = AVURLAsset(
            url: qualityPreviewURL(selectedQuality),
            options: ["AVURLAssetHTTPHeaderFieldsKey": request.headers]
        )
        let item = AVPlayerItem(asset: asset)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.defaultRate = playbackRate
        newPlayer.volume = volume
        newPlayer.isMuted = isMuted
        player = newPlayer
        configurePlaybackItem(item, on: newPlayer)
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

    @MainActor
    private func switchQuality(
        _ source: PlannerMediaLibraryPreviewSource,
        on player: AVPlayer
    ) async {
        guard source.quality != selectedQuality else { return }
        let currentSeconds = player.currentTime().seconds
        let resumePlayback = player.rate != 0
        let resumeTime = CMTime(
            seconds: currentSeconds.isFinite ? max(currentSeconds, 0) : 0,
            preferredTimescale: 600
        )
        let asset = AVURLAsset(
            url: qualityPreviewURL(source.quality),
            options: ["AVURLAssetHTTPHeaderFieldsKey": request.headers]
        )
        let item = AVPlayerItem(asset: asset)
        player.pause()
        player.replaceCurrentItem(with: item)
        player.defaultRate = playbackRate
        selectedQuality = source.quality
        playbackFailed = false
        configurePlaybackItem(item, on: player)
        for await status in item.publisher(for: \.status).values {
            guard !Task.isCancelled else { return }
            if status == .failed {
                playbackFailed = true
                return
            }
            if status == .readyToPlay {
                let rate = playbackRate
                player.seek(to: resumeTime, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
                    if finished && resumePlayback {
                        player.playImmediately(atRate: rate)
                    }
                }
                return
            }
        }
    }

    @MainActor
    private func configurePlaybackItem(_ item: AVPlayerItem, on player: AVPlayer) {
        if let loopObserver {
            NotificationCenter.default.removeObserver(loopObserver)
        }
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak player] _ in
            guard self.isLooping, let player else { return }
            player.seek(to: .zero) { _ in
                if self.isLooping {
                    player.play()
                }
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
        view.playerLayer.videoGravity = .resizeAspect
    }
}

private final class FileLibraryPlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }
}

private func fileLibraryTimelineCommentInitials(_ name: String) -> String {
    let parts = name.split(whereSeparator: \.isWhitespace)
    guard let first = parts.first else { return "?" }
    if parts.count == 1 {
        return String(first.prefix(2)).uppercased()
    }
    guard let last = parts.last else { return "?" }
    return "\(first.prefix(1))\(last.prefix(1))".uppercased()
}

private struct FileLibraryFullscreenMediaPlayer<Controls: View, CenterPlaybackButton: View>: View {
    let player: AVPlayer
    let comments: [PlannerMediaLibraryComment]
    let selectedCommentID: Int?
    let annotationEditorVisible: Bool
    let controlsVisible: Bool
    let onDismiss: () -> Void
    let onSurfaceTap: () -> Void
    @ViewBuilder let centerPlaybackButton: () -> CenterPlaybackButton
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        GeometryReader { geometry in
            let videoAspectRatio: CGFloat = 16.0 / 9.0
            let videoWidth = min(
                geometry.size.width,
                geometry.size.height * videoAspectRatio
            )
            let videoHeight = videoWidth / videoAspectRatio
            ZStack {
                Color.black.ignoresSafeArea()
                FileLibraryPlayerSurface(player: player)
                    .frame(width: videoWidth, height: videoHeight)
                    .overlay {
                        if !annotationEditorVisible {
                            FileLibraryCommentAnnotationOverlay(
                                player: player,
                                comments: comments,
                                selectedCommentID: selectedCommentID,
                                isSeeking: false
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onSurfaceTap)
                if controlsVisible {
                    centerPlaybackButton()
                        .frame(width: videoWidth, height: videoHeight)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
                VStack(spacing: 0) {
                    Spacer()
                    controls()
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.72)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                }
                if controlsVisible {
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .frame(width: 28, height: 28)
                            .foregroundStyle(.white)
                    }
                    .padding(8)
                    .background(Color.black.opacity(0.45), in: Circle())
                    .frame(width: videoWidth, height: videoHeight, alignment: .topTrailing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: controlsVisible)
        }
        .ignoresSafeArea()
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
