import Foundation

enum PlannerDateFormatting {
    static func displayDate(_ date: Date, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.setLocalizedDateFormatFromTemplate("ddMMyyyy")
        return formatter.string(from: date)
    }

    static func displayDate(_ value: String?, locale: Locale = .current) -> String? {
        guard let value else { return nil }
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = String(trimmedValue.prefix(10))

        let inputFormatter = DateFormatter()
        inputFormatter.locale = Locale(identifier: "en_US_POSIX")
        inputFormatter.calendar = Calendar(identifier: .gregorian)
        inputFormatter.dateFormat = "yyyy-MM-dd"
        inputFormatter.isLenient = false
        guard let date = inputFormatter.date(from: dateText) else { return trimmedValue }

        let outputFormatter = DateFormatter()
        outputFormatter.locale = locale
        outputFormatter.calendar = Calendar(identifier: .gregorian)
        outputFormatter.setLocalizedDateFormatFromTemplate("ddMMyyyy")
        return outputFormatter.string(from: date)
    }
}
