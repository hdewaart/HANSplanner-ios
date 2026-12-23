import SwiftUI

struct ClientsView: View {
    let session: PlannerSession
    private let embeddedInNavigationStack: Bool
    private let onSelectTab: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var clients: [PlannerClient] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isCreatingClient = false
    @State private var refreshID = 0
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false
    private let api = PlannerAPI()

    init(
        session: PlannerSession,
        embeddedInNavigationStack: Bool = false,
        onSelectTab: @escaping (String) -> Void = { _ in }
    ) {
        self.session = session
        self.embeddedInNavigationStack = embeddedInNavigationStack
        self.onSelectTab = onSelectTab
    }

    private var selectedCompanyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var selectedCompany: PlannerCompany? {
        session.companies.first { $0.id == selectedCompanyID }
    }

    var body: some View {
        if embeddedInNavigationStack {
            screen
        } else {
            NavigationStack {
                screen
            }
        }
    }

    private var screen: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                if embeddedInNavigationStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 24))
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("clients.back")
                }
                PlannerInlineSearchField(
                    prompt: "Search clients",
                    text: $search,
                    accessibilityIdentifier: "clients.search"
                )
                Button {
                    isCreatingClient = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.semibold))
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Create client")
                .disabled(selectedCompanyID == nil)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)

            Group {
                if isLoading && clients.isEmpty {
                    ProgressView("Loading clients…")
                } else if let errorMessage, clients.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load clients", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(LocalizedStringKey(errorMessage))
                    } actions: {
                        Button("Try again") {
                            Task { await loadClients() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if clients.isEmpty && !isLoading {
                    ContentUnavailableView.search(text: search)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(clients) { client in
                                NavigationLink(value: client.id) {
                                    ClientRow(client: client)
                                }
                                .buttonStyle(.plain)
                            }
                            if let errorMessage {
                                Text(LocalizedStringKey(errorMessage))
                                    .font(.footnote)
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .refreshable { await loadClients() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(embeddedInNavigationStack ? "" : "Clients")
        .toolbar(
            embeddedInNavigationStack ? .hidden : .visible,
            for: .navigationBar
        )
        .navigationBarBackButtonHidden(embeddedInNavigationStack)
        .safeAreaInset(edge: .top, spacing: 0) {
            if embeddedInNavigationStack {
                PlannerAppHeader(
                    title: Text("Clients"),
                    company: selectedCompany,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab
                ) {
                    EmptyView()
                }
            }
        }
        .navigationDestination(for: Int.self) { clientID in
            ClientDetailsView(
                api: api,
                session: session,
                companyID: selectedCompanyID,
                clientID: clientID,
                onMutation: { refreshID += 1 }
            )
        }
        .sheet(isPresented: $isCreatingClient) {
            NavigationStack {
                ClientEditorView(
                    api: api,
                    session: session,
                    companyID: selectedCompanyID,
                    client: nil,
                    onSaved: { refreshID += 1 },
                    onConflict: { message in
                        conflictMessage = message
                        showConflictAlert = true
                    }
                )
            }
        }
        .alert("Client changed", isPresented: $showConflictAlert) {
            Button("OK") {
                Task { await loadClients() }
            }
        } message: {
            Text(LocalizedStringKey(conflictMessage))
        }
        .task(id: "\(selectedCompanyID ?? 0):\(search):\(refreshID)") {
            if !search.isEmpty {
                try? await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            await loadClients()
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    @MainActor
    private func loadClients() async {
        guard let selectedCompanyID else {
            clients = []
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await api.getClients(
                session: session,
                companyID: selectedCompanyID,
                search: search
            )
            clients = page.data
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ClientRow: View {
    let client: PlannerClient

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 5) {
            plannerClientNameText(client)
                .font(.headline)
                .foregroundStyle(.primary)
            HStack(spacing: 6) {
                if let number = client.relationNumber {
                    Text("Client #\(String(number))")
                }
                if let city = client.city, !city.isEmpty {
                    if client.relationNumber != nil {
                        Text("·")
                    }
                    Text(city)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if let phone = client.phone, !phone.isEmpty {
                Label(phone, systemImage: "phone")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
    }

}

private struct ClientDetailsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let clientID: Int
    let onMutation: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var client: PlannerClientDetails?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isEditing = false
    @State private var showDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false

    private var headerTitle: Text {
        client.map(plannerClientNameText) ?? Text("Client")
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading client…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let client {
                details(client)
            } else {
                ContentUnavailableView {
                    Label("Couldn’t load client", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(LocalizedStringKey(errorMessage ?? "The client could not be loaded."))
                } actions: {
                    Button("Try again") {
                        Task { await loadClient() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            AppDetailsHeader(title: headerTitle, onBack: { dismiss() }) {
                if client != nil {
                    AppDetailsHeaderEditButton(
                        accessibilityLabel: "Edit client"
                    ) {
                        isEditing = true
                    }
                    Menu {
                        Button {
                            isEditing = true
                        } label: {
                            Label {
                                Text("Edit client")
                            } icon: {
                                PlannerEditIcon(size: 18)
                            }
                        }
                        Button("Delete client", systemImage: "trash", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                        .disabled(isDeleting)
                    } label: {
                        Image(systemName: "ellipsis.vertical")
                            .font(.title3)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Client actions")
                }
            }
            .background(PlannerPalette.background(for: colorScheme))
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $isEditing) {
            if let client {
                NavigationStack {
                    ClientEditorView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        client: client,
                        onSaved: {
                            onMutation()
                            await loadClient()
                        },
                        onConflict: { message in
                            conflictMessage = message
                            showConflictAlert = true
                        }
                    )
                }
            }
        }
        .confirmationDialog(
            "Delete this client?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete client", role: .destructive) {
                Task { await deleteClient() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The client and its contacts will be removed from the active lists.")
        }
        .alert("Client changed", isPresented: $showConflictAlert) {
            Button("OK") {
                Task { await loadClient() }
            }
        } message: {
            Text(LocalizedStringKey(conflictMessage))
        }
        .task(id: "\(companyID ?? 0):\(clientID)") {
            await loadClient()
        }
    }

    @ViewBuilder
    private func details(_ client: PlannerClientDetails) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if let errorMessage {
                    Text(LocalizedStringKey(errorMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                PlannerDetailCard(title: "Summary") {
                    HStack(alignment: .center, spacing: 8) {
                        Text(client.name)
                            .font(.title3.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if client.enabled == 2 {
                            Text("Inactive")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.secondary.opacity(0.14), in: Capsule())
                        }
                        if let relationNumber = client.relationNumber {
                            Text("#\(String(relationNumber))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.secondary.opacity(0.14), in: Capsule())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                }
                PlannerDetailCard(title: "General") {
                    detailRow("Client number", value: client.relationNumber.map(String.init))
                    detailRow(
                        "Status",
                        value: client.enabled.map { $0 == 1 ? "Active" : "Inactive" }
                    )
                    detailRow("Internal account", value: client.internalAccount ? "Yes" : "No")
                    detailRow("Email", value: client.email)
                    detailRow("Phone", value: client.phone)
                    detailRow("Other phone", value: client.secondPhone)
                    detailRow("Website", value: client.website)
                    if let rateID = client.rateID {
                        PlannerDetailRow(
                            label: "Rate",
                            value: "",
                            valueText: Text("Rate #\(String(rateID))")
                        )
                    }
                    detailRow("Alternate currency", value: client.alternateCurrencyCode)
                }
                PlannerDetailCard(title: "Address") {
                    detailRow("Address", value: [client.address, client.addressExt]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
                    detailRow("City", value: [client.postalCode, client.city]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
                    detailRow("Country", value: client.countryCode)
                }
                if client.postAddress != nil
                    || client.postPostalCode != nil
                    || client.postCity != nil
                    || client.postCountryCode != nil {
                    PlannerDetailCard(title: "Postal address") {
                        detailRow("Address", value: client.postAddress)
                        detailRow("City", value: [client.postPostalCode, client.postCity]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "))
                        detailRow("Country", value: client.postCountryCode)
                    }
                }
                PlannerDetailCard(title: "Invoice details") {
                    detailRow("Attention", value: client.invoiceAttention)
                    detailRow("Invoice email", value: client.invoiceEmail)
                    detailRow("IBAN", value: client.iban)
                    detailRow("Tax number", value: client.taxNumber)
                }
                if let remarks = client.remarks, !remarks.isEmpty {
                    PlannerDetailCard(title: "Remarks") {
                        Text(remarks)
                            .font(.body)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 14)
                            .textSelection(.enabled)
                    }
                }
                PlannerDetailCard(title: "Contacts") {
                    if client.contacts.isEmpty {
                        Text("No contacts")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 14)
                    } else {
                        ForEach(client.contacts) { contact in
                            VStack(alignment: .leading, spacing: 4) {
                                plannerContactNameText(contact)
                                    .font(.system(.body, weight: .semibold))
                                if let function = contact.function, !function.isEmpty {
                                    Text(function)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                if let email = contact.email, !email.isEmpty {
                                    Label(email, systemImage: "envelope")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if let phone = contact.phone, !phone.isEmpty {
                                    Label(phone, systemImage: "phone")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if let mobile = contact.mobile, !mobile.isEmpty {
                                    Label(mobile, systemImage: "iphone")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    @ViewBuilder
    private func detailRow(_ title: LocalizedStringKey, value: String?) -> some View {
        if let value, !value.isEmpty {
            PlannerDetailRow(label: title, value: value)
        }
    }

    @MainActor
    private func loadClient() async {
        guard let companyID else {
            isLoading = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            client = try await api.getClientDetails(
                session: session,
                companyID: companyID,
                clientID: clientID
            )
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteClient() async {
        guard let companyID, let client else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api.deleteClient(
                session: session,
                companyID: companyID,
                clientID: client.id,
                updatedAt: client.updatedAt
            )
            onMutation()
            dismiss()
        } catch let error as PlannerAPIError {
            if case let .conflict(message) = error {
                conflictMessage = message
                showConflictAlert = true
            } else {
                errorMessage = error.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
