import SwiftUI

struct AppDetailsHeader<Actions: View>: View {
    let title: Text?
    let onBack: () -> Void
    var backAccessibilityIdentifier = "appDetailsHeader.back"
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.title3.weight(.semibold))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("Back")
            .accessibilityIdentifier(backAccessibilityIdentifier)

            if let title {
                title
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 16)
            }

            actions()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
    }
}

struct AppDetailsHeaderEditButton: View {
    let accessibilityLabel: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PlannerEditIcon()
                .frame(width: 48, height: 48)
        }
        .accessibilityLabel(accessibilityLabel)
    }
}

struct PlannerEditIcon: View {
    var size: CGFloat = 24

    var body: some View {
        PlannerEditShape()
            .stroke(
                style: StrokeStyle(
                    lineWidth: 1.8 * size / 24,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .frame(width: size, height: size)
            // A stroked shape only receives taps on its lines, so buttons would ignore taps inside the pencil.
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }
}

private struct PlannerEditShape: Shape {
    func path(in rect: CGRect) -> Path {
        let scaleX = rect.width / 24
        let scaleY = rect.height / 24

        var path = Path()
        path.move(to: CGPoint(x: 4 * scaleX, y: 16.5 * scaleY))
        path.addLine(to: CGPoint(x: 4 * scaleX, y: 20 * scaleY))
        path.addLine(to: CGPoint(x: 7.5 * scaleX, y: 20 * scaleY))
        path.addLine(to: CGPoint(x: 19.5 * scaleX, y: 8 * scaleY))
        path.addLine(to: CGPoint(x: 16 * scaleX, y: 4.5 * scaleY))
        path.closeSubpath()
        path.move(to: CGPoint(x: 14 * scaleX, y: 6.5 * scaleY))
        path.addLine(to: CGPoint(x: 17.5 * scaleX, y: 10 * scaleY))

        return path
    }
}
