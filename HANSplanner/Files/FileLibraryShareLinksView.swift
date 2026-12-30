import SwiftUI

struct FileLibraryShareLinksView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var links: [PlannerMediaLibraryShareLink] = []
    @State private var isLoading = true
    @State private var loadError: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView()
                } else if let loadError {
                    ContentUnavailableView {
                        Label("Share links unavailable", systemImage: "link")
                    } description: {
                        Text(verbatim: loadError)
                    } actions: {
                        Button("Try again") {
                            Task { await loadLinks() }
                        }
                    }
                } else if links.isEmpty {
                    ContentUnavailableView(
                        "No share links",
                        systemImage: "link",
                        description: Text("There are no available share links.")
                    )
                } else {
                    List(links) { link in
                        HStack(spacing: 12) {
                            Button {
                                guard let url = link.url.flatMap(URL.init(string:)) else { return }
                                openURL(url)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: link.title)
                                        .foregroundStyle(.primary)
                                    Text(String.localizedStringWithFormat(
                                        String(
                                            localized: "%d files",
                                            locale: PlannerApplicationLanguage.currentLocale
                                        ),
                                        link.itemCount
                                    ))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(link.url.flatMap(URL.init(string:)) == nil)

                            if let url = link.url.flatMap(URL.init(string:)) {
                                ShareLink(item: url) {
                                    Image(systemName: "square.and.arrow.up")
                                        .foregroundStyle(.secondary)
                                }
                                .accessibilityLabel("Share link")
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Share Links")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await loadLinks() }
        }
    }

    @MainActor
    private func loadLinks() async {
        guard let companyID else {
            isLoading = false
            loadError = String(
                localized: "Your account has no available company.",
                locale: PlannerApplicationLanguage.currentLocale
            )
            return
        }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            links = try await api.getMediaLibraryShareLinks(
                session: session,
                companyID: companyID
            )
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }
}
