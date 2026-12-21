import Foundation

func plannerCalendarIsFullWorkday(
    start: Date,
    end: Date,
    workdayStartMinutes: Int?,
    workdayEndMinutes: Int?
) -> Bool {
    guard let workdayStartMinutes,
          let workdayEndMinutes,
          (0..<24 * 60).contains(workdayStartMinutes),
          (0..<24 * 60).contains(workdayEndMinutes) else {
        return false
    }

    return minutesSinceMidnight(start) == workdayStartMinutes
        && minutesSinceMidnight(end) == workdayEndMinutes
}

func plannerCalendarApplyingFullWorkday(
    start: Date,
    end: Date,
    workdayStartMinutes: Int?,
    workdayEndMinutes: Int?
) -> (start: Date, end: Date)? {
    guard let workdayStartMinutes,
          let workdayEndMinutes,
          (0..<24 * 60).contains(workdayStartMinutes),
          (0..<24 * 60).contains(workdayEndMinutes),
          let updatedStart = date(
            start,
            atMinutesSinceMidnight: workdayStartMinutes
          ),
          let updatedEnd = date(
            end,
            atMinutesSinceMidnight: workdayEndMinutes
          ) else {
        return nil
    }

    return (updatedStart, updatedEnd)
}

private func minutesSinceMidnight(_ date: Date) -> Int {
    let components = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (components.hour ?? 0) * 60 + (components.minute ?? 0)
}

private func date(_ date: Date, atMinutesSinceMidnight minutes: Int) -> Date? {
    Calendar.current.date(
        bySettingHour: minutes / 60,
        minute: minutes % 60,
        second: 0,
        of: date
    )
}
