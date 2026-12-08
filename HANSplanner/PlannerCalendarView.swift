import SwiftUI

enum PlannerCalendarPeriod: String, CaseIterable, Identifiable {
    case day
    case week
    case month

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    fileprivate func range(containing date: Date) -> PlannerCalendarDateRange {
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

private struct PlannerCalendarDateRange {
    let start: Date
    let end: Date
}

struct PlannerCalendarView: View {
    let session: PlannerSession
    let defaultPeriod: PlannerCalendarPeriod
    let defaultStartMinutes: Int
    let hiddenResourceIDs: Set<Int>
    let showDeletedEvents: Bool

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedCompanyID: Int?
    @State private var selectedDate = Date()
    @State private var period: PlannerCalendarPeriod = .week
    @State private var events: [PlannerCalendarEvent] = []
    @State private var resources: [PlannerCalendarResource] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var resourceError: String?
    @State private var calendarMutationError: String?
    @State private var isSavingCalendarEvent = false
    @State private var isPresentingAgendaEditor = false
    @State private var agendaEventToEdit: PlannerCalendarEvent?
    @State private var pendingAgendaConflict: String?
    @State private var navigationPath = NavigationPath()

    private let api = PlannerAPI()

    init(
        session: PlannerSession,
        defaultPeriod: PlannerCalendarPeriod = .week,
        defaultStartMinutes: Int = 8 * 60,
        hiddenResourceIDs: Set<Int> = [],
        showDeletedEvents: Bool = false
    ) {
        self.session = session
        self.defaultPeriod = defaultPeriod
        self.defaultStartMinutes = defaultStartMinutes
        self.hiddenResourceIDs = hiddenResourceIDs
        self.showDeletedEvents = showDeletedEvents
        _period = State(initialValue: defaultPeriod)
        _selectedCompanyID = State(
            initialValue: session.activeCompany?.id ?? session.companies.first?.id
        )
    }

    private var selectedCompany: PlannerCompany? {
        session.companies.first { $0.id == selectedCompanyID }
    }

    private var selectedRange: PlannerCalendarDateRange {
        period.range(containing: selectedDate)
    }

    private var loadKey: String {
        "\(selectedCompanyID ?? -1)-\(period.rawValue)-\(selectedRange.start.timeIntervalSince1970)-deleted:\(showDeletedEvents)"
    }

    private var visibleResources: [PlannerCalendarResource] {
        resources.filter { !hiddenResourceIDs.contains($0.id) }
    }

    private var visibleEvents: [PlannerCalendarEvent] {
        let hiddenNames = Set(
            resources
                .filter { hiddenResourceIDs.contains($0.id) }
                .map(\.name)
        )
        return events.filter { event in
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

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 12) {
                dateControls
                    .padding(.horizontal, 16)

                Picker("Calendar period", selection: $period) {
                    ForEach(PlannerCalendarPeriod.allCases) { value in
                        Text(value.title).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("calendar.period")
                .padding(.horizontal, 16)

                eventContent
            }
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if session.companies.count > 1 {
                    ToolbarItem(placement: .topBarTrailing) {
                        companyPicker
                    }
                } else if let selectedCompany {
                    ToolbarItem(placement: .topBarTrailing) {
                        HStack(spacing: 6) {
                            PlannerCompanyLogo(company: selectedCompany)
                            Text(selectedCompany.shortName.isEmpty ? selectedCompany.name : selectedCompany.shortName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        agendaEventToEdit = nil
                        isPresentingAgendaEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Create agenda event")
                    .accessibilityIdentifier("calendar.createAgenda")
                    .disabled(selectedCompanyID == nil || resources.isEmpty || isLoading)
                }
            }
            .navigationDestination(for: Int.self) { eventID in
                if let event = events.first(where: { $0.id == eventID }) {
                    PlannerCalendarEventDetailsView(event: event) {
                        agendaEventToEdit = event
                        isPresentingAgendaEditor = true
                    }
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
        }
        .alert(
            "Couldn’t update calendar item",
            isPresented: Binding(
                get: { calendarMutationError != nil },
                set: { if !$0 { calendarMutationError = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                calendarMutationError = nil
            }
        } message: {
            Text(calendarMutationError ?? "")
        }
        .onChange(of: defaultPeriod) { _, newPeriod in
            period = newPeriod
        }
        .sheet(
            isPresented: $isPresentingAgendaEditor,
            onDismiss: {
                agendaEventToEdit = nil
                guard let conflict = pendingAgendaConflict else { return }
                pendingAgendaConflict = nil
                Task {
                    await loadCalendar()
                    calendarMutationError = conflict
                }
            }
        ) {
            NavigationStack {
                PlannerAgendaEditorView(
                    resources: resources,
                    event: agendaEventToEdit,
                    selectedDate: selectedDate,
                    defaultStartMinutes: defaultStartMinutes
                ) { title, description, start, end, resourceIDs in
                    try await saveAgendaEvent(
                        event: agendaEventToEdit,
                        title: title,
                        description: description,
                        start: start,
                        end: end,
                        resourceIDs: resourceIDs
                    )
                } onConflict: { message in
                    pendingAgendaConflict = message
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var dateControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button {
                    selectedDate = period.advance(selectedDate, by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Previous period")
                .accessibilityIdentifier("calendar.previous")

                Spacer(minLength: 0)
                Text(rangeTitle)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)

                Button {
                    selectedDate = period.advance(selectedDate, by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Next period")
                .accessibilityIdentifier("calendar.next")
            }

            HStack {
                Button("Today") {
                    selectedDate = Date()
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("calendar.today")
                Spacer()
            }
        }
    }

    private var companyPicker: some View {
        Menu {
            ForEach(session.companies) { company in
                Button {
                    if company.id != selectedCompanyID {
                        events = []
                        resources = []
                        errorMessage = nil
                        resourceError = nil
                        selectedCompanyID = company.id
                    }
                } label: {
                    if company.id == selectedCompanyID {
                        Label(company.name, systemImage: "checkmark")
                    } else {
                        Text(company.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                PlannerCompanyLogo(company: selectedCompany)
                Image(systemName: "building.2")
            }
        }
        .accessibilityLabel("Select company")
    }

    private var eventContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if isLoading && events.isEmpty {
                    ProgressView("Loading calendar…")
                        .frame(maxWidth: .infinity, minHeight: 180)
                } else if let errorMessage, events.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load calendar", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try again") {
                            Task { await loadCalendar() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(minHeight: 220)
                } else if events.isEmpty {
                    ContentUnavailableView(
                        "No events",
                        systemImage: "calendar",
                        description: Text("There are no events in this period.")
                    )
                    .frame(minHeight: 220)
                } else if visibleEvents.isEmpty {
                    ContentUnavailableView(
                        "No visible events",
                        systemImage: "eye.slash",
                        description: Text("All events belong to hidden resources. Change this in Settings.")
                    )
                    .frame(minHeight: 220)
                } else {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    if let resourceError {
                        Text("Couldn’t load calendar resources: \(resourceError)")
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
                        period: period,
                        start: selectedRange.start,
                        end: selectedRange.end,
                        initialScrollDate: selectedDate,
                        defaultStartMinutes: defaultStartMinutes,
                        locale: locale,
                        isSaving: isSavingCalendarEvent,
                        onEventSelected: { navigationPath.append($0.id) },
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
                }
            }
            .padding(.vertical, 8)
        }
        .refreshable {
            await loadCalendar()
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

    private func loadCalendar() async {
        guard let companyID = selectedCompanyID else {
            events = []
            resources = []
            errorMessage = "Select a company to load its calendar."
            resourceError = nil
            return
        }

        isLoading = true
        errorMessage = nil
        resourceError = nil
        defer { isLoading = false }

        do {
            let fetchedEvents = try await api.getCalendarEvents(
                session: session,
                companyID: companyID,
                start: selectedRange.start,
                end: selectedRange.end,
                showDeletedEvents: showDeletedEvents
            )
            guard !Task.isCancelled else { return }
            events = fetchedEvents
                .filter {
                    $0.start < selectedRange.end &&
                        ($0.end > selectedRange.start || $0.start >= selectedRange.start)
                }
                .sorted { $0.start < $1.start }
            do {
                resources = try await api.getCalendarResources(
                    session: session,
                    companyID: companyID
                )
                resourceError = nil
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                resources = []
                resourceError = error.localizedDescription
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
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

    private func saveAgendaEvent(
        event: PlannerCalendarEvent?,
        title: String,
        description: String,
        start: Date,
        end: Date,
        resourceIDs: [Int]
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
                resourceIDs: resourceIDs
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
    let onEdit: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PlannerDetailCard(title: "Event") {
                    PlannerDetailRow(label: "Title", value: event.detailsTitle)
                    PlannerDetailRow(label: "Start", value: dateTime(event.start))
                    PlannerDetailRow(label: "End", value: dateTime(event.end))
                    PlannerDetailRow(label: "Booking number", value: event.bookingNumber ?? "")
                    PlannerDetailRow(label: "Project number", value: event.projectNumber ?? "")
                    PlannerDetailRow(label: "Resource", value: event.resourceName ?? "")
                    PlannerDetailRow(label: "Account", value: event.accountName ?? "")
                    PlannerDetailRow(label: "Status", value: event.calendarStatusText(today: Date()))
                }

                if let description = event.descriptionText, !description.isEmpty {
                    PlannerDetailCard(title: "Description") {
                        PlannerDetailRow(label: "Details", value: description)
                    }
                }

                if let instructions = event.plainInstructions {
                    PlannerDetailCard(title: "Instructions") {
                        PlannerDetailRow(label: "Details", value: instructions)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle(event.detailsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if event.eventType == 2 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit", action: onEdit)
                        .accessibilityIdentifier("calendar.agenda.edit")
                }
            }
        }
    }

    private func dateTime(_ date: Date) -> String {
        let dateText = PlannerDateFormatting.displayDate(date, locale: locale)
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return "\(dateText) \(formatter.string(from: date))"
    }
}
