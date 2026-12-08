import SwiftUI
import UIKit

enum PlannerPalette {
    static let primary = Color(red: 0.145, green: 0.388, blue: 0.922)
    static let confirmedFill = Color(red: 0.004, green: 0.400, blue: 0.188)
    static let confirmedText = Color(red: 0.863, green: 0.988, blue: 0.906)
    static let unconfirmedFill = Color(red: 0.537, green: 0.294, blue: 0)
    static let unconfirmedText = Color(red: 0.996, green: 0.976, blue: 0.761)

    static func background(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.067, green: 0.094, blue: 0.153)
            : Color(red: 0.953, green: 0.957, blue: 0.965)
    }

    static func surface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.122, green: 0.161, blue: 0.216)
            : .white
    }

    static func cardFill(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.125, green: 0.173, blue: 0.231)
            : Color(red: 0.875, green: 0.898, blue: 0.929)
    }

    static func outline(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.294, green: 0.337, blue: 0.392)
            : Color(red: 0.820, green: 0.843, blue: 0.882)
    }
}

struct PlannerFormSectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(PlannerPalette.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}

struct PlannerOutlinedTextField: View {
    let title: String
    @Binding var text: String
    var keyboardType: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization? = .sentences
    var autocorrectionDisabled = false
    var axis: Axis = .horizontal
    var lineLimit: ClosedRange<Int>? = nil
    var contentType: UITextContentType? = nil
    var accessibilityIdentifier: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool

    @ViewBuilder
    var body: some View {
        if let accessibilityIdentifier {
            field.accessibilityIdentifier(accessibilityIdentifier)
        } else {
            field
        }
    }

    private var field: some View {
        input
            .font(.body)
            .keyboardType(keyboardType)
            .textContentType(contentType)
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(autocorrectionDisabled)
            .padding(.horizontal, 12)
            .padding(.vertical, axis == .horizontal ? 0 : 12)
            .frame(minHeight: axis == .horizontal ? 56 : 88)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isFocused ? PlannerPalette.primary : PlannerPalette.outline(for: colorScheme),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .focused($isFocused)
    }

    @ViewBuilder
    private var input: some View {
        if let lineLimit {
            TextField(title, text: $text, axis: axis)
                .lineLimit(lineLimit)
        } else {
            TextField(title, text: $text, axis: axis)
        }
    }
}

struct PlannerDropdownField<MenuContent: View>: View {
    let title: String
    let selection: String
    @ViewBuilder let content: () -> MenuContent

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Menu(content: content) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(selection.isEmpty ? "Select" : selection)
                        .font(.body)
                        .foregroundStyle(selection.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

struct PlannerStaticField: View {
    let title: String
    let value: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(PlannerPalette.surface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
    }
}

struct PlannerSearchablePicker<Item: Identifiable>: View where Item.ID: Hashable {
    let title: String
    let items: [Item]
    @Binding var selection: Item.ID?
    let itemName: (Item) -> String

    @Environment(\.colorScheme) private var colorScheme
    @State private var isPresented = false
    @State private var search = ""

    private var selectedName: String {
        guard let selection,
              let item = items.first(where: { $0.id == selection }) else {
            return ""
        }
        return itemName(item)
    }

    private var filteredItems: [Item] {
        guard !search.isEmpty else { return items }
        return items.filter { itemName($0).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Button {
            search = ""
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(selectedName.isEmpty ? "Select" : selectedName)
                        .font(.body)
                        .foregroundStyle(selectedName.isEmpty ? .secondary : .primary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "magnifyingglass")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 56)
            .background(PlannerPalette.surface(for: colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                VStack(spacing: 0) {
                    TextField("Search \(title.lowercased())", text: $search)
                        .padding(12)
                        .background(
                            PlannerPalette.background(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .padding(16)
                    List(filteredItems) { item in
                        Button {
                            selection = item.id
                            isPresented = false
                        } label: {
                            HStack {
                                Text(itemName(item))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if selection == item.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(PlannerPalette.primary)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isPresented = false }
                    }
                    if selection != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Clear") { selection = nil }
                        }
                    }
                }
            }
        }
    }
}

struct PlannerPhoneField: View {
    let title: String
    @Binding var text: String
    @Binding var countryCode: String?
    let countries: [PlannerCountry]

    @Environment(\.colorScheme) private var colorScheme
    @State private var isCountryPickerPresented = false
    @State private var countrySearch = ""

    private var selectedCountry: PlannerCountry? {
        countries.first { $0.code.caseInsensitiveCompare(countryCode ?? "") == .orderedSame }
    }

    private var filteredCountries: [PlannerCountry] {
        guard !countrySearch.isEmpty else { return countries }
        return countries.filter {
            $0.name.localizedCaseInsensitiveContains(countrySearch)
                || $0.code.localizedCaseInsensitiveContains(countrySearch)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                countrySearch = ""
                isCountryPickerPresented = true
            } label: {
                HStack(spacing: 5) {
                    Text(selectedCountry.map { flag(for: $0.code) } ?? "🌐")
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(minWidth: 42, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Phone country")

            TextField(title, text: $text)
                .keyboardType(.phonePad)
                .textInputAutocapitalization(.never)
                .font(.body)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
        .background(PlannerPalette.surface(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(PlannerPalette.outline(for: colorScheme), lineWidth: 1)
        }
        .sheet(isPresented: $isCountryPickerPresented) {
            NavigationStack {
                VStack(spacing: 0) {
                    TextField("Search countries", text: $countrySearch)
                        .padding(12)
                        .background(
                            PlannerPalette.background(for: colorScheme),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .padding(16)
                    List(filteredCountries) { country in
                        Button {
                            countryCode = country.code
                            isCountryPickerPresented = false
                        } label: {
                            HStack {
                                Text("\(flag(for: country.code))  \(country.name)")
                                    .foregroundStyle(.primary)
                                Spacer()
                                if countryCode == country.code {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(PlannerPalette.primary)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
                .navigationTitle("Phone country")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isCountryPickerPresented = false }
                    }
                }
            }
        }
    }

    private func flag(for countryCode: String) -> String {
        let scalars = countryCode.uppercased().unicodeScalars.compactMap {
            UnicodeScalar(127_397 + $0.value)
        }
        return String(String.UnicodeScalarView(scalars))
    }
}

struct PlannerDetailCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PlannerPalette.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlannerPalette.cardFill(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct PlannerDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(value.isEmpty ? "Not set" : value)
                .font(.body)
                .foregroundStyle(value.isEmpty ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
