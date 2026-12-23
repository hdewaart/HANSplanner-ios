import SwiftUI

struct ContactsView: View {
    let session: PlannerSession
    private let embeddedInNavigationStack: Bool
    private let onSelectTab: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var contacts: [PlannerContactSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var isCreatingContact = false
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
                    .accessibilityIdentifier("contacts.back")
                }
                PlannerInlineSearchField(
                    prompt: "Search contacts",
                    text: $search,
                    accessibilityIdentifier: "contacts.search"
                )
                Button {
                    isCreatingContact = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title3.weight(.semibold))
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Create contact")
                .disabled(selectedCompanyID == nil)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)

            Group {
                if isLoading && contacts.isEmpty {
                    ProgressView("Loading contacts…")
                } else if let errorMessage, contacts.isEmpty {
                    ContentUnavailableView {
                        Label("Couldn’t load contacts", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(LocalizedStringKey(errorMessage))
                    } actions: {
                        Button("Try again") {
                            Task { await loadContacts() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if contacts.isEmpty && !isLoading {
                    ContentUnavailableView.search(text: search)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(contacts) { contact in
                                NavigationLink(value: contact.id) {
                                    ContactRow(contact: contact)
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
                    .refreshable { await loadContacts() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(embeddedInNavigationStack ? "" : "Contacts")
        .toolbar(
            embeddedInNavigationStack ? .hidden : .visible,
            for: .navigationBar
        )
        .navigationBarBackButtonHidden(embeddedInNavigationStack)
        .safeAreaInset(edge: .top, spacing: 0) {
            if embeddedInNavigationStack {
                PlannerAppHeader(
                    title: Text("Contacts"),
                    company: selectedCompany,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab
                ) {
                    EmptyView()
                }
            }
        }
        .navigationDestination(for: Int.self) { contactID in
            ContactDetailsView(
                api: api,
                session: session,
                companyID: selectedCompanyID,
                contactID: contactID,
                onMutation: { refreshID += 1 }
            )
        }
        .sheet(isPresented: $isCreatingContact) {
            NavigationStack {
                ContactEditorView(
                    api: api,
                    session: session,
                    companyID: selectedCompanyID,
                    contact: nil,
                    onSaved: { refreshID += 1 },
                    onConflict: { message in
                        conflictMessage = message
                        showConflictAlert = true
                    }
                )
            }
        }
        .alert("Contact changed", isPresented: $showConflictAlert) {
            Button("OK") {
                Task { await loadContacts() }
            }
        } message: {
            Text(LocalizedStringKey(conflictMessage))
        }
        .task(id: "\(selectedCompanyID ?? 0):\(search):\(refreshID)") {
            if !search.isEmpty {
                try? await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            await loadContacts()
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    @MainActor
    private func loadContacts() async {
        guard let selectedCompanyID else {
            contacts = []
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await api.getContacts(
                session: session,
                companyID: selectedCompanyID,
                search: search
            )
            contacts = page.data
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ContactRow: View {
    let contact: PlannerContactSummary

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 5) {
            plannerContactNameText(contact)
                .font(.headline)
                .foregroundStyle(.primary)
            if let function = contact.function, !function.isEmpty {
                Text(function)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let clientName = contact.clientName, !clientName.isEmpty {
                Label(clientName, systemImage: "building.2")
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

private struct ContactDetailsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let contactID: Int
    let onMutation: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var contact: PlannerContactSummary?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isEditing = false
    @State private var showDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading contact…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let contact {
                ScrollView {
                    VStack(spacing: 12) {
                    if let errorMessage {
                            Text(LocalizedStringKey(errorMessage))
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    PlannerDetailCard(title: "Summary") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(contact.name)
                                .font(.title3.weight(.semibold))
                            if contact.status == 2 {
                                Text("Inactive")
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
                        PlannerDetailCard(title: "Contact") {
                            detailRow("Function", value: contact.function)
                            detailRow(
                                "Status",
                                value: contact.status.map { $0 == 1 ? "Active" : "Inactive" }
                            )
                            detailRow("Client", value: contact.clientName)
                            detailRow("Email", value: contact.email)
                            detailRow("Phone", value: contact.phone)
                            detailRow("Fax", value: contact.fax)
                            detailRow("Mobile", value: contact.mobile)
                            detailRow("Private phone", value: contact.privatePhone)
                        }
                        if let remarks = contact.remarks, !remarks.isEmpty {
                            PlannerDetailCard(title: "Remarks") {
                                Text(remarks)
                                    .font(.body)
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 14)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(16)
                }
                .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            } else {
                ContentUnavailableView {
                    Label("Couldn’t load contact", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(LocalizedStringKey(errorMessage ?? "The contact could not be loaded."))
                } actions: {
                    Button("Try again") {
                        Task { await loadContact() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(contact.map(plannerContactNameText) ?? Text("Contact"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if contact != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            isEditing = true
                        } label: {
                            Label {
                                Text("Edit contact")
                            } icon: {
                                PlannerEditIcon(size: 18)
                            }
                        }
                        Button("Delete contact", systemImage: "trash", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                        .disabled(isDeleting)
                    } label: {
                        Image(systemName: "ellipsis.vertical")
                            .font(.title3)
                    }
                    .accessibilityLabel("Contact actions")
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            if let contact {
                NavigationStack {
                    ContactEditorView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        contact: contact,
                        onSaved: {
                            onMutation()
                            await loadContact()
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
            "Delete this contact?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete contact", role: .destructive) {
                Task { await deleteContact() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This contact will be removed from the active contact list.")
        }
        .alert("Contact changed", isPresented: $showConflictAlert) {
            Button("OK") {
                Task { await loadContact() }
            }
        } message: {
            Text(LocalizedStringKey(conflictMessage))
        }
        .task(id: "\(companyID ?? 0):\(contactID)") {
            await loadContact()
        }
    }

    @ViewBuilder
    private func detailRow(_ title: LocalizedStringKey, value: String?) -> some View {
        if let value, !value.isEmpty {
            PlannerDetailRow(label: title, value: value)
        }
    }

    @MainActor
    private func loadContact() async {
        guard let companyID else {
            isLoading = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            contact = try await api.getContactDetails(
                session: session,
                companyID: companyID,
                contactID: contactID
            )
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteContact() async {
        guard let companyID, let contact else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api.deleteContact(
                session: session,
                companyID: companyID,
                contactID: contact.id,
                updatedAt: contact.updatedAt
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
