import Foundation

enum CountdownFormat {
    // Keep the concrete Foundation style: WidgetKit's remote renderer cannot
    // execute an app-defined formatter. UTC makes a day exactly 24 elapsed hours.
    static var components: Date.ComponentsFormatStyle { components(showsDays: true) }

    static func components(showsDays: Bool) -> Date.ComponentsFormatStyle {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var format = Date.ComponentsFormatStyle(style: .narrow, locale: Locale(identifier: "zh_CN"),
            calendar: calendar, fields: showsDays ? [.day, .hour, .minute, .second] : [.hour, .minute, .second])
        if #available(macOS 15.0, iOS 18.0, *) {
            // dateRange(endingAt:) fixes the upper bound. Negative ranges advance
            // the lower bound; the default positive style advances the end date
            // and makes SwiftUI reject every dynamic update in the widget.
            format.isPositive = false
        }
        return format
    }

    // Fixed two-digit units prevent WidgetKit countdown labels from dropping
    // zero-valued seconds/minutes or shifting width on single-digit ticks.
    @available(macOS 15.0, iOS 18.0, *)
    static var units: Duration.UnitsFormatStyle { units(showsDays: true) }

    @available(macOS 15.0, iOS 18.0, *)
    static func units(showsDays: Bool) -> Duration.UnitsFormatStyle {
        var format = Duration.UnitsFormatStyle(
            allowedUnits: showsDays ? [.days, .hours, .minutes, .seconds] : [.hours, .minutes, .seconds],
            width: .narrow,
            zeroValueUnits: .show(length: 2),
            valueLength: 2,
            fractionalPart: .hide(rounded: .down)
        )
        format.locale = Locale(identifier: "zh_CN")
        return format
    }
}
