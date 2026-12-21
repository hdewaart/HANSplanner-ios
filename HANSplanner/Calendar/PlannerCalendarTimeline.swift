import SwiftUI

func plannerCalendarEventHeight(for eventType: Int?) -> CGFloat {
    switch eventType ?? -1 {
    case 2, 3, 5:
        return 20
    default:
        return 44
    }
}

enum PlannerCalendarZoomAction {
    case zoomIn
    case zoomOut
    case reset
}

let plannerCalendarMinimumZoomScale: CGFloat = 0.6
let plannerCalendarMaximumZoomScale: CGFloat = 1.8
let plannerCalendarDefaultZoomScale: CGFloat = 1

func plannerCalendarZoomScale(
    current: CGFloat,
    action: PlannerCalendarZoomAction
) -> CGFloat {
    switch action {
    case .zoomIn:
        min(CGFloat((current * 5).rounded() + 1) / 5, plannerCalendarMaximumZoomScale)
    case .zoomOut:
        max(CGFloat((current * 5).rounded() - 1) / 5, plannerCalendarMinimumZoomScale)
    case .reset:
        plannerCalendarDefaultZoomScale
    }
}

enum PlannerCalendarTimelineDragMode: Equatable {
    case move
    case resizeStart
    case resizeEnd
}

func plannerCalendarCanMoveEvent(
    eventType: Int?,
    sourceCategory: Int?,
    targetCategory: Int?
) -> Bool {
    if eventType == 2 { return true }
    guard let sourceCategory, let targetCategory else { return false }
    let expectedCategory: Int
    switch eventType {
    case 1:
        expectedCategory = 0
    case 3:
        expectedCategory = 1
    case 5:
        expectedCategory = 2
    default:
        return sourceCategory == targetCategory
    }
    return sourceCategory == expectedCategory && targetCategory == expectedCategory
}

func plannerCalendarMovedResources(
    resources: String?,
    resourceID: Int?,
    sourceResourceID: Int?,
    targetResourceID: Int
) -> String {
    var resourceIDs = (resources ?? "")
        .split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    if resourceIDs.isEmpty, let resourceID {
        resourceIDs.append(String(resourceID))
    }
    if let oldResourceID = sourceResourceID ?? resourceID {
        resourceIDs.removeAll { $0 == String(oldResourceID) }
    }
    let targetID = String(targetResourceID)
    if !resourceIDs.contains(targetID) {
        resourceIDs.append(targetID)
    }
    return resourceIDs.joined(separator: ",")
}

func plannerCalendarTimelineChangedRange(
    period: PlannerCalendarPeriod,
    start: Date,
    end: Date,
    mode: PlannerCalendarTimelineDragMode,
    deltaX: CGFloat,
    columnWidth: CGFloat
) -> (start: Date, end: Date)? {
    guard deltaX.isFinite, columnWidth > 0 else { return nil }
    let newStart: Date
    let newEnd: Date
    if period == .day {
        let minutes = Int((deltaX / columnWidth * 60 / 15).rounded()) * 15
        let delta = TimeInterval(minutes * 60)
        switch mode {
        case .move:
            newStart = start.addingTimeInterval(delta)
            newEnd = end.addingTimeInterval(delta)
        case .resizeStart:
            newStart = start.addingTimeInterval(delta)
            newEnd = end
        case .resizeEnd:
            newStart = start
            newEnd = end.addingTimeInterval(delta)
        }
    } else {
        let days = Int((deltaX / columnWidth).rounded())
        let calendar = Calendar.current
        switch mode {
        case .move:
            newStart = calendar.date(byAdding: .day, value: days, to: start) ?? start
            newEnd = calendar.date(byAdding: .day, value: days, to: end) ?? end
        case .resizeStart:
            newStart = calendar.date(byAdding: .day, value: days, to: start) ?? start
            newEnd = end
        case .resizeEnd:
            newStart = start
            newEnd = calendar.date(byAdding: .day, value: days, to: end) ?? end
        }
    }
    guard newEnd > newStart else { return nil }
    return (newStart, newEnd)
}

struct PlannerCalendarTimelineAxis {
    let period: PlannerCalendarPeriod
    let start: Date
    let end: Date
    var zoomScale: CGFloat = plannerCalendarDefaultZoomScale

    var columnWidth: CGFloat {
        let baseWidth: CGFloat = switch period {
        case .day: 120
        case .week: 124
        case .month: 80
        }
        return baseWidth * zoomScale
    }

    var columnCount: Int {
        if period == .day {
            return max(1, Int(ceil(end.timeIntervalSince(start) / 3_600)))
        }
        return max(1, Calendar.current.dateComponents([.day], from: start, to: end).day ?? 1)
    }

    var contentWidth: CGFloat {
        CGFloat(columnCount) * columnWidth
    }

    func date(atColumn index: Int) -> Date {
        if period == .day {
            return start.addingTimeInterval(Double(index) * 3_600)
        }
        return Calendar.current.date(byAdding: .day, value: index, to: start) ?? start
    }

    func columnOffset(to date: Date) -> CGFloat {
        if period == .day {
            return CGFloat(date.timeIntervalSince(start) / 3_600)
        }
        return CGFloat(Calendar.current.dateComponents([.day], from: start, to: date).day ?? 0)
    }

    func rebasedScrollOffset(_ offset: CGFloat, newStart: Date) -> CGFloat {
        offset - columnOffset(to: newStart) * columnWidth
    }

    func windowShiftAnchor(offset: CGFloat, viewportWidth: CGFloat) -> Date? {
        let maxOffset = contentWidth - viewportWidth
        guard maxOffset > columnWidth * 2 else { return nil }
        if offset <= columnWidth { return start }
        if maxOffset - offset <= columnWidth { return date(atColumn: columnCount - 1) }
        return nil
    }

    func nowPosition(for date: Date) -> CGFloat? {
        guard period == .day, date >= start, date < end else { return nil }
        return CGFloat(date.timeIntervalSince(start) / 3_600)
    }

    func eventBounds(for event: PlannerCalendarEvent) -> (x: CGFloat, width: CGFloat)? {
        eventBounds(start: event.start, end: event.end)
    }

    func operatorBarFrame(
        for booking: PlannerCalendarEvent,
        blocks: [PlannerCalendarTimelineBlock],
        rowHeight: CGFloat
    ) -> CGRect? {
        guard let bounds = eventBounds(for: booking) else { return nil }
        let visibleStart = max(start, booking.start)
        let visibleEnd = min(end, booking.end)
        var centerY = blocks.first.map { $0.y + $0.height / 2 } ?? rowHeight / 2
        var longestOverlap: TimeInterval = 0
        for block in blocks where block.event.eventType == 3 {
            let overlap = min(visibleEnd, block.event.end).timeIntervalSince(max(visibleStart, block.event.start))
            if overlap > longestOverlap {
                longestOverlap = overlap
                centerY = block.y + block.height / 2
            }
        }
        let barHeight: CGFloat = 6
        let y = centerY + plannerCalendarEventHeight(for: 3) / 2 - barHeight - 1
        return CGRect(x: bounds.x, y: y, width: bounds.width, height: barHeight)
    }

    func eventBounds(start eventStart: Date, end eventEnd: Date) -> (x: CGFloat, width: CGFloat)? {
        guard eventEnd > eventStart, eventEnd > start, eventStart < end else { return nil }
        if period == .day {
            let clippedStart = max(start, eventStart)
            let clippedEnd = min(end, eventEnd)
            guard clippedEnd > clippedStart else { return nil }
            let x = CGFloat(clippedStart.timeIntervalSince(start) / 3_600) * columnWidth
            let width = CGFloat(clippedEnd.timeIntervalSince(clippedStart) / 3_600) * columnWidth
            return (x, min(max(24, width), contentWidth - x))
        }

        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: start)
        let eventStartDay = calendar.startOfDay(for: eventStart)
        let eventEndDay = calendar.startOfDay(for: eventEnd)
        let startColumn = calendar.dateComponents([.day], from: firstDay, to: eventStartDay).day ?? 0
        let endColumn = calendar.dateComponents([.day], from: firstDay, to: eventEndDay).day ?? 0
        let endExclusive = endColumn + (eventEnd > eventEndDay ? 1 : 0)
        let clippedStart = max(0, startColumn)
        let clippedEnd = min(columnCount, max(clippedStart + 1, endExclusive))
        guard clippedStart < columnCount, clippedEnd > clippedStart else { return nil }
        return (
            CGFloat(clippedStart) * columnWidth,
            CGFloat(clippedEnd - clippedStart) * columnWidth
        )
    }
}

func plannerCalendarTimelineInitialPosition(
    period: PlannerCalendarPeriod,
    start: Date,
    end: Date,
    anchor: Date,
    defaultStartMinutes: Int
) -> (column: Int, fraction: CGFloat) {
    let axis = PlannerCalendarTimelineAxis(period: period, start: start, end: end)
    let position: Double
    if period == .day {
        let startMinutes = min(max(defaultStartMinutes, 0), 24 * 60 - 1)
        let startTime = Calendar.current.date(
            bySettingHour: startMinutes / 60,
            minute: startMinutes % 60,
            second: 0,
            of: anchor,
            matchingPolicy: .nextTimePreservingSmallerComponents
        )
        position = (startTime ?? start).timeIntervalSince(start) / 3_600
    } else {
        let calendar = Calendar.current
        let startOfRange = calendar.startOfDay(for: start)
        let anchorDay = calendar.startOfDay(for: anchor)
        let dayOffset = calendar.dateComponents([.day], from: startOfRange, to: anchorDay).day ?? 0
        position = Double(dayOffset)
    }

    let lastColumnPosition = Double(max(0, axis.columnCount - 1)) + 0.999
    let boundedPosition = min(max(position, 0), lastColumnPosition)
    let column = min(axis.columnCount - 1, Int(boundedPosition))
    return (column, CGFloat(boundedPosition - Double(column)))
}

func plannerCalendarTimelineSearchScrollOffset(
    eventX: CGFloat,
    viewportWidth: CGFloat,
    resourceColumnWidth: CGFloat
) -> CGFloat {
    max(0, eventX - (viewportWidth + resourceColumnWidth) / 2)
}

private struct PlannerCalendarTimelineRow: Identifiable {
    enum Content {
        case group(String, Text)
        case resource(PlannerCalendarResource, [PlannerCalendarEvent])
        case unassigned([PlannerCalendarEvent])
    }

    let id: String
    let content: Content
}

private struct PlannerCalendarTimelineRowFrame {
    let rowID: String
    let resource: PlannerCalendarResource?
    let minY: CGFloat
    let maxY: CGFloat
}

struct PlannerCalendarTimelineBlock: Identifiable {
    let event: PlannerCalendarEvent
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat

    var id: String {
        "\(event.id)-\(event.resourceID ?? -1)-\(event.start.timeIntervalSince1970)"
    }
}

private struct PlannerCalendarTimelineExtensionBand: Identifiable {
    enum Kind: String {
        case lead
        case bumper
        case cleanup
    }

    let kind: Kind
    let start: Date
    let end: Date

    var id: String { kind.rawValue }
}

private struct PlannerCalendarTimelineExtensionPlacement: Identifiable {
    let id: String
    let band: PlannerCalendarTimelineExtensionBand
    let event: PlannerCalendarEvent
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
}

private struct PlannerCalendarTimelineDragState {
    let eventID: Int
    let sourceResourceID: Int?
    let rowID: String
    let mode: PlannerCalendarTimelineDragMode
    let translationX: CGFloat
    let translationY: CGFloat
    let targetResourceID: Int?
    let validationMessage: String?
}

private struct PlannerCalendarTimelineDropTarget {
    let resource: PlannerCalendarResource?
    let validationMessage: String?
}

private struct PlannerCalendarTimelineScrollGeometry: Equatable, PreferenceKey {
    var key: String?
    var offset: CGFloat?
    var viewportWidth: CGFloat?

    static let defaultValue = Self()

    static func reduce(value: inout Self, nextValue: () -> Self) {
        let next = nextValue()
        value.key = next.key ?? value.key
        value.offset = next.offset ?? value.offset
        value.viewportWidth = next.viewportWidth ?? value.viewportWidth
    }
}

struct PlannerCalendarTimeline: View {
    let events: [PlannerCalendarEvent]
    let resources: [PlannerCalendarResource]
    let companyID: Int?
    let period: PlannerCalendarPeriod
    let start: Date
    let end: Date
    let initialScrollDate: Date
    let defaultStartMinutes: Int
    let zoomScale: CGFloat
    let locale: Locale
    let isSaving: Bool
    let highlightedSearchEventID: Int?
    let selectedEventID: Int?
    let onVisibleDateChange: (Date) -> Void
    let onWindowShift: (Date) -> Void
    let onSearchTargetRow: (String) -> Void
    let onEventSelected: (PlannerCalendarEvent) -> Void
    let onEventTimeChange: (PlannerCalendarEvent, Date, Date, Int?, String?) async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var activeDrag: PlannerCalendarTimelineDragState?
    @State private var collapsedResourceGroups: Set<String> = []
    @State private var currentTime: Date?
    @State private var positionedScrollKey: String?
    @State private var requestedScrollKey: String?
    @State private var rebasedTarget: (key: String, column: CGFloat)?
    @Namespace private var scrollSpace

    private let resourceColumnWidth: CGFloat = 140
    private let groupHeaderHeight: CGFloat = 20
    private let trackGap: CGFloat = 2
    private let rowVerticalPadding: CGFloat = 2
    private let hourLabelWidth: CGFloat = 24

    private var headerHeight: CGFloat {
        period == .month ? 44 : 30
    }

    private var weekCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        return calendar
    }

    private var axis: PlannerCalendarTimelineAxis {
        PlannerCalendarTimelineAxis(
            period: period,
            start: start,
            end: end,
            zoomScale: zoomScale
        )
    }

    private var initialScrollPosition: (column: Int, fraction: CGFloat) {
        plannerCalendarTimelineInitialPosition(
            period: period,
            start: start,
            end: end,
            anchor: initialScrollDate,
            defaultStartMinutes: defaultStartMinutes
        )
    }

    private var liveTime: Date? {
        scenePhase == .active ? currentTime : nil
    }

    private var liveTimeX: CGFloat? {
        guard let liveTime else { return nil }
        return axis.nowPosition(for: liveTime).map { $0 * axis.columnWidth }
    }

    private var periodBoundaryPositions: [CGFloat] {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        var boundary = calendar.startOfDay(for: start)
        if boundary < start {
            guard let nextBoundary = calendar.date(byAdding: .day, value: 1, to: boundary) else {
                return []
            }
            boundary = nextBoundary
        }

        var positions: [CGFloat] = []
        while boundary < end {
            if period.range(containing: boundary).start == boundary {
                positions.append(axis.columnOffset(to: boundary) * axis.columnWidth)
            }
            guard let nextBoundary = calendar.date(byAdding: .day, value: 1, to: boundary),
                  nextBoundary > boundary else {
                break
            }
            boundary = nextBoundary
        }
        return positions
    }

    private var initialScrollKey: String {
        "\(windowKey(start))-\(zoomScale)"
    }

    private func windowKey(_ windowStart: Date) -> String {
        let dayStart = period == .day ? defaultStartMinutes : -1
        return "\(companyID ?? -1)-\(period.rawValue)-\(windowStart.timeIntervalSince1970)-\(initialScrollDate.timeIntervalSince1970)-\(dayStart)"
    }

    private var rows: [PlannerCalendarTimelineRow] {
        let sortedResources = resources.enumerated()
            .sorted { left, right in
                let leftSortKey = resourceGroupSortKey(for: left.element) ?? "\u{10FFFF}"
                let rightSortKey = resourceGroupSortKey(for: right.element) ?? "\u{10FFFF}"
                if leftSortKey != rightSortKey {
                    return leftSortKey < rightSortKey
                }
                let leftPosition = left.element.position ?? left.offset
                let rightPosition = right.element.position ?? right.offset
                return leftPosition == rightPosition ? left.offset < right.offset : leftPosition < rightPosition
            }
            .map(\.element)

        var result: [PlannerCalendarTimelineRow] = []
        var previousGroupKey: String?
        for resource in sortedResources {
            let groupKey = resourceGroupKey(for: resource)
            if let groupKey, groupKey != previousGroupKey {
                let normalizedGroupLabel = resource.groupLabel?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let groupLabel = normalizedGroupLabel.flatMap { $0.isEmpty ? nil : $0 } ?? groupKey
                let label = Text(verbatim: capitalizedFirstCharacter(groupLabel))
                result.append(
                    PlannerCalendarTimelineRow(
                        id: "group-\(groupKey)",
                        content: .group(groupKey, label)
                    )
                )
            }
            previousGroupKey = groupKey
            let resourceEvents = events.filter { event in
                event.assignedResourceIDs.contains(resource.id)
                    || (event.resourceID == nil && event.resourceName == resource.name)
            }
            result.append(
                PlannerCalendarTimelineRow(
                    id: "resource-\(resource.id)",
                    content: .resource(resource, resourceEvents)
                )
            )
        }

        let knownResourceIDs = Set(sortedResources.map(\.id))
        let unassignedEvents = events.filter { event in
            !event.assignedResourceIDs.contains(where: knownResourceIDs.contains)
                && !sortedResources.contains { event.resourceName == $0.name }
        }
        if !unassignedEvents.isEmpty {
            result.append(
                PlannerCalendarTimelineRow(
                    id: "unassigned",
                    content: .unassigned(unassignedEvents)
                )
            )
        }
        return result
    }

    private var visibleRows: [PlannerCalendarTimelineRow] {
        rows.filter { row in
            guard case let .resource(resource, _) = row.content,
                  let groupKey = resourceGroupKey(for: resource) else {
                return true
            }
            return !collapsedResourceGroups.contains(groupKey)
        }
    }

    private var rowFrames: [PlannerCalendarTimelineRowFrame] {
        var top = headerHeight
        var frames: [PlannerCalendarTimelineRowFrame] = []
        for row in visibleRows {
            switch row.content {
            case .group:
                top += groupHeaderHeight
            case let .resource(resource, rowEvents):
                let bottom = top + rowHeight(for: rowEvents)
                frames.append(
                    PlannerCalendarTimelineRowFrame(
                        rowID: row.id,
                        resource: resource,
                        minY: top,
                        maxY: bottom
                    )
                )
                top = bottom
            case let .unassigned(rowEvents):
                let bottom = top + rowHeight(for: rowEvents)
                frames.append(
                    PlannerCalendarTimelineRowFrame(
                        rowID: row.id,
                        resource: nil,
                        minY: top,
                        maxY: bottom
                    )
                )
                top = bottom
            }
        }
        return frames
    }

    private func searchTargetRow(for eventID: Int) -> PlannerCalendarTimelineRow? {
        guard let event = events.first(where: { $0.id == eventID }) else { return nil }
        let matchingRows = rows.filter { row in
            switch row.content {
            case .group:
                return false
            case let .resource(_, rowEvents), let .unassigned(rowEvents):
                return rowEvents.contains { $0.id == eventID }
            }
        }
        if let resourceID = event.resourceID,
           let primaryResourceRow = matchingRows.first(where: { row in
               guard case let .resource(resource, _) = row.content else { return false }
               return resource.id == resourceID
           }) {
            return primaryResourceRow
        }
        return matchingRows.first
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    VStack(spacing: 0) {
                        ZStack(alignment: .topLeading) {
                            timelineHeader
                            timelineScrollTarget
                        }
                        ForEach(visibleRows) { row in
                            timelineRow(for: row)
                                .id(row.id)
                        }
                    }
                    .frame(width: axis.contentWidth, alignment: .leading)
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(
                                key: PlannerCalendarTimelineScrollGeometry.self,
                                value: .init(key: initialScrollKey, offset: -geometry.frame(in: .named(scrollSpace)).minX)
                            )
                        }
                    }
                }
                .coordinateSpace(name: scrollSpace)
                .accessibilityIdentifier("calendar.timeline.grid")
                .scrollIndicators(.visible)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: PlannerCalendarTimelineScrollGeometry.self,
                            value: .init(viewportWidth: geometry.size.width)
                        )
                    }
                }
                .onPreferenceChange(PlannerCalendarTimelineScrollGeometry.self) { geometry in
                    updateScrollWindow(geometry, proxy: proxy)
                }
                .task(id: highlightedSearchEventID) {
                    guard searchTargetX != nil else { return }
                    await Task.yield()
                    proxy.scrollTo(initialScrollKey, anchor: .center)
                }
            }

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: headerHeight)
                ForEach(visibleRows) { row in
                    resourceLabel(for: row)
                        .id("calendar.timeline.label.\(row.id)")
                }
            }
            .frame(width: resourceColumnWidth, alignment: .leading)
            .zIndex(1)
        }
        .background(PlannerPalette.background(for: colorScheme))
        .onChange(of: companyID) { _, _ in
            collapsedResourceGroups.removeAll()
        }
        .task(id: highlightedSearchEventID) {
            guard let highlightedSearchEventID,
                  let row = searchTargetRow(for: highlightedSearchEventID) else {
                return
            }
            if case let .resource(resource, _) = row.content,
               let groupKey = resourceGroupKey(for: resource),
               collapsedResourceGroups.contains(groupKey) {
                _ = withAnimation(.easeInOut(duration: 0.2)) {
                    collapsedResourceGroups.remove(groupKey)
                }
                DispatchQueue.main.async {
                    onSearchTargetRow(row.id)
                }
            } else {
                onSearchTargetRow(row.id)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                let now = Date()
                currentTime = now
                let millisecondsSinceEpoch = Int64(now.timeIntervalSince1970 * 1_000)
                let delayMilliseconds = 60_000 - millisecondsSinceEpoch % 60_000
                do {
                    try await Task.sleep(nanoseconds: UInt64(delayMilliseconds) * 1_000_000)
                } catch {
                    return
                }
            }
        }
    }

    private func updateScrollWindow(
        _ geometry: PlannerCalendarTimelineScrollGeometry,
        proxy: ScrollViewProxy
    ) {
        guard geometry.key == initialScrollKey, let offset = geometry.offset,
              let viewportWidth = geometry.viewportWidth, viewportWidth > 0 else { return }
        let maxOffset = max(0, axis.contentWidth - viewportWidth)
        if requestedScrollKey != initialScrollKey {
            requestedScrollKey = initialScrollKey
            positionedScrollKey = nil
            let shouldCenter = searchTargetX != nil ||
                (period != .day && rebasedTarget?.key != windowKey(start))
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                proxy.scrollTo(
                    initialScrollKey,
                    anchor: shouldCenter ? .center : .topLeading
                )
            }
        }
        if positionedScrollKey != initialScrollKey {
            let desiredOffset = searchTargetX.map {
                plannerCalendarTimelineSearchScrollOffset(
                    eventX: $0,
                    viewportWidth: viewportWidth,
                    resourceColumnWidth: resourceColumnWidth
                )
            } ?? (period != .day && rebasedTarget?.key != windowKey(start)
                ? initialScrollTargetX - viewportWidth / 2
                : initialScrollTargetX)
            let target = min(desiredOffset, maxOffset)
            guard abs(offset - target) < 2 else { return }
            positionedScrollKey = initialScrollKey
        }
        guard activeDrag == nil, !isSaving else { return }

        let dateOffset = max(0, offset + (period == .day ? hourLabelWidth / 2 : 0))
        let visibleColumn = min(axis.columnCount - 1, Int(dateOffset / axis.columnWidth))
        onVisibleDateChange(axis.date(atColumn: visibleColumn))

        let boundedOffset = min(max(0, offset), maxOffset)
        guard let anchor = axis.windowShiftAnchor(offset: boundedOffset, viewportWidth: viewportWidth) else {
            return
        }
        let nextWindow = period.timelineWindow(around: anchor)
        guard nextWindow.start != start else { return }
        rebasedTarget = (
            windowKey(nextWindow.start),
            max(0, axis.rebasedScrollOffset(boundedOffset, newStart: nextWindow.start)) / axis.columnWidth
        )
        onWindowShift(anchor)
    }

    private func timelineGridLines(height: CGFloat, periodBoundariesOnly: Bool = false) -> some View {
        let subdivisions = period == .day ? 4 : 1
        let tickCount = axis.columnCount * subdivisions
        let nowX = liveTimeX
        return Canvas { context, size in
            if periodBoundariesOnly {
                let boundaries = periodBoundaryPositions.filter { $0 > 0 }
                for x in [0.5] + boundaries + [size.width - 0.5] {
                    context.stroke(
                        verticalLine(x: x, height: size.height),
                        with: .color(PlannerPalette.calendarPeriodBoundary(for: colorScheme)),
                        lineWidth: 1
                    )
                }
            } else {
                for tick in 0...tickCount {
                    let isColumnBoundary = tick % subdivisions == 0
                    let x = CGFloat(tick) * axis.columnWidth / CGFloat(subdivisions)
                    context.stroke(
                        verticalLine(x: x, height: size.height),
                        with: .color(
                            PlannerPalette.outline(for: colorScheme)
                                .opacity(isColumnBoundary ? 1 : 0.45)
                        ),
                        lineWidth: 1
                    )
                }
            }
            if let nowX {
                context.stroke(
                    verticalLine(x: nowX, height: size.height),
                    with: .color(PlannerPalette.calendarNowIndicator),
                    lineWidth: 1
                )
            }
        }
        .frame(width: axis.contentWidth, height: height)
        .allowsHitTesting(false)
    }

    private func timelinePeriodBoundaryLines(height: CGFloat) -> some View {
        Canvas { context, size in
            for x in periodBoundaryPositions {
                context.stroke(
                    verticalLine(x: x, height: size.height),
                    with: .color(PlannerPalette.calendarPeriodBoundary(for: colorScheme)),
                    lineWidth: 1
                )
            }
        }
        .frame(width: axis.contentWidth, height: height)
        .allowsHitTesting(false)
    }

    private func verticalLine(x: CGFloat, height: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: x, y: 0))
        path.addLine(to: CGPoint(x: x, y: height))
        return path
    }

    private func currentTimeLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private var timelineScrollTarget: some View {
        let target = initialScrollKey
        return HStack(spacing: 0) {
            Color.clear.frame(width: initialScrollTargetX, height: 1)
            Color.clear
                .frame(width: 1, height: 1)
                .id(target)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var initialScrollTargetX: CGFloat {
        if let searchTargetX {
            return max(0, searchTargetX - resourceColumnWidth / 2)
        }
        if let rebasedTarget, rebasedTarget.key == windowKey(start) {
            return rebasedTarget.column * axis.columnWidth
        }
        let position = initialScrollPosition
        let x = (CGFloat(position.column) + position.fraction) * axis.columnWidth
        // Leave just enough room for the label centered on the opening tick.
        if period == .day {
            return max(0, x - hourLabelWidth / 2)
        }
        return x + axis.columnWidth / 2 - resourceColumnWidth / 2
    }

    private var searchTargetX: CGFloat? {
        guard period == .day,
              let highlightedSearchEventID,
              let event = events.first(where: { $0.id == highlightedSearchEventID }) else {
            return nil
        }
        return axis.nowPosition(for: event.start).map { $0 * axis.columnWidth }
    }

    private var timelineHeader: some View {
        HStack(spacing: 0) {
            ForEach(0..<axis.columnCount, id: \.self) { index in
                let date = axis.date(atColumn: index)
                Group {
                    if period == .day {
                        let anchorDay = Calendar.current.startOfDay(for: initialScrollDate)
                        dayTimelineHeaderColumn(date, hourIndex: index - Int(axis.columnOffset(to: anchorDay)))
                    } else {
                        VStack(spacing: 1) {
                            if period == .month && weekCalendar.component(.weekday, from: date) == 2 {
                                Text("W\(weekCalendar.component(.weekOfYear, from: date))")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.secondary)
                            }
                            Text(columnTitle(date))
                                .font(.system(size: period == .month ? 10 : 11, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                }
                .frame(width: axis.columnWidth, height: headerHeight)
            }
        }
        .frame(height: headerHeight)
        .background {
            timelineGridLines(height: headerHeight, periodBoundariesOnly: true)
        }
        .background(PlannerPalette.calendarTimelineHeaderBackground(for: colorScheme))
        .overlay(alignment: .topLeading) {
            if let nowX = liveTimeX, let liveTime {
                let labelX = min(
                    max(nowX - 18, 0),
                    max(0, axis.contentWidth - 36)
                )
                Text(currentTimeLabel(liveTime))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(width: 36, height: 16)
                    .background(
                        PlannerPalette.calendarNowIndicator,
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .offset(x: labelX, y: 0)
            }
        }
    }

    private func dayTimelineHeaderColumn(_ date: Date, hourIndex: Int) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(width: axis.columnWidth, height: headerHeight)

            Text(columnTitle(date))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: hourLabelWidth, height: 16)
                .offset(x: -hourLabelWidth / 2, y: 6)
                .accessibilityIdentifier("calendar.timeline.hour.\(hourIndex)")

            ForEach([15, 30, 45], id: \.self) { minute in
                Text(String(minute))
                    .font(.system(size: 10))
                    .foregroundStyle(Color.secondary)
                    .frame(width: 20, height: 12)
                    .offset(
                        x: axis.columnWidth * CGFloat(minute) / 60 - 10,
                        y: 8
                    )
                    .accessibilityIdentifier("calendar.timeline.minute.\(hourIndex).\(minute)")
            }

            ForEach([0, 15, 30, 45], id: \.self) { minute in
                Image(systemName: "arrowtriangle.down.fill")
                    .resizable()
                    .foregroundStyle(Color.secondary)
                    .accessibilityHidden(true)
                    .frame(width: 8, height: 5)
                    .offset(
                        x: axis.columnWidth * CGFloat(minute) / 60 - 4,
                        y: 24
                    )
            }
        }
        .frame(width: axis.columnWidth, height: headerHeight)
    }

    @ViewBuilder
    private func resourceLabel(for row: PlannerCalendarTimelineRow) -> some View {
        switch row.content {
        case let .group(groupKey, label):
            let isCollapsed = collapsedResourceGroups.contains(groupKey)
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isCollapsed {
                            collapsedResourceGroups.remove(groupKey)
                        } else {
                            collapsedResourceGroups.insert(groupKey)
                        }
                    }
                } label: {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 18, height: 18)
                        .background(
                            PlannerPalette.primary,
                            in: RoundedRectangle(cornerRadius: 2, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCollapsed ? "Expand resource group" : "Collapse resource group")
                .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")

                label
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .frame(width: resourceColumnWidth, height: groupHeaderHeight, alignment: .leading)
        case let .resource(resource, rowEvents):
            resourceLabelBadge(
                plannerCalendarResourceNameText(resource),
                fill: resourceLabelFill(for: resource)
            )
            .frame(
                width: resourceColumnWidth,
                height: rowHeight(for: rowEvents),
                alignment: .topLeading
            )
            .allowsHitTesting(false)
        case let .unassigned(rowEvents):
            resourceLabelBadge(
                Text("Unassigned"),
                fill: PlannerPalette.surface(for: colorScheme).opacity(0.78)
            )
            .frame(
                width: resourceColumnWidth,
                height: rowHeight(for: rowEvents),
                alignment: .topLeading
            )
            .allowsHitTesting(false)
        }
    }

    private func resourceLabelBadge(_ label: Text, fill: Color) -> some View {
        label
            .font(.caption)
            .foregroundStyle(Color.primary.opacity(0.6))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private func resourceLabelFill(for resource: PlannerCalendarResource) -> Color {
        if resource.checkAvailability == false {
            return PlannerPalette.calendarResourceAvailabilityUnchecked
        }
        if resource.allowEditing == false {
            return PlannerPalette.calendarResourceEditingDisallowed
        }
        return PlannerPalette.surface(for: colorScheme).opacity(0.78)
    }

    private func resourceGroupKey(for resource: PlannerCalendarResource) -> String? {
        resourceGroupSortKey(for: resource) ?? normalizedGroupKey(resource.groupKey)
    }

    private func resourceGroupSortKey(for resource: PlannerCalendarResource) -> String? {
        normalizedGroupKey(resource.groupSortKey)
    }

    private func normalizedGroupKey(_ value: String?) -> String? {
        guard let normalized = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !normalized.isEmpty else {
            return nil
        }
        return normalized
    }

    private func capitalizedFirstCharacter(_ value: String) -> String {
        guard let firstCharacter = value.first else { return value }
        return String(firstCharacter).uppercased() + String(value.dropFirst())
    }

    @ViewBuilder
    private func timelineRow(for row: PlannerCalendarTimelineRow) -> some View {
        switch row.content {
        case .group:
            ZStack(alignment: .topLeading) {
                Rectangle().fill(PlannerPalette.background(for: colorScheme))
                timelineGridLines(height: groupHeaderHeight)
                Rectangle().fill(PlannerPalette.calendarGroupHeaderBackground(for: colorScheme))
                timelinePeriodBoundaryLines(height: groupHeaderHeight)
            }
            .frame(height: groupHeaderHeight)
            .overlay(alignment: .bottom) {
                PlannerPalette.outline(for: colorScheme).opacity(0.5).frame(height: 1)
            }
        case let .resource(resource, rowEvents):
            let operatorBookings = period == .day && resource.category == 1
                ? events.filter { $0.bookedOperatorID == resource.id && ($0.eventType ?? -1) != 0 }
                : []
            timelineLane(
                rowEvents: rowEvents,
                operatorBookings: operatorBookings,
                resource: resource,
                rowID: row.id
            )
        case let .unassigned(rowEvents):
            timelineLane(
                rowEvents: rowEvents,
                operatorBookings: [],
                resource: nil,
                rowID: row.id
            )
        }
    }

    private func timelineLane(
        rowEvents: [PlannerCalendarEvent],
        operatorBookings: [PlannerCalendarEvent],
        resource: PlannerCalendarResource?,
        rowID: String
    ) -> some View {
        let blocks = timelineBlocks(for: rowEvents)
        let extensionPlacements = extensionBandPlacements(
            for: blocks,
            resource: resource,
            rowID: rowID
        )
        let height = rowHeight(for: rowEvents)
        let isDraggingFromRow = activeDrag?.rowID == rowID
        return ZStack(alignment: .topLeading) {
            if period == .day {
                PlannerPalette.background(for: colorScheme)
                    .frame(width: axis.contentWidth, height: height)
                timelineGridLines(height: height)
            } else {
                HStack(spacing: 0) {
                    ForEach(0..<axis.columnCount, id: \.self) { index in
                        let weekend = [1, 7].contains(
                            Calendar.current.component(.weekday, from: axis.date(atColumn: index))
                        )
                        Rectangle()
                            .fill(
                                weekend
                                    ? PlannerPalette.surface(for: colorScheme).opacity(0.7)
                                    : PlannerPalette.background(for: colorScheme)
                            )
                            .frame(width: axis.columnWidth, height: height)
                            .overlay(alignment: .leading) {
                                PlannerPalette.outline(for: colorScheme)
                                    .opacity(0.45)
                                    .frame(width: 1)
                            }
                    }
                }
            }
            timelinePeriodBoundaryLines(height: height)
            if let highlightedSearchEventID,
               let highlightedEvent = events.first(where: { $0.id == highlightedSearchEventID }),
               let bounds = axis.eventBounds(for: highlightedEvent) {
                Rectangle()
                    .fill(Color(red: 0x37 / 255, green: 0x88 / 255, blue: 0xD8 / 255).opacity(0.3))
                    .frame(width: bounds.width, height: height)
                    .offset(x: bounds.x)
            }
            ForEach(extensionPlacements) { placement in
                extensionBandView(placement.band, event: placement.event)
                    .frame(width: placement.width, height: placement.height)
                    .offset(x: placement.x, y: placement.y)
            }
            ForEach(blocks.indices, id: \.self) { blockIndex in
                let block = blocks[blockIndex]
                let dragState = dragState(for: block, resource: resource, rowID: rowID)
                let dragRange = dragState.flatMap { range(for: block.event, drag: $0) }
                let draggedBounds = dragRange.flatMap { axis.eventBounds(start: $0.start, end: $0.end) }
                if let dragRange {
                    if let draggedBounds {
                        positionedEventBlock(
                            block,
                            x: draggedBounds.x,
                            width: draggedBounds.width,
                            isDragging: true,
                            start: dragRange.start,
                            end: dragRange.end,
                            translationY: dragState?.mode == .move ? dragState?.translationY ?? 0 : 0,
                            resource: resource,
                            rowID: rowID
                        )
                    } else {
                        EmptyView()
                    }
                } else {
                    positionedEventBlock(
                        block,
                        x: block.x,
                        width: block.width,
                        isDragging: false,
                        start: block.event.start,
                        end: block.event.end,
                        translationY: 0,
                        resource: resource,
                        rowID: rowID
                    )
                }
            }
            ForEach(blocks.indices, id: \.self) { blockIndex in
                let block = blocks[blockIndex]
                if let dragState = dragState(for: block, resource: resource, rowID: rowID),
                   let message = dragState.validationMessage {
                    Text(LocalizedStringKey(message))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 8))
                        .offset(x: block.x, y: max(0, block.y - 32))
                        .zIndex(2)
                }
            }
            ForEach(operatorBookings) { booking in
                if let frame = axis.operatorBarFrame(for: booking, blocks: blocks, rowHeight: height) {
                    Button {
                        onEventSelected(booking)
                    } label: {
                        Capsule()
                            .fill(PlannerPalette.calendarOperatorBar)
                            .frame(width: frame.width, height: frame.height)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Operator booking")
                    .offset(x: frame.minX, y: frame.minY)
                }
            }
        }
        .frame(width: axis.contentWidth, height: height, alignment: .topLeading)
        .overlay(alignment: .bottom) {
            PlannerPalette.outline(for: colorScheme).frame(height: 1)
        }
        .overlay(alignment: .topLeading) {
            if let nowX = liveTimeX {
                Canvas { context, size in
                    var line = Path()
                    line.move(to: CGPoint(x: nowX, y: 0))
                    line.addLine(to: CGPoint(x: nowX, y: size.height))
                    context.stroke(
                        line,
                        with: .color(PlannerPalette.calendarNowIndicator),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)
            }
        }
        .zIndex(isDraggingFromRow ? 2 : 0)
    }

    private func positionedEventBlock(
        _ block: PlannerCalendarTimelineBlock,
        x: CGFloat,
        width: CGFloat,
        isDragging: Bool,
        start: Date,
        end: Date,
        translationY: CGFloat,
        resource: PlannerCalendarResource?,
        rowID: String
    ) -> some View {
        Button {
            onEventSelected(block.event)
        } label: {
            timelineEventBlock(block, width: width, start: start, end: end)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(
            block.event.bookingNumber.map { "calendar.event.booking.\($0)" }
                ?? "calendar.event.\(block.event.id)"
        )
        .accessibilityValue(
            block.event.id == selectedEventID ? "Selected"
                : block.event.id == highlightedSearchEventID ? "Search result" : ""
        )
        .overlay(alignment: .leading) {
            if !isDragging {
                RoundedRectangle(cornerRadius: 2)
                    .fill(PlannerPalette.outline(for: colorScheme))
                    .frame(width: 4)
                    .padding(.vertical, 4)
            }
        }
        .overlay(alignment: .trailing) {
            if !isDragging {
                RoundedRectangle(cornerRadius: 2)
                    .fill(PlannerPalette.outline(for: colorScheme))
                    .frame(width: 4)
                    .padding(.vertical, 4)
            }
        }
        .offset(x: x, y: block.y + translationY)
        .zIndex(isDragging ? 1 : 0)
        .simultaneousGesture(eventDragGesture(for: block, resource: resource, rowID: rowID))
    }

    private func eventDragGesture(
        for block: PlannerCalendarTimelineBlock,
        resource: PlannerCalendarResource?,
        rowID: String
    ) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
            .onChanged { value in
                guard !isSaving else { return }
                guard case let .second(true, drag?) = value else { return }
                let existingState = dragState(for: block, resource: resource, rowID: rowID)
                let mode = existingState?.mode ?? dragMode(
                    startX: drag.startLocation.x,
                    width: block.width
                )
                let target = mode == .move
                    ? dropTarget(
                        for: block,
                        sourceResource: resource,
                        sourceRowID: rowID,
                        startY: drag.startLocation.y,
                        translationY: drag.translation.height
                    )
                    : PlannerCalendarTimelineDropTarget(
                        resource: resource,
                        validationMessage: nil
                    )
                activeDrag = PlannerCalendarTimelineDragState(
                    eventID: block.event.id,
                    sourceResourceID: resource?.id,
                    rowID: rowID,
                    mode: mode,
                    translationX: drag.translation.width,
                    translationY: mode == .move ? drag.translation.height : 0,
                    targetResourceID: target.resource?.id,
                    validationMessage: target.validationMessage
                )
            }
            .onEnded { value in
                guard !isSaving else { return }
                guard case let .second(true, drag?) = value else {
                    activeDrag = nil
                    return
                }
                let state = dragState(for: block, resource: resource, rowID: rowID)
                let mode = state?.mode ?? dragMode(startX: drag.startLocation.x, width: block.width)
                guard let range = plannerCalendarTimelineChangedRange(
                    period: period,
                    start: block.event.start,
                    end: block.event.end,
                    mode: mode,
                    deltaX: drag.translation.width,
                    columnWidth: axis.columnWidth
                ) else {
                    activeDrag = nil
                    return
                }
                let target = mode == .move
                    ? dropTarget(
                        for: block,
                        sourceResource: resource,
                        sourceRowID: rowID,
                        startY: drag.startLocation.y,
                        translationY: drag.translation.height
                    )
                    : PlannerCalendarTimelineDropTarget(
                        resource: resource,
                        validationMessage: nil
                    )
                guard target.validationMessage == nil else {
                    activeDrag = nil
                    return
                }
                let targetResourceID = target.resource?.id
                let resourceChanged = targetResourceID != nil && targetResourceID != resource?.id
                guard range.start != block.event.start ||
                        range.end != block.event.end ||
                        resourceChanged else {
                    activeDrag = nil
                    return
                }
                activeDrag = PlannerCalendarTimelineDragState(
                    eventID: block.event.id,
                    sourceResourceID: resource?.id,
                    rowID: rowID,
                    mode: mode,
                    translationX: drag.translation.width,
                    translationY: mode == .move ? drag.translation.height : 0,
                    targetResourceID: targetResourceID,
                    validationMessage: nil
                )
                let newResourceID = resourceChanged
                    ? (state?.targetResourceID ?? targetResourceID)
                    : (block.event.resourceID ?? resource?.id)
                let newResources = resourceChanged ? newResourceID.map {
                    plannerCalendarMovedResources(
                        resources: block.event.assignedResources,
                        resourceID: block.event.resourceID,
                        sourceResourceID: resource?.id,
                        targetResourceID: $0
                    )
                } : nil
                Task {
                    await onEventTimeChange(
                        block.event,
                        range.start,
                        range.end,
                        newResourceID,
                        newResources
                    )
                    activeDrag = nil
                }
            }
    }

    private func dropTarget(
        for block: PlannerCalendarTimelineBlock,
        sourceResource: PlannerCalendarResource?,
        sourceRowID: String,
        startY: CGFloat,
        translationY: CGFloat
    ) -> PlannerCalendarTimelineDropTarget {
        guard let sourceFrame = rowFrames.first(where: { $0.rowID == sourceRowID }) else {
            return PlannerCalendarTimelineDropTarget(
                resource: nil,
                validationMessage: "Drop the event on a resource row."
            )
        }
        let timelineY = sourceFrame.minY + block.y + startY + translationY
        guard let targetFrame = rowFrames.first(where: {
            timelineY >= $0.minY && timelineY < $0.maxY
        }) else {
            return PlannerCalendarTimelineDropTarget(
                resource: nil,
                validationMessage: "Drop the event on a resource row."
            )
        }
        guard let targetResource = targetFrame.resource else {
            return PlannerCalendarTimelineDropTarget(
                resource: nil,
                validationMessage: targetFrame.rowID == sourceRowID
                    ? nil
                    : "Drop the event on a resource row."
            )
        }
        if targetResource.id == sourceResource?.id {
            return PlannerCalendarTimelineDropTarget(
                resource: targetResource,
                validationMessage: nil
            )
        }
        let sourceCategory = sourceResource?.category ?? block.event.resourceCategory
        guard plannerCalendarCanMoveEvent(
            eventType: block.event.eventType,
            sourceCategory: sourceCategory,
            targetCategory: targetResource.category
        ) else {
            let message = block.event.eventType == 5 && targetResource.category != 2
                ? "Equipment to non-equipment resource not allowed."
                : "Calendar items can only be moved to resources of the same type."
            return PlannerCalendarTimelineDropTarget(
                resource: targetResource,
                validationMessage: message
            )
        }
        return PlannerCalendarTimelineDropTarget(
            resource: targetResource,
            validationMessage: nil
        )
    }

    private func dragState(
        for block: PlannerCalendarTimelineBlock,
        resource: PlannerCalendarResource?,
        rowID: String
    ) -> PlannerCalendarTimelineDragState? {
        guard let activeDrag,
              activeDrag.eventID == block.event.id,
              activeDrag.sourceResourceID == resource?.id,
              activeDrag.rowID == rowID else {
            return nil
        }
        return activeDrag
    }

    private func dragMode(startX: CGFloat, width: CGFloat) -> PlannerCalendarTimelineDragMode {
        let edgeWidth = min(20, width / 3)
        if startX <= edgeWidth {
            return .resizeStart
        }
        if startX >= width - edgeWidth {
            return .resizeEnd
        }
        return .move
    }

    private func range(
        for event: PlannerCalendarEvent,
        drag: PlannerCalendarTimelineDragState
    ) -> (start: Date, end: Date)? {
        return plannerCalendarTimelineChangedRange(
            period: period,
            start: event.start,
            end: event.end,
            mode: drag.mode,
            deltaX: drag.translationX,
            columnWidth: axis.columnWidth
        )
    }

    private func extensionBands(
        for event: PlannerCalendarEvent,
        start: Date,
        end: Date
    ) -> [PlannerCalendarTimelineExtensionBand] {
        guard period == .day, [1, 5].contains(event.eventType ?? -1) else { return [] }
        let lead = TimeInterval(max(0, event.leadTimeMinutes)) * 60
        let bumper = TimeInterval(max(0, event.bumperTimeMinutes)) * 60
        let cleanup = TimeInterval(max(0, event.cleanupTimeMinutes)) * 60
        var bands: [PlannerCalendarTimelineExtensionBand] = []
        if lead > 0 {
            bands.append(
                PlannerCalendarTimelineExtensionBand(
                    kind: .lead,
                    start: start.addingTimeInterval(-lead),
                    end: start
                )
            )
        }
        if bumper > 0 {
            bands.append(
                PlannerCalendarTimelineExtensionBand(
                    kind: .bumper,
                    start: end,
                    end: end.addingTimeInterval(bumper)
                )
            )
        }
        if cleanup > 0 {
            bands.append(
                PlannerCalendarTimelineExtensionBand(
                    kind: .cleanup,
                    start: end.addingTimeInterval(bumper),
                    end: end.addingTimeInterval(bumper + cleanup)
                )
            )
        }
        return bands
    }

    private func extensionBandPlacements(
        for blocks: [PlannerCalendarTimelineBlock],
        resource: PlannerCalendarResource?,
        rowID: String
    ) -> [PlannerCalendarTimelineExtensionPlacement] {
        var placements: [PlannerCalendarTimelineExtensionPlacement] = []
        for block in blocks {
            let drag = dragState(for: block, resource: resource, rowID: rowID)
            let eventRange: (start: Date, end: Date)?
            if let drag {
                eventRange = range(for: block.event, drag: drag)
            } else {
                eventRange = nil
            }
            let verticalDelta: CGFloat
            if let drag, drag.mode == .move {
                verticalDelta = drag.translationY
            } else {
                verticalDelta = 0
            }
            let bands = extensionBands(
                for: block.event,
                start: eventRange?.start ?? block.event.start,
                end: eventRange?.end ?? block.event.end
            )
            for band in bands {
                guard let bounds = axis.eventBounds(start: band.start, end: band.end) else {
                    continue
                }
                placements.append(
                    PlannerCalendarTimelineExtensionPlacement(
                        id: "\(block.id)-\(band.id)",
                        band: band,
                        event: block.event,
                        x: bounds.x,
                        y: block.y + verticalDelta,
                        width: bounds.width,
                        height: block.height
                    )
                )
            }
        }
        return placements
    }

    private func extensionBandView(
        _ band: PlannerCalendarTimelineExtensionBand,
        event: PlannerCalendarEvent
    ) -> some View {
        let fill = event.calendarAppearance(today: Date())
            .map { PlannerPalette.calendarEventColors(for: $0).fill }
            ?? PlannerPalette.cardFill(for: colorScheme)
        return ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(fill.opacity(0.35))
            if band.kind == .cleanup {
                Canvas { context, size in
                    var x = -size.height
                    while x < size.width {
                        var stripe = Path()
                        stripe.move(to: CGPoint(x: x, y: 0))
                        stripe.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        context.stroke(
                            stripe,
                            with: .color(.white.opacity(0.35)),
                            lineWidth: 1
                        )
                        x += 8
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .allowsHitTesting(false)
    }

    private func timelineEventBlock(
        _ block: PlannerCalendarTimelineBlock,
        width: CGFloat,
        start: Date,
        end: Date
    ) -> some View {
        let appearance = block.event.calendarAppearance(today: Date())
        let colors = appearance.map(PlannerPalette.calendarEventColors(for:))
            ?? PlannerCalendarEventColors(
                fill: PlannerPalette.cardFill(for: colorScheme),
                border: PlannerPalette.outline(for: colorScheme),
                content: .primary
            )
        let isSearchHighlighted = block.event.id == highlightedSearchEventID
        let isSelected = block.event.id == selectedEventID
        let fill = isSearchHighlighted
            ? Color(red: 0xFF / 255, green: 0xEB / 255, blue: 0x3B / 255)
            : colors.fill
        let border = isSearchHighlighted ? Color.red : isSelected ? Color.accentColor : colors.border
        let content = isSearchHighlighted ? Color.black : colors.content
        let summary = timelineSummaryText(for: block.event, start: start, end: end)

        return Group {
            if block.height <= 20 {
                summary
                    .font(.system(size: period == .month ? 8 : 9, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(content)
                    .strikethrough(!block.event.enabled, color: colors.border)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    if block.event.timelineTitle != nil {
                        plannerCalendarLocalizedDetailsTitle(block.event)
                            .font(.system(size: period == .month ? 9 : 10, weight: .semibold))
                            .lineLimit(1)
                            .foregroundStyle(content)
                            .strikethrough(!block.event.enabled, color: colors.border)
                    }
                    summary
                        .font(.system(size: 9))
                        .lineLimit(1)
                        .foregroundStyle(content)
                        .strikethrough(!block.event.enabled, color: colors.border)
                    if let description = block.event.descriptionText, !description.isEmpty {
                        Text(description)
                            .font(.system(size: 8))
                            .lineLimit(1)
                            .foregroundStyle(content)
                    }
                }
            }
        }
        .padding(4)
        .frame(width: width, height: block.height, alignment: .leading)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(border, lineWidth: isSearchHighlighted || isSelected ? 2 : 1)
        }
        .opacity(block.event.enabled ? 1 : 0.5)
    }

    private func timelineSummaryText(
        for event: PlannerCalendarEvent,
        start: Date,
        end: Date
    ) -> Text {
        let timeRange = Text(verbatim: timeRangeText(start: start, end: end)).bold()
        if event.eventType == 3 {
            var summary = timeRange
            if let resourceName = event.resourceName {
                summary = summary + Text(verbatim: " \(resourceName)")
            } else {
                summary = summary + Text(verbatim: " ") + Text("Calendar item")
            }
            if let status = employeeTimelineStatus(for: event) {
                summary = summary + Text(verbatim: " · ") + Text(status)
            }
            return summary
        }
        if event.eventType == 2, event.plainInstructions == nil {
            return timeRange + Text(verbatim: " ") + Text("Calendar item")
        }

        guard let detail = event.timelineDetail else { return timeRange }
        return timeRange + Text(verbatim: " \(detail)")
    }

    private func timeRangeText(start: Date, end: Date) -> String {
        "\(timeText(start)) - \(timeText(end))"
    }

    private func employeeTimelineStatus(for event: PlannerCalendarEvent) -> LocalizedStringKey? {
        if let birthday = event.resourceBirthday,
           plannerCalendarDatesShareMonthAndDay(birthday, event.start) {
            return "Birthday"
        }
        switch event.worktype {
        case 0: return nil
        case 1: return "Vacation"
        case 2: return "Ill"
        default: return "Other"
        }
    }

    private func timelineBlocks(for rowEvents: [PlannerCalendarEvent]) -> [PlannerCalendarTimelineBlock] {
        var trackEnds: [Date] = []
        var trackHeights: [CGFloat] = []
        var placements: [(event: PlannerCalendarEvent, x: CGFloat, width: CGFloat, track: Int, height: CGFloat)] = []
        var seenEventIDs = Set<Int>()
        for event in rowEvents.sorted(by: { $0.start < $1.start }) {
            guard seenEventIDs.insert(event.id).inserted else { continue }
            guard let bounds = axis.eventBounds(for: event) else { continue }
            let height = eventHeight(for: event)
            let track = trackEnds.firstIndex(where: { $0 <= event.start }) ?? trackEnds.count
            if track == trackEnds.count {
                trackEnds.append(event.end)
                trackHeights.append(height)
            } else {
                trackEnds[track] = event.end
                trackHeights[track] = max(trackHeights[track], height)
            }
            placements.append((event, bounds.x, bounds.width, track, height))
        }
        var trackOffsets: [CGFloat] = []
        var nextOffset = rowVerticalPadding
        for height in trackHeights {
            trackOffsets.append(nextOffset)
            nextOffset += height + trackGap
        }
        let contentBottom = nextOffset - trackGap
        let rowCenterOffset = (rowHeight(contentBottom: contentBottom) - contentBottom - rowVerticalPadding) / 2
        return placements.map { placement in
            PlannerCalendarTimelineBlock(
                event: placement.event,
                x: placement.x,
                y: rowCenterOffset + trackOffsets[placement.track]
                    + (trackHeights[placement.track] - placement.height) / 2,
                width: placement.width,
                height: placement.height
            )
        }
    }

    private func rowHeight(for rowEvents: [PlannerCalendarEvent]) -> CGFloat {
        let blocks = timelineBlocks(for: rowEvents)
        let contentBottom = blocks.map { $0.y + $0.height }.max() ?? 0
        return rowHeight(contentBottom: contentBottom)
    }

    private func rowHeight(contentBottom: CGFloat) -> CGFloat {
        max(plannerCalendarEventHeight(for: nil) + 2 * rowVerticalPadding, contentBottom + rowVerticalPadding)
    }

    private func eventHeight(for event: PlannerCalendarEvent) -> CGFloat {
        plannerCalendarEventHeight(for: event.eventType)
    }

    private func columnTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        switch period {
        case .day:
            formatter.dateFormat = "HH"
        case .week:
            formatter.setLocalizedDateFormatFromTemplate("EEE d")
        case .month:
            formatter.dateFormat = "d"
        }
        return formatter.string(from: date)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
