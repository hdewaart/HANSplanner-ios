import SwiftUI

struct MoreHomeView: View {
    let session: PlannerSession
    let onSelectTab: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Form {
            Section {
                Button {
                    onSelectTab("settings")
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("more.settings")

                Button {
                    onSelectTab("account")
                } label: {
                    Label("Account", systemImage: "person.crop.circle")
                }
                .accessibilityIdentifier("more.account")
            }
        }
        .scrollContentBackground(.hidden)
        .background(PlannerPalette.background(for: colorScheme))
        .safeAreaInset(edge: .top, spacing: 0) {
            PlannerAppHeader(
                title: Text("More"),
                company: session.activeCompany ?? session.companies.first,
                userName: session.user?.name ?? "HANSplanner",
                onSelectTab: onSelectTab
            ) {
                EmptyView()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
