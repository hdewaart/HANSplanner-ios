import SwiftUI

struct RelationsView: View {
    let session: PlannerSession
    var onSelectTab: (String) -> Void = { _ in }
    var onBack: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var search = ""
    @State private var isCreatingClient = false
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false
    private let api = PlannerAPI()

    private var companyID: Int? {
        session.activeCompany?.id ?? session.companies.first?.id
    }

    private var normalizedSearch: String {
        search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsClients: Bool {
        matchesSearch(
            normalizedSearch,
            terms: [
                String(localized: "Clients", locale: locale),
                String(localized: "Manage client details and relationships.", locale: locale)
            ]
        )
    }

    private var showsContacts: Bool {
        matchesSearch(
            normalizedSearch,
            terms: [
                String(localized: "Contacts", locale: locale),
                String(localized: "Manage people and their client links.", locale: locale)
            ]
        )
    }

    private func matchesSearch(_ query: String, terms: [String]) -> Bool {
        query.isEmpty || terms.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if showsClients {
                        NavigationLink {
                            ClientsView(session: session, embeddedInNavigationStack: true)
                        } label: {
                            RelationCategoryCard(
                                title: "Clients",
                                description: "Manage client details and relationships.",
                                symbol: "building.2"
                            )
                        }
                        .accessibilityIdentifier("relations.clients")
                    }

                    if showsContacts {
                        NavigationLink {
                            ContactsView(session: session, embeddedInNavigationStack: true)
                        } label: {
                            RelationCategoryCard(
                                title: "Contacts",
                                description: "Manage people and their client links.",
                                symbol: "person.crop.rectangle"
                            )
                        }
                        .accessibilityIdentifier("relations.contacts")
                    }

                    if !normalizedSearch.isEmpty && !showsClients && !showsContacts {
                        ContentUnavailableView.search(text: normalizedSearch)
                    }
                }
                .padding(16)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    PlannerAppHeader(
                        title: Text("Relations"),
                        company: session.activeCompany,
                        userName: session.user?.name ?? "HANSplanner",
                        onSelectTab: onSelectTab
                    ) {
                        EmptyView()
                    }
                    HStack(spacing: 4) {
                        Button(action: onBack) {
                            Image(systemName: "arrow.left")
                                .font(.title3)
                                .frame(width: 40, height: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Back")

                        PlannerInlineSearchField(
                            prompt: "Search relations",
                            text: $search,
                            accessibilityIdentifier: "relations.search"
                        )
                        .frame(maxWidth: .infinity)

                        Button {
                            isCreatingClient = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.title3)
                                .frame(width: 48, height: 48)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Create client")
                        .accessibilityIdentifier("relations.createClient")
                        .disabled(companyID == nil)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
                .background(PlannerPalette.background(for: colorScheme))
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .sheet(isPresented: $isCreatingClient) {
                NavigationStack {
                    ClientEditorView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        client: nil,
                        onSaved: {},
                        onConflict: { message in
                            conflictMessage = message
                            showConflictAlert = true
                        }
                    )
                }
            }
            .alert("Client changed", isPresented: $showConflictAlert) {
                Button("OK") {}
            } message: {
                Text(LocalizedStringKey(conflictMessage))
            }
        }
    }
}

private struct RelationCategoryCard: View {
    let title: LocalizedStringKey
    let description: LocalizedStringKey
    let symbol: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(PlannerPalette.primary)
                .frame(width: 48, height: 48)
                .background(
                    PlannerPalette.primary.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlannerPalette.cardFill(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
