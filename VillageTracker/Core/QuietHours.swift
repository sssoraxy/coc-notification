import Foundation

struct QuietHours: Codable, Equatable {
    var isEnabled = false
    var startMinute = 22 * 60
    var endMinute = 8 * 60

    var isValid: Bool { (0..<1440).contains(startMinute) && (0..<1440).contains(endMinute) }
    var isAllDay: Bool { startMinute == endMinute }
    var startText: String { clockText(startMinute) }
    var endText: String { clockText(endMinute) }
    var timeRangeText: String {
        if isAllDay { return "全天" }
        return startText + "–" + (startMinute > endMinute ? "次日 " : "") + endText
    }

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled, isValid else { return false }
        if isAllDay { return true }
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let minute = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        if startMinute < endMinute { return minute >= startMinute && minute < endMinute }
        return minute >= startMinute || minute < endMinute
    }

    func date(for minute: Int, relativeTo date: Date = Date(), calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: max(0, min(1439, minute)) / 60,
                      minute: max(0, min(1439, minute)) % 60, second: 0, of: date) ?? date
    }

    static func minute(from date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private func clockText(_ minute: Int) -> String {
        let value = max(0, min(1439, minute))
        return String(format: "%02d:%02d", value / 60, value % 60)
    }
}
