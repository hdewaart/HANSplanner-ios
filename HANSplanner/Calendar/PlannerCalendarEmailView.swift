import SwiftUI

enum PlannerCalendarEmailKind: String, Identifiable {
    case projectBookings = "confirmation"
    case jobsForOperator = "jobs_for_operator"

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .projectBookings: "Project bookings"
        case .jobsForOperator: "Jobs for operator"
        }
    }
}

struct PlannerCalendarEmailView: View {
    let event: PlannerCalendarEvent
    let kind: PlannerCalendarEmailKind
    let session: PlannerSession
    let companyID: Int
    let api: PlannerAPI
    let onSent: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var to: String
    @State private var cc: String
    @State private var bcc: String
    @State private var mailInfo: String
    @State private var includeDateRange = true
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var operatorChoices: [PlannerCalendarOperatorChoice] = []
    @State private var selectedOperators: [String] = []
    @State private var mediaItems: [PlannerCalendarProjectMediaItem] = []
    @State private var selectedMediaIDs: [Int] = []
    @State private var isLoadingOperators = false
    @State private var isLoadingMedia = false
    @State private var isSending = false
    @State private var errorMessage: String?

    init(
        event: PlannerCalendarEvent,
        kind: PlannerCalendarEmailKind,
        session: PlannerSession,
        companyID: Int,
        api: PlannerAPI,
        onSent: @escaping (String) -> Void
    ) {
        self.event = event
        self.kind = kind
        self.session = session
        self.companyID = companyID
        self.api = api
        self.onSent = onSent
        _to = State(initialValue: Self.normalizedRecipients(event.mailTo))
        _cc = State(initialValue: Self.normalizedRecipients(event.mailCc))
        _bcc = State(initialValue: Self.normalizedRecipients(event.mailBcc))
        _mailInfo = State(initialValue: event.mailInfo ?? "")
        _startDate = State(initialValue: event.start)
        _endDate = State(initialValue: event.end)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Recipients") {
                    TextField("To", text: $to, axis: .vertical)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("calendar.email.to")
                    TextField("CC", text: $cc, axis: .vertical)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("BCC", text: $bcc, axis: .vertical)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Message") {
                    TextField("Extra information", text: $mailInfo, axis: .vertical)
                        .lineLimit(3...8)
                }

                Section("Dates") {
                    Toggle("Include date range", isOn: $includeDateRange)
                    if includeDateRange {
                        DatePicker("Start date", selection: $startDate, displayedComponents: .date)
                        DatePicker("End date", selection: $endDate, displayedComponents: .date)
                    }
                }

                if kind == .jobsForOperator {
                    Section("Operators") {
                        if isLoadingOperators {
                            ProgressView()
                        } else if operatorChoices.isEmpty {
                            Text("No operators found.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(operatorChoices) { choice in
                                Toggle(choice.label, isOn: operatorBinding(for: choice.value))
                            }
                        }
                    }
                }

                if event.projectID != nil {
                    Section("Attachments") {
                        if isLoadingMedia {
                            ProgressView()
                        } else if mediaItems.isEmpty {
                            Text("No files in this project.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(mediaItems) { item in
                                Toggle(isOn: mediaBinding(for: item.id)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: item.title)
                                        if let detail = mediaDetail(item) {
                                            Text(verbatim: detail)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(verbatim: errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send", action: send)
                        .disabled(isSending)
                        .accessibilityIdentifier("calendar.email.send")
                }
            }
            .task(id: operatorLoadKey) {
                await loadOperators()
            }
            .task {
                await loadMedia()
            }
        }
    }

    private var operatorLoadKey: String {
        guard kind == .jobsForOperator else { return "none" }
        return "\(includeDateRange)-\(apiDate(startDate))-\(apiDate(endDate))"
    }

    private func operatorBinding(for value: String) -> Binding<Bool> {
        Binding(
            get: { selectedOperators.contains(value) },
            set: { isOn in
                if isOn {
                    if !selectedOperators.contains(value) { selectedOperators.append(value) }
                } else {
                    selectedOperators.removeAll { $0 == value }
                }
            }
        )
    }

    private func mediaBinding(for id: Int) -> Binding<Bool> {
        Binding(
            get: { selectedMediaIDs.contains(id) },
            set: { isOn in
                if isOn {
                    if !selectedMediaIDs.contains(id) { selectedMediaIDs.append(id) }
                } else {
                    selectedMediaIDs.removeAll { $0 == id }
                }
            }
        )
    }

    private func mediaDetail(_ item: PlannerCalendarProjectMediaItem) -> String? {
        var parts: [String] = []
        if let ext = item.extensionName?.trimmingCharacters(in: .whitespacesAndNewlines), !ext.isEmpty {
            parts.append(ext.uppercased())
        }
        if let bytes = item.sizeBytes {
            parts.append(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func loadOperators() async {
        guard kind == .jobsForOperator else { return }
        isLoadingOperators = true
        defer { isLoadingOperators = false }
        do {
            let choices = try await api.getCalendarOperatorChoices(
                session: session,
                companyID: companyID,
                eventID: event.id,
                startDate: includeDateRange ? apiDate(startDate) : nil,
                endDate: includeDateRange ? apiDate(endDate) : nil
            )
            operatorChoices = choices
            let valid = Set(choices.map(\.value))
            selectedOperators = selectedOperators.filter { valid.contains($0) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadMedia() async {
        guard let projectID = event.projectID else { return }
        isLoadingMedia = true
        defer { isLoadingMedia = false }
        do {
            let items = try await api.getCalendarProjectMedia(
                session: session,
                companyID: companyID,
                projectID: projectID
            )
            mediaItems = items
            selectedMediaIDs = items.map(\.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func send() {
        let recipients = Self.normalizedRecipients(to)
        guard !recipients.isEmpty else {
            errorMessage = String(
                localized: "Enter at least one recipient.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        if includeDateRange, endDate < startDate {
            errorMessage = String(
                localized: "The end date must be on or after the start date.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        errorMessage = nil
        isSending = true
        let payload: [String: Any] = [
            "eventId": event.id,
            "to": recipients,
            "cc": Self.normalizedRecipients(cc),
            "bcc": Self.normalizedRecipients(bcc),
            "mailInfo": mailInfo,
            "mailType": kind.rawValue,
            "startDate": includeDateRange ? apiDate(startDate) : "",
            "endDate": includeDateRange ? apiDate(endDate) : "",
            "operator": selectedOperators.first ?? "",
            "operators": selectedOperators,
            "mediaIds": selectedMediaIDs
        ]
        Task {
            do {
                let message = try await api.sendCalendarEventEmail(
                    session: session,
                    companyID: companyID,
                    payload: payload
                )
                onSent(message)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSending = false
        }
    }

    private func apiDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Splits comma- or semicolon-separated addresses, trims them, and removes duplicates.
    private static func normalizedRecipients(_ value: String?) -> String {
        let parts = (value ?? "")
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = parts.filter { seen.insert($0).inserted }
        return unique.joined(separator: ", ")
    }
}
