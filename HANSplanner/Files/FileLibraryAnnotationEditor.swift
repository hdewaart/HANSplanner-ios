import SwiftUI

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
