import SwiftUI
import UIKit

struct FileLibraryVersionCompareView: View {
    private enum ComparisonMode: String, CaseIterable {
        case split
        case slider
    }

    let versions: [PlannerMediaLibraryVersion]
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var leftVersionID: Int
    @State private var rightVersionID: Int
    @State private var leftPreview = VersionComparePreviewState()
    @State private var rightPreview = VersionComparePreviewState()
    @State private var comparisonMode = ComparisonMode.split
    @State private var sliderPosition = 0.5

    init(
        versions: [PlannerMediaLibraryVersion],
        api: PlannerAPI,
        session: PlannerSession,
        companyID: Int?
    ) {
        self.versions = versions
        self.api = api
        self.session = session
        self.companyID = companyID
        let latest = versions.first(where: \.isLatest) ?? versions.first
        let previous = versions.first(where: { $0.id != latest?.id }) ?? latest
        _leftVersionID = State(initialValue: latest?.id ?? 0)
        _rightVersionID = State(initialValue: previous?.id ?? 0)
    }

    private var leftVersion: PlannerMediaLibraryVersion? {
        versions.first { $0.id == leftVersionID }
    }

    private var rightVersion: PlannerMediaLibraryVersion? {
        versions.first { $0.id == rightVersionID }
    }

    private var canUseSlider: Bool {
        leftVersion.map { FileLibraryPreviewKind.resolve(for: $0.item) == .image } == true
            && rightVersion.map { FileLibraryPreviewKind.resolve(for: $0.item) == .image } == true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) {
                            versionPicker(
                                title: "First version",
                                selection: $leftVersionID,
                                excluding: rightVersionID
                            )
                            versionPicker(
                                title: "Second version",
                                selection: $rightVersionID,
                                excluding: leftVersionID
                            )
                        }
                        VStack(spacing: 10) {
                            versionPicker(
                                title: "First version",
                                selection: $leftVersionID,
                                excluding: rightVersionID
                            )
                            versionPicker(
                                title: "Second version",
                                selection: $rightVersionID,
                                excluding: leftVersionID
                            )
                        }
                    }

                    if canUseSlider {
                        Picker("Comparison view", selection: $comparisonMode) {
                            Text("Split view").tag(ComparisonMode.split)
                            Text("Slider").tag(ComparisonMode.slider)
                        }
                        .pickerStyle(.segmented)
                    }

                    if let leftVersion, let rightVersion {
                        if comparisonMode == .slider,
                           canUseSlider,
                           let leftImage = leftPreview.image,
                           let rightImage = rightPreview.image {
                            sliderComparison(leftImage: leftImage, rightImage: rightImage)
                        } else {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .top, spacing: 12) {
                                    previewColumn(version: leftVersion, state: leftPreview)
                                    previewColumn(version: rightVersion, state: rightPreview)
                                }
                                VStack(spacing: 12) {
                                    previewColumn(version: leftVersion, state: leftPreview)
                                    previewColumn(version: rightVersion, state: rightPreview)
                                }
                            }
                        }
                    } else {
                        Text("Two previewable versions are needed to compare.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Compare versions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .task(id: leftVersionID) {
            guard let item = leftVersion?.item else { return }
            leftPreview = await loadPreview(for: item)
        }
        .task(id: rightVersionID) {
            guard let item = rightVersion?.item else { return }
            rightPreview = await loadPreview(for: item)
        }
        .onChange(of: canUseSlider) { _, canUse in
            if !canUse { comparisonMode = .split }
        }
    }

    private func versionPicker(
        title: LocalizedStringKey,
        selection: Binding<Int>,
        excluding versionID: Int
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(versions.filter { $0.id != versionID }) { version in
                Text("Version \(version.version)").tag(version.id)
            }
        }
        .pickerStyle(.menu)
        .frame(minWidth: 145, maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            PlannerPalette.surface(for: colorScheme),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    @ViewBuilder
    private func previewColumn(
        version: PlannerMediaLibraryVersion,
        state: VersionComparePreviewState
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Version \(version.version)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PlannerPalette.primary)
                .lineLimit(1)
            FileLibraryPreviewCard(
                kind: FileLibraryPreviewKind.resolve(for: version.item),
                title: version.item.title,
                fileName: version.item.downloadFilename,
                image: state.image,
                document: state.document,
                mediaRequest: state.mediaRequest,
                isLoading: state.isLoading,
                error: state.error
            )
            .frame(minHeight: 240, maxHeight: 330)
        }
        .frame(minWidth: 260, maxWidth: .infinity, alignment: .leading)
    }

    private func sliderComparison(leftImage: UIImage, rightImage: UIImage) -> some View {
        VStack(spacing: 12) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Image(uiImage: rightImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    Image(uiImage: leftImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: geometry.size.width * sliderPosition)
                        }
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2)
                        .offset(x: geometry.size.width * sliderPosition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(FileLibraryPreviewCard.stageFill)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            sliderPosition = min(max(value.location.x / geometry.size.width, 0), 1)
                        }
                )
            }
            .frame(height: 340)
            Slider(value: $sliderPosition, in: 0...1)
                .accessibilityLabel("Comparison slider")
        }
    }

    @MainActor
    private func loadPreview(for item: PlannerMediaLibraryItem) async -> VersionComparePreviewState {
        let kind = FileLibraryPreviewKind.resolve(for: item)
        guard let companyID else {
            return VersionComparePreviewState(
                isLoading: false,
                error: String(
                    localized: "An active company is required to load this preview.",
                    locale: PlannerApplicationLanguage.currentLocale
                )
            )
        }
        do {
            switch kind {
            case .image:
                let data = try await api.getMediaLibraryPreview(
                    session: session,
                    companyID: companyID,
                    itemID: item.id
                )
                guard let image = UIImage(data: data) else {
                    return VersionComparePreviewState(
                        isLoading: false,
                        error: String(
                            localized: "This version preview could not be loaded.",
                            locale: PlannerApplicationLanguage.currentLocale
                        )
                    )
                }
                return VersionComparePreviewState(image: image, isLoading: false)
            case .document:
                let document = try await api.getMediaLibraryDocumentPreview(
                    session: session,
                    companyID: companyID,
                    itemID: item.id
                )
                return VersionComparePreviewState(document: document, isLoading: false)
            case .media:
                let request = try api.mediaLibraryPreviewRequest(
                    session: session,
                    companyID: companyID,
                    itemID: item.id,
                    previewSources: item.previewSources
                )
                return VersionComparePreviewState(mediaRequest: request, isLoading: false)
            case .none:
                return VersionComparePreviewState(
                    isLoading: false,
                    error: String(
                        localized: "This file does not have an available preview.",
                        locale: PlannerApplicationLanguage.currentLocale
                    )
                )
            }
        } catch is CancellationError {
            return VersionComparePreviewState(isLoading: false)
        } catch {
            return VersionComparePreviewState(
                isLoading: false,
                error: error.localizedDescription
            )
        }
    }
}

private struct VersionComparePreviewState {
    var image: UIImage?
    var document: PlannerMediaLibraryDocumentPreview?
    var mediaRequest: PlannerMediaLibraryPreviewRequest?
    var isLoading: Bool
    var error: String?

    init(
        image: UIImage? = nil,
        document: PlannerMediaLibraryDocumentPreview? = nil,
        mediaRequest: PlannerMediaLibraryPreviewRequest? = nil,
        isLoading: Bool = true,
        error: String? = nil
    ) {
        self.image = image
        self.document = document
        self.mediaRequest = mediaRequest
        self.isLoading = isLoading
        self.error = error
    }
}
