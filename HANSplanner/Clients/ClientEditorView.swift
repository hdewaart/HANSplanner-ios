import SwiftUI

struct ClientEditorView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let client: PlannerClientDetails?
    let onSaved: () async -> Void
    let onConflict: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var countries: [PlannerCountry] = []
    @State private var rates: [PlannerRate] = []
    @State private var name: String
    @State private var status: Int
    @State private var address: String
    @State private var addressExt: String
    @State private var postalCode: String
    @State private var city: String
    @State private var countryCode: String?
    @State private var phone: String
    @State private var phoneCountryCode: String?
    @State private var secondPhone: String
    @State private var secondPhoneCountryCode: String?
    @State private var email: String
    @State private var website: String
    @State private var remarks: String
    @State private var postAddress: String
    @State private var postPostalCode: String
    @State private var postCity: String
    @State private var postCountryCode: String?
    @State private var invoiceAttention: String
    @State private var invoiceEmail: String
    @State private var iban: String
    @State private var taxNumber: String
    @State private var internalAccount: Bool
    @State private var rateID: Int?
    @State private var alternateCountryCode: String?
    @State private var alternateCurrencyCode: String?
    @State private var isLoadingCountries = true
    @State private var isLoadingRates = true
    @State private var isSaving = false
    @State private var countryErrorMessage: String?
    @State private var rateErrorMessage: String?
    @State private var errorMessage: String?

    init(
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?,
        client: PlannerClientDetails?,
        onSaved: @escaping () async -> Void,
        onConflict: @escaping (String) -> Void
    ) {
        self.api = api
        self.session = session
        self.companyID = companyID
        self.client = client
        self.onSaved = onSaved
        self.onConflict = onConflict
        _name = State(initialValue: client?.name ?? "")
        _status = State(initialValue: client?.enabled ?? 1)
        _address = State(initialValue: client?.address ?? "")
        _addressExt = State(initialValue: client?.addressExt ?? "")
        _postalCode = State(initialValue: client?.postalCode ?? "")
        _city = State(initialValue: client?.city ?? "")
        _countryCode = State(initialValue: client?.countryCode)
        _phone = State(initialValue: client?.phone ?? "")
        _phoneCountryCode = State(
            initialValue: client?.countryCode ?? Locale.current.region?.identifier ?? "NL"
        )
        _secondPhone = State(initialValue: client?.secondPhone ?? "")
        _secondPhoneCountryCode = State(
            initialValue: client?.countryCode ?? Locale.current.region?.identifier ?? "NL"
        )
        _email = State(initialValue: client?.email ?? "")
        _website = State(initialValue: client?.website ?? "")
        _remarks = State(initialValue: client?.remarks ?? "")
        _postAddress = State(initialValue: client?.postAddress ?? "")
        _postPostalCode = State(initialValue: client?.postPostalCode ?? "")
        _postCity = State(initialValue: client?.postCity ?? "")
        _postCountryCode = State(initialValue: client?.postCountryCode)
        _invoiceAttention = State(initialValue: client?.invoiceAttention ?? "")
        _invoiceEmail = State(initialValue: client?.invoiceEmail ?? "")
        _iban = State(initialValue: client?.iban ?? "")
        _taxNumber = State(initialValue: client?.taxNumber ?? "")
        _internalAccount = State(initialValue: client?.internalAccount ?? false)
        _rateID = State(initialValue: client?.rateID)
        _alternateCountryCode = State(initialValue: client?.alternateCountryCode)
        _alternateCurrencyCode = State(initialValue: client?.alternateCurrencyCode)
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

                PlannerFormSectionTitle(title: "Client")
                PlannerOutlinedTextField(
                    title: "Name",
                    text: $name,
                    capitalization: .words
                )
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
                PlannerStaticField(
                    title: "Client number",
                    value: client?.relationNumber.map(String.init) ?? "",
                    localizedValue: client?.relationNumber == nil ? "Assigned when saved" : nil
                )

                PlannerFormSectionTitle(title: "Address")
                PlannerOutlinedTextField(title: "Street address", text: $address)
                PlannerOutlinedTextField(title: "Address line 2", text: $addressExt)
                HStack(spacing: 10) {
                    PlannerOutlinedTextField(
                        title: "Postal code",
                        text: $postalCode,
                        capitalization: .characters
                    )
                    .frame(maxWidth: 140)
                    PlannerOutlinedTextField(title: "City", text: $city)
                }
                countryPicker("Country", selection: $countryCode)
                if let countryErrorMessage {
                    Text(LocalizedStringKey(countryErrorMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                PlannerPhoneField(
                    title: "Phone",
                    text: $phone,
                    countryCode: $phoneCountryCode,
                    countries: countries
                )
                PlannerPhoneField(
                    title: "Other phone",
                    text: $secondPhone,
                    countryCode: $secondPhoneCountryCode,
                    countries: countries
                )
                PlannerOutlinedTextField(
                    title: "Email",
                    text: $email,
                    keyboardType: .emailAddress,
                    capitalization: .never,
                    autocorrectionDisabled: true
                )
                PlannerOutlinedTextField(
                    title: "Website",
                    text: $website,
                    capitalization: .never,
                    autocorrectionDisabled: true
                )

                PlannerFormSectionTitle(title: "Remarks")
                PlannerOutlinedTextField(
                    title: "Remarks",
                    text: $remarks,
                    axis: .vertical,
                    lineLimit: 3...8
                )

                PlannerFormSectionTitle(title: "Postal address")
                PlannerOutlinedTextField(title: "Street address", text: $postAddress)
                HStack(spacing: 10) {
                    PlannerOutlinedTextField(
                        title: "Postal code",
                        text: $postPostalCode,
                        capitalization: .characters
                    )
                    .frame(maxWidth: 140)
                    PlannerOutlinedTextField(title: "City", text: $postCity)
                }
                countryPicker("Country", selection: $postCountryCode)

                PlannerFormSectionTitle(title: "Invoice details")
                PlannerOutlinedTextField(title: "Attention", text: $invoiceAttention)
                PlannerOutlinedTextField(
                    title: "IBAN",
                    text: $iban,
                    capitalization: .characters,
                    autocorrectionDisabled: true
                )
                PlannerOutlinedTextField(title: "Tax number", text: $taxNumber)
                PlannerOutlinedTextField(
                    title: "Invoice email",
                    text: $invoiceEmail,
                    keyboardType: .emailAddress,
                    capitalization: .never,
                    autocorrectionDisabled: true
                )

                PlannerFormSectionTitle(title: "Rates and currency")
                PlannerDropdownField(
                    title: "Rate",
                    selection: rates.first(where: { $0.id == rateID })?.name ?? "",
                    emptySelectionLabel: "No rate"
                ) {
                    Button("No rate") { rateID = nil }
                    ForEach(rates) { rate in
                        Button(rate.name) { rateID = rate.id }
                    }
                }
                if let rateErrorMessage {
                    Text(LocalizedStringKey(rateErrorMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                PlannerSearchablePicker(
                    title: "Alternate currency",
                    searchPrompt: "Search countries",
                    items: countries.filter { $0.currencyCode != nil },
                    selection: $alternateCountryCode,
                    itemName: { country in
                        "\(country.name) · \(country.currencySymbol ?? country.currencyCode ?? "")"
                    }
                )

                Toggle("Internal account", isOn: $internalAccount)
                    .tint(PlannerPalette.primary)
                    .padding(.horizontal, 4)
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
                .disabled(isSaving || isLoadingCountries || isLoadingRates)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(PlannerPalette.surface(for: colorScheme))
        }
        .navigationTitle(LocalizedStringKey(client == nil ? "New client" : "Edit client"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: companyID) {
            await loadReferences()
        }
        .onChange(of: alternateCountryCode) { _, countryCode in
            alternateCurrencyCode = countries.first {
                $0.code.caseInsensitiveCompare(countryCode ?? "") == .orderedSame
            }?.currencyCode
        }
        .onChange(of: countryCode) { _, countryCode in
            guard let countryCode else { return }
            phoneCountryCode = countryCode
            secondPhoneCountryCode = countryCode
        }
    }

    private func countryPicker(
        _ title: LocalizedStringKey,
        selection: Binding<String?>
    ) -> some View {
        PlannerDropdownField(
            title: title,
            selection: countries.first { $0.code == selection.wrappedValue }?.name ?? "",
            emptySelectionLabel: "None"
        ) {
            Button("None") { selection.wrappedValue = nil }
            ForEach(countries) { country in
                Button(country.name) { selection.wrappedValue = country.code }
            }
        }
    }

    @MainActor
    private func loadReferences() async {
        guard let companyID else {
            isLoadingCountries = false
            isLoadingRates = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoadingCountries = true
        countryErrorMessage = nil
        do {
            countries = try await api.getCountries(session: session, companyID: companyID)
        } catch is CancellationError {
            return
        } catch {
            countryErrorMessage = error.localizedDescription
        }
        isLoadingCountries = false

        isLoadingRates = true
        rateErrorMessage = nil
        do {
            rates = try await api.getRates(session: session, companyID: companyID)
        } catch is CancellationError {
            return
        } catch {
            rateErrorMessage = error.localizedDescription
        }
        isLoadingRates = false
    }

    private func save() {
        guard let companyID else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, trimmedName.count <= 50 else {
            errorMessage = "Enter a client name of 1 to 50 characters."
            return
        }
        var payload: [String: Any] = [
            "name": trimmedName,
            "enabled": status,
            "internal_account": internalAccount,
            "address": nullable(address),
            "address_ext": nullable(addressExt),
            "pcode": nullable(postalCode),
            "city": nullable(city),
            "country_code": nullable(countryCode),
            "phone_nr1": nullable(phone),
            "phone_nr2": nullable(secondPhone),
            "email": nullable(email),
            "url": nullable(website),
            "remarks": nullable(remarks),
            "post_address": nullable(postAddress),
            "post_pcode": nullable(postPostalCode),
            "post_city": nullable(postCity),
            "post_country_code": nullable(postCountryCode),
            "invoice_attention": nullable(invoiceAttention),
            "invoice_email": nullable(invoiceEmail),
            "iban": nullable(iban),
            "tax_nr": nullable(taxNumber),
            "rate_id": nullable(rateID),
            "alternate_country_code": nullable(alternateCountryCode),
            "alternate_currency_code": nullable(alternateCurrencyCode)
        ]
        if client == nil {
            payload["owner"] = companyID
        }
        Task {
            isSaving = true
            errorMessage = nil
            defer { isSaving = false }
            do {
                _ = try await api.saveClient(
                    session: session,
                    companyID: companyID,
                    clientID: client?.id,
                    updatedAt: client?.updatedAt,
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

    private func nullable(_ value: String?) -> Any {
        guard let value,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return NSNull()
        }
        return value
    }

    private func nullable(_ value: Int?) -> Any {
        guard let value else { return NSNull() }
        return value
    }
}
