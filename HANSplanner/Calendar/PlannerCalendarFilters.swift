import SwiftUI

struct PlannerCalendarFilters: Equatable {
    var operatorID: Int? = nil
    var eventType: Int? = nil
    var accountID: Int? = nil
    var startDate: Date? = nil
    var endDate: Date? = nil

    var isActive: Bool {
        operatorID != nil || eventType != nil || accountID != nil ||
            startDate != nil || endDate != nil
    }

    var hasValidDateRange: Bool {
        guard let startDate, let endDate else { return true }
        return startDate <= endDate
    }

    func matches(_ event: PlannerCalendarEvent, calendar: Calendar = .current) -> Bool {
        guard hasValidDateRange else { return false }

        let matchesOperator = operatorID == nil ||
            event.bookedOperatorID == operatorID ||
            (event.eventType == 3 && event.resourceID == operatorID)
        let matchesType = eventType == nil || event.eventType == eventType
        let matchesAccount = accountID == nil || event.accountID == accountID

        let rangeStart = startDate.map { calendar.startOfDay(for: $0) }
        let rangeEnd = endDate.flatMap { date in
            calendar.date(
                byAdding: .day,
                value: 1,
                to: calendar.startOfDay(for: date)
            )
        }
        let matchesDateRange = (rangeStart.map { event.end > $0 } ?? true) &&
            (endDate == nil || rangeEnd.map { event.start < $0 } == true)

        return matchesOperator && matchesType && matchesAccount && matchesDateRange
    }
}

private struct PlannerCalendarFilterOption: Identifiable {
    let id: Int
    let title: String
}

struct PlannerCalendarFiltersSheet: View {
    let events: [PlannerCalendarEvent]
    let resources: [PlannerCalendarResource]
    let onApply: (PlannerCalendarFilters) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftFilters: PlannerCalendarFilters

    init(
        filters: PlannerCalendarFilters,
        events: [PlannerCalendarEvent],
        resources: [PlannerCalendarResource],
        onApply: @escaping (PlannerCalendarFilters) -> Void
    ) {
        self.events = events
        self.resources = resources
        self.onApply = onApply
        _draftFilters = State(initialValue: filters)
    }

    private var operatorOptions: [PlannerCalendarFilterOption] {
        var names: [Int: String] = [:]
        resources
            .filter { $0.category == 1 }
            .forEach { names[$0.id] = $0.name }
        for event in events {
            if let operatorID = event.bookedOperatorID {
                if let name = event.bookedOperator, !name.isEmpty {
                    names[operatorID] = name
                } else {
                    names[operatorID] = "Operator \(operatorID)"
                }
            }
            if event.eventType == 3, let resourceID = event.resourceID {
                names[resourceID] = event.resourceName ?? "Operator \(resourceID)"
            }
        }
        return names.map { PlannerCalendarFilterOption(id: $0.key, title: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private var accountOptions: [PlannerCalendarFilterOption] {
        var names: [Int: String] = [:]
        for event in events {
            if let accountID = event.accountID {
                if let name = event.accountName, !name.isEmpty {
                    names[accountID] = name
                } else {
                    names[accountID] = "Account \(accountID)"
                }
            }
        }
        return names.map { PlannerCalendarFilterOption(id: $0.key, title: $0.value) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private var eventTypeOptions: [PlannerCalendarFilterOption] {
        [
            PlannerCalendarFilterOption(id: 1, title: "Room booking"),
            PlannerCalendarFilterOption(id: 5, title: "Equipment"),
            PlannerCalendarFilterOption(id: 2, title: "Agenda"),
            PlannerCalendarFilterOption(id: 3, title: "Employee")
        ]
    }

    var body: some View {
        Form {
            Section("Resources and operators") {
                Picker("Operator", selection: $draftFilters.operatorID) {
                    Text("All").tag(Int?.none)
                    ForEach(operatorOptions) { option in
                        Text(option.title).tag(Int?.some(option.id))
                    }
                }
            }
            Section("Event display") {
                Picker("Event type", selection: $draftFilters.eventType) {
                    Text("All").tag(Int?.none)
                    ForEach(eventTypeOptions) { option in
                        Text(option.title).tag(Int?.some(option.id))
                    }
                }
            }
            Section("Relations") {
                Picker("Account", selection: $draftFilters.accountID) {
                    Text("All").tag(Int?.none)
                    ForEach(accountOptions) { option in
                        Text(option.title).tag(Int?.some(option.id))
                    }
                }
            }
            Section("Date range") {
                Toggle(
                    "Start date",
                    isOn: dateEnabledBinding(for: \.startDate)
                )
                if draftFilters.startDate != nil {
                    DatePicker(
                        "From",
                        selection: dateBinding(for: \.startDate),
                        displayedComponents: .date
                    )
                }
                Toggle(
                    "End date",
                    isOn: dateEnabledBinding(for: \.endDate)
                )
                if draftFilters.endDate != nil {
                    DatePicker(
                        "Through",
                        selection: dateBinding(for: \.endDate),
                        displayedComponents: .date
                    )
                }
                if !draftFilters.hasValidDateRange {
                    Text("The end date must not be before the start date.")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Calendar filters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") { draftFilters = PlannerCalendarFilters() }
                    .disabled(!draftFilters.isActive)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") {
                    onApply(draftFilters)
                    dismiss()
                }
                .disabled(!draftFilters.hasValidDateRange)
            }
        }
    }

    private func dateEnabledBinding(
        for keyPath: WritableKeyPath<PlannerCalendarFilters, Date?>
    ) -> Binding<Bool> {
        Binding(
            get: { draftFilters[keyPath: keyPath] != nil },
            set: { enabled in
                draftFilters[keyPath: keyPath] = enabled
                    ? draftFilters[keyPath: keyPath] ?? Calendar.current.startOfDay(for: Date())
                    : nil
            }
        )
    }

    private func dateBinding(
        for keyPath: WritableKeyPath<PlannerCalendarFilters, Date?>
    ) -> Binding<Date> {
        Binding(
            get: { draftFilters[keyPath: keyPath] ?? Calendar.current.startOfDay(for: Date()) },
            set: { draftFilters[keyPath: keyPath] = $0 }
        )
    }
}
