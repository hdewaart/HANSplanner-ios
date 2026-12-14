import SwiftUI

struct ContactEditorView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let contact: PlannerContactSummary?
    let onSaved: () async -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var clients: [PlannerClient] = []
    @State private var countries: [PlannerCountry] = []
    @State private var relationID: Int?
    @State private var displayName: String
    @State private var function: String
    @State private var functionSuggestions: [String] = []
    @State private var isLoadingFunctionSuggestions = false
    @State private var functionSuggestionsError: String?
    @State private var email: String
    @State private var phone: String
    @State private var phoneCountryCode: String?
    @State private var fax: String
    @State private var faxCountryCode: String?
    @State private var mobile: String
    @State private var mobileCountryCode: String?
    @State private var privatePhone: String
    @State private var privatePhoneCountryCode: String?
    @State private var remarks: String
    @State private var status: Int
    @State private var isLoadingClients = true
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?,
        contact: PlannerContactSummary?,
        onSaved: @escaping () async -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.api = api
        self.session = session
        self.companyID = companyID
        self.contact = contact
        self.onSaved = onSaved
        self.onConflict = onConflict
        _relationID = State(initialValue: contact?.relationID)
        _displayName = State(initialValue: contact?.name ?? "")
        _function = State(initialValue: contact?.function ?? "")
        _email = State(initialValue: contact?.email ?? "")
        _phone = State(initialValue: contact?.phone ?? "")
        _phoneCountryCode = State(initialValue: Locale.current.region?.identifier ?? "NL")
        _fax = State(initialValue: contact?.fax ?? "")
        _faxCountryCode = State(initialValue: Locale.current.region?.identifier ?? "NL")
        _mobile = State(initialValue: contact?.mobile ?? "")
        _mobileCountryCode = State(initialValue: Locale.current.region?.identifier ?? "NL")
        _privatePhone = State(initialValue: contact?.privatePhone ?? "")
        _privatePhoneCountryCode = State(initialValue: Locale.current.region?.identifier ?? "NL")
        _remarks = State(initialValue: contact?.remarks ?? "")
        _status = State(initialValue: contact?.status ?? 1)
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
                PlannerFormSectionTitle(title: "Contact")
                PlannerSearchablePicker(
                    title: "Client",
                    searchPrompt: "Search clients",
                    items: clients,
                    selection: $relationID,
                    itemName: \.name
                )
                PlannerOutlinedTextField(
                    title: "Name",
                    text: $displayName,
                    capitalization: .words
                )

                PlannerFormSectionTitle(title: "Contact details")
                PlannerPhoneField(
                    title: "Phone",
                    text: $phone,
                    countryCode: $phoneCountryCode,
                    countries: countries
                )
                PlannerPhoneField(
                    title: "Mobile",
                    text: $mobile,
                    countryCode: $mobileCountryCode,
                    countries: countries
                )
                PlannerPhoneField(
                    title: "Private phone",
                    text: $privatePhone,
                    countryCode: $privatePhoneCountryCode,
                    countries: countries
                )
                PlannerPhoneField(
                    title: "Private mobile nr.",
                    text: $fax,
                    countryCode: $faxCountryCode,
                    countries: countries
                )
                PlannerOutlinedTextField(
                    title: "Email",
                    text: $email,
                    keyboardType: .emailAddress,
                    capitalization: .never,
                    autocorrectionDisabled: true
                )
                PlannerOutlinedTextField(title: "Function", text: $function)
                if isLoadingFunctionSuggestions {
                    ProgressView()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let functionSuggestionsError {
                    Text(LocalizedStringKey(functionSuggestionsError))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if !functionSuggestions.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(functionSuggestions, id: \.self) { suggestion in
                            Button(suggestion) {
                                function = suggestion
                                functionSuggestions = []
                            }
                            .font(.body)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 12)
                        }
                    }
                    .background(PlannerPalette.cardFill(for: colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                PlannerDropdownField(
                    title: "Status",
                    selection: "",
                    emptySelectionLabel: status == 1
                        ? LocalizedStringKey("Active")
                        : LocalizedStringKey("Inactive")
                ) {
                    Button("Active") { status = 1 }
                    Button("Inactive") { status = 2 }
                }

                PlannerFormSectionTitle(title: "Remarks")
                PlannerOutlinedTextField(
                    title: "Remarks",
                    text: $remarks,
                    axis: .vertical,
                    lineLimit: 3...8
                )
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
                .disabled(isSaving || isLoadingClients || relationID == nil)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(PlannerPalette.surface(for: colorScheme))
        }
        .navigationTitle(LocalizedStringKey(contact == nil ? "New contact" : "Edit contact"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: companyID) {
            await loadClients()
        }
        .task(id: function) {
            await loadFunctionSuggestions()
        }
        .onChange(of: relationID) { _, relationID in
            updatePhoneCountryCodes(for: relationID)
        }
    }

    @MainActor
    private func loadClients() async {
        guard let companyID else {
            isLoadingClients = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoadingClients = true
        defer { isLoadingClients = false }
        do {
            let firstPage = try await api.getClients(
                session: session,
                companyID: companyID,
                search: "",
                perPage: 100
            )
            clients = firstPage.data
            if firstPage.lastPage > 1 {
                var allClients = firstPage.data
                for pageNumber in 2...firstPage.lastPage {
                    let page = try await api.getClients(
                        session: session,
                        companyID: companyID,
                        search: "",
                        page: pageNumber,
                        perPage: 100
                    )
                    allClients.append(contentsOf: page.data)
                }
                clients = allClients
            }
            countries = try await api.getCountries(session: session, companyID: companyID)
            updatePhoneCountryCodes(for: relationID)
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updatePhoneCountryCodes(for relationID: Int?) {
        let countryCode = clients.first { $0.id == relationID }?.countryCode
            ?? Locale.current.region?.identifier
            ?? "NL"
        phoneCountryCode = countryCode
        faxCountryCode = countryCode
        mobileCountryCode = countryCode
        privatePhoneCountryCode = countryCode
    }

    @MainActor
    private func loadFunctionSuggestions() async {
        let query = function.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            functionSuggestions = []
            functionSuggestionsError = nil
            return
        }
        guard let companyID else {
            functionSuggestionsError = "Your account has no available company."
            return
        }
        functionSuggestions = []
        functionSuggestionsError = nil
        do {
            try await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            isLoadingFunctionSuggestions = true
            defer { isLoadingFunctionSuggestions = false }
            functionSuggestions = try await api.getContactFunctionSuggestions(
                session: session,
                companyID: companyID,
                query: query
            )
        } catch is CancellationError {
            return
        } catch {
            functionSuggestionsError = error.localizedDescription
        }
    }

    private func save() {
        guard let companyID, let relationID else { return }
        let trimmedDisplayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDisplayName.isEmpty, trimmedDisplayName.count <= 75 else {
            errorMessage = "Enter a display name of 1 to 75 characters."
            return
        }
        let firstName = String(trimmedDisplayName.prefix(25))
        let lastName = String(trimmedDisplayName.dropFirst(25))
        let payload: [String: Any] = [
            "relation_id": relationID,
            "first_name": firstName,
            "last_name": nullable(lastName),
            "display_name": trimmedDisplayName,
            "function": nullable(function),
            "enabled": status,
            "email": nullable(email),
            "phone_nr": nullable(phone),
            "fax_nr": nullable(fax),
            "mobile_nr": nullable(mobile),
            "private_nr": nullable(privatePhone),
            "remarks": nullable(remarks)
        ]
        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }
            do {
                try await api.saveContact(
                    session: session,
                    companyID: companyID,
                    contactID: contact?.id,
                    updatedAt: contact?.updatedAt,
                    payload: payload
                )
                await onSaved()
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

    private func nullable(_ value: String) -> Any {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return NSNull()
        }
        return value
    }
}
