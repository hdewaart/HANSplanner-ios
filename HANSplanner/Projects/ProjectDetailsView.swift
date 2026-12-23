import SwiftUI

struct ProjectDetailsView: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let projectID: Int
    let realtimeRefreshID: Int
    let onMutation: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var project: PlannerProjectDetails?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var isEditing = false
    @State private var showDeleteConfirmation = false
    @State private var isDeleting = false
    @State private var conflictMessage = ""
    @State private var showConflictAlert = false

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading project…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let project {
                details(project)
            } else {
                ContentUnavailableView {
                    Label("Couldn’t load project", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(LocalizedStringKey(errorMessage ?? "The project could not be loaded."))
                } actions: {
                    Button("Try again") {
                        Task { await loadProject() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            AppDetailsHeader(title: headerTitle, onBack: { dismiss() }) {
                if project != nil {
                    AppDetailsHeaderEditButton(
                        accessibilityLabel: "Edit project"
                    ) {
                        isEditing = true
                    }
                    Menu {
                        Button {
                            isEditing = true
                        } label: {
                            Label {
                                Text("Edit project")
                            } icon: {
                                PlannerEditIcon(size: 18)
                            }
                        }
                        Button("Delete project", systemImage: "trash", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                        .disabled(isDeleting)
                    } label: {
                        Image(systemName: "ellipsis.vertical")
                            .font(.title3)
                            .frame(width: 48, height: 48)
                    }
                    .accessibilityLabel("Project actions")
                }
            }
            .background(PlannerPalette.background(for: colorScheme))
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $isEditing) {
            if let project {
                NavigationStack {
                    ProjectEditorView(
                        api: api,
                        session: session,
                        companyID: companyID,
                        project: project,
                        onSaved: { _ in
                            onMutation()
                            await loadProject()
                        },
                        onConflict: { message in
                            conflictMessage = message
                            showConflictAlert = true
                        }
                    )
                }
            }
        }
        .confirmationDialog(
            "Delete this project?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete project", role: .destructive) {
                Task { await deleteProject() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This project will be removed from the active project list.")
        }
        .alert("Project changed", isPresented: $showConflictAlert) {
            Button("OK") {
                Task { await loadProject() }
            }
        } message: {
            Text(LocalizedStringKey(conflictMessage))
        }
        .task(id: "\(companyID ?? 0):\(projectID):\(realtimeRefreshID)") {
            await loadProject()
        }
    }

    private var headerTitle: Text {
        guard let project else { return Text("Project #\(String(projectID))") }
        return project.title.map { Text(verbatim: $0) }
            ?? Text("Project #\(String(project.projectNumber))")
    }

    @ViewBuilder
    private func details(_ project: PlannerProjectDetails) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                if let errorMessage {
                    Text(LocalizedStringKey(errorMessage))
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                PlannerDetailCard(title: "Summary") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("P#\(String(project.projectNumber))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(project.status == 1 ? "Confirmed" : "Unconfirmed")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.secondary.opacity(0.14), in: Capsule())
                        }
                        Text(projectSummaryTitle(for: project))
                        .font(.title3.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                }
                PlannerDetailCard(title: "Project details") {
                    detailRow("Project number", value: String(project.projectNumber))
                    detailRow("Title", value: project.title)
                    detailRow("Product", value: project.product)
                    detailRow("Advertiser", value: project.advertiser)
                    detailRow(
                        "Created",
                        value: PlannerDateFormatting.displayDate(project.created, locale: locale)
                    )
                    detailRow(
                        "Due date",
                        value: PlannerDateFormatting.displayDate(project.dueDate, locale: locale)
                    )
                    detailRow("Status", value: project.status.map {
                        $0 == 1 ? "Confirmed" : "Unconfirmed"
                    })
                    detailRow("Created by", value: project.createdBy)
                }
                PlannerDetailCard(title: "Client and production") {
                    detailRow("Account", value: project.account?.name)
                    detailRow("Agency", value: project.agency?.name)
                    detailRow("Production company", value: project.productionCompany?.name)
                }
                if let fixedPrice = project.fixedPrice, !fixedPrice.isEmpty {
                    PlannerDetailCard(title: "Pricing") {
                        detailRow("Fixed price", value: fixedPrice)
                    }
                }
                if let description = project.description, !description.isEmpty {
                    PlannerDetailCard(title: "Description") {
                        Text(description)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 14)
                            .textSelection(.enabled)
                    }
                }
                if let instructions = project.instructions, !instructions.isEmpty {
                    PlannerDetailCard(title: "Instructions") {
                        Text(instructions)
                            .font(.body)
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 14)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(16)
        }
        .background(PlannerPalette.background(for: colorScheme).ignoresSafeArea())
    }

    private func projectSummaryTitle(for project: PlannerProjectDetails) -> String {
        if let title = project.title?.trimmingCharacters(in: .whitespacesAndNewlines),
           !title.isEmpty {
            return title
        }
        if let product = project.product?.trimmingCharacters(in: .whitespacesAndNewlines),
           !product.isEmpty {
            return product
        }
        return "Untitled project"
    }

    @ViewBuilder
    private func detailRow(_ title: LocalizedStringKey, value: String?) -> some View {
        if let value, !value.isEmpty {
            PlannerDetailRow(label: title, value: value)
        }
    }

    @MainActor
    private func loadProject() async {
        guard let companyID else {
            isLoading = false
            errorMessage = "Your account has no available company."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            project = try await api.getProjectDetails(
                session: session,
                companyID: companyID,
                projectID: projectID
            )
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func deleteProject() async {
        guard let companyID, let project else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await api.deleteProject(
                session: session,
                companyID: companyID,
                projectID: project.id,
                updatedAt: project.updatedAt
            )
            onMutation()
            dismiss()
        } catch let error as PlannerAPIError {
            if case let .conflict(message) = error {
                conflictMessage = message
                showConflictAlert = true
            } else {
                errorMessage = error.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
