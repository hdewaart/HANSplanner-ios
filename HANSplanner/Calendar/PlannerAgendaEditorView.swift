import SwiftUI

struct PlannerAgendaEditorView: View {
    let resources: [PlannerCalendarResource]
    let event: PlannerCalendarEvent?
    let onSave: (String, String, Date, Date, [Int], Bool, Bool, Bool) async throws -> Void
    let onConflict: (String) -> Void
    let workdayStartMinutes: Int?
    let workdayEndMinutes: Int?

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var descriptionText = ""
    @State private var start: Date
    @State private var end: Date
    @State private var fullWorkday = false
    @State private var maintenance: Bool
    @State private var blockOperator: Bool
    @State private var hideRemarks: Bool
    @State private var selectedResourceIDs: [Int]
    @State private var validationMessage: String?
    @State private var saveError: String?
    @State private var isSaving = false

    init(
        resources: [PlannerCalendarResource],
        event: PlannerCalendarEvent?,
        selectedDate: Date,
        defaultStartMinutes: Int,
        workdayStartMinutes: Int? = nil,
        workdayEndMinutes: Int? = nil,
        onSave: @escaping (String, String, Date, Date, [Int], Bool, Bool, Bool) async throws -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.resources = resources
        self.event = event
        self.onSave = onSave
        self.onConflict = onConflict
        self.workdayStartMinutes = workdayStartMinutes
        self.workdayEndMinutes = workdayEndMinutes
        let calendar = Calendar.current
        let startMinutes = min(max(defaultStartMinutes, 0), 24 * 60 - 1)
        let dayStart = calendar.startOfDay(for: selectedDate)
        let defaultStart = calendar.date(
            byAdding: .minute,
            value: startMinutes,
            to: dayStart
        ) ?? selectedDate
        let initialStart = event?.start ?? defaultStart
        _title = State(initialValue: event?.title ?? "")
        _descriptionText = State(initialValue: event?.descriptionText ?? "")
        _start = State(initialValue: initialStart)
        let initialEnd = event?.end
            ?? calendar.date(byAdding: .hour, value: 1, to: initialStart)
            ?? initialStart.addingTimeInterval(3_600)
        _end = State(initialValue: initialEnd)
        _fullWorkday = State(
            initialValue: plannerCalendarIsFullWorkday(
                start: initialStart,
                end: initialEnd,
                workdayStartMinutes: workdayStartMinutes,
                workdayEndMinutes: workdayEndMinutes
            )
        )
        _maintenance = State(initialValue: event?.maintenance ?? false)
        _blockOperator = State(initialValue: event?.blockOperator ?? false)
        _hideRemarks = State(initialValue: event?.hideRemarks ?? false)
        var initialResourceIDs = (event?.assignedResources ?? "")
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .reduce(into: [Int]()) { ids, id in
                if !ids.contains(id) { ids.append(id) }
            }
        if let primaryResourceID = event?.resourceID,
           !initialResourceIDs.contains(primaryResourceID) {
            initialResourceIDs.insert(primaryResourceID, at: 0)
        }
        if initialResourceIDs.isEmpty, let firstResourceID = resources.first?.id {
            initialResourceIDs = [firstResourceID]
        }
        _selectedResourceIDs = State(initialValue: initialResourceIDs)
    }

    var body: some View {
        Form {
            Section("Resources") {
                HStack(spacing: 12) {
                    if resources.isEmpty && event == nil {
                        Text("No editable resources are available.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        PlannerDropdownField(
                            title: "Resources",
                            selection: resourceSelectionSummary,
                            emptySelectionLabel: "Select resources"
                        ) {
                            ForEach(resources) { resource in
                                Button {
                                    setResourceSelected(
                                        resource.id,
                                        selected: !selectedResourceIDs.contains(resource.id)
                                    )
                                } label: {
                                    if selectedResourceIDs.contains(resource.id) {
                                        Label(resource.name, systemImage: "checkmark")
                                    } else {
                                        Text(resource.name)
                                    }
                                }
                            }
                            ForEach(
                                selectedResourceIDs.filter { id in
                                    !resources.contains { $0.id == id }
                                },
                                id: \.self
                            ) { resourceID in
                                Button {
                                    setResourceSelected(resourceID, selected: false)
                                } label: {
                                    Label(
                                        "Unavailable resource \(String(resourceID))",
                                        systemImage: "checkmark"
                                    )
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Toggle("Maintenance", isOn: $maintenance)
                        .fixedSize(horizontal: true, vertical: false)
                }
                if selectedResourceIDs.isEmpty {
                    Text("Select at least one resource.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section("Schedule") {
                DatePicker("Start", selection: $start)
                DatePicker("End", selection: $end)
                Toggle("Full workday", isOn: fullWorkdayBinding)
                    .disabled(workdayStartMinutes == nil || workdayEndMinutes == nil)
                if workdayStartMinutes == nil || workdayEndMinutes == nil {
                    Text("Set both workday times in Settings to use this option.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Details") {
                TextField("Title", text: $title)
                    .textInputAutocapitalization(.sentences)
                    .onChange(of: title) { _, value in
                        if value.count > 100 {
                            title = String(value.prefix(100))
                        }
                    }
                TextField("Description", text: $descriptionText, axis: .vertical)
                    .lineLimit(3...6)
                    .onChange(of: descriptionText) { _, value in
                        if value.count > 100 {
                            descriptionText = String(value.prefix(100))
                        }
                    }
                HStack(spacing: 12) {
                    Toggle("Block operator", isOn: $blockOperator)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Toggle("Hide remarks", isOn: $hideRemarks)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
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
        .navigationTitle(LocalizedStringKey(event == nil ? "New agenda event" : "Edit agenda event"))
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
                    isSaving
                        || (resources.isEmpty && (event == nil || selectedResourceIDs.isEmpty))
                )
                .accessibilityIdentifier("calendar.agenda.save")
            }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func setResourceSelected(_ resourceID: Int, selected: Bool) {
        if selected {
            if !selectedResourceIDs.contains(resourceID) {
                selectedResourceIDs.append(resourceID)
            }
        } else {
            selectedResourceIDs.removeAll { $0 == resourceID }
        }
    }

    private var resourceSelectionSummary: String {
        selectedResourceIDs.map { resourceID in
            resources.first(where: { $0.id == resourceID })?.name
                ?? "Unavailable resource \(resourceID)"
        }
        .joined(separator: ", ")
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
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            validationMessage = "Enter a title."
            return
        }
        guard !selectedResourceIDs.isEmpty else {
            validationMessage = "Select at least one resource."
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
        guard end.timeIntervalSince(start) <= 24 * 60 * 60 else {
            validationMessage = "Agenda events cannot be longer than 24 hours."
            return
        }

        validationMessage = nil
        saveError = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await onSave(
                    title.trimmingCharacters(in: .whitespacesAndNewlines),
                    descriptionText.trimmingCharacters(in: .whitespacesAndNewlines),
                    start,
                    end,
                    selectedResourceIDs,
                    maintenance,
                    blockOperator,
                    hideRemarks
                )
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
