import Foundation

@available(macOS 15.0, iOS 18.0, *)
enum CountdownFormat {
    // WidgetKit renders this Foundation style remotely. Keep every field at
    // least two digits wide, including zero seconds on a minute boundary.
    static var units: Duration.UnitsFormatStyle { units(showsDays: true) }

    static func units(showsDays: Bool) -> Duration.UnitsFormatStyle {
        var format = Duration.UnitsFormatStyle(
            allowedUnits: showsDays ? [.days, .hours, .minutes, .seconds] : [.hours, .minutes, .seconds],
            width: .narrow,
            zeroValueUnits: .show(length: 2),
            valueLengthLimits: 2...,
            fractionalPart: .hide(rounded: .down)
        )
        format.locale = Locale(identifier: "zh_CN")
        return format
    }

    static func remaining(until end: Date, at date: Date, showsDays: Bool) -> String {
        units(showsDays: showsDays).format(.seconds(min(0, date.timeIntervalSince(end))))
    }
}
