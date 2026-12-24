import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WebKit

private struct FileLibraryEditOption: Identifiable {
    let value: String
    let label: LocalizedStringKey

    var id: String { value }
}

private struct FileLibrarySpotDeliControls: View {
    @Binding var broadcasters: [String]
    @Binding var exchange: Bool
    @Binding var tagOn: Bool
    let isDisabled: Bool

    private let broadcasterOptions = ["Ster", "Ad Alliance", "Talpa"]

    private var broadcasterSummary: String {
        broadcasters.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Only used in SpotDeli.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    broadcasterSelector
                    toggleControl("Exchange", isOn: $exchange)
                    toggleControl("Tag-on", isOn: $tagOn)
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    broadcasterSelector
                    HStack(spacing: 12) {
                        toggleControl("Exchange", isOn: $exchange)
                        toggleControl("Tag-on", isOn: $tagOn)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 10)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(uiColor: .separator), lineWidth: 1)
        }
    }

    private var broadcasterSelector: some View {
        HStack(spacing: 8) {
            Text("Broadcasters")
                .font(.body.weight(.semibold))
            Menu {
                ForEach(broadcasterOptions, id: \.self) { broadcaster in
                    Toggle(
                        broadcaster,
                        isOn: Binding(
                            get: { broadcasters.contains(broadcaster) },
                            set: { isSelected in
                                if isSelected && !broadcasters.contains(broadcaster) {
                                    broadcasters.append(broadcaster)
                                } else if !isSelected {
                                    broadcasters.removeAll { $0 == broadcaster }
                                }
                            }
                        )
                    )
                }
            } label: {
                HStack(spacing: 8) {
                    Text(broadcasterSummary.isEmpty ? "Not set" : broadcasterSummary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(width: 220, height: 40)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(uiColor: .separator), lineWidth: 1)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(isDisabled)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func toggleControl(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 4) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(Text(label))
                .disabled(isDisabled)
            Text(label)
                .fixedSize()
        }
    }
}

struct FileLibraryEditDetailsSheet: View {
    let api: PlannerAPI
    let session: PlannerSession
    let companyID: Int?
    let file: PlannerMediaLibraryItem
    @Binding var draft: PlannerMediaLibraryEditData
    @Binding var error: String?
    @Binding var isSaving: Bool
    @Binding var isDeleting: Bool
    let onSave: () async -> Void
    let onDelete: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var activeTab = 0
    @State private var relationTab = 0
    @State private var projectSearch = ""
    @State private var relationSearch = ""
    @State private var tagInput = ""
    @State private var advertiserOptions: [String] = []
    @State private var isLoadingAdvertisers = false
    @State private var advertiserLookupError: String?
    @State private var projects: [PlannerProject] = []
    @State private var relations: [PlannerMediaLibraryRelation] = []
    @State private var selectorError: String?
    @State private var pendingProjectDetails: PlannerProjectDetails?
    @State private var showProjectCopyConfirmation = false
    @State private var showDeleteConfirmation = false
    @FocusState private var isAdvertiserFocused: Bool

    private let categories: [FileLibraryEditOption] = [
        .init(value: "video_masters", label: "Video masters"),
        .init(value: "video", label: "Videos"),
        .init(value: "image", label: "Images"),
        .init(value: "audio", label: "Audio"),
        .init(value: "document", label: "Documents"),
        .init(value: "archive", label: "Archives"),
        .init(value: "wip", label: "WIP"),
        .init(value: "offline_edit", label: "Offline edit"),
        .init(value: "artwork", label: "Artwork"),
        .init(value: "print", label: "Print"),
        .init(value: "purchase_order", label: "Purchase order (PO)"),
        .init(value: "other", label: "Other")
    ]

    private let contents: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "generic", label: "Generic"),
        .init(value: "master", label: "Master"),
        .init(value: "olv", label: "OLV (online version)"),
        .init(value: "tvc", label: "TVC Content (TV commercial)")
    ]

    private let statuses: [FileLibraryEditOption] = [
        .init(value: "", label: "Not set"),
        .init(value: "waiting_for_approval", label: "Waiting for approval"),
        .init(value: "rejected", label: "Rejected"),
        .init(value: "approved", label: "Approved")
    ]

    private var relationName: String {
        switch relationTab {
        case 0: draft.accountName
        case 1: draft.agencyName
        default: draft.productionCompanyName
        }
    }

    private var contentOptions: [FileLibraryEditOption] {
        guard !draft.content.isEmpty, !contents.contains(where: { $0.value == draft.content }) else {
            return contents
        }
        return contents + [FileLibraryEditOption(
            value: draft.content,
            label: LocalizedStringKey(draft.content)
        )]
    }

    private var statusOptions: [FileLibraryEditOption] {
        guard !draft.status.isEmpty, !statuses.contains(where: { $0.value == draft.status }) else {
            return statuses
        }
        return statuses + [FileLibraryEditOption(
            value: draft.status,
            label: LocalizedStringKey(draft.status)
        )]
    }

    var body: some View {
        Form {
            Picker("Editor tab", selection: $activeTab) {
                Text("Details").tag(0)
                Text("File information").tag(1)
                Text("Derivatives").tag(2)
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            if activeTab == 0 {
                detailsForm
            } else if activeTab == 1 {
                Section("File information") {
                    if file.fileInformation.isEmpty {
                        Text("No file information is available.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(file.fileInformation) { row in
                            if row.isSection {
                                Text(row.label)
                                    .font(.headline)
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.leading, CGFloat(row.depth) * 12)
                            } else {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.label)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(row.value)
                                        .font(.body)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.leading, CGFloat(row.depth) * 12)
                            }
                        }
                    }
                }
            } else {
                Section("Derivatives") {
                    if file.derivatives.isEmpty {
                        Text("No generated derivatives are available for this file yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(file.derivatives) { derivative in
                            VStack(alignment: .leading, spacing: 6) {
                                LabeledContent("Method", value: derivative.method)
                                if let type = derivative.type {
                                    LabeledContent("Type", value: type)
                                }
                                if let params = derivative.params {
                                    LabeledContent("Parameters", value: params)
                                }
                                if derivative.width != nil || derivative.height != nil {
                                    LabeledContent(
                                        "Dimensions",
                                        value: "\(derivative.width.map(String.init) ?? "—") × \(derivative.height.map(String.init) ?? "—")"
                                    )
                                }
                                if let size = derivative.sizeHuman {
                                    LabeledContent("Size", value: size)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }

            if let selectorError {
                Section {
                    Text(verbatim: selectorError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            if let error {
                Section {
                    Text(verbatim: error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Edit media")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .disabled(isSaving || isDeleting)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    commitPendingTags()
                    Task { await onSave() }
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Save")
                    }
                }
                .disabled(isSaving || isDeleting || draft.filename.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).isEmpty)
                .accessibilityIdentifier("fileLibrary.saveDetails")
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Delete", role: .destructive) {
                    showDeleteConfirmation = true
                }
                .disabled(isSaving || isDeleting)
            }
        }
        .confirmationDialog(
            "Use project details?",
            isPresented: $showProjectCopyConfirmation,
            titleVisibility: .visible
        ) {
            Button("Use project details") {
                guard let project = pendingProjectDetails else { return }
                copyProjectDetails(project)
                pendingProjectDetails = nil
            }
            Button("Keep current details", role: .cancel) {
                pendingProjectDetails = nil
            }
        } message: {
            Text("Changing the project number can also update the account, agency, production company, product, and title. Continue?")
        }
        .confirmationDialog(
            "Delete this file?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move to Recently Deleted", role: .destructive) {
                Task { await onDelete() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can restore this file later.")
        }
        .task(id: "\(companyID ?? 0):\(projectSearch)") {
            await searchProjects()
        }
        .task(id: "\(companyID ?? 0):\(draft.advertiser)") {
            await searchAdvertisers()
        }
        .task(id: "\(companyID ?? 0):\(relationTab):\(relationSearch)") {
            await searchRelations()
        }
    }

    @ViewBuilder
    private var detailsForm: some View {
        Section {
            Text("Add a filename, description, project relations, product, and title without changing the original file.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField("Filename", text: $draft.filename)
                .textInputAutocapitalization(.sentences)
                .onChange(of: draft.filename) { _, value in
                    draft.filename = clampedTo120(value)
                }
            TextField("Search projects", text: $projectSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            ForEach(projects) { project in
                Button {
                    Task { await selectProject(project) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Project \(project.projectNumber)")
                            .font(.body.weight(.medium))
                        Text([project.product, project.title]
                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(isSaving || isDeleting)
            }
            TextField(
                "Project number",
                text: Binding(
                    get: { draft.projectNumber },
                    set: { value in
                        draft.projectNumber = String(value.filter(\.isNumber).prefix(20))
                        draft.projectID = nil
                    }
                )
            )
            .keyboardType(.numberPad)
            if draft.projectID != nil || !draft.projectNumber.isEmpty {
                Button("Clear project", role: .destructive) {
                    draft.projectID = nil
                    draft.projectNumber = ""
                }
            }
        } header: {
            Text("Project")
        }

        Section("Project relations") {
            Picker("Relation type", selection: $relationTab) {
                Text("Account").tag(0)
                Text("Agency").tag(1)
                Text("Production Company").tag(2)
            }
            .pickerStyle(.segmented)
            TextField("Search relations", text: $relationSearch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(draft.projectID == nil && draft.projectNumber.isEmpty)
            if !relationName.isEmpty {
                LabeledContent("Selected", value: relationName)
                Button("Clear relation", role: .destructive) {
                    setRelation(nil)
                }
            }
            ForEach(relations) { relation in
                Button {
                    setRelation(relation)
                    relationSearch = ""
                } label: {
                    Text(verbatim: relation.name)
                }
                .disabled(isSaving || isDeleting || (draft.projectID == nil && draft.projectNumber.isEmpty))
            }
        }

        Section("Editorial details") {
            TextField("Product", text: $draft.product)
                .onChange(of: draft.product) { _, value in
                    if value.count > 100 { draft.product = String(value.prefix(100)) }
                }
            TextField("Title", text: $draft.title)
                .onChange(of: draft.title) { _, value in
                    if value.count > 100 { draft.title = String(value.prefix(100)) }
                }
            TextField("Description", text: $draft.description, axis: .vertical)
                .lineLimit(3...6)
                .onChange(of: draft.description) { _, value in
                    if value.count > 1000 { draft.description = String(value.prefix(1000)) }
                }
            TextField("Advertiser", text: $draft.advertiser)
                .focused($isAdvertiserFocused)
                .onChange(of: draft.advertiser) { _, value in
                    if value.count > 40 { draft.advertiser = String(value.prefix(40)) }
                }
            if isAdvertiserFocused {
                if isLoadingAdvertisers {
                    ProgressView("Loading advertisers...")
                }
                if let advertiserLookupError {
                    Text(verbatim: advertiserLookupError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                ForEach(advertiserOptions, id: \.self) { advertiser in
                    Button {
                        draft.advertiser = advertiser
                        isAdvertiserFocused = false
                    } label: {
                        Text(verbatim: advertiser)
                    }
                    .disabled(isSaving || isDeleting)
                }
                let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
                if !query.isEmpty && !advertiserOptions.contains(where: {
                    $0.caseInsensitiveCompare(query) == .orderedSame
                }) {
                    Button {
                        draft.advertiser = query
                        isAdvertiserFocused = false
                    } label: {
                        Label {
                            Text("Create \"\(query)\"")
                        } icon: {
                            PlannerAddIcon()
                        }
                    }
                    .disabled(isSaving || isDeleting)
                }
            }
            Picker("Category", selection: $draft.displayCategory) {
                Text("Not set").tag("")
                ForEach(categories) { category in
                    Text(category.label).tag(category.value)
                }
            }
            Picker("Content", selection: $draft.content) {
                ForEach(contentOptions) { content in
                    Text(content.label).tag(content.value)
                }
            }
            .onChange(of: draft.content) { _, value in
                if value.isEmpty {
                    draft.status = ""
                    draft.comment = ""
                }
            }
        }

        if !draft.content.isEmpty {
            Section("Approval") {
                Picker("Status", selection: $draft.status) {
                    ForEach(statusOptions) { status in
                        Text(status.label).tag(status.value)
                    }
                }
                TextField("Approved By", text: $draft.approvedBy)
                    .onChange(of: draft.approvedBy) { _, value in
                        draft.approvedBy = clampedTo120(value)
                    }
                FileLibrarySpotDeliControls(
                    broadcasters: $draft.broadcasters,
                    exchange: $draft.exchange,
                    tagOn: $draft.tagOn,
                    isDisabled: isSaving || isDeleting
                )
                TextField("Comment", text: $draft.comment)
                    .onChange(of: draft.comment) { _, value in
                        if value.count > 40 { draft.comment = String(value.prefix(40)) }
                    }
            }
        }

        Section("Tags") {
            FileLibraryTagInput(tags: $draft.tags, input: $tagInput)
        }
    }

    private func commitPendingTags() {
        draft.tags = normalizedFileLibraryTags(
            draft.tags + tagInput.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        tagInput = ""
    }

    private func searchProjects() async {
        guard let companyID else {
            projects = []
            return
        }
        let query = projectSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            projects = try await api.getProjects(
                session: session,
                companyID: companyID,
                search: query,
                page: 1
            ).data
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func searchAdvertisers() async {
        guard let companyID else {
            advertiserOptions = []
            return
        }
        let query = draft.advertiser.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoadingAdvertisers = true
        defer { isLoadingAdvertisers = false }
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            advertiserOptions = try await api.getAdvertiserSuggestions(
                session: session,
                companyID: companyID,
                search: query
            )
            advertiserLookupError = nil
        } catch is CancellationError {
            return
        } catch {
            advertiserLookupError = error.localizedDescription
        }
    }

    private func searchRelations() async {
        guard let companyID else {
            relations = []
            return
        }
        let query = relationSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !query.isEmpty {
                try await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            let results = try await api.getMediaLibraryRelations(
                session: session,
                companyID: companyID,
                search: query
            )
            guard !Task.isCancelled else { return }
            relations = results
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func selectProject(_ project: PlannerProject) async {
        guard let companyID else { return }
        do {
            let details = try await api.getProjectDetails(
                session: session,
                companyID: companyID,
                projectID: project.id
            )
            draft.projectID = details.id
            draft.projectNumber = String(details.projectNumber)
            pendingProjectDetails = details
            showProjectCopyConfirmation = true
            projectSearch = ""
            projects = []
            selectorError = nil
        } catch is CancellationError {
            return
        } catch {
            selectorError = error.localizedDescription
        }
    }

    private func copyProjectDetails(_ project: PlannerProjectDetails) {
        draft.title = project.title ?? ""
        draft.product = project.product ?? ""
        draft.accountID = project.accountID
        draft.accountName = project.account?.name ?? ""
        draft.agencyID = project.agencyID
        draft.agencyName = project.agency?.name ?? ""
        draft.productionCompanyID = project.productionCompanyID
        draft.productionCompanyName = project.productionCompany?.name ?? ""
        draft.description = project.description ?? ""
        draft.advertiser = project.advertiser ?? ""
    }

    private func setRelation(_ relation: PlannerMediaLibraryRelation?) {
        switch relationTab {
        case 0:
            draft.accountID = relation?.id
            draft.accountName = relation?.name ?? ""
        case 1:
            draft.agencyID = relation?.id
            draft.agencyName = relation?.name ?? ""
        default:
            draft.productionCompanyID = relation?.id
            draft.productionCompanyName = relation?.name ?? ""
        }
    }
}

private func normalizedFileLibraryTags(_ tags: [String]) -> [String] {
    var seen = Set<String>()
    return tags.compactMap { tag in
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
        return trimmed
    }
}

private struct FileLibraryTagInput: View {
    @Binding var tags: [String]
    @Binding var input: String
    @FocusState private var isFocused: Bool

    var body: some View {
        FileLibraryTagFlowLayout {
            ForEach(Array(tags.enumerated()), id: \.offset) { index, tag in
                HStack(spacing: 5) {
                    Text(tag)
                        .lineLimit(1)
                    Button {
                        tags.remove(at: index)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove tag")
                }
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.secondary.opacity(0.14), in: Capsule())
            }

            TextField("For example: promo, homepage, client review", text: $input)
                .textFieldStyle(.plain)
                .frame(minWidth: 140, idealWidth: 180, maxWidth: 240, alignment: .leading)
                .focused($isFocused)
                .submitLabel(.done)
                .onSubmit(commitInput)
                .onChange(of: input) { _, value in
                    guard value.contains(",") else { return }
                    let parts = value.split(separator: ",", omittingEmptySubsequences: false)
                    tags = normalizedFileLibraryTags(tags + parts.dropLast().map(String.init))
                    input = parts.last.map(String.init) ?? ""
                }
                .onChange(of: isFocused) { _, focused in
                    if !focused { commitInput() }
                }
        }
        .padding(8)
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(.quaternary, lineWidth: 1)
        }
    }

    private func commitInput() {
        tags = normalizedFileLibraryTags(
            tags + input.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        )
        input = ""
    }
}

private struct FileLibraryTagFlowLayout: Layout {
    private let horizontalSpacing: CGFloat = 8
    private let verticalSpacing: CGFloat = 8

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        layout(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layout(subviews, width: bounds.width)
        for (subview, origin) in zip(subviews, result.origins) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: .unspecified
            )
        }
    }

    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var contentWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + verticalSpacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            contentWidth = max(contentWidth, x - horizontalSpacing)
        }

        return (
            CGSize(width: min(contentWidth, width), height: subviews.isEmpty ? 0 : y + rowHeight),
            origins
        )
    }
}

