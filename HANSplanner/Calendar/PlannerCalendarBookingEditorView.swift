import SwiftUI

struct PlannerCalendarBookingDraft {
    let eventType: Int
    let bookingNumber: Int
    let projectNumber: Int
    let projectID: Int?
    let facilityID: Int?
    let resourceID: Int
    let start: Date
    let end: Date
    let title: String
    let product: String
    let advertiser: String
    let description: String
    let option: Bool
    let maintenance: Bool
    let leadTimeMinutes: Int
    let bumperTimeMinutes: Int
    let cleanupTimeMinutes: Int
    let incrementBookingNumber: Bool
    let accountID: Int?
    let agencyID: Int?
    let productionCompanyID: Int?
    let rateID: Int?
}

private enum PlannerCalendarBookingPrompt: String, Identifiable {
    case copyBooking
    case copyProject
    case useNewBookingNumber

    var id: String { rawValue }
}

private enum PlannerCalendarRelationField: String, CaseIterable, Identifiable {
    case account
    case agency
    case productionCompany

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .account: return "Account"
        case .agency: return "Agency"
        case .productionCompany: return "Production company"
        }
    }
}

private enum PlannerCalendarBookingSheet: Identifiable {
    case bookingLookup
    case projectLookup
    case relationLookup(PlannerCalendarRelationField)
    case prompt(PlannerCalendarBookingPrompt)

    var id: String {
        switch self {
        case .bookingLookup: return "booking-lookup"
        case .projectLookup: return "project-lookup"
        case let .relationLookup(field): return "relation-lookup-\(field.id)"
        case let .prompt(prompt): return "prompt-\(prompt.id)"
        }
    }
}

struct PlannerCalendarBookingEditorView: View {
    let eventType: Int
    let resources: [PlannerCalendarResource]
    let selectedDate: Date
    let defaultStartMinutes: Int
    let searchBookings: (String, Int) async throws -> PlannerBookingChoices
    let previewNextBookingNumber: () async throws -> Int
    let searchProjects: (String, Int) async throws -> PlannerProjectPage
    let searchAdvertisers: (String) async throws -> [String]
    let loadProject: (Int) async throws -> PlannerProjectDetails
    let searchClients: (String, Int) async throws -> PlannerClientPage
    let loadRates: () async throws -> [PlannerRate]
    let loadFacilities: (Int) async throws -> [PlannerFacility]
    let onSave: (PlannerCalendarBookingDraft) async throws -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var activeSheet: PlannerCalendarBookingSheet?
    @State private var nextSheet: PlannerCalendarBookingSheet?
    @State private var bookingToCopy: PlannerBookingChoice?
    @State private var projectToCopy: PlannerProject?
    @State private var bookingNumber = ""
    @State private var projectNumber = ""
    @State private var selectedProjectNumber: String?
    @State private var projectID: Int?
    @State private var resourceID: Int?
    @State private var start: Date
    @State private var end: Date
    @State private var title = ""
    @State private var product = ""
    @State private var advertiser = ""
    @State private var advertiserOptions: [String] = []
    @State private var isLoadingAdvertisers = false
    @State private var advertiserLookupError: String?
    @State private var description = ""
    @State private var option = false
    @State private var maintenance = false
    @State private var leadTimeMinutes = 0
    @State private var bumperTimeMinutes = 0
    @State private var cleanupTimeMinutes = 0
    @State private var incrementBookingNumber = false
    @State private var accountID: Int?
    @State private var agencyID: Int?
    @State private var productionCompanyID: Int?
    @State private var rateID: Int?
    @State private var accountName: String?
    @State private var agencyName: String?
    @State private var productionCompanyName: String?
    @State private var facilityID: Int?
    @State private var facilities: [PlannerFacility] = []
    @State private var rates: [PlannerRate] = []
    @State private var isLoadingFacilities = false
    @State private var isLoadingRates = false
    @State private var facilityError: String?
    @State private var ratesError: String?
    @State private var facilityRetry = 0
    @State private var ratesRetry = 0
    @State private var isLoadingProjectDetails = false
    @State private var isLoadingBookingNumber = false
    @State private var isSaving = false
    @State private var validationMessage: String?
    @State private var saveError: String?
    @FocusState private var isAdvertiserFocused: Bool

    init(
        eventType: Int,
        resources: [PlannerCalendarResource],
        selectedDate: Date,
        defaultStartMinutes: Int,
        searchBookings: @escaping (String, Int) async throws -> PlannerBookingChoices,
        previewNextBookingNumber: @escaping () async throws -> Int,
        searchProjects: @escaping (String, Int) async throws -> PlannerProjectPage,
        searchAdvertisers: @escaping (String) async throws -> [String],
        loadProject: @escaping (Int) async throws -> PlannerProjectDetails,
        searchClients: @escaping (String, Int) async throws -> PlannerClientPage,
        loadRates: @escaping () async throws -> [PlannerRate],
        loadFacilities: @escaping (Int) async throws -> [PlannerFacility],
        onSave: @escaping (PlannerCalendarBookingDraft) async throws -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.eventType = eventType
        self.resources = resources
        self.selectedDate = selectedDate
        self.defaultStartMinutes = defaultStartMinutes
        self.searchBookings = searchBookings
        self.previewNextBookingNumber = previewNextBookingNumber
        self.searchProjects = searchProjects
        self.searchAdvertisers = searchAdvertisers
        self.loadProject = loadProject
        self.searchClients = searchClients
        self.loadRates = loadRates
        self.loadFacilities = loadFacilities
        self.onSave = onSave
        self.onConflict = onConflict

        let calendar = Calendar.current
        let initialStart = calendar.date(
            bySettingHour: defaultStartMinutes / 60,
            minute: defaultStartMinutes % 60,
            second: 0,
            of: selectedDate
        ) ?? selectedDate
        _start = State(initialValue: initialStart)
        _end = State(
            initialValue: calendar.date(byAdding: .hour, value: 1, to: initialStart)
                ?? initialStart.addingTimeInterval(3600)
        )
        let resourceCategory = eventType == 1 ? 0 : 2
        _resourceID = State(
            initialValue: resources.first {
                $0.category == resourceCategory && $0.allowEditing != false
            }?.id
        )
    }

    private var isRoomBooking: Bool { eventType == 1 }
    private var resourceCategory: Int { isRoomBooking ? 0 : 2 }
    private var resourceOptions: [PlannerCalendarResource] {
        resources.filter {
            $0.category == resourceCategory && $0.allowEditing != false
        }
    }

    var body: some View {
        Form {
            Section("References") {
                HStack {
                    TextField("Booking number", text: bookingNumberBinding)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("calendar.booking.number")
                    Button {
                        activeSheet = .bookingLookup
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search bookings")
                    .accessibilityIdentifier("calendar.booking.search")
                }
                Button("Use a new booking number") {
                    activeSheet = .prompt(.useNewBookingNumber)
                }
                .disabled(isSaving || isLoadingProjectDetails || isLoadingBookingNumber)

                HStack {
                    TextField("Project number", text: projectNumberBinding)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("calendar.project.number")
                    Button {
                        activeSheet = .projectLookup
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Search projects")
                    .accessibilityIdentifier("calendar.project.search")
                }
            }

            Section("Linked relations") {
                ForEach(PlannerCalendarRelationField.allCases) { field in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(field.title)
                                .font(.subheadline)
                            if let name = relationName(field) {
                                Text(verbatim: name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else if let id = relationID(field) {
                                Text("Relation #\(String(id))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text("Not selected")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Button("Choose") {
                            activeSheet = .relationLookup(field)
                        }
                        .accessibilityIdentifier("calendar.booking.relation.\(field.id)")
                        if relationID(field) != nil {
                            Button {
                                setRelation(nil, name: nil, for: field)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Clear selection")
                        }
                    }
                }
            }

            Section("Resource") {
                if resourceOptions.isEmpty {
                    if isRoomBooking {
                        Text("No editable room resources are available.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("No editable equipment resources are available.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Resource", selection: $resourceID) {
                        ForEach(resourceOptions) { resource in
                            plannerCalendarResourceNameText(resource)
                                .tag(Optional(resource.id))
                        }
                    }
                    .accessibilityIdentifier("calendar.booking.resource")
                }
                if isRoomBooking {
                    if isLoadingFacilities {
                        ProgressView("Loading facilities…")
                    } else if let facilityError {
                        Text(LocalizedStringKey(facilityError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Retry loading facilities") {
                            facilityRetry += 1
                        }
                    } else if !facilities.isEmpty {
                        Picker("Facility", selection: $facilityID) {
                            Text("No facility")
                                .tag(Optional<Int>.none)
                            ForEach(facilities) { facility in
                                Text(facility.name)
                                    .tag(Optional(facility.id))
                            }
                        }
                        .accessibilityIdentifier("calendar.booking.facility")
                    } else if resourceID != nil {
                        Text("No facilities are available for this room.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Rate") {
                if isLoadingRates {
                    ProgressView("Loading rates…")
                } else if let ratesError {
                    Text(LocalizedStringKey(ratesError))
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Button("Retry loading rates") {
                        ratesRetry += 1
                    }
                } else if rates.isEmpty {
                    Text("No rates are available.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Rate", selection: $rateID) {
                        Text("No rate")
                            .tag(Optional<Int>.none)
                        if let rateID, !rates.contains(where: { $0.id == rateID }) {
                            Text("Rate #\(String(rateID))")
                                .tag(Optional(rateID))
                        }
                        ForEach(rates) { rate in
                            Text(rate.name)
                                .tag(Optional(rate.id))
                        }
                    }
                    .accessibilityIdentifier("calendar.booking.rate")
                }
                Toggle("Option", isOn: $option)
            }

            Section("Schedule") {
                DatePicker("Start", selection: $start)
                DatePicker("End", selection: $end)
                Stepper(
                    "Lead time: \(durationText(leadTimeMinutes))",
                    value: $leadTimeMinutes,
                    in: 0...1425,
                    step: 15
                )
                Stepper(
                    "Bumper time: \(durationText(bumperTimeMinutes))",
                    value: $bumperTimeMinutes,
                    in: 0...1425,
                    step: 15
                )
                Stepper(
                    "Cleanup time: \(durationText(cleanupTimeMinutes))",
                    value: $cleanupTimeMinutes,
                    in: 0...1425,
                    step: 15
                )
            }

            Section("Booking details") {
                TextField("Product", text: $product)
                    .textInputAutocapitalization(.sentences)
                TextField("Title", text: $title)
                    .textInputAutocapitalization(.sentences)
                if isRoomBooking {
                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(2...5)
                }
                if isRoomBooking {
                    TextField("Advertiser", text: $advertiser)
                        .focused($isAdvertiserFocused)
                        .textInputAutocapitalization(.words)
                    if isAdvertiserFocused {
                        if isLoadingAdvertisers {
                            ProgressView("Loading advertisers...")
                        }
                        if let advertiserLookupError {
                            Text(verbatim: advertiserLookupError)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        ForEach(advertiserOptions, id: \.self) { option in
                            Button {
                                advertiser = option
                                isAdvertiserFocused = false
                            } label: {
                                Text(verbatim: option)
                            }
                            .buttonStyle(.plain)
                            .disabled(isSaving)
                        }
                        let query = advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !query.isEmpty && !advertiserOptions.contains(where: {
                            $0.caseInsensitiveCompare(query) == .orderedSame
                        }) {
                            Button {
                                advertiser = query
                                isAdvertiserFocused = false
                            } label: {
                                Label {
                                    Text("Create \"\(query)\"")
                                } icon: {
                                    PlannerAddIcon()
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(isSaving)
                        }
                        if !isLoadingAdvertisers && advertiserOptions.isEmpty && query.isEmpty {
                            Text("No advertiser suggestions")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Toggle("Maintenance", isOn: $maintenance)
            }

            if isLoadingProjectDetails {
                Section {
                    ProgressView("Loading project details…")
                }
            }
            if isLoadingBookingNumber {
                Section {
                    ProgressView("Getting the next booking number…")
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
        .disabled(isSaving || isLoadingProjectDetails || isLoadingBookingNumber)
        .navigationTitle(LocalizedStringKey(
            isRoomBooking ? "Create room booking" : "Create equipment event"
        ))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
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
                        isLoadingProjectDetails ||
                        isLoadingBookingNumber ||
                    isLoadingFacilities ||
                    resourceID == nil ||
                    resourceOptions.isEmpty
                )
                .accessibilityIdentifier("calendar.booking.save")
            }
        }
        .interactiveDismissDisabled(isSaving)
        .sheet(item: $activeSheet, onDismiss: presentNextSheet) { sheet in
            NavigationStack {
                switch sheet {
                case .bookingLookup:
                    PlannerCalendarBookingLookupView(searchBookings: searchBookings) { booking in
                        bookingNumber = String(booking.number)
                        incrementBookingNumber = false
                        bookingToCopy = booking
                        transitionTo(.prompt(.copyBooking))
                    }
                case .projectLookup:
                    PlannerCalendarProjectLookupView(searchProjects: searchProjects) { project in
                        projectNumber = String(project.projectNumber)
                        projectID = project.id
                        selectedProjectNumber = projectNumber
                        projectToCopy = project
                        transitionTo(.prompt(.copyProject))
                    }
                case let .relationLookup(field):
                    PlannerCalendarRelationLookupView(searchClients: searchClients) { client in
                        setRelation(client?.id, name: client?.name, for: field)
                    }
                case let .prompt(prompt):
                    promptView(prompt)
                }
            }
        }
        .task(id: "\(resourceID ?? 0)-\(facilityRetry)") {
            await loadFacilitiesForSelection()
        }
        .task(id: ratesRetry) {
            await loadRatesIfNeeded()
        }
        .task(id: advertiser) {
            await searchAdvertisersForInput()
        }
        .onChange(of: projectNumber) { _, value in
            guard value != selectedProjectNumber else { return }
            projectID = nil
            selectedProjectNumber = nil
        }
        .onChange(of: resourceID) { oldValue, newValue in
            guard oldValue != nil, oldValue != newValue else { return }
            facilityID = nil
            facilities = []
            facilityError = nil
        }
    }

    private var bookingNumberBinding: Binding<String> {
        Binding(
            get: { bookingNumber },
            set: {
                bookingNumber = $0
                incrementBookingNumber = false
            }
        )
    }

    private var projectNumberBinding: Binding<String> {
        Binding(
            get: { projectNumber },
            set: {
                projectNumber = $0
                if $0 != selectedProjectNumber {
                    projectID = nil
                    selectedProjectNumber = nil
                }
            }
        )
    }

    private func searchAdvertisersForInput() async {
        guard isRoomBooking else {
            advertiserOptions = []
            return
        }
        let query = advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            do {
                try await Task.sleep(for: .milliseconds(250))
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
        guard !Task.isCancelled else { return }
        isLoadingAdvertisers = true
        defer { isLoadingAdvertisers = false }
        do {
            advertiserOptions = try await searchAdvertisers(query)
            advertiserLookupError = nil
        } catch is CancellationError {
            return
        } catch {
            advertiserLookupError = error.localizedDescription
        }
    }

    private func relationID(_ field: PlannerCalendarRelationField) -> Int? {
        switch field {
        case .account: return accountID
        case .agency: return agencyID
        case .productionCompany: return productionCompanyID
        }
    }

    private func relationName(_ field: PlannerCalendarRelationField) -> String? {
        switch field {
        case .account: return accountName
        case .agency: return agencyName
        case .productionCompany: return productionCompanyName
        }
    }

    private func setRelation(
        _ id: Int?,
        name: String?,
        for field: PlannerCalendarRelationField
    ) {
        switch field {
        case .account:
            accountID = id
            accountName = name
        case .agency:
            agencyID = id
            agencyName = name
        case .productionCompany:
            productionCompanyID = id
            productionCompanyName = name
        }
    }

    @MainActor
    private func loadFacilitiesForSelection() async {
        guard isRoomBooking, let resourceID else {
            facilities = []
            facilityID = nil
            facilityError = nil
            isLoadingFacilities = false
            return
        }
        isLoadingFacilities = true
        facilityError = nil
        defer {
            if !Task.isCancelled {
                isLoadingFacilities = false
            }
        }
        do {
            let loadedFacilities = try await loadFacilities(resourceID)
            try Task.checkCancellation()
            facilities = loadedFacilities
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            facilityError = error.localizedDescription
        }
    }

    @MainActor
    private func loadRatesIfNeeded() async {
        isLoadingRates = true
        ratesError = nil
        defer {
            if !Task.isCancelled {
                isLoadingRates = false
            }
        }
        do {
            let loadedRates = try await loadRates()
            try Task.checkCancellation()
            rates = loadedRates
            if rateID == nil {
                rateID = rates.first(where: \.isDefault)?.id
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            ratesError = error.localizedDescription
        }
    }

    @ViewBuilder
    private func promptView(_ prompt: PlannerCalendarBookingPrompt) -> some View {
        switch prompt {
        case .copyBooking:
            PlannerCalendarEditorPromptView(
                title: "Use this booking?",
                message: "Copy the booking’s project, details, and linked relations?",
                confirmTitle: "Copy details",
                onCancel: {
                    bookingToCopy = nil
                    transitionTo(.prompt(.useNewBookingNumber))
                },
                onConfirm: {
                    if let bookingToCopy { copyBookingDetails(bookingToCopy) }
                    bookingToCopy = nil
                    transitionTo(.prompt(.useNewBookingNumber))
                }
            )
        case .copyProject:
            PlannerCalendarEditorPromptView(
                title: "Use this project?",
                message: "Copy the project details and linked relations?",
                confirmTitle: "Copy details",
                onCancel: { projectToCopy = nil },
                onConfirm: {
                    guard let projectID = projectToCopy?.id else { return }
                    projectToCopy = nil
                    isLoadingProjectDetails = true
                    Task {
                        defer { isLoadingProjectDetails = false }
                        do {
                            copyProjectDetails(try await loadProject(projectID))
                        } catch {
                            saveError = error.localizedDescription
                        }
                    }
                }
            )
        case .useNewBookingNumber:
            PlannerCalendarEditorPromptView(
                title: "Use a new booking number?",
                message: "Preview the next number now; the server allocates it when you save.",
                confirmTitle: "Assign new number",
                onCancel: {},
                onConfirm: {
                    isLoadingBookingNumber = true
                    Task {
                        defer { isLoadingBookingNumber = false }
                        do {
                            bookingNumber = String(try await previewNextBookingNumber())
                            incrementBookingNumber = true
                            validationMessage = nil
                        } catch {
                            saveError = error.localizedDescription
                        }
                    }
                }
            )
        }
    }

    private func transitionTo(_ sheet: PlannerCalendarBookingSheet?) {
        nextSheet = sheet
        activeSheet = nil
    }

    private func presentNextSheet() {
        guard let nextSheet else { return }
        self.nextSheet = nil
        activeSheet = nextSheet
    }

    private func copyBookingDetails(_ booking: PlannerBookingChoice) {
        projectNumber = booking.projectNumber.map(String.init) ?? ""
        projectID = booking.projectID
        facilityID = booking.facilityID
        selectedProjectNumber = projectNumber
        title = booking.title ?? ""
        product = booking.product ?? ""
        advertiser = booking.advertiser ?? ""
        description = booking.description ?? ""
        accountID = booking.accountID
        agencyID = booking.agencyID
        productionCompanyID = booking.productionCompanyID
        rateID = booking.rateID
        accountName = booking.accountName
        agencyName = booking.agencyName
        productionCompanyName = booking.productionCompanyName
    }

    private func copyProjectDetails(_ project: PlannerProjectDetails) {
        title = project.title ?? ""
        product = project.product ?? ""
        advertiser = project.advertiser ?? ""
        description = project.description ?? ""
        accountID = project.accountID
        agencyID = project.agencyID
        productionCompanyID = project.productionCompanyID
        rateID = project.rateID
        accountName = project.account?.name
        agencyName = project.agency?.name
        productionCompanyName = project.productionCompany?.name
    }

    private func durationText(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    private func save() {
        guard let bookingNumber = Int(bookingNumber), bookingNumber > 0 else {
            validationMessage = "Enter or select a valid booking number."
            return
        }
        guard let projectNumber = Int(projectNumber), projectNumber > 0 else {
            validationMessage = "Enter or select a valid project number."
            return
        }
        if isRoomBooking,
           !isLoadingFacilities,
           facilityError == nil,
           let facilityID,
           !facilities.contains(where: { $0.id == facilityID }) {
            validationMessage = "Select a facility available for the chosen room."
            return
        }
        guard let resourceID else {
            validationMessage = "Select a resource before saving."
            return
        }
        guard !isLoadingProjectDetails, !isLoadingBookingNumber else { return }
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
        guard let maximumEnd = calendar.date(byAdding: .day, value: 1, to: start),
              end <= maximumEnd else {
            validationMessage = "A booking cannot be longer than one calendar day."
            return
        }

        validationMessage = nil
        saveError = nil
        isSaving = true
        let draft = PlannerCalendarBookingDraft(
            eventType: eventType,
            bookingNumber: bookingNumber,
            projectNumber: projectNumber,
            projectID: projectID,
            facilityID: facilityID,
            resourceID: resourceID,
            start: start,
            end: end,
            title: title,
            product: product,
            advertiser: advertiser,
            description: description,
            option: option,
            maintenance: maintenance,
            leadTimeMinutes: leadTimeMinutes,
            bumperTimeMinutes: bumperTimeMinutes,
            cleanupTimeMinutes: cleanupTimeMinutes,
            incrementBookingNumber: incrementBookingNumber,
            accountID: accountID,
            agencyID: agencyID,
            productionCompanyID: productionCompanyID,
            rateID: rateID
        )
        Task {
            defer { isSaving = false }
            do {
                try await onSave(draft)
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

private struct PlannerCalendarEditorPromptView: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let confirmTitle: LocalizedStringKey
    let onCancel: () -> Void
    let onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.title3.weight(.semibold))
            Text(message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            HStack {
                Button("Cancel", role: .cancel) {
                    onCancel()
                    dismiss()
                }
                .buttonStyle(.bordered)
                Spacer()
                Button(confirmTitle) {
                    onConfirm()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents([.height(220)])
    }
}

private func plannerBookingLookupTitle(_ booking: PlannerBookingChoice) -> Text {
    let hasName = [booking.product, booking.title, booking.accountName]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .contains { !$0.isEmpty }
    let title = hasName
        ? Text(verbatim: booking.displayTitle)
        : Text("Booking #\(String(booking.number))")
    return Text(verbatim: "B#\(booking.number) · ") + title
}

private func plannerProjectLookupTitle(_ project: PlannerProjectDetails) -> Text {
    plannerProjectLookupTitle(
        projectNumber: project.projectNumber,
        title: project.title,
        product: project.product
    )
}

private func plannerProjectLookupTitle(_ project: PlannerProject) -> Text {
    plannerProjectLookupTitle(
        projectNumber: project.projectNumber,
        title: project.title,
        product: project.product
    )
}

private func plannerProjectLookupTitle(
    projectNumber: Int,
    title: String?,
    product: String?
) -> Text {
    if let title {
        return Text(verbatim: "P#\(projectNumber) · \(title)")
    }
    if let product {
        return Text(verbatim: "P#\(projectNumber) · \(product)")
    }
    return Text(verbatim: "P#\(projectNumber) · ") + Text("Untitled project")
}

private struct PlannerCalendarBookingLookupView: View {
    let searchBookings: (String, Int) async throws -> PlannerBookingChoices
    let onSelect: (PlannerBookingChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var bookings: [PlannerBookingChoice] = []
    @State private var hasMore = false
    @State private var page = 1
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                TextField("Search by booking number or details", text: $search)
                    .textInputAutocapitalization(.never)
                    .onSubmit { Task { await load(reset: true) } }
                    .accessibilityIdentifier("calendar.booking.lookup.search")
                Button("Search") { Task { await load(reset: true) } }
            }
            if let error {
                ContentUnavailableView(
                    "Couldn’t load bookings",
                    systemImage: "exclamationmark.triangle",
                    description: Text(LocalizedStringKey(error))
                )
            } else if bookings.isEmpty && !isLoading {
                ContentUnavailableView("No bookings found", systemImage: "magnifyingglass")
            }
            ForEach(bookings) { booking in
                Button {
                    onSelect(booking)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        plannerBookingLookupTitle(booking)
                            .foregroundStyle(.primary)
                        if let created = booking.created, !created.isEmpty {
                            Text(created)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if hasMore {
                Button("Load more bookings") { Task { await load(reset: false) } }
                    .disabled(isLoading)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Find booking")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .task { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        let targetPage = reset ? 1 : page + 1
        defer { isLoading = false }
        do {
            let result = try await searchBookings(search, targetPage)
            if reset {
                bookings = result.data
            } else {
                bookings.append(contentsOf: result.data)
            }
            page = targetPage
            hasMore = result.hasMore
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct PlannerCalendarProjectLookupView: View {
    let searchProjects: (String, Int) async throws -> PlannerProjectPage
    let onSelect: (PlannerProject) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var projects: [PlannerProject] = []
    @State private var page = 1
    @State private var lastPage = 1
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                TextField("Search by project number or details", text: $search)
                    .textInputAutocapitalization(.never)
                    .onSubmit { Task { await load(reset: true) } }
                    .accessibilityIdentifier("calendar.project.lookup.search")
                Button("Search") { Task { await load(reset: true) } }
            }
            if let error {
                ContentUnavailableView(
                    "Couldn’t load projects",
                    systemImage: "exclamationmark.triangle",
                    description: Text(LocalizedStringKey(error))
                )
            } else if projects.isEmpty && !isLoading {
                ContentUnavailableView("No projects found", systemImage: "magnifyingglass")
            }
            ForEach(projects) { project in
                Button {
                    onSelect(project)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        plannerProjectLookupTitle(project)
                            .foregroundStyle(.primary)
                        if let account = project.accountName, !account.isEmpty {
                            Text(account)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if page < lastPage {
                Button("Load more projects") { Task { await load(reset: false) } }
                    .disabled(isLoading)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Find project")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .task { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        let targetPage = reset ? 1 : page + 1
        defer { isLoading = false }
        do {
            let result = try await searchProjects(search, targetPage)
            if reset {
                projects = result.data
            } else {
                projects.append(contentsOf: result.data)
            }
            page = result.currentPage
            lastPage = result.lastPage
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct PlannerCalendarRelationLookupView: View {
    let searchClients: (String, Int) async throws -> PlannerClientPage
    let onSelect: (PlannerClient?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var clients: [PlannerClient] = []
    @State private var page = 1
    @State private var lastPage = 1
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        List {
            Section {
                TextField("Search accounts and relations", text: $search)
                    .textInputAutocapitalization(.never)
                    .onSubmit { Task { await load(reset: true) } }
                    .accessibilityIdentifier("calendar.booking.relation.search")
                Button("Search") { Task { await load(reset: true) } }
                Button("Clear selection", role: .destructive) {
                    onSelect(nil)
                    dismiss()
                }
            }
            if let error {
                ContentUnavailableView(
                    "Couldn’t load relations",
                    systemImage: "exclamationmark.triangle",
                    description: Text(LocalizedStringKey(error))
                )
            } else if clients.isEmpty && !isLoading {
                ContentUnavailableView("No relations found", systemImage: "magnifyingglass")
            }
            ForEach(clients) { client in
                Button {
                    onSelect(client)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        plannerClientNameText(client)
                            .foregroundStyle(.primary)
                        if let relationNumber = client.relationNumber {
                            Text("Relation #\(String(relationNumber))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if page < lastPage {
                Button("Load more relations") { Task { await load(reset: false) } }
                    .disabled(isLoading)
            }
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Find relation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .task { await load(reset: true) }
    }

    private func load(reset: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        let targetPage = reset ? 1 : page + 1
        defer { isLoading = false }
        do {
            let result = try await searchClients(search, targetPage)
            if reset {
                clients = result.data
            } else {
                clients.append(contentsOf: result.data)
            }
            page = result.currentPage
            lastPage = result.lastPage
        } catch {
            self.error = error.localizedDescription
        }
    }
}
