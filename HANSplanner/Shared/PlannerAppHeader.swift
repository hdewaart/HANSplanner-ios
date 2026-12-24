import SwiftUI

struct PlannerAppHeader<Actions: View>: View {
    let title: Text
    var titleBadge: String? = nil
    let company: PlannerCompany?
    let userName: String
    let onSelectTab: (String) -> Void
    var onBack: (() -> Void)? = nil
    @ViewBuilder let actions: () -> Actions

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 24))
                            .frame(width: 48, height: 48)
                            .contentShape(Rectangle())
                            .foregroundStyle(.primary)
                    }
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("appHeader.back")
                } else {
                    PlannerAppNavigationMenu(userName: userName, onSelectTab: onSelectTab)
                }
                title
                    .font(.title.weight(.semibold))
                    .lineLimit(1)
                if let titleBadge {
                    Text(verbatim: titleBadge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(PlannerPalette.mediaLibraryPreviewBadgeContent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(
                            PlannerPalette.mediaLibraryPreviewBadgeFill,
                            in: Capsule()
                        )
                }
                Spacer(minLength: 8)
                actions()
                PlannerCompanyHeader(company: company, fallbackName: userName)
                    .padding(.trailing, 16)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            Divider()
        }
        .background(PlannerPalette.background(for: colorScheme))
    }
}

struct PlannerCompanyMenuContext {
    var companies: [PlannerCompany] = []
    var activeCompanyID: Int?
    var onSelect: (PlannerCompany) -> Void = { _ in }
}

private struct PlannerCompanyMenuKey: EnvironmentKey {
    static let defaultValue = PlannerCompanyMenuContext()
}

extension EnvironmentValues {
    var plannerCompanyMenu: PlannerCompanyMenuContext {
        get { self[PlannerCompanyMenuKey.self] }
        set { self[PlannerCompanyMenuKey.self] = newValue }
    }
}

struct PlannerAppNavigationMenu: View {
    let userName: String
    let onSelectTab: (String) -> Void

    @Environment(\.plannerCompanyMenu) private var companyMenu

    private var companySelection: Binding<Int> {
        Binding(
            get: { companyMenu.activeCompanyID ?? companyMenu.companies.first?.id ?? 0 },
            set: { id in
                if let company = companyMenu.companies.first(where: { $0.id == id }) {
                    companyMenu.onSelect(company)
                }
            }
        )
    }

    var body: some View {
        Menu {
            Section {
                if companyMenu.companies.count > 1 {
                    Picker("Company", selection: companySelection) {
                        ForEach(companyMenu.companies) { company in
                            Text(company.name).tag(company.id)
                        }
                    }
                    .accessibilityIdentifier("calendar.navigationMenu.company")
                }
            } header: {
                Text(userName)
            }
            Section {
                Button {
                    onSelectTab("settings")
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("calendar.navigationMenu.settings")
                Button {
                    onSelectTab("account")
                } label: {
                    Label("Account", systemImage: "person.crop.circle")
                }
                .accessibilityIdentifier("calendar.navigationMenu.account")
            } header: {
                Text(userName)
            }
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 24))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .foregroundStyle(.primary)
        }
        .accessibilityLabel("Open navigation menu")
        .accessibilityIdentifier("calendar.navigationMenu")
    }
}

struct PlannerCompanyHeader: View {
    let company: PlannerCompany?
    let fallbackName: String

    var body: some View {
        HStack(spacing: 6) {
            PlannerCompanyLogo(company: company)
            Text(company?.name ?? fallbackName)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PlannerHeaderIconMenu<Content: View>: View {
    let systemName: String
    let accessibilityLabel: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu {
            content()
        } label: {
            VStack(spacing: 3) {
                ForEach(0..<3) { _ in
                    Circle()
                        .fill(.primary)
                        .frame(width: 3, height: 3)
                }
            }
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(accessibilityLabel)
    }
}

struct PlannerInlineSearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    let accessibilityIdentifier: String

    init(
        prompt: LocalizedStringKey,
        text: Binding<String>,
        accessibilityIdentifier: String = "fileLibrary.search"
    ) {
        self.prompt = prompt
        self._text = text
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier(accessibilityIdentifier)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
