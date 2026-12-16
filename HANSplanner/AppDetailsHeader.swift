import SwiftUI

struct AppDetailsHeader<Actions: View>: View {
    let title: Text
    let onBack: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.title3.weight(.semibold))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("Back")

            title
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 16)

            actions()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
    }
}

struct AppDetailsHeaderIconButton: View {
    let systemName: String
    let accessibilityLabel: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3)
                .frame(width: 48, height: 48)
        }
        .accessibilityLabel(accessibilityLabel)
    }
}
