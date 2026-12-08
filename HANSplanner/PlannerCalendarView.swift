import SwiftUI

private enum PlannerCalendarPeriod: String, CaseIterable, Identifiable {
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

private struct PlannerCalendarDayGroup: Identifiable {
    let date: Date
    let resourceGroups: [PlannerCalendarResourceGroup]

    var id: Date { date }
}

private struct PlannerCalendarResourceGroup: Identifiable {
    let resource: PlannerCalendarResource?
    let events: [PlannerCalendarEvent]

    var id: String { resource.map { "resource-\($0.id)" } ?? "unassigned" }
}

struct PlannerCalendarView: View {
    let session: PlannerSession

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

    private let api = PlannerAPI()

    init(session: PlannerSession) {
        self.session = session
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
        "\(selectedCompanyID ?? -1)-\(period.rawValue)-\(selectedRange.start.timeIntervalSince1970)"
    }

    var body: some View {
        NavigationStack {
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
            }
            .navigationDestination(for: Int.self) { eventID in
                if let event = events.first(where: { $0.id == eventID }) {
                    PlannerCalendarEventDetailsView(event: event)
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
                    selectedCompanyID = company.id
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
            Group {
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
                } else {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if let resourceError {
                            Text("Couldn’t load calendar resources: \(resourceError)")
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(groupedEvents) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(dayTitle(group.date))
                                    .font(.headline)
                                    .foregroundStyle(PlannerPalette.primary)
                                    .padding(.horizontal, 2)

                                ForEach(group.resourceGroups) { resourceGroup in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 8) {
                                            Text(resourceGroup.resource?.name ?? "Unassigned resource")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if let groupLabel = resourceGroup.resource?.groupLabel {
                                                Text(groupLabel)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(.horizontal, 2)

                                        ForEach(resourceGroup.events) { event in
                                            NavigationLink(value: event.id) {
                                                PlannerCalendarEventRow(event: event, locale: locale)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
        }
        .refreshable {
            await loadCalendar()
        }
    }

    private var groupedEvents: [PlannerCalendarDayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: events) { event in
            calendar.startOfDay(for: max(event.start, selectedRange.start))
        }
        return grouped.keys.sorted().map { date in
            let dayEvents = (grouped[date] ?? []).sorted { $0.start < $1.start }
            var resourceGroups = resources.compactMap { resource -> PlannerCalendarResourceGroup? in
                let matchingEvents = dayEvents.filter { event in
                    event.resourceID == resource.id
                        || (event.resourceID == nil && event.resourceName == resource.name)
                }
                guard !matchingEvents.isEmpty else { return nil }
                return PlannerCalendarResourceGroup(resource: resource, events: matchingEvents)
            }
            let unassignedEvents = dayEvents.filter { event in
                !resources.contains { resource in
                    event.resourceID == resource.id
                        || (event.resourceID == nil && event.resourceName == resource.name)
                }
            }
            if !unassignedEvents.isEmpty {
                resourceGroups.append(
                    PlannerCalendarResourceGroup(resource: nil, events: unassignedEvents)
                )
            }
            return PlannerCalendarDayGroup(
                date: date,
                resourceGroups: resourceGroups
            )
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

    private func dayTitle(_ date: Date) -> String {
        "\(weekdayTitle(date)), \(PlannerDateFormatting.displayDate(date, locale: locale))"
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
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let fetchedEvents = try await api.getCalendarEvents(
                session: session,
                companyID: companyID,
                start: selectedRange.start,
                end: selectedRange.end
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
}

private struct PlannerCalendarEventRow: View {
    let event: PlannerCalendarEvent
    let locale: Locale

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(timeText(event.start)) – \(timeText(event.end))")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 72, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                Text(event.displayTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if !event.displayMetadata.isEmpty {
                    Text(event.displayMetadata.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    if event.completed {
                        Label("Completed", systemImage: "checkmark.circle.fill")
                    }
                    if event.maintenance {
                        Label("Maintenance", systemImage: "wrench.and.screwdriver.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(alignment: .leading) {
            Capsule()
                .fill(PlannerPalette.primary)
                .frame(width: 3)
                .padding(.vertical, 10)
        }
        .accessibilityElement(children: .combine)
    }

    private func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}

private struct PlannerCalendarEventDetailsView: View {
    let event: PlannerCalendarEvent

    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                PlannerDetailCard(title: "Event") {
                    PlannerDetailRow(label: "Title", value: event.displayTitle)
                    PlannerDetailRow(label: "Start", value: dateTime(event.start))
                    PlannerDetailRow(label: "End", value: dateTime(event.end))
                    PlannerDetailRow(label: "Booking number", value: event.bookingNumber ?? "")
                    PlannerDetailRow(label: "Project number", value: event.projectNumber ?? "")
                    PlannerDetailRow(label: "Resource", value: event.resourceName ?? "")
                    PlannerDetailRow(label: "Account", value: event.accountName ?? "")
                    PlannerDetailRow(
                        label: "Status",
                        value: event.maintenance ? "Maintenance" : (event.completed ? "Completed" : "Scheduled")
                    )
                }

                if let description = event.descriptionText, !description.isEmpty {
                    PlannerDetailCard(title: "Description") {
                        PlannerDetailRow(label: "Details", value: description)
                    }
                }

                if let instructions = event.instructions, !instructions.isEmpty {
                    PlannerDetailCard(title: "Instructions") {
                        PlannerDetailRow(label: "Details", value: instructions)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle(event.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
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
