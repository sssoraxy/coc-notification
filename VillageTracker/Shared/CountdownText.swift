import SwiftUI

struct CountdownText: View {
    let end: Date
    var finishedText = "已完成"
    var date = Date()
    var widget = false
    var showsDays = true
    var live = false
    var widgetPreview = false
    var body: some View {
        Group {
            if widgetPreview, end > date, #available(iOS 18.0, macOS 15.0, *) {
                Text(CountdownFormat.units(showsDays: showsDays).format(.seconds(date.timeIntervalSince(end))))
            } else if !widget {
                if live, end > date {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(DisplayTime.remaining(until: end, now: context.date, finishedText: finishedText, showsDays: showsDays))
                    }
                } else {
                    Text(DisplayTime.remaining(until: end, now: date, finishedText: finishedText, showsDays: showsDays))
                }
            } else if end <= date {
                Text(finishedText)
            } else if #available(iOS 18.0, *) {
                Text(.durationOffset(to: end), format: CountdownFormat.units(showsDays: showsDays))
                    .contentTransition(.identity)
                    .transaction { $0.animation = nil }
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            } else {
                Text(DisplayTime.remaining(until: end, now: date, finishedText: finishedText, showsDays: showsDays))
            }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
    }
}
