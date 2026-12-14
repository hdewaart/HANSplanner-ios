import SwiftUI

struct ProjectEditorView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let project: PlannerProjectDetails?
    let onSaved: (Int) async -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var rates: [PlannerRate] = []
    @State private var clients: [PlannerClient] = []
    @State private var selectedClientTab = 0
    @State private var title: String
    @State private var product: String
    @State private var advertiser: String
    @State private var createdBy: String
    @State private var descriptionText: String
    @State private var instructions: String
    @State private var fixedPrice: String
    @State private var status: Int
    @State private var rateID: Int?
    @State private var accountID: Int?
    @State private var agencyID: Int?
    @State private var productionCompanyID: Int?
    @State private var createdDate: Date
    @State private var dueDate: Date?
    @State private var isLoadingLookups = true
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?,
        project: PlannerProjectDetails?,
        onSaved: @escaping (Int) async -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.api = api
        self.session = session
        self.companyID = companyID
        self.project = project
        self.onSaved = onSaved
        self.onConflict = onConflict
        _title = State(initialValue: project?.title ?? "")
        _product = State(initialValue: project?.product ?? "")
        _advertiser = State(initialValue: project?.advertiser ?? "")
        _createdBy = State(initialValue: project?.createdBy ?? "")
        _descriptionText = State(initialValue: project?.description ?? "")
        _instructions = State(initialValue: project?.instructions ?? "")
        _fixedPrice = State(initialValue: project?.fixedPrice ?? "")
        _status = State(initialValue: project?.status ?? 2)
        _rateID = State(initialValue: project?.rateID)
        _accountID = State(initialValue: project?.accountID)
        _agencyID = State(initialValue: project?.agencyID)
        _productionCompanyID = State(initialValue: project?.productionCompanyID)
        _createdDate = State(initialValue: Self.parseDate(project?.created) ?? .now)
        _dueDate = State(initialValue: Self.parseDate(project?.dueDate))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let errorMessage {
                    Text(LocalizedStringKey(errorMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                PlannerFormSectionTitle(title: "Project")
                if let project {
                    PlannerStaticField(title: "Project number", value: String(project.projectNumber))
                }

                PlannerFormSectionTitle(title: "Client and production")
                Picker("Client type", selection: $selectedClientTab) {
                    Text("Account").tag(0)
                    Text("Agency").tag(1)
                    Text("Production").tag(2)
                }
                .pickerStyle(.segmented)
                PlannerSearchablePicker(
                    title: selectedClientTitle,
                    searchPrompt: "Search clients",
                    items: clients,
                    selection: selectedRelationID,
                    itemName: \.name
                )

                PlannerFormSectionTitle(title: "Pricing")
                if rates.isEmpty && !isLoadingLookups {
                    Text("No rates are available for this company.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                HStack(spacing: 10) {
                    PlannerDropdownField(
                        title: "Rate",
                        selection: rates.first(where: { $0.id == rateID })?.name ?? "",
                        emptySelectionLabel: "Select rate"
                    ) {
                        ForEach(rates) { rate in
                            Button(rate.name) { rateID = rate.id }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    PlannerOutlinedTextField(
                        title: "Fixed price",
                        text: $fixedPrice,
                        keyboardType: .decimalPad,
                        capitalization: .never
                    )
                    .frame(maxWidth: .infinity)
                }

                PlannerFormSectionTitle(title: "Status and deadline")
                HStack(alignment: .top, spacing: 10) {
                    PlannerDropdownField(
                        title: "Status",
                        selection: "",
                        emptySelectionLabel: status == 1
                            ? LocalizedStringKey("Confirmed")
                            : LocalizedStringKey("Unconfirmed")
                    ) {
                        Button("Unconfirmed") { status = 2 }
                        Button("Confirmed") { status = 1 }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(
                            "Set due date",
                            isOn: Binding(
                                get: { dueDate != nil },
                                set: { dueDate = $0 ? (dueDate ?? .now) : nil }
                            )
                        )
                        .tint(PlannerPalette.primary)
                        .frame(minHeight: 56)
                        if dueDate != nil {
                            datePickerField(
                                title: "Due date",
                                selection: Binding(
                                    get: { dueDate ?? .now },
                                    set: { dueDate = $0 }
                                )
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                PlannerFormSectionTitle(title: "Project details")
                PlannerOutlinedTextField(title: "Product", text: $product)
                PlannerOutlinedTextField(title: "Title", text: $title)
                PlannerOutlinedTextField(
                    title: "Description",
                    text: $descriptionText,
                    axis: .vertical,
                    lineLimit: 2...5
                )
                PlannerOutlinedTextField(title: "Advertiser", text: $advertiser)
                PlannerOutlinedTextField(
                    title: "Instructions",
                    text: $instructions,
                    axis: .vertical,
                    lineLimit: 3...8
                )

                PlannerFormSectionTitle(title: "Created")
                HStack(spacing: 10) {
                    datePickerField(title: "Created", selection: $createdDate)
                        .frame(maxWidth: .infinity)
                    PlannerOutlinedTextField(title: "Created by", text: $createdBy)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 12) {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                    .disabled(isSaving)
                Button {
                    save()
                } label: {
                    if isSaving {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("Save")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isSaving || isLoadingLookups || rateID == nil)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(PlannerPalette.surface(for: colorScheme))
        }
        .navigationTitle(LocalizedStringKey(project == nil ? "New project" : "Edit project"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: companyID) {
            await loadLookups()
        }
    }

    private var selectedClientTitle: LocalizedStringKey {
        switch selectedClientTab {
        case 0: return "Account"
        case 1: return "Agency"
        default: return "Production company"
        }
    }

    private var selectedRelationID: Binding<Int?> {
        Binding(
            get: {
                switch selectedClientTab {
                case 0: accountID
                case 1: agencyID
                default: productionCompanyID
                }
            },
            set: { value in
                switch selectedClientTab {
                case 0: accountID = value
                case 1: agencyID = value
                default: productionCompanyID = value
                }
            }
        )
    }

    private func datePickerField(title: LocalizedStringKey, selection: Binding<Date>) -> some View {
        DatePicker(title, selection: selection, displayedComponents: .date)
            .datePickerStyle(.compact)
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
    }

    @MainActor
    private func loadLookups() async {
        guard let companyID else {
            isLoadingLookups = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoadingLookups = true
        errorMessage = nil
        defer { isLoadingLookups = false }
        do {
            async let loadedRates = api.getRates(session: session, companyID: companyID)
            async let firstPage = api.getClients(
                session: session,
                companyID: companyID,
                search: "",
                perPage: 100
            )
            let (availableRates, page) = try await (loadedRates, firstPage)
            rates = availableRates
            clients = page.data
            if rateID == nil {
                rateID = rates.first(where: \.isDefault)?.id ?? rates.first?.id
            }
            if page.lastPage > 1 {
                var allClients = page.data
                for pageNumber in 2...page.lastPage {
                    let nextPage = try await api.getClients(
                        session: session,
                        companyID: companyID,
                        search: "",
                        page: pageNumber,
                        perPage: 100
                    )
                    allClients.append(contentsOf: nextPage.data)
                }
                clients = allClients
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        guard let companyID, let rateID else { return }
        let normalizedPrice = fixedPrice.replacingOccurrences(of: ",", with: ".")
        let priceValue: Any
        if !normalizedPrice.isEmpty {
            guard let parsedPrice = Double(normalizedPrice), parsedPrice >= 0 else {
                errorMessage = "Fixed price must be a non-negative number."
                return
            }
            priceValue = parsedPrice
        } else {
            priceValue = NSNull()
        }
        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }
            let payload: [String: Any] = [
                "rate_id": rateID,
                "status": status,
                "fixed_price": priceValue,
                "account_id": nullable(accountID),
                "agency_id": nullable(agencyID),
                "production_company_id": nullable(productionCompanyID),
                "title": nullable(title),
                "product": nullable(product),
                "advertiser": nullable(advertiser),
                "created_by": nullable(createdBy),
                "description": nullable(descriptionText),
                "instructions": nullable(instructions),
                "created": Self.formatDate(createdDate),
                "due_date": nullable(dueDate.map(Self.formatDate))
            ]
            do {
                let savedID = try await api.saveProject(
                    session: session,
                    companyID: companyID,
                    projectID: project?.id,
                    updatedAt: project?.updatedAt,
                    payload: payload
                )
                await onSaved(savedID)
                dismiss()
            } catch let error as PlannerAPIError {
                if case let .conflict(message) = error {
                    onConflict(message)
                    dismiss()
                } else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func nullable(_ value: Int?) -> Any {
        guard let value else { return NSNull() }
        return value
    }

    private func nullable(_ value: String?) -> Any {
        guard let value,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return NSNull()
        }
        return value
    }

    private static func parseDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let day = String(value.prefix(10))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: day)
    }

    private static func formatDate(_ value: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: value)
    }
}
