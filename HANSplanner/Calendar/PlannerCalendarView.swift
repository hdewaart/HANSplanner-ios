import SwiftUI
import UIKit

enum PlannerCalendarPeriod: String, CaseIterable, Identifiable {
    case day
    case week
    case month

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    func range(containing date: Date) -> PlannerCalendarDateRange {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let day = calendar.startOfDay(for: date)

        switch self {
        case .day:
            return PlannerCalendarDateRange(
                start: day,
                end: calendar.date(byAdding: .day, value: 1, to: day)!
            )
        case .week:
            let weekday = calendar.component(.weekday, from: day)
            let daysSinceMonday = (weekday + 5) % 7
            let start = calendar.date(byAdding: .day, value: -daysSinceMonday, to: day)!
            return PlannerCalendarDateRange(
                start: start,
                end: calendar.date(byAdding: .day, value: 7, to: start)!
            )
        case .month:
            let components = calendar.dateComponents([.year, .month], from: day)
            let start = calendar.date(from: components)!
            return PlannerCalendarDateRange(
                start: start,
                end: calendar.date(byAdding: .month, value: 1, to: start)!
            )
        }
    }

    func timelineWindow(around date: Date) -> PlannerCalendarDateRange {
        PlannerCalendarDateRange(
            start: range(containing: advance(date, by: -1)).start,
            end: range(containing: advance(date, by: 1)).end
        )
    }

    func advance(_ date: Date, by amount: Int) -> Date {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let component: Calendar.Component
        let step: Int
        switch self {
        case .day:
            component = .day
            step = amount
        case .week:
            component = .day
            step = amount * 7
        case .month:
            let components = calendar.dateComponents([.year, .month], from: date)
            let monthStart = calendar.date(from: components)!
            return calendar.date(byAdding: .month, value: amount, to: monthStart) ?? monthStart
        }
        return calendar.date(byAdding: component, value: step, to: date) ?? date
    }
}

struct PlannerCalendarDateRange: Equatable {
    let start: Date
    let end: Date
}

private enum PlannerCalendarEditor: String, Identifiable {
    case agenda
    case employee
    case createEvent
    case filters
    case deadlines

    var id: String { rawValue }
}

private enum PlannerCalendarCreateEventType: String, CaseIterable, Identifiable {
    case roomBooking
    case equipment
    case employee
    case agenda

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .roomBooking: return "Room booking"
        case .equipment: return "Equipment event"
        case .employee: return "Employee event"
        case .agenda: return "Agenda event"
        }
    }
}

private struct PlannerCalendarZoomResetIcon: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 21, y: 3))
            path.addLine(to: CGPoint(x: 13, y: 11))
            path.move(to: CGPoint(x: 13, y: 5))
            path.addLine(to: CGPoint(x: 13, y: 11))
            path.addLine(to: CGPoint(x: 19, y: 11))
            path.move(to: CGPoint(x: 3, y: 21))
            path.addLine(to: CGPoint(x: 11, y: 13))
            path.move(to: CGPoint(x: 11, y: 19))
            path.addLine(to: CGPoint(x: 11, y: 13))
            path.addLine(to: CGPoint(x: 5, y: 13))
        }
        .stroke(
            Color.primary,
            style: StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter)
        )
        .frame(width: 24, height: 24)
    }
}

private struct PlannerCalendarAddIcon: View {
    let color: Color

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 12, y: 5))
            path.addLine(to: CGPoint(x: 12, y: 19))
            path.move(to: CGPoint(x: 5, y: 12))
            path.addLine(to: CGPoint(x: 19, y: 12))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        .frame(width: 24, height: 24)
    }
}

func plannerCalendarBookingNumberSearch(_ query: String) -> Int? {
    let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty,
          value.allSatisfy(\.isNumber),
          let number = Int(value),
          number > 0 else {
        return nil
    }
    return number
}

func plannerCalendarFindBookingEvent(
    _ events: [PlannerCalendarEvent],
    bookingNumber: Int
) -> PlannerCalendarEvent? {
    events.first {
        $0.bookingNumber.flatMap(Int.init) == bookingNumber
            && ($0.eventType == nil || $0.eventType == 1 || $0.eventType == 5)
    }
}

func plannerCalendarSearchDate(_ query: String, locale: Locale) -> Date? {
    let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedQuery.isEmpty else { return nil }

    let formatters: [DateFormatter] = {
        let appDateFormatter = DateFormatter()
        appDateFormatter.locale = locale
        appDateFormatter.calendar = Calendar.current
        appDateFormatter.setLocalizedDateFormatFromTemplate("ddMMyyyy")

        let isoDateFormatter = DateFormatter()
        isoDateFormatter.locale = Locale(identifier: "en_US_POSIX")
        isoDateFormatter.calendar = Calendar(identifier: .gregorian)
        isoDateFormatter.timeZone = Calendar.current.timeZone
        isoDateFormatter.dateFormat = "yyyy-MM-dd"
        isoDateFormatter.isLenient = false

        let localizedDateFormatters = [DateFormatter.Style.medium, .long, .full].map { style in
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = Calendar.current
            formatter.dateStyle = style
            formatter.timeStyle = .none
            return formatter
        }
        return [appDateFormatter, isoDateFormatter] + localizedDateFormatters
    }()

    for formatter in formatters {
        guard let date = formatter.date(from: normalizedQuery) else { continue }
        guard formatter.string(from: date).localizedCaseInsensitiveCompare(normalizedQuery) == .orderedSame else {
            continue
        }
        return Calendar.current.startOfDay(for: date)
    }
    return nil
}

func plannerCalendarEventMatchesSearch(
    _ event: PlannerCalendarEvent,
    query: String,
    locale: Locale
) -> Bool {
    let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedQuery.isEmpty else { return true }
    if let queryDate = plannerCalendarSearchDate(normalizedQuery, locale: locale) {
        return Calendar.current.isDate(event.start, inSameDayAs: queryDate)
    }

    let searchableValues = [
        event.bookingNumber,
        event.projectNumber,
        event.product,
        event.title,
        event.accountName
    ].compactMap { $0 }

    let dateComponents = Calendar.current.dateComponents([.year, .month, .day], from: event.start)
    let isoDate = dateComponents.year.flatMap { year in
        dateComponents.month.flatMap { month in
            dateComponents.day.map { day in
                String(format: "%04d-%02d-%02d", year, month, day)
            }
        }
    }
    let displayDate = PlannerDateFormatting.displayDate(event.start, locale: locale)

    return searchableValues.contains {
        $0.localizedCaseInsensitiveContains(normalizedQuery)
    } || displayDate.localizedCaseInsensitiveContains(normalizedQuery)
        || (isoDate?.localizedCaseInsensitiveContains(normalizedQuery) ?? false)
}

func plannerCalendarSearchEvents(
    _ events: [PlannerCalendarEvent],
    query: String,
    locale: Locale
) -> [PlannerCalendarEvent] {
    let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalizedQuery.isEmpty else { return [] }

    var seen = Set<Int>()
    let matches = events
        .filter { seen.insert($0.id).inserted }
        .filter { plannerCalendarEventMatchesSearch($0, query: normalizedQuery, locale: locale) }
        .sorted { $0.start < $1.start }

    guard let number = Int(normalizedQuery), number > 0 else { return matches }
    let bookingTypes: Set<Int> = [1, 5]
    let bookingMatches = matches.filter {
        Int($0.bookingNumber ?? "") == number && $0.eventType.map(bookingTypes.contains) == true
    }
    if !bookingMatches.isEmpty { return bookingMatches }

    let projectMatches = matches.filter {
        Int($0.projectNumber ?? "") == number && $0.eventType.map(bookingTypes.contains) == true
    }
    return projectMatches.isEmpty ? matches : projectMatches
}

struct PlannerCalendarSearchResults {
    let matches: [PlannerCalendarEvent]
    private(set) var index: Int?

    init(matches: [PlannerCalendarEvent] = [], referenceDate: Date = Date()) {
        self.matches = matches
        index = matches.indices.min {
            abs(matches[$0].start.timeIntervalSince(referenceDate)) <
                abs(matches[$1].start.timeIntervalSince(referenceDate))
        }
    }

    var current: PlannerCalendarEvent? { index.map { matches[$0] } }
    var canAdvance: Bool { matches.count > 1 }

    mutating func advance() {
        guard canAdvance, let index else { return }
        self.index = (index + 1) % matches.count
    }
}

struct PlannerCalendarView: View {
    let session: PlannerSession
    let defaultPeriod: PlannerCalendarPeriod
    let defaultStartMinutes: Int
    let calendarWorkdayStartMinutes: Int?
    let calendarWorkdayEndMinutes: Int?
    let hiddenResourceIDs: Set<Int>
    let showDeletedEvents: Bool
    let onSelectTab: (String) -> Void
    let isVisible: Bool

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var isCalendarSearchFocused: Bool
    @State private var selectedDate = Date()
    @State private var timelineWindowAnchor: Date?
    @State private var visibleTimelineDate: Date?
    @State private var calendarLoadID: UUID?
    @State private var period: PlannerCalendarPeriod = .week
    @State private var zoomScale = plannerCalendarDefaultZoomScale
    @State private var isCalendarSearchVisible = false
    @State private var calendarSearchQuery = ""
    @State private var searchResults = PlannerCalendarSearchResults()
    @State private var calendarFilters = PlannerCalendarFilters()
    @State private var projectDeadlinesPage = PlannerProjectDeadlinesPage.empty
    @State private var projectDeadlinesError: String?
    @State private var isLoadingProjectDeadlines = false
    @State private var projectDeadlineLoadID = UUID()
    private var searchedCalendarEvent: PlannerCalendarEvent? { searchResults.current }
    @State private var selectedEventID: Int?
    private var selectedEvent: PlannerCalendarEvent? {
        guard let selectedEventID else { return nil }
        return events.first { $0.id == selectedEventID }
            ?? searchResults.matches.first { $0.id == selectedEventID }
    }
    @State private var calendarSearchError: String?
    @State private var events: [PlannerCalendarEvent] = []
    @State private var resources: [PlannerCalendarResource] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var resourceError: String?
    @State private var calendarMutationError: String?
    @State private var isSavingCalendarEvent = false
    @State private var activeCalendarEditor: PlannerCalendarEditor?
    @State private var agendaEventToEdit: PlannerCalendarEvent?
    @State private var employeeEventToEdit: PlannerCalendarEvent?
    @State private var createEventType: PlannerCalendarCreateEventType = .roomBooking
    @State private var pendingAgendaConflict: String?
    @State private var pendingEmployeeConflict: String?
    @State private var pendingBookingConflict: String?
    @State private var isPresentingScheduleEditor = false
    @State private var pendingScheduleConflict: String?
    @State private var eventToDelete: PlannerCalendarEvent?
    @State private var isDeletingCalendarEvent = false
    @State private var lastForegroundRefreshAt: Date?
    @State private var navigationPath = NavigationPath()

    private let api = PlannerAPI()

    init(
        session: PlannerSession,
        defaultPeriod: PlannerCalendarPeriod = .day,
        defaultStartMinutes: Int = 8 * 60,
        calendarWorkdayStartMinutes: Int? = nil,
        calendarWorkdayEndMinutes: Int? = nil,
        hiddenResourceIDs: Set<Int> = [],
        showDeletedEvents: Bool = false,
        onSelectTab: @escaping (String) -> Void,
        isVisible: Bool = true
    ) {
        self.session = session
        self.defaultPeriod = defaultPeriod
        self.defaultStartMinutes = defaultStartMinutes
        self.calendarWorkdayStartMinutes = calendarWorkdayStartMinutes
        self.calendarWorkdayEndMinutes = calendarWorkdayEndMinutes
        self.hiddenResourceIDs = hiddenResourceIDs
        self.showDeletedEvents = showDeletedEvents
        self.onSelectTab = onSelectTab
        self.isVisible = isVisible
        _period = State(initialValue: defaultPeriod)
    }

    private var selectedCompanyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var selectedCompany: PlannerCompany? {
        session.companies.first { $0.id == selectedCompanyID }
    }

    private var currentUserName: String {
        session.user?.name ?? "HANSplanner"
    }

    private var projectDeadlineIndicatorColor: Color {
        if projectDeadlinesPage.data.contains(where: { $0.deadlineStatus == "overdue" }) {
            return .red
        }
        return projectDeadlinesPage.data.isEmpty ? .secondary : .orange
    }

    private var selectedRange: PlannerCalendarDateRange {
        period.range(containing: visibleTimelineDate ?? selectedDate)
    }

    private var timelineWindow: PlannerCalendarDateRange {
        period.timelineWindow(around: timelineWindowAnchor ?? selectedDate)
    }

    private var loadKey: String {
        "\(selectedCompanyID ?? -1)-\(period.rawValue)-\(timelineWindow.start.timeIntervalSince1970)-deleted:\(showDeletedEvents)"
    }

    private var visibleResources: [PlannerCalendarResource] {
        resources.filter { !hiddenResourceIDs.contains($0.id) }
    }

    private var resourceVisibleEvents: [PlannerCalendarEvent] {
        let hiddenNames = Set(
            resources
                .filter { hiddenResourceIDs.contains($0.id) }
                .map(\.name)
        )
        let searchableEvents = (events + searchResults.matches)
            .reduce(into: [Int: PlannerCalendarEvent]()) { result, event in
                result[event.id] = event
            }
            .values
        return searchableEvents.filter { event in
            let assignedIDs = event.assignedResourceIDs
            if !assignedIDs.isEmpty && assignedIDs.isSubset(of: hiddenResourceIDs) {
                return false
            }
            if assignedIDs.isEmpty,
               let resourceName = event.resourceName,
               hiddenNames.contains(resourceName) {
                return false
            }
            return true
        }
    }

    private var visibleEvents: [PlannerCalendarEvent] {
        var filteredEvents = resourceVisibleEvents.filter { event in
            calendarFilters.matches(event) && plannerCalendarEventMatchesSearch(
                event,
                query: calendarSearchQuery,
                locale: locale
            )
        }
        if let searchedCalendarEvent,
           !calendarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           calendarFilters.matches(searchedCalendarEvent),
           !filteredEvents.contains(where: { $0.id == searchedCalendarEvent.id }) {
            filteredEvents.append(searchedCalendarEvent)
        }
        return filteredEvents
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 12) {
                calendarControls

                if isCalendarSearchVisible {
                    calendarSearchField
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                eventContent
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .overlay(alignment: .bottomTrailing) {
                if verticalSizeClass != .compact {
                    createCalendarItemButton
                        .padding(.trailing, 20)
                        .padding(.bottom, 16)
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                calendarTopHeader
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Int.self) { eventID in
                if let event = events.first(where: { $0.id == eventID }) {
                    PlannerCalendarEventDetailsView(
                        event: event,
                        session: session,
                        companyID: selectedCompanyID,
                        company: selectedCompany,
                        onSelectTab: onSelectTab,
                        workdayStartMinutes: calendarWorkdayStartMinutes,
                        workdayEndMinutes: calendarWorkdayEndMinutes,
                        resources: resources,
                        onEditAgenda: {
                            agendaEventToEdit = event
                            activeCalendarEditor = .agenda
                        },
                        onEditSchedule: {
                            if event.eventType == 3 {
                                employeeEventToEdit = event
                                activeCalendarEditor = .employee
                            } else {
                                isPresentingScheduleEditor = true
                            }
                        },
                        onSaveSchedule: { start, end, resourceID in
                            try await saveCalendarSchedule(
                                event,
                                start: start,
                                end: end,
                                resourceID: resourceID
                            )
                        },
                        onScheduleConflict: { message in
                            pendingScheduleConflict = message
                        },
                        onScheduleEditorDismiss: {
                            guard let conflict = pendingScheduleConflict else { return }
                            pendingScheduleConflict = nil
                            Task {
                                await loadCalendar()
                                calendarMutationError = conflict
                            }
                        },
                        onDelete: { eventToDelete = event },
                        isPresentingScheduleEditor: $isPresentingScheduleEditor
                    )
                } else {
                    ContentUnavailableView(
                        "Event unavailable",
                        systemImage: "calendar.badge.exclamationmark",
                        description: Text("This event is no longer in the selected calendar period.")
                    )
                }
            }
            .task(id: loadKey) {
                await loadCalendar()
            }
            .task(id: "\(selectedCompanyID ?? -1)-\(isVisible)-\(scenePhase == .active)") {
                await loadProjectDeadlines(page: 1)
            }
        }
        .sheet(item: $activeCalendarEditor, onDismiss: {
            agendaEventToEdit = nil
            employeeEventToEdit = nil
            let conflict = pendingAgendaConflict
                ?? pendingEmployeeConflict
                ?? pendingBookingConflict
            pendingAgendaConflict = nil
            pendingEmployeeConflict = nil
            pendingBookingConflict = nil
            guard let conflict else { return }
            Task {
                await loadCalendar()
                calendarMutationError = conflict
            }
        }) { editor in
            NavigationStack {
                switch editor {
                case .agenda:
                    calendarAgendaEditor
                case .employee:
                    calendarEmployeeEditor
                case .createEvent:
                    Group {
                        switch createEventType {
                        case .roomBooking:
                            calendarBookingEditor(eventType: 1)
                        case .equipment:
                            calendarBookingEditor(eventType: 5)
                        case .employee:
                            calendarEmployeeEditor
                        case .agenda:
                            calendarAgendaEditor
                        }
                    }
                    .safeAreaInset(edge: .top) {
                        Picker(selection: $createEventType) {
                            ForEach(PlannerCalendarCreateEventType.allCases) { type in
                                Text(type.title).tag(type)
                            }
                        } label: {
                            Text(createEventType.title)
                        }
                        .pickerStyle(.menu)
                        .accessibilityIdentifier("calendar.createEventType")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(PlannerPalette.surface(for: colorScheme))
                    }
                case .filters:
                    PlannerCalendarFiltersSheet(
                        filters: calendarFilters,
                        events: events,
                        resources: resources
                    ) { filters in
                        let updatedVisibleEvents = resourceVisibleEvents.filter { event in
                            filters.matches(event) && plannerCalendarEventMatchesSearch(
                                event,
                                query: calendarSearchQuery,
                                locale: locale
                            )
                        }
                        if let selectedEventID,
                           !updatedVisibleEvents.contains(where: { $0.id == selectedEventID }) {
                            self.selectedEventID = nil
                        }
                        calendarFilters = filters
                    }
                case .deadlines:
                    PlannerProjectDeadlinesSheet(
                        page: projectDeadlinesPage,
                        isLoading: isLoadingProjectDeadlines,
                        error: projectDeadlinesError,
                        locale: locale,
                        onRetry: {
                            Task {
                                await loadProjectDeadlines(
                                    page: projectDeadlinesPage.currentPage
                                )
                            }
                        },
                        onPageChange: { page in
                            Task { await loadProjectDeadlines(page: page) }
                        },
                        onProjectNumberSelected: { projectNumber in
                            calendarSearchQuery = String(projectNumber)
                            isCalendarSearchVisible = true
                            selectedEventID = nil
                        }
                    )
                }
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: isVisible) { _, visible in
            if visible { refreshIfVisible() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshIfVisible() }
        }
        .task(id: isVisible && scenePhase == .active) {
            guard isVisible, scenePhase == .active,
                  let url = PlannerCalendarRealtimeConfiguration.currentURL() else {
                return
            }
            await listenForCalendarChanges(url: url) {
                Task { await loadCalendar() }
            }
        }
        .task(id: "\(calendarSearchQuery)|\(isVisible)|\(scenePhase)") {
            await searchCalendarEvents()
        }
        .alert(
            "Couldn’t change calendar item",
            isPresented: Binding(
                get: { calendarMutationError != nil },
                set: { if !$0 { calendarMutationError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                calendarMutationError = nil
            }
        } message: {
            Text(LocalizedStringKey(calendarMutationError ?? ""))
        }
        .confirmationDialog(
            "Delete this Calendar item?",
            isPresented: Binding(
                get: { eventToDelete != nil },
                set: { if !$0 && !isDeletingCalendarEvent { eventToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                guard let event = eventToDelete else { return }
                Task { await deleteCalendarEvent(event) }
            }
            .disabled(isDeletingCalendarEvent)
            Button("Cancel", role: .cancel) {
                eventToDelete = nil
            }
            .disabled(isDeletingCalendarEvent)
        } message: {
            if let eventToDelete {
                plannerCalendarLocalizedDetailsTitle(eventToDelete)
            }
        }
        .onChange(of: defaultPeriod) { _, newPeriod in
            selectPeriod(newPeriod)
        }
        .onChange(of: isCalendarSearchVisible) { _, visible in
            if visible {
                isCalendarSearchFocused = true
            }
        }
        .onChange(of: selectedCompanyID) { _, _ in
            events = []
            resources = []
            errorMessage = nil
            resourceError = nil
            calendarSearchQuery = ""
            selectedEventID = nil
            calendarFilters = PlannerCalendarFilters()
            projectDeadlinesPage = .empty
            projectDeadlinesError = nil
            isLoadingProjectDeadlines = false
            projectDeadlineLoadID = UUID()
        }
    }

    private var calendarAgendaEditor: some View {
        PlannerAgendaEditorView(
            resources: resources,
            event: agendaEventToEdit,
            selectedDate: visibleTimelineDate ?? selectedDate,
            defaultStartMinutes: defaultStartMinutes,
            workdayStartMinutes: calendarWorkdayStartMinutes,
            workdayEndMinutes: calendarWorkdayEndMinutes
        ) { title, description, start, end, resourceIDs, maintenance, blockOperator, hideRemarks in
            try await saveAgendaEvent(
                event: agendaEventToEdit,
                title: title,
                description: description,
                start: start,
                end: end,
                resourceIDs: resourceIDs,
                maintenance: maintenance,
                blockOperator: blockOperator,
                hideRemarks: hideRemarks
            )
        } onConflict: { message in
            pendingAgendaConflict = message
        }
    }

    private var calendarEmployeeEditor: some View {
        PlannerCalendarEmployeeEditorView(
            event: employeeEventToEdit,
            resources: resources,
            selectedDate: visibleTimelineDate ?? selectedDate,
            defaultStartMinutes: defaultStartMinutes,
            workdayStartMinutes: calendarWorkdayStartMinutes,
            workdayEndMinutes: calendarWorkdayEndMinutes
        ) { event, start, end, resourceID, worktype in
            try await saveEmployeeEvent(
                event: event,
                start: start,
                end: end,
                resourceID: resourceID,
                worktype: worktype
            )
        } onConflict: { message in
            pendingEmployeeConflict = message
        }
    }

    private func calendarBookingEditor(eventType: Int) -> some View {
        PlannerCalendarBookingEditorView(
            eventType: eventType,
            resources: resources,
            selectedDate: visibleTimelineDate ?? selectedDate,
            defaultStartMinutes: defaultStartMinutes,
            searchBookings: { search, page in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before searching bookings."
                    )
                }
                return try await api.getCalendarBookingChoices(
                    session: session,
                    companyID: companyID,
                    search: search,
                    page: page
                )
            },
            previewNextBookingNumber: {
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before previewing a booking number."
                    )
                }
                return try await api.getCalendarNextBookingNumber(
                    session: session,
                    companyID: companyID
                )
            },
            searchProjects: { search, page in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before searching projects."
                    )
                }
                return try await api.getProjects(
                    session: session,
                    companyID: companyID,
                    search: search,
                    page: page
                )
            },
            searchAdvertisers: { search in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before searching advertisers."
                    )
                }
                return try await api.getAdvertiserSuggestions(
                    session: session,
                    companyID: companyID,
                    search: search
                )
            },
            loadProject: { projectID in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before loading project details."
                    )
                }
                return try await api.getProjectDetails(
                    session: session,
                    companyID: companyID,
                    projectID: projectID
                )
            },
            searchClients: { search, page in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before searching relations."
                    )
                }
                return try await api.getClients(
                    session: session,
                    companyID: companyID,
                    search: search,
                    page: page
                )
            },
            loadRates: {
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before loading rates."
                    )
                }
                return try await api.getRates(
                    session: session,
                    companyID: companyID
                )
            },
            loadFacilities: { resourceID in
                guard let companyID = selectedCompanyID else {
                    throw PlannerAPIError.requestFailed(
                        "Select a company before loading facilities."
                    )
                }
                return try await api.getCalendarSubFacilities(
                    session: session,
                    companyID: companyID,
                    resourceID: resourceID
                )
            },
            onSave: { draft in
                try await saveBookingEvent(draft)
            },
            onConflict: { message in
                pendingBookingConflict = message
            }
        )
    }

    private var calendarSearchField: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search events", text: $calendarSearchQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isCalendarSearchFocused)
                    .submitLabel(.search)
                    .onSubmit {
                        isCalendarSearchFocused = false
                        showNextSearchResult()
                    }
                    .accessibilityIdentifier("calendar.search.field")
                if !calendarSearchQuery.isEmpty {
                    Button {
                        calendarSearchQuery = ""
                        isCalendarSearchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear calendar search")
                }
                Button(action: showNextSearchResult) {
                    HStack(spacing: 4) {
                        Text("Next")
                        if let index = searchResults.index {
                            Text(verbatim: "\(index + 1)/\(searchResults.matches.count)")
                                .monospacedDigit()
                        }
                    }
                }
                .disabled(!searchResults.canAdvance)
                .accessibilityIdentifier("calendar.search.next")
            }
            .padding(12)
            .background(
                PlannerPalette.surface(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
        }
    }

    private var calendarControls: some View {
        VStack(spacing: 4) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    calendarControlButton("Previous period", icon: "chevron.left", id: "calendar.previous") {
                        jumpToDate(period.advance(visibleTimelineDate ?? selectedDate, by: -1))
                    }

                    Button {
                        jumpToDate(Date())
                    } label: {
                        Text("Today")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 4)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("calendar.today")

                    calendarControlButton("Next period", icon: "chevron.right", id: "calendar.next") {
                        jumpToDate(period.advance(visibleTimelineDate ?? selectedDate, by: 1))
                    }

                    HStack(spacing: 0) {
                        ForEach(PlannerCalendarPeriod.allCases) { value in
                            Button {
                                selectPeriod(value)
                            } label: {
                                Text(LocalizedStringKey(value.title))
                                    .font(.subheadline.weight(period == value ? .semibold : .regular))
                                    .padding(.horizontal, 8)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .background {
                                        if period == value {
                                            Capsule()
                                                .fill(Color(uiColor: .secondarySystemFill))
                                                .padding(3)
                                        }
                                    }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("calendar.period.\(value.rawValue)")
                            .accessibilityAddTraits(period == value ? .isSelected : [])
                        }
                    }
                    .background(Color(uiColor: .tertiarySystemFill), in: Capsule())

                    calendarControlButton(
                        "Calendar filters",
                        icon: "line.3.horizontal.decrease",
                        id: "calendar.filters",
                        tint: calendarFilters.isActive ? .accentColor : nil
                    ) {
                        activeCalendarEditor = .filters
                    }

                    calendarControlButton(
                        "Project deadlines",
                        icon: "clock",
                        id: "calendar.projectDeadlines",
                        tint: projectDeadlineIndicatorColor
                    ) {
                        activeCalendarEditor = .deadlines
                    }

                    calendarControlButton("Zoom out", icon: "minus.magnifyingglass", id: "calendar.zoomOut") {
                        changeZoom(.zoomOut)
                    }
                    .disabled(zoomScale <= plannerCalendarMinimumZoomScale + 0.1)

                    Button {
                        changeZoom(.reset)
                    } label: {
                        PlannerCalendarZoomResetIcon()
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Reset zoom")
                    .accessibilityIdentifier("calendar.zoomReset")
                    .disabled(zoomScale == plannerCalendarDefaultZoomScale)

                    calendarControlButton("Zoom in", icon: "plus.magnifyingglass", id: "calendar.zoomIn") {
                        changeZoom(.zoomIn)
                    }
                    .disabled(zoomScale >= plannerCalendarMaximumZoomScale - 0.1)

                    calendarControlButton(
                        LocalizedStringKey(
                            isCalendarSearchVisible ? "Close calendar search" : "Search calendar"
                        ),
                        icon: isCalendarSearchVisible ? "xmark" : "magnifyingglass",
                        id: "calendar.search.toggle"
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isCalendarSearchVisible.toggle()
                            if !isCalendarSearchVisible {
                                calendarSearchQuery = ""
                                isCalendarSearchFocused = false
                            }
                        }
                    }

                    if verticalSizeClass == .compact {
                        Button(action: presentCreateEventEditor) {
                            PlannerCalendarAddIcon(color: .primary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Create calendar item")
                        .accessibilityIdentifier("calendar.createEvent")
                        .disabled(selectedCompanyID == nil || resources.isEmpty || isLoading)
                    }

                    Button(role: .destructive) {
                        if let selectedEvent {
                            eventToDelete = selectedEvent
                        }
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Delete")
                    .accessibilityIdentifier("calendar.deleteSelection")
                    .disabled(selectedEvent == nil || isDeletingCalendarEvent)

                    calendarControlButton(
                        "Clear selection",
                        icon: "xmark.circle",
                        id: "calendar.clearSelection"
                    ) {
                        selectedEventID = nil
                    }
                    .disabled(selectedEvent == nil)

                    Button {
                        Task { await loadCalendar() }
                    } label: {
                        Group {
                            if isLoading {
                                ProgressView()
                                    .frame(width: 44, height: 44)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .frame(width: 44, height: 44)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Refresh calendar")
                    .accessibilityIdentifier("calendar.refresh")
                    .disabled(isLoading || selectedCompanyID == nil)
                }
                .padding(.horizontal, 8)
                .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("calendar.controls")

            Text(rangeTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var createCalendarItemButton: some View {
        Button(action: presentCreateEventEditor) {
            HStack(spacing: 10) {
                PlannerCalendarAddIcon(color: .white)
                Text("Create calendar item")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .background(PlannerPalette.primary, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("calendar.createEvent")
        .disabled(selectedCompanyID == nil || resources.isEmpty || isLoading)
    }

    private func presentCreateEventEditor() {
        createEventType = .roomBooking
        activeCalendarEditor = .createEvent
    }

    private func calendarControlButton(
        _ label: LocalizedStringKey,
        icon: String,
        id: String,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .foregroundStyle(tint ?? Color.primary)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func changeZoom(_ action: PlannerCalendarZoomAction) {
        withAnimation(.easeInOut(duration: 0.2)) {
            zoomScale = plannerCalendarZoomScale(current: zoomScale, action: action)
        }
    }

    private func jumpToDate(_ date: Date) {
        selectedDate = date
        visibleTimelineDate = nil
        timelineWindowAnchor = nil
    }

    private func searchCalendarEvents() async {
        calendarSearchError = nil
        searchResults = PlannerCalendarSearchResults()
        let query = calendarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty,
              isVisible,
              scenePhase == .active else {
            return
        }

        var fetchedEvents: [PlannerCalendarEvent] = []
        do {
            try await Task.sleep(for: .milliseconds(500))
            guard let companyID = selectedCompanyID else { return }
            if let searchDate = plannerCalendarSearchDate(query, locale: locale) {
                let start = Calendar.current.startOfDay(for: searchDate)
                guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else {
                    throw PlannerAPIError.requestFailed("Could not determine the selected search date.")
                }
                fetchedEvents = try await api.getCalendarEvents(
                    session: session,
                    companyID: companyID,
                    start: start,
                    end: end,
                    showDeletedEvents: showDeletedEvents
                )
            } else if let bookingNumber = plannerCalendarBookingNumberSearch(query) {
                fetchedEvents = try await api.getCalendarEventsByBookingNumber(
                    session: session,
                    companyID: companyID,
                    bookingNumber: bookingNumber,
                    showDeletedEvents: showDeletedEvents
                )
                if fetchedEvents.isEmpty {
                    fetchedEvents = try await api.getCalendarEventsBySearch(
                        session: session,
                        companyID: companyID,
                        query: query,
                        showDeletedEvents: showDeletedEvents
                    )
                }
            } else {
                fetchedEvents = try await api.getCalendarEventsBySearch(
                    session: session,
                    companyID: companyID,
                    query: query,
                    showDeletedEvents: showDeletedEvents
                )
            }
            try Task.checkCancellation()
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            calendarSearchError = error.localizedDescription
        }
        guard calendarSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines) == query else {
            return
        }

        searchResults = PlannerCalendarSearchResults(
            matches: plannerCalendarSearchEvents(fetchedEvents + events, query: query, locale: locale),
            referenceDate: visibleTimelineDate ?? selectedDate
        )
        showCurrentSearchResult()
    }

    private func showNextSearchResult() {
        guard searchResults.canAdvance else { return }
        searchResults.advance()
        showCurrentSearchResult()
    }

    private func showCurrentSearchResult() {
        guard let event = searchedCalendarEvent else { return }
        period = .day
        jumpToDate(event.start)
    }

    private func selectPeriod(_ newPeriod: PlannerCalendarPeriod) {
        guard period != newPeriod else { return }
        jumpToDate(visibleTimelineDate ?? selectedDate)
        period = newPeriod
    }

    private var calendarTopHeader: some View {
        PlannerAppHeader(
            title: Text("Calendar"),
            company: selectedCompany,
            userName: currentUserName,
            onSelectTab: onSelectTab
        ) {
            EmptyView()
        }
    }

    private var eventContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if isLoading && events.isEmpty && visibleResources.isEmpty {
                        ProgressView("Loading calendar…")
                            .frame(maxWidth: .infinity, minHeight: 180)
                    } else if let errorMessage, events.isEmpty && visibleResources.isEmpty {
                        ContentUnavailableView {
                            Label("Couldn’t load calendar", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(LocalizedStringKey(errorMessage))
                        } actions: {
                            Button("Try again") {
                                Task { await loadCalendar() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .frame(minHeight: 220)
                    } else {
                        if let errorMessage {
                            Text(LocalizedStringKey(errorMessage))
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        if let resourceError {
                            Text("Couldn’t load calendar resources: \(resourceError)")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        if let calendarSearchError {
                            Text(calendarSearchError)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        if isSavingCalendarEvent {
                            ProgressView("Saving calendar item…")
                                .frame(maxWidth: .infinity)
                        }
                        PlannerCalendarTimeline(
                            events: visibleEvents,
                            resources: visibleResources,
                            companyID: selectedCompanyID,
                            period: period,
                            start: timelineWindow.start,
                            end: timelineWindow.end,
                            initialScrollDate: selectedDate,
                            defaultStartMinutes: defaultStartMinutes,
                            zoomScale: zoomScale,
                            locale: locale,
                            isSaving: isSavingCalendarEvent,
                            highlightedSearchEventID: searchedCalendarEvent?.id,
                            selectedEventID: selectedEventID,
                            onVisibleDateChange: { date in
                                let day = Calendar.current.startOfDay(for: date)
                                if Calendar.current.startOfDay(for: visibleTimelineDate ?? selectedDate) != day {
                                    visibleTimelineDate = day
                                }
                            },
                            onWindowShift: { timelineWindowAnchor = $0 },
                            onSearchTargetRow: { rowID in
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    proxy.scrollTo("calendar.timeline.label.\(rowID)", anchor: .center)
                                }
                            },
                            onEventSelected: { event in
                                if selectedEventID == event.id {
                                    navigationPath.append(event.id)
                                } else {
                                    selectedEventID = event.id
                                }
                            },
                            onEventTimeChange: { event, start, end, resourceID, assignedResources in
                                await saveCalendarEvent(
                                    event,
                                    start: start,
                                    end: end,
                                    resourceID: resourceID,
                                    assignedResources: assignedResources
                                )
                            }
                        )
                        if !isLoading && errorMessage == nil && visibleEvents.isEmpty {
                            Text(
                                LocalizedStringKey(
                                    events.isEmpty ? "No events"
                                        : resourceVisibleEvents.isEmpty ? "No visible events" : "No matching events"
                                )
                            )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
            .refreshable {
                await loadCalendar()
            }
        }
    }

    private var rangeTitle: String {
        switch period {
        case .day:
            return "\(weekdayTitle(selectedRange.start)), \(PlannerDateFormatting.displayDate(selectedRange.start, locale: locale))"
        case .week:
            let lastDay = Calendar.current.date(byAdding: .day, value: -1, to: selectedRange.end)!
            return "\(PlannerDateFormatting.displayDate(selectedRange.start, locale: locale)) – \(PlannerDateFormatting.displayDate(lastDay, locale: locale))"
        case .month:
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = Calendar.current
            formatter.setLocalizedDateFormatFromTemplate("MMMMyyyy")
            return formatter.string(from: selectedRange.start)
        }
    }

    private func weekdayTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar.current
        formatter.setLocalizedDateFormatFromTemplate("EEEE")
        return formatter.string(from: date)
    }

    private func loadProjectDeadlines(page: Int) async {
        guard isVisible,
              scenePhase == .active,
              session.user?.emailVerified == true,
              let companyID = selectedCompanyID else {
            return
        }

        let requestID = UUID()
        projectDeadlineLoadID = requestID
        isLoadingProjectDeadlines = true
        projectDeadlinesError = nil
        defer {
            if projectDeadlineLoadID == requestID {
                isLoadingProjectDeadlines = false
            }
        }

        do {
            let response = try await api.getProjectDeadlines(
                session: session,
                companyID: companyID,
                page: page
            )
            guard !Task.isCancelled,
                  projectDeadlineLoadID == requestID,
                  selectedCompanyID == companyID else {
                return
            }
            projectDeadlinesPage = response
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled,
                  projectDeadlineLoadID == requestID,
                  selectedCompanyID == companyID else {
                return
            }
            projectDeadlinesError = error.localizedDescription
        }
    }

    private func loadCalendar() async {
        let requestID = UUID()
        calendarLoadID = requestID
        let requestKey = loadKey
        let window = timelineWindow
        guard let companyID = selectedCompanyID else {
            events = []
            resources = []
            errorMessage = "Select a company to load its calendar."
            resourceError = nil
            isLoading = false
            return
        }

        isLoading = true
        errorMessage = nil
        resourceError = nil
        defer {
            if calendarLoadID == requestID { isLoading = false }
        }

        do {
            let fetchedEvents = try await api.getCalendarEvents(
                session: session,
                companyID: companyID,
                start: window.start,
                end: window.end,
                showDeletedEvents: showDeletedEvents
            )
            guard !Task.isCancelled, calendarLoadID == requestID, loadKey == requestKey else { return }
            var visibleEvents = fetchedEvents
                .filter {
                    $0.start < window.end &&
                        ($0.end > window.start || $0.start >= window.start)
                }
                .sorted { $0.start < $1.start }
            if let searchedCalendarEvent,
               !visibleEvents.contains(where: { $0.id == searchedCalendarEvent.id }) {
                visibleEvents.append(searchedCalendarEvent)
                visibleEvents.sort { $0.start < $1.start }
            }
            events = visibleEvents
            do {
                let fetchedResources = try await api.getCalendarResources(
                    session: session,
                    companyID: companyID
                )
                guard !Task.isCancelled, calendarLoadID == requestID, loadKey == requestKey else { return }
                resources = fetchedResources
                resourceError = nil
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard !Task.isCancelled, calendarLoadID == requestID, loadKey == requestKey else { return }
                resourceError = error.localizedDescription
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, calendarLoadID == requestID, loadKey == requestKey else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func refreshIfVisible() {
        guard isVisible, scenePhase == .active else { return }
        let now = Date()
        guard now.timeIntervalSince(lastForegroundRefreshAt ?? .distantPast) >= 5 else {
            return
        }
        lastForegroundRefreshAt = now
        Task { await loadCalendar() }
    }

    private func saveCalendarEvent(
        _ event: PlannerCalendarEvent,
        start: Date,
        end: Date,
        resourceID: Int?,
        assignedResources: String?
    ) async {
        guard !isSavingCalendarEvent else { return }
        guard let companyID = selectedCompanyID else {
            calendarMutationError = "Select a company before updating this calendar item."
            return
        }

        isSavingCalendarEvent = true
        defer { isSavingCalendarEvent = false }
        do {
            try await api.updateCalendarEvent(
                session: session,
                companyID: companyID,
                event: event,
                start: start,
                end: end,
                resourceID: resourceID,
                assignedResources: assignedResources
            )
            await loadCalendar()
        } catch {
            await loadCalendar()
            calendarMutationError = error.localizedDescription
        }
    }

    private func saveCalendarSchedule(
        _ event: PlannerCalendarEvent,
        start: Date,
        end: Date,
        resourceID: Int
    ) async throws {
        guard let companyID = selectedCompanyID else {
            throw PlannerAPIError.requestFailed(
                "Select a company before updating this calendar item."
            )
        }

        isSavingCalendarEvent = true
        defer { isSavingCalendarEvent = false }
        do {
            try await api.updateCalendarEvent(
                session: session,
                companyID: companyID,
                event: event,
                start: start,
                end: end,
                resourceID: resourceID,
                assignedResources: resourceID == event.resourceID
                    ? nil
                    : String(resourceID)
            )
        } catch let error as PlannerAPIError {
            if case .conflict = error {
                throw error
            }
            Task { await loadCalendar() }
            throw error
        } catch {
            Task { await loadCalendar() }
            throw error
        }
        Task { await loadCalendar() }
    }

    private func deleteCalendarEvent(_ event: PlannerCalendarEvent) async {
        guard !isDeletingCalendarEvent else { return }
        guard let companyID = selectedCompanyID else {
            calendarMutationError = "Select a company before deleting this calendar item."
            return
        }

        isDeletingCalendarEvent = true
        defer { isDeletingCalendarEvent = false }
        do {
            try await api.deleteCalendarEvent(
                session: session,
                companyID: companyID,
                event: event
            )
            eventToDelete = nil
            if selectedEventID == event.id {
                selectedEventID = nil
            }
            navigationPath = NavigationPath()
            await loadCalendar()
        } catch {
            await loadCalendar()
            eventToDelete = nil
            calendarMutationError = error.localizedDescription
        }
    }

    private func saveAgendaEvent(
        event: PlannerCalendarEvent?,
        title: String,
        description: String,
        start: Date,
        end: Date,
        resourceIDs: [Int],
        maintenance: Bool,
        blockOperator: Bool,
        hideRemarks: Bool
    ) async throws {
        guard let companyID = selectedCompanyID else {
            throw PlannerAPIError.requestFailed("Select a company before saving an agenda event.")
        }

        isSavingCalendarEvent = true
        defer { isSavingCalendarEvent = false }
        do {
            try await api.saveCalendarAgendaEvent(
                session: session,
                companyID: companyID,
                event: event,
                title: title,
                description: description,
                start: start,
                end: end,
                resourceIDs: resourceIDs,
                maintenance: maintenance,
                blockOperator: blockOperator,
                hideRemarks: hideRemarks
            )
        } catch let error as PlannerAPIError {
            if case .conflict = error {
                throw error
            }
            await loadCalendar()
            throw error
        } catch {
            await loadCalendar()
            throw error
        }
        await loadCalendar()
    }

    private func saveEmployeeEvent(
        event: PlannerCalendarEvent?,
        start: Date,
        end: Date,
        resourceID: Int,
        worktype: Int
    ) async throws {
        guard let companyID = selectedCompanyID else {
            throw PlannerAPIError.requestFailed(
                "Select a company before saving an employee event."
            )
        }

        isSavingCalendarEvent = true
        defer { isSavingCalendarEvent = false }
        do {
            try await api.saveCalendarEmployeeEvent(
                session: session,
                companyID: companyID,
                event: event,
                start: start,
                end: end,
                resourceID: resourceID,
                worktype: worktype
            )
        } catch let error as PlannerAPIError {
            if case .conflict = error {
                throw error
            }
            await loadCalendar()
            throw error
        } catch {
            await loadCalendar()
            throw error
        }
        await loadCalendar()
    }

    private func saveBookingEvent(_ draft: PlannerCalendarBookingDraft) async throws {
        guard let companyID = selectedCompanyID else {
            throw PlannerAPIError.requestFailed(
                "Select a company before saving a booking event."
            )
        }

        isSavingCalendarEvent = true
        defer { isSavingCalendarEvent = false }
        do {
            try await api.saveCalendarBookingEvent(
                session: session,
                companyID: companyID,
                eventType: draft.eventType,
                bookingNumber: draft.bookingNumber,
                projectNumber: draft.projectNumber,
                projectID: draft.projectID,
                facilityID: draft.facilityID,
                resourceID: draft.resourceID,
                start: draft.start,
                end: draft.end,
                title: draft.title,
                product: draft.product,
                advertiser: draft.advertiser,
                description: draft.description,
                option: draft.option,
                maintenance: draft.maintenance,
                leadTimeMinutes: draft.leadTimeMinutes,
                bumperTimeMinutes: draft.bumperTimeMinutes,
                cleanupTimeMinutes: draft.cleanupTimeMinutes,
                incrementBookingNumber: draft.incrementBookingNumber,
                accountID: draft.accountID,
                agencyID: draft.agencyID,
                productionCompanyID: draft.productionCompanyID,
                rateID: draft.rateID
            )
        } catch let error as PlannerAPIError {
            if case .conflict = error {
                throw error
            }
            await loadCalendar()
            throw error
        } catch {
            await loadCalendar()
            throw error
        }
        await loadCalendar()
    }
}

private struct PlannerCalendarEventDetailsView: View {
    let event: PlannerCalendarEvent
    let session: PlannerSession
    let companyID: Int?
    let company: PlannerCompany?
    let onSelectTab: (String) -> Void
    let workdayStartMinutes: Int?
    let workdayEndMinutes: Int?
    let resources: [PlannerCalendarResource]
    let onEditAgenda: () -> Void
    let onEditSchedule: () -> Void
    let onSaveSchedule: (Date, Date, Int) async throws -> Void
    let onScheduleConflict: (String) -> Void
    let onScheduleEditorDismiss: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Binding var isPresentingScheduleEditor: Bool
    @State private var emailKind: PlannerCalendarEmailKind?
    @State private var emailNotice: String?
    @State private var rates: [PlannerRate]?
    @State private var ratesError: String?
    @State private var isLoadingRates = false
    private let api = PlannerAPI()

    var body: some View {
        VStack(spacing: 0) {
            PlannerCalendarEventDetailsHeader(
                title: Text(eventDetailsTitle),
                editLabel: event.eventType == 2 ? "Edit agenda" : "Edit schedule",
                editAccessibilityIdentifier: event.eventType == 2
                    ? "calendar.agenda.edit"
                    : "calendar.event.editSchedule",
                onBack: { dismiss() },
                onEdit: {
                    if event.eventType == 2 {
                        onEditAgenda()
                    } else {
                        onEditSchedule()
                    }
                },
                actions: {
                    Menu {
                        if [1, 5].contains(event.eventType ?? -1), companyID != nil {
                            Menu("Email") {
                                Button("Booking(s) in this Project") {
                                    emailKind = .projectBookings
                                }
                                Button("Job(s) for operator") {
                                    emailKind = .jobsForOperator
                                }
                            }
                        }
                        Button("Delete", role: .destructive, action: onDelete)
                            .accessibilityIdentifier("calendar.event.delete")
                    } label: {
                        Image(systemName: "ellipsis.vertical")
                            .font(.title3)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Calendar actions")
                    .accessibilityIdentifier("calendar.event.actions")
                }
            )

            ScrollView {
                VStack(spacing: 12) {
                    PlannerCalendarEventSummaryCard(
                        title: eventTitle,
                        subtitle: eventSubtitle,
                        type: eventTypeLabel,
                        date: eventDate,
                        time: eventTime,
                        resource: resourceNamesText,
                        option: event.bookingOption,
                        maintenance: event.maintenance,
                        completed: event.completed,
                        operatorMissing: shouldShowMissingOperatorWarning,
                        colorScheme: colorScheme
                    )

                    if !detailFields.isEmpty {
                        PlannerDetailCard(title: eventDetailsTitle) {
                            ForEach(detailFields.indices, id: \.self) { index in
                                PlannerCalendarEventDetailRow(
                                    label: detailFields[index].label,
                                    value: detailFields[index].value
                                )
                            }
                        }
                    }

                    if let instructions = eventInstructions {
                        PlannerCalendarEventTextSection(
                            title: "Instructions",
                            text: instructions
                        )
                    }

                    if let trafficInfo = event.plainTrafficInfo {
                        PlannerCalendarEventTextSection(
                            title: "Traffic information",
                            text: trafficInfo
                        )
                    }

                    if let invoiceInfo = event.plainInvoiceInfo {
                        PlannerCalendarEventTextSection(
                            title: "Invoice information",
                            text: invoiceInfo
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            PlannerAppHeader(
                title: Text("Calendar"),
                company: company,
                userName: session.user?.name ?? "HANSplanner",
                onSelectTab: onSelectTab
            ) {
                EmptyView()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(PlannerPalette.surface(for: colorScheme).ignoresSafeArea())
        .task(id: "\(companyID ?? 0):\(event.id):\(event.rateID ?? 0)") {
            guard [1, 5].contains(event.eventType ?? -1),
                  event.rateID != nil,
                  let companyID else {
                rates = []
                isLoadingRates = false
                    ratesError = nil
                return
            }
            rates = nil
            isLoadingRates = true
            ratesError = nil
            defer { isLoadingRates = false }
            do {
                rates = try await api.getRates(session: session, companyID: companyID)
            } catch is CancellationError {
                return
            } catch {
                ratesError = error.localizedDescription
            }
        }
        .sheet(
            isPresented: $isPresentingScheduleEditor,
            onDismiss: onScheduleEditorDismiss
        ) {
            NavigationStack {
                PlannerCalendarScheduleEditorView(
                    event: event,
                    resources: resources,
                    workdayStartMinutes: workdayStartMinutes,
                    workdayEndMinutes: workdayEndMinutes,
                    onSave: onSaveSchedule,
                    onConflict: onScheduleConflict
                )
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $emailKind) { kind in
            if let companyID {
                NavigationStack {
                    PlannerCalendarEmailView(
                        event: event,
                        kind: kind,
                        session: session,
                        companyID: companyID,
                        api: api,
                        onSent: { message in emailNotice = message }
                    )
                }
            }
        }
        .alert(
            "Email",
            isPresented: Binding(
                get: { emailNotice != nil },
                set: { if !$0 { emailNotice = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: emailNotice ?? "")
        }
    }

    private var eventTitle: String? {
        let title = [event.title, event.product, event.advertiser]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        if let title { return title }
        guard let bookingNumber = event.bookingNumber,
              let number = Int(bookingNumber),
              number > 0 else {
            return nil
        }
        let format = String(localized: "Booking #%@", locale: locale)
        return String(format: format, locale: locale, arguments: [bookingNumber])
    }

    private var eventSubtitle: String? {
        let product = event.product?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let product, !product.isEmpty, product != eventTitle else { return nil }
        return product
    }

    private var eventDate: String {
        let start = weekdayDate(event.start)
        let end = weekdayDate(event.end)
        return Calendar.current.isDate(event.start, inSameDayAs: event.end)
            ? start
            : "\(start) – \(end)"
    }

    private var eventTime: String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "HH:mm"
        return "\(formatter.string(from: event.start)) – \(formatter.string(from: event.end))"
    }

    private func weekdayDate(_ date: Date) -> String {
        let weekdayFormatter = DateFormatter()
        weekdayFormatter.locale = locale
        weekdayFormatter.calendar = Calendar(identifier: .gregorian)
        weekdayFormatter.dateFormat = "EEEE"
        return "\(weekdayFormatter.string(from: date)), " +
            PlannerDateFormatting.displayDate(date, locale: locale)
    }

    private var eventDescription: String? {
        if let description = event.descriptionText?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !description.isEmpty {
            return description
        }
        return event.eventType == 2
            ? event.plainInstructions ?? String(localized: "Calendar item", locale: locale)
            : nil
    }

    private var eventInstructions: String? {
        event.eventType == 2 ? nil : event.plainInstructions
    }

    private var isBookingOrEquipment: Bool {
        [1, 5].contains(event.eventType ?? -1)
    }

    private var rateText: String? {
        guard isBookingOrEquipment, let rateID = event.rateID else { return nil }
        if let ratesError { return ratesError }
        if isLoadingRates || rates == nil {
            return String(localized: "Loading rate…", locale: locale)
        }
        if let rate = rates?.first(where: { $0.id == rateID }) {
            return rate.name
        }
        let format = String(localized: "Rate #%@", locale: locale)
        return String(format: format, locale: locale, arguments: [String(rateID)])
    }

    private var detailFields: [(label: LocalizedStringKey, value: String)] {
        var fields: [(label: LocalizedStringKey, value: String)] = []
        func append(_ label: LocalizedStringKey, _ value: String?) {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else {
                return
            }
            fields.append((label, value))
        }
        append("Booking number", event.bookingNumber)
        append("Project number", event.projectNumber)
        append("Rate", rateText)
        append("Account", event.accountName)
        append("Agency", event.agencyName)
        append("Production company", event.productionCompanyName)
        append("Advertiser", event.advertiser)
        append("Booked operator", event.bookedOperator)
        append("Description", eventDescription)
        return fields
    }

    private var eventDetailsTitle: LocalizedStringKey {
        switch event.eventType ?? -1 {
        case 1: return "Room details"
        case 2: return "Agenda details"
        case 3: return "Employee details"
        case 5: return "Equipment details"
        default: return "Event details"
        }
    }

    private var eventTypeLabel: LocalizedStringKey? {
        switch event.eventType ?? -1 {
        case 1: return "Room / Booking"
        case 2: return "Agenda"
        case 3: return "Employee"
        case 5: return "Equipment"
        default: return nil
        }
    }

    private struct PlannerCalendarEventSummaryCard: View {
        let title: String?
        let subtitle: String?
        let type: LocalizedStringKey?
        let date: String
        let time: String
        let resource: Text?
        let option: Bool
        let maintenance: Bool
        let completed: Bool
        let operatorMissing: Bool

        let colorScheme: ColorScheme

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if let type {
                    HStack {
                        Spacer()
                        Text(type)
                            .font(.caption)
                            .foregroundStyle(typeBadgeColors.content)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(typeBadgeColors.fill, in: Capsule())
                    }
                }
                if let title {
                    Text(verbatim: title)
                        .font(.title2)
                        .foregroundStyle(.primary)
                }
                if let subtitle {
                    Text(verbatim: subtitle)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                Text("\(date) · \(time)")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                if let resource {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("Resource: ")
                            .foregroundStyle(.secondary)
                        resource
                            .foregroundStyle(.primary)
                    }
                    .font(.system(size: 14))
                }
                if option || maintenance || completed {
                    HStack(spacing: 8) {
                        if option {
                            statusBadge("Option", colors: PlannerPalette.calendarEventColors(for: .option))
                        }
                        if maintenance {
                            statusBadge(
                                "Maintenance",
                                colors: PlannerPalette.calendarEventColors(for: .maintenance)
                            )
                        }
                        if completed {
                            statusBadge("Completed", colors: PlannerPalette.calendarTypeBadgeColors(for: colorScheme))
                        }
                    }
                }
                if operatorMissing {
                    Text("No operator booked")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlannerPalette.cardFill(for: colorScheme),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }

        private var typeBadgeColors: PlannerCalendarEventColors {
            PlannerPalette.calendarTypeBadgeColors(for: colorScheme)
        }

        private func statusBadge(
            _ title: LocalizedStringKey,
            colors: PlannerCalendarEventColors
        ) -> some View {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(colors.fill, in: Capsule())
                .foregroundStyle(colors.content)
        }
    }

    private var resourceNamesText: Text? {
        guard event.eventType == 2 else {
            if let resourceName = event.resourceName?.trimmingCharacters(
                in: .whitespacesAndNewlines
            ), !resourceName.isEmpty {
                return Text(verbatim: resourceName)
            }
            return event.resourceID.map { Text(verbatim: "Resource \(String($0))") }
        }

        let resourceIDs = event.assignedResourceIDs.sorted()
        guard !resourceIDs.isEmpty else {
            guard let resourceName = event.resourceName, !resourceName.isEmpty else {
                return nil
            }
            return Text(verbatim: resourceName)
        }
        let names = resourceIDs.map { resourceID -> Text in
            if let resource = resources.first(where: { $0.id == resourceID }) {
                return plannerCalendarResourceNameText(resource)
            }
            if resourceID == event.resourceID, let resourceName = event.resourceName {
                return Text(verbatim: resourceName)
            }
            return Text(verbatim: "Resource \(String(resourceID))")
        }
        guard let firstName = names.first else { return nil }
        return names.dropFirst().reduce(firstName) { result, name in
            result + Text(verbatim: ", ") + name
        }
    }

    private var shouldShowMissingOperatorWarning: Bool {
        guard [1, 5].contains(event.eventType ?? -1),
              event.bookedOperator?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
        else {
            return false
        }
        guard let invoiceStatus = event.invoiceStatus?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !invoiceStatus.isEmpty, invoiceStatus != "not_invoiced" else {
            return true
        }
        return false
    }
}

private struct PlannerCalendarEventDetailsHeader<Actions: View>: View {
    let title: Text
    let editLabel: LocalizedStringKey
    let editAccessibilityIdentifier: String
    let onBack: () -> Void
    let onEdit: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 24))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("Back")
            .accessibilityIdentifier("calendar.event.back")

            title
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)

            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.title3)
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(editLabel)
            .accessibilityIdentifier(editAccessibilityIdentifier)

            actions()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
    }
}

private struct PlannerCalendarEventTextSection: View {
    let title: LocalizedStringKey
    let text: String

    var body: some View {
        PlannerDetailCard(title: title) {
            Text(verbatim: text)
                .font(.body)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .textSelection(.enabled)
        }
    }
}

private struct PlannerCalendarEventDetailRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        PlannerCalendarEventDetailsRowLayout {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.body)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct PlannerCalendarEventDetailsRowLayout: Layout {
    private let labelFraction: CGFloat = 0.42
    private let spacing: CGFloat = 12

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard subviews.count == 2, let width = proposal.width else {
            return .zero
        }
        let labelWidth = (width - spacing) * labelFraction
        let valueWidth = width - spacing - labelWidth
        let labelSize = subviews[0].sizeThatFits(.init(width: labelWidth, height: nil))
        let valueSize = subviews[1].sizeThatFits(.init(width: valueWidth, height: nil))
        return CGSize(width: width, height: max(labelSize.height, valueSize.height))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard subviews.count == 2 else { return }
        let labelWidth = (bounds.width - spacing) * labelFraction
        let valueWidth = bounds.width - spacing - labelWidth
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY),
            proposal: .init(width: labelWidth, height: bounds.height)
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + labelWidth + spacing, y: bounds.minY),
            proposal: .init(width: valueWidth, height: bounds.height)
        )
    }
}
