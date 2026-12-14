import SwiftUI

struct PlannerProjectDeadlinesSheet: View {
    let page: PlannerProjectDeadlinesPage
    let isLoading: Bool
    let error: String?
    let locale: Locale
    let onRetry: () -> Void
    let onPageChange: (Int) -> Void
    let onProjectNumberSelected: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Text("Only projects with incomplete bookings are shown.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if isLoading {
                Section {
                    HStack {
                        ProgressView()
                        Text("Loading project deadlines…")
                            .padding(.leading, 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            } else if let error {
                Section {
                    Text(error)
                        .foregroundStyle(.red)
                    Button("Try again", action: onRetry)
                }
            } else if page.data.isEmpty {
                ContentUnavailableView(
                    "No project deadlines",
                    systemImage: "checkmark.circle",
                    description: Text("No overdue or upcoming project deadlines.")
                )
            } else {
                Section {
                    ForEach(page.data) { project in
                        Button {
                            dismiss()
                            onProjectNumberSelected(project.projectNumber)
                        } label: {
                            projectRow(project)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if page.lastPage > 1 {
                    Section {
                        HStack {
                            Text("Showing \(page.from)–\(page.to) of \(page.total)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Previous") {
                                onPageChange(page.currentPage - 1)
                            }
                            .disabled(page.currentPage <= 1)
                            Button("Next") {
                                onPageChange(page.currentPage + 1)
                            }
                            .disabled(page.currentPage >= page.lastPage)
                        }
                    }
                }
            }
        }
        .navigationTitle("Project deadlines")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
    }

    private func projectRow(_ project: PlannerProjectDeadline) -> some View {
        let isOverdue = project.deadlineStatus == "overdue"
        let title = [project.product, project.title]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Untitled project"

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Project \(project.projectNumber)")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Text(deadlineStatus(project))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isOverdue ? .red : .orange)
            }
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Text("Due \(formattedDate(project.dueDate))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func deadlineStatus(_ project: PlannerProjectDeadline) -> String {
        if project.deadlineStatus == "overdue" {
            return project.daysUntilDue == -1
                ? "Overdue by 1 day"
                : "Overdue by \(abs(project.daysUntilDue)) days"
        }
        if project.daysUntilDue == 0 { return "Due today" }
        if project.daysUntilDue == 1 { return "Due in 1 day" }
        return "Due in \(project.daysUntilDue) days"
    }

    private func formattedDate(_ value: String) -> String {
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.calendar = Calendar(identifier: .gregorian)
        input.timeZone = TimeZone(secondsFromGMT: 0)
        input.dateFormat = "yyyy-MM-dd"
        guard let date = input.date(from: value) else { return value }

        let output = DateFormatter()
        output.locale = locale
        output.calendar = Calendar(identifier: .gregorian)
        output.timeZone = TimeZone(secondsFromGMT: 0)
        output.dateStyle = .long
        output.timeStyle = .none
        return output.string(from: date)
    }
}
