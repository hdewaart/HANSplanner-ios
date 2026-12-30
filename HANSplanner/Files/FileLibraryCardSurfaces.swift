import SwiftUI

private struct FileLibraryCardSurfaceModifier: ViewModifier {
    let isSelected: Bool
    let isPartiallySelected: Bool
    let showsOutline: Bool

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .background(
                isSelected ? PlannerPalette.mediaLibrarySelectionCardFill(for: colorScheme) : .clear,
                in: shape
            )
            .background(PlannerPalette.cardFill(for: colorScheme), in: shape)
            .overlay {
                if isSelected {
                    shape.strokeBorder(
                        PlannerPalette.mediaLibrarySelectionCardBorder(for: colorScheme),
                        lineWidth: 4
                    )
                } else if isPartiallySelected {
                    shape.strokeBorder(
                        PlannerPalette.mediaLibrarySelectionPartialBorder(for: colorScheme),
                        lineWidth: 2
                    )
                } else if showsOutline {
                    shape.stroke(Color.primary.opacity(0.12), lineWidth: 1)
                }
            }
            .clipShape(shape)
            .shadow(
                color: colorScheme == .dark
                    ? Color.white.opacity(0.24)
                    : Color.black.opacity(0.2),
                radius: 7,
                y: 3
            )
    }
}

extension View {
    func fileLibraryFolderCardSurface(
        isSelected: Bool = false,
        isPartiallySelected: Bool = false
    ) -> some View {
        modifier(
            FileLibraryCardSurfaceModifier(
                isSelected: isSelected,
                isPartiallySelected: isPartiallySelected,
                showsOutline: true
            )
        )
    }

    func fileLibraryItemCardSurface(
        isSelected: Bool = false,
        showsOutline: Bool = false
    ) -> some View {
        modifier(
            FileLibraryCardSurfaceModifier(
                isSelected: isSelected,
                isPartiallySelected: false,
                showsOutline: showsOutline
            )
        )
    }
}
