import SwiftUI

struct AppSettingsView: View {
    let session: PlannerSession
    var onSelectTab: (String) -> Void = { _ in }
    var onSelectCompany: (PlannerCompany) -> Void = { _ in }
    @Binding var appearanceMode: String
    @Binding var applicationLanguage: String
    @Binding var defaultCalendarPeriod: String
    @Binding var defaultCalendarStartMinutes: Int
    @Binding var calendarWorkdayStartMinutes: Int?
    @Binding var calendarWorkdayEndMinutes: Int?
    @Binding var hiddenResourceIDsRaw: String
    @Binding var showDeletedEvents: Bool
    @Binding var fileLibrarySort: String
    @Binding var fileLibraryTableSortBy: String
    @Binding var fileLibrarySortDirection: String
    @Binding var fileLibraryFoldersOrder: String

    @Environment(\.colorScheme) private var colorScheme
    @State private var resources: [PlannerCalendarResource] = []
    @State private var isLoadingResources = false
    @State private var resourcesError: String?

    private var companySelection: Binding<Int> {
        Binding(
            get: { session.activeCompany?.id ?? session.companies.first?.id ?? 0 },
            set: { id in
                if let company = session.companies.first(where: { $0.id == id }) {
                    onSelectCompany(company)
                }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if session.companies.count > 1 {
                    Section("Company") {
                        Picker("Active company", selection: companySelection) {
                            ForEach(session.companies) { company in
                                Text(company.name).tag(company.id)
                            }
                        }
                    }
                }

                Section {
                    NavigationLink("Calendar", destination: calendarSettings)
                    NavigationLink("File Library", destination: fileLibrarySettings)
                }

                Section("Language") {
                    Picker("Application language", selection: $applicationLanguage) {
                        ForEach(PlannerApplicationLanguage.allCases) { language in
                            if language == .followDevice {
                                Text("Follow device")
                                    .tag(language.rawValue)
                                    .accessibilityIdentifier(
                                        "settings.applicationLanguage.\(language.rawValue)"
                                    )
                            } else {
                                Text(language.nativeName)
                                    .tag(language.rawValue)
                                    .accessibilityIdentifier(
                                        "settings.applicationLanguage.\(language.rawValue)"
                                    )
                            }
                        }
                    }
                    .accessibilityIdentifier("settings.applicationLanguage")
                }

                Section("Appearance") {
                    Picker("Theme", selection: $appearanceMode) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.segmented)
                }

            }
            .scrollContentBackground(.hidden)
            .background(PlannerPalette.background(for: colorScheme))
            .safeAreaInset(edge: .top, spacing: 0) {
                PlannerAppHeader(
                    title: Text("Settings"),
                    company: session.activeCompany ?? session.companies.first,
                    userName: session.user?.name ?? "HANSplanner",
                    onSelectTab: onSelectTab
                ) {
                    EmptyView()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task(id: session.activeCompany?.id ?? session.companies.first?.id) {
                await loadResources()
            }
        }
    }

    private var calendarSettings: some View {
        Form {
            Section("Calendar") {
                    Picker("Default view", selection: $defaultCalendarPeriod) {
                        Text("Day").tag(PlannerCalendarPeriod.day.rawValue)
                        Text("Week").tag(PlannerCalendarPeriod.week.rawValue)
                        Text("Month").tag(PlannerCalendarPeriod.month.rawValue)
                    }

                    DatePicker(
                        "Calendar start time",
                        selection: calendarStartTime,
                        displayedComponents: .hourAndMinute
                    )
                    Text("Choose the first visible time when Day view opens.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Text("Full workday times")
                        .font(.headline)
                    Text("Set the times applied by Full Workday in the event editor.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    DatePicker(
                        "Start",
                        selection: calendarWorkdayStartTime,
                        displayedComponents: .hourAndMinute
                    )
                    if calendarWorkdayStartMinutes == nil {
                        Text("Not set")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Clear start") {
                        calendarWorkdayStartMinutes = nil
                    }
                    .disabled(calendarWorkdayStartMinutes == nil)
                    DatePicker(
                        "End",
                        selection: calendarWorkdayEndTime,
                        displayedComponents: .hourAndMinute
                    )
                    if calendarWorkdayEndMinutes == nil {
                        Text("Not set")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Clear end") {
                        calendarWorkdayEndMinutes = nil
                    }
                    .disabled(calendarWorkdayEndMinutes == nil)

                    Toggle("Show deleted events", isOn: $showDeletedEvents)
            }

            Section("Hidden resources") {
                    if isLoadingResources {
                        ProgressView("Loading resources…")
                    } else if let resourcesError {
                        Text(LocalizedStringKey(resourcesError))
                            .font(.footnote)
                            .foregroundStyle(.red)
                        Button("Try again") {
                            Task { await loadResources() }
                        }
                    } else if resources.isEmpty {
                        Text("No resources available.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(resources) { resource in
                            Toggle(
                                resource.name,
                                isOn: Binding(
                                    get: { hiddenResourceIDs.contains(resource.id) },
                                    set: { setResourceHidden(resource.id, hidden: $0) }
                                )
                            )
                        }
                    }
            }
        }
        .scrollContentBackground(.hidden)
        .background(PlannerPalette.background(for: colorScheme))
        .navigationTitle("Calendar")
    }

    private var fileLibrarySettings: some View {
        Form {
            Section {
                Text("These sorting preferences are saved only on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Picker("Order", selection: $fileLibrarySort) {
                    Text("Newest first").tag("newest")
                    Text("Oldest first").tag("oldest")
                    Text("Recently updated").tag("recently_updated")
                    Text("ID: ascending").tag("id")
                    Text("ID: descending").tag("id_descending")
                }
                Picker("Sort by", selection: $fileLibraryTableSortBy) {
                    Text("Default").tag("none")
                    Text("File name").tag("file")
                    Text("Category").tag("category")
                    Text("Resolution").tag("resolution")
                    Text("Status").tag("status")
                    Text("Publication status").tag("publication_status")
                    Text("Versions").tag("versions")
                    Text("Comments").tag("comments")
                    Text("Uploaded by").tag("uploaded_by")
                    Text("Uploaded at").tag("uploaded_at")
                    Text("Size").tag("size")
                }
                Picker("Sort direction", selection: $fileLibrarySortDirection) {
                    Text("Ascending").tag("asc")
                    Text("Descending").tag("desc")
                }
                Picker("Folder placement", selection: $fileLibraryFoldersOrder) {
                    Text("Folders separate").tag("separate")
                    Text("Mix folders with files").tag("together")
                }
            } header: {
                Text("File Library")
            }
        }
        .scrollContentBackground(.hidden)
        .background(PlannerPalette.background(for: colorScheme))
        .navigationTitle("File Library")
    }

    private var hiddenResourceIDs: Set<Int> {
        Set(
            hiddenResourceIDsRaw
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        )
    }

    private var calendarStartTime: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.year = 2000
                components.month = 1
                components.day = 1
                components.hour = defaultCalendarStartMinutes / 60
                components.minute = defaultCalendarStartMinutes % 60
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                guard let hour = components.hour, let minute = components.minute else { return }
                defaultCalendarStartMinutes = hour * 60 + minute
            }
        )
    }

    private var calendarWorkdayStartTime: Binding<Date> {
        workdayTimeBinding(minutes: calendarWorkdayStartMinutes, defaultMinutes: 9 * 60) {
            calendarWorkdayStartMinutes = $0
        }
    }

    private var calendarWorkdayEndTime: Binding<Date> {
        workdayTimeBinding(minutes: calendarWorkdayEndMinutes, defaultMinutes: 17 * 60) {
            calendarWorkdayEndMinutes = $0
        }
    }

    private func workdayTimeBinding(
        minutes: Int?,
        defaultMinutes: Int,
        onChange: @escaping (Int?) -> Void
    ) -> Binding<Date> {
        Binding(
            get: { timeDate(minutes: minutes ?? defaultMinutes) },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                guard let hour = components.hour, let minute = components.minute else { return }
                onChange(hour * 60 + minute)
            }
        )
    }

    private func timeDate(minutes: Int) -> Date {
        var components = DateComponents()
        components.year = 2000
        components.month = 1
        components.day = 1
        components.hour = minutes / 60
        components.minute = minutes % 60
        return Calendar.current.date(from: components) ?? Date()
    }

    private func setResourceHidden(_ resourceID: Int, hidden: Bool) {
        var ids = hiddenResourceIDs
        if hidden {
            ids.insert(resourceID)
        } else {
            ids.remove(resourceID)
        }
        hiddenResourceIDsRaw = ids.sorted().map(String.init).joined(separator: ",")
    }

    @MainActor
    private func loadResources() async {
        guard let companyID = session.activeCompany?.id ?? session.companies.first?.id else {
            resources = []
            resourcesError = nil
            return
        }

        isLoadingResources = true
        resourcesError = nil
        defer { isLoadingResources = false }
        do {
            resources = try await PlannerAPI().getCalendarResources(
                session: session,
                companyID: companyID
            )
        } catch is CancellationError {
            return
        } catch {
            resourcesError = error.localizedDescription
        }
    }
}
