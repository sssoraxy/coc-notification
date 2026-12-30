import SwiftUI

struct CountdownText: View {
    let end: Date
    var finishedText = "已完成"
    var date = Date()
    var widget = false
    var showsDays = true
    var live = false
    var widgetPreview = false
    @Environment(\.multilineTextAlignment) private var alignment

    var body: some View {
        Group {
            if end <= date {
                Text(finishedText)
            } else if widgetPreview, #available(iOS 18.0, macOS 15.0, *) {
                Text(CountdownFormat.remaining(until: end, at: date, showsDays: showsDays))
            } else if widget, #available(iOS 18.0, macOS 15.0, *) {
                widgetCountdown
            } else if live, !widget {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(DisplayTime.remaining(until: end, now: context.date, finishedText: finishedText, showsDays: showsDays))
                }
            } else {
                Text(DisplayTime.remaining(until: end, now: date, finishedText: finishedText, showsDays: showsDays))
            }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
    }

    @available(iOS 18.0, macOS 15.0, *)
    private var widgetCountdown: some View {
        let format = CountdownFormat.units(showsDays: showsDays)
        // WidgetKit may keep this entry after end. The offset would then count up.
        // Switch to a fixed zero during the first second after end, when rounding
        // down makes both labels read zero. Both masks advance in the system host.
        return Text(.durationOffset(to: end), format: format)
            .mask { deadlineMask(countsDown: true) }
            .overlay {
                Text(format.format(.zero))
                    .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
                    .mask { deadlineMask(countsDown: false) }
                    .accessibilityHidden(true)
            }
            .accessibilityLabel(Text(timerInterval: date...end, countsDown: true))
            .environment(\.locale, format.locale)
    }

    private func deadlineMask(countsDown: Bool) -> some View {
        // Remove the inactive track and use the center of the fill, away from
        // its rounded ends. Mirroring the second mask makes the two complementary.
        ProgressView(timerInterval: end...end.addingTimeInterval(1), countsDown: countsDown)
            .progressViewStyle(.linear).labelsHidden().tint(.white)
            .frame(height: 4).background(.black).compositingGroup()
            .contrast(4).luminanceToAlpha()
            .scaleEffect(x: countsDown ? 14 : -14, y: 8)
    }
}
