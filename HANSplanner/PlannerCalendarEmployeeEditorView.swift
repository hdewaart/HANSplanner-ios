import SwiftUI

struct PlannerCalendarEmployeeEditorView: View {
    let event: PlannerCalendarEvent?
    let resources: [PlannerCalendarResource]
    let selectedDate: Date
    let defaultStartMinutes: Int
    let workdayStartMinutes: Int?
    let workdayEndMinutes: Int?
    let onSave: (PlannerCalendarEvent?, Date, Date, Int, Int) async throws -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var end: Date
    @State private var selectedResourceID: Int?
    @State private var worktype: Int
    @State private var fullWorkday = false
    @State private var validationMessage: String?
    @State private var saveError: String?
    @State private var isSaving = false

    init(
        event: PlannerCalendarEvent?,
        resources: [PlannerCalendarResource],
        selectedDate: Date,
        defaultStartMinutes: Int,
        workdayStartMinutes: Int?,
        workdayEndMinutes: Int?,
        onSave: @escaping (PlannerCalendarEvent?, Date, Date, Int, Int) async throws -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.event = event
        self.resources = resources
        self.selectedDate = selectedDate
        self.defaultStartMinutes = defaultStartMinutes
        self.workdayStartMinutes = workdayStartMinutes
        self.workdayEndMinutes = workdayEndMinutes
        self.onSave = onSave
        self.onConflict = onConflict

        let calendar = Calendar.current
        let initialStart = event?.start ?? calendar.date(
            bySettingHour: defaultStartMinutes / 60,
            minute: defaultStartMinutes % 60,
            second: 0,
            of: selectedDate
        ) ?? selectedDate
        let initialEnd = event?.end ?? calendar.date(byAdding: .hour, value: 1, to: initialStart)
            ?? initialStart.addingTimeInterval(3600)
        _start = State(initialValue: initialStart)
        _end = State(initialValue: initialEnd)
        _selectedResourceID = State(initialValue: event?.resourceID)
        _worktype = State(initialValue: event?.worktype ?? 0)
        _fullWorkday = State(
            initialValue: plannerCalendarIsFullWorkday(
                start: initialStart,
                end: initialEnd,
                workdayStartMinutes: workdayStartMinutes,
                workdayEndMinutes: workdayEndMinutes
            )
        )
    }

    var body: some View {
        Form {
            Section("Employee event") {
                if resourceOptions.isEmpty {
                    LabeledContent("Employee") {
                        if let resourceName = event?.resourceName {
                            Text(verbatim: resourceName)
                        } else {
                            Text("Unavailable")
                        }
                    }
                } else {
                    Picker("Employee", selection: $selectedResourceID) {
                        ForEach(resourceOptions) { resource in
                            plannerCalendarResourceNameText(resource)
                                .tag(Optional(resource.id))
                        }
                    }
                }

                Picker("Type", selection: $worktype) {
                    Text("Work").tag(0)
                    Text("Vacation").tag(1)
                    Text("Illness").tag(2)
                    Text("Other").tag(3)
                }

                Toggle("Full workday", isOn: fullWorkdayBinding)
                    .disabled(workdayStartMinutes == nil || workdayEndMinutes == nil)
                if workdayStartMinutes == nil || workdayEndMinutes == nil {
                    Text("Set both workday times in Settings to use this option.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                DatePicker("Start", selection: $start)
                DatePicker("End", selection: $end)
            }

            if event?.updatedAt == nil && event != nil {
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
        .navigationTitle(LocalizedStringKey(
            event == nil ? "Create employee event" : "Edit employee event"
        ))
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
                .disabled(
                    isSaving ||
                        (event != nil && event?.updatedAt == nil) ||
                        selectedResourceID == nil
                )
                .accessibilityIdentifier("calendar.employee.save")
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onChange(of: start) { _, _ in
            fullWorkday = plannerCalendarIsFullWorkday(
                start: start,
                end: end,
                workdayStartMinutes: workdayStartMinutes,
                workdayEndMinutes: workdayEndMinutes
            )
        }
        .onChange(of: end) { _, _ in
            fullWorkday = plannerCalendarIsFullWorkday(
                start: start,
                end: end,
                workdayStartMinutes: workdayStartMinutes,
                workdayEndMinutes: workdayEndMinutes
            )
        }
    }

    private var resourceOptions: [PlannerCalendarResource] {
        var options = resources.filter { $0.category == 1 && $0.allowEditing != false }
        if options.isEmpty && resources.allSatisfy({ $0.category == nil }) {
            options = resources.filter { $0.allowEditing != false }
        }
        if let currentResourceID = event?.resourceID,
           let currentResource = resources.first(where: { $0.id == currentResourceID }),
           !options.contains(currentResource) {
            options.append(currentResource)
        }
        return options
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

    private func save() {
        guard !isSaving else { return }
        guard let selectedResourceID else {
            validationMessage = "Select an employee before saving."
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
                try await onSave(event, start, end, selectedResourceID, worktype)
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
