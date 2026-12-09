import SwiftUI

struct PlannerCalendarScheduleEditorView: View {
    let event: PlannerCalendarEvent
    let resources: [PlannerCalendarResource]
    let workdayStartMinutes: Int?
    let workdayEndMinutes: Int?
    let onSave: (Date, Date, Int) async throws -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var end: Date
    @State private var selectedResourceID: Int?
    @State private var fullWorkday = false
    @State private var validationMessage: String?
    @State private var saveError: String?
    @State private var isSaving = false

    init(
        event: PlannerCalendarEvent,
        resources: [PlannerCalendarResource],
        workdayStartMinutes: Int? = nil,
        workdayEndMinutes: Int? = nil,
        onSave: @escaping (Date, Date, Int) async throws -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.event = event
        self.resources = resources
        self.workdayStartMinutes = workdayStartMinutes
        self.workdayEndMinutes = workdayEndMinutes
        self.onSave = onSave
        self.onConflict = onConflict
        _start = State(initialValue: event.start)
        _end = State(initialValue: event.end)
        _selectedResourceID = State(initialValue: event.resourceID)
        _fullWorkday = State(
            initialValue: plannerCalendarIsFullWorkday(
                start: event.start,
                end: event.end,
                workdayStartMinutes: workdayStartMinutes,
                workdayEndMinutes: workdayEndMinutes
            )
        )
    }

    var body: some View {
        Form {
            Section {
                if resourceOptions.isEmpty {
                    LabeledContent("Resource") {
                        if let resourceName = event.resourceName {
                            Text(verbatim: resourceName)
                        } else {
                            Text("Unavailable")
                        }
                    }
                } else {
                    Picker("Resource", selection: $selectedResourceID) {
                        ForEach(resourceOptions) { resource in
                            plannerCalendarResourceNameText(resource)
                                .tag(Optional(resource.id))
                        }
                    }
                }
                if event.eventType == 3 {
                    Toggle("Full workday", isOn: fullWorkdayBinding)
                        .disabled(workdayStartMinutes == nil || workdayEndMinutes == nil)
                    if workdayStartMinutes == nil || workdayEndMinutes == nil {
                        Text("Set both workday times in Settings to use this option.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                DatePicker("Start", selection: $start)
                DatePicker("End", selection: $end)
            } header: {
                plannerCalendarLocalizedDetailsTitle(event)
            }

            if event.updatedAt == nil {
                Section {
                    Text("Reload the calendar before editing this item.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let validationMessage {
                Section {
                    Text(LocalizedStringKey(validationMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if let saveError {
                Section {
                    Text(LocalizedStringKey(saveError))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .disabled(isSaving)
        .navigationTitle("Edit schedule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
                .disabled(isSaving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    save()
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Save")
                    }
                }
                .disabled(isSaving || event.updatedAt == nil || selectedResourceID == nil)
                .accessibilityIdentifier("calendar.event.saveSchedule")
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private var fullWorkdayBinding: Binding<Bool> {
        Binding(
            get: { fullWorkday },
            set: { enabled in
                guard enabled else {
                    fullWorkday = false
                    return
                }
                guard let schedule = plannerCalendarApplyingFullWorkday(
                    start: start,
                    end: end,
                    workdayStartMinutes: workdayStartMinutes,
                    workdayEndMinutes: workdayEndMinutes
                ) else {
                    validationMessage = "Set valid workday times in Settings first."
                    return
                }
                start = schedule.start
                end = schedule.end
                fullWorkday = true
            }
        )
    }

    private var resourceOptions: [PlannerCalendarResource] {
        let category: Int
        switch event.eventType ?? -1 {
        case 1:
            category = 0
        case 3:
            category = 1
        case 5:
            category = 2
        default:
            return []
        }

        var options = resources.filter {
            $0.category == category && $0.allowEditing != false
        }
        if options.isEmpty && resources.allSatisfy({ $0.category == nil }) {
            options = resources.filter { $0.allowEditing != false }
        }
        if let currentResource = resources.first(where: { $0.id == event.resourceID }),
           !options.contains(currentResource) {
            options.append(currentResource)
        }
        return options
    }

    private func save() {
        guard !isSaving else { return }
        guard let selectedResourceID else {
            validationMessage = "Select a resource before saving."
            return
        }
        let calendar = Calendar.current
        guard calendar.component(.minute, from: start) % 15 == 0,
              calendar.component(.minute, from: end) % 15 == 0 else {
            validationMessage = "Start and end times must be on a 15-minute boundary."
            return
        }
        guard end > start else {
            validationMessage = "End time must be after start time."
            return
        }

        validationMessage = nil
        saveError = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await onSave(start, end, selectedResourceID)
                dismiss()
            } catch let error as PlannerAPIError {
                if case let .conflict(message) = error {
                    onConflict(message)
                    dismiss()
                } else {
                    saveError = error.localizedDescription
                }
            } catch {
                saveError = error.localizedDescription
            }
        }
    }
}
