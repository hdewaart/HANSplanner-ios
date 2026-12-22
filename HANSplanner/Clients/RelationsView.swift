import SwiftUI

struct RelationsView: View {
    let session: PlannerSession
    var onSelectTab: (String) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    NavigationLink {
                        ClientsView(
                            session: session,
                            embeddedInNavigationStack: true,
                            onSelectTab: onSelectTab
                        )
                    } label: {
                        RelationCategoryCard(
                            title: "Clients",
                            description: "Manage client details and relationships.",
                            symbol: "building.2"
                        )
                    }
                    .accessibilityIdentifier("relations.clients")

                    NavigationLink {
                        ContactsView(
                            session: session,
                            embeddedInNavigationStack: true,
                            onSelectTab: onSelectTab
                        )
                    } label: {
                        RelationCategoryCard(
                            title: "Contacts",
                            description: "Manage people and their client links.",
                            symbol: "person.crop.rectangle"
                        )
                    }
                    .accessibilityIdentifier("relations.contacts")
                }
                .padding(16)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                PlannerAppHeader(
                    title: Text("Relations"),
                    company: session.activeCompany,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab
                ) {
                    EmptyView()
                }
                .background(PlannerPalette.background(for: colorScheme))
            }
            .toolbar(.hidden, for: .navigationBar)
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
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
