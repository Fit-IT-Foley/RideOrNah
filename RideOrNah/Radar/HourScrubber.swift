import Presentation
import SwiftUI

/// The hour control: a bar per hour as tall as its share of Ride areas, ride-window ticks, the
/// hours before sunrise and after sunset shaded, and a thumb on the hour shown. VoiceOver gets a
/// slider that reads each hour in words.
struct HourScrubber: View {
    let hours: [RadarHour]
    let sunrise: Date?
    let sunset: Date?
    @Binding var index: Int
    /// The key under the strip. Off inside the map's time panel, where the key card has it.
    var showsLegend = true

    /// The thumb's half width: bars and thumb share the same centers.
    let inset: CGFloat = 14
    let barWidth: CGFloat = 8
    let barsHeight: CGFloat = 44
    let trackY: CGFloat = 76

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    ForEach(darkSpans(width), id: \.lowerBound) { span in
                        RoundedRectangle(cornerRadius: 6).fill(Theme.darkHours)
                            .frame(width: span.upperBound - span.lowerBound, height: barsHeight)
                            .offset(x: span.lowerBound)
                    }
                    ForEach(hours.indices, id: \.self) { hourIndex in
                        let hour = hours[hourIndex]
                        let height = 6 + 34 * CGFloat(hour.rideCount) / CGFloat(max(hour.areaCount, 1))
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                            .fill(hour.rideCount > 0 ? Theme.accent : Color.white.opacity(0.22))
                            .opacity(hourIndex == index ? 1 : 0.42)
                            .frame(width: barWidth, height: height)
                            .offset(x: x(hourIndex, width) - barWidth / 2, y: barsHeight - height)
                    }
                    ForEach(windowSpans(width), id: \.lowerBound) { span in
                        Capsule().fill(Theme.accent)
                            .frame(width: span.upperBound - span.lowerBound, height: 4)
                            .offset(x: span.lowerBound, y: barsHeight + 5)
                    }
                    Capsule().fill(Color.white.opacity(0.16))
                        .frame(width: width, height: 4)
                        .offset(y: trackY - 2)
                    Circle().fill(Theme.ink)
                        .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 4))
                        .frame(width: 28, height: 28)
                        .offset(x: x(index, width) - 14, y: trackY - 14)
                }
                .frame(width: width, height: 92, alignment: .topLeading)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        index = nearest(drag.location.x, width)
                    })
            }
            .frame(height: 92)
            ticks
            if showsLegend { legend }
        }
        .sensoryFeedback(.selection, trigger: index)
        .accessibilityRepresentation {
            Slider(
                value: Binding(
                    get: { Double(index) }, set: { index = min(max(Int($0.rounded()), 0), hours.count - 1) }),
                in: 0...Double(max(hours.count - 1, 1)), step: 1
            ) {
                Text("Hour")
            }
            .accessibilityValue(Text(hours[min(index, hours.count - 1)].spoken))
        }
        .accessibilityIdentifier("radar.hour")
    }

    var ticks: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(tickIndices, id: \.self) { tick in
                    Text(short(hours[tick].label))
                        .fixedSize()
                        .alignmentGuide(.leading) { $0.width / 2 }
                        .offset(x: x(tick, proxy.size.width))
                }
            }
        }
        .frame(height: 14)
        .font(.caption2)
        .foregroundStyle(Theme.inkQuiet)
        .accessibilityHidden(true)
    }

    var legend: some View {
        ViewThatFits {
            HStack(spacing: 14) { legendItems }
            VStack(alignment: .leading, spacing: 6) { legendItems }
        }
        .font(.caption)
        .foregroundStyle(Theme.inkSecondary)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }

    @ViewBuilder var legendItems: some View { Self.legendItems }

    @ViewBuilder static var legendItems: some View {
        HStack(spacing: 6) {
            Capsule().fill(Theme.accent).frame(width: 14, height: 4)
            Text("Ride windows")
        }
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(Theme.darkHours).frame(width: 12, height: 12)
            Text("Dark")
        }
        HStack(spacing: 6) {
            UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2).fill(Theme.accent)
                .frame(width: 5, height: 12)
            Text("Bar height: areas that are Ride")
        }
    }

    /// Every fourth hour on the clock, and the last hour.
    var tickIndices: [Int] {
        let picked = hours.indices.filter { hourIndex in
            let hour = Calendar.current.component(.hour, from: hours[hourIndex].start)
            return hour % 4 == 0 && hourIndex < hours.count - 2
        }
        return picked + (hours.isEmpty ? [] : [hours.count - 1])
    }

    /// `8 AM` becomes `8A`.
    func short(_ label: String) -> String {
        label.replacingOccurrences(of: " AM", with: "A").replacingOccurrences(of: " PM", with: "P")
    }

    func step(_ width: CGFloat) -> CGFloat { hours.count > 1 ? (width - 2 * inset) / CGFloat(hours.count - 1) : 0 }

    func x(_ hourIndex: Int, _ width: CGFloat) -> CGFloat {
        hours.count > 1 ? inset + CGFloat(hourIndex) * step(width) : width / 2
    }

    /// Where a moment falls on the strip, by its offset from the first hour.
    func x(_ date: Date, _ width: CGFloat) -> CGFloat {
        guard let first = hours.first else { return 0 }
        let offset = CGFloat(date.timeIntervalSince(first.start) / 3600)
        return min(max(inset + offset * step(width), 0), width)
    }

    func nearest(_ location: CGFloat, _ width: CGFloat) -> Int {
        guard hours.count > 1 else { return 0 }
        return min(max(Int(((location - inset) / step(width)).rounded()), 0), hours.count - 1)
    }

    func darkSpans(_ width: CGFloat) -> [ClosedRange<CGFloat>] {
        guard let first = hours.first, let last = hours.last else { return [] }
        var spans: [ClosedRange<CGFloat>] = []
        if let sunrise, sunrise > first.start { spans.append(0...x(sunrise, width)) }
        if let sunset, sunset < last.start.addingTimeInterval(3600) { spans.append(x(sunset, width)...width) }
        return spans.filter { $0.upperBound > $0.lowerBound }
    }

    func windowSpans(_ width: CGFloat) -> [ClosedRange<CGFloat>] {
        var spans: [ClosedRange<CGFloat>] = []
        var start: Int?
        for hourIndex in hours.indices {
            if hours[hourIndex].inRideWindow {
                if start == nil { start = hourIndex }
            } else if let first = start {
                spans.append(span(first, hourIndex - 1, width))
                start = nil
            }
        }
        if let first = start { spans.append(span(first, hours.count - 1, width)) }
        return spans
    }

    func span(_ first: Int, _ last: Int, _ width: CGFloat) -> ClosedRange<CGFloat> {
        let half = max(step(width) / 2 - 1, barWidth / 2)
        return max(x(first, width) - half, 0)...min(x(last, width) + half, width)
    }
}
