import LiveRain
import Presentation
import SwiftUI

/// The glass panel at the bottom of the map: Play, the time shown, a note and a summary, and the
/// view's strip: forecast hours in Quick glance, the last hour of radar frames in Live radar.
struct RadarTimePanel<Strip: View>: View {
    let time: String
    let note: String
    var noteColor: Color = Theme.inkSecondary
    let summary: String
    let isPlaying: Bool
    let isEnabled: Bool
    let play: () -> Void
    @ViewBuilder var strip: Strip

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Button(action: play) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .foregroundStyle(Theme.ground)
                        .background(isEnabled ? Theme.ink : Theme.inkQuiet, in: .circle)
                }
                .disabled(!isEnabled)
                .accessibilityLabel(isPlaying ? "Pause" : "Play")
                .accessibilityIdentifier("radar.play")
                VStack(alignment: .leading, spacing: 2) {
                    Text(time)
                        .font(Theme.display(.title, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(note)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(noteColor)
                        .lineLimit(2)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("radar.time")
                Spacer(minLength: 4)
                Text(summary)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("radar.summary")
            }
            strip
        }
        .padding(12)
        .adaptiveSurface(in: .rect(cornerRadius: 22))
    }
}

/// Live radar's strip: a bar per stop in the strength of that frame's strongest rain, a thumb on
/// the stop shown, and ticks from −60m to Latest, as many stops as the rider's step gives. VoiceOver gets a slider that says each frame's
/// time and age.
struct FrameScrubber: View {
    let stops: [LiveRadarStop]
    @Binding var index: Int
    let isEnabled: Bool

    let inset: CGFloat = 14
    let barWidth: CGFloat = 10
    let barsHeight: CGFloat = 34
    let trackY: CGFloat = 50

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    ForEach(stops.indices, id: \.self) { stop in
                        let band = isEnabled ? stops[stop].band ?? 0 : 0
                        let height = 6 + 3.4 * CGFloat(max(Int(band) - 1, 0))
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                            .fill(Theme.rainBand(band))
                            .opacity(stop == index ? 1 : 0.5)
                            .frame(width: barWidth, height: height)
                            .offset(x: x(stop, width) - barWidth / 2, y: barsHeight - height)
                    }
                    Capsule().fill(Color.white.opacity(0.16))
                        .frame(width: width, height: 4)
                        .offset(y: trackY - 2)
                    if isEnabled {
                        Circle().fill(Theme.ink)
                            .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 4))
                            .frame(width: 28, height: 28)
                            .offset(x: x(index, width) - 14, y: trackY - 14)
                    }
                }
                .frame(width: width, height: 66, alignment: .topLeading)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        guard isEnabled else { return }
                        index = nearest(drag.location.x, width)
                    })
            }
            .frame(height: 66)
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    ForEach(stops.indices.filter { stops[$0].tick != nil }, id: \.self) { stop in
                        Text(stops[stop].tick ?? "")
                            .fixedSize()
                            .alignmentGuide(.leading) { $0.width / 2 }
                            .offset(x: x(stop, proxy.size.width))
                    }
                }
            }
            .frame(height: 14)
            .font(.caption2)
            .foregroundStyle(Theme.inkQuiet)
            .accessibilityHidden(true)
        }
        .sensoryFeedback(.selection, trigger: index)
        .accessibilityRepresentation {
            Slider(
                value: Binding(get: { Double(index) }, set: { index = min(max(Int($0.rounded()), 0), last) }),
                in: 0...Double(max(last, 1)), step: 1
            ) {
                Text("Radar time, the last hour")
            }
            .disabled(!isEnabled)
            .accessibilityValue(Text(stops.indices.contains(index) ? stops[index].spoken : "No radar"))
        }
        .accessibilityIdentifier("radar.frame")
    }

    /// The newest stop's index.
    var last: Int { max(stops.count - 1, 0) }
    func step(_ width: CGFloat) -> CGFloat { (width - 2 * inset) / CGFloat(max(last, 1)) }
    func x(_ stop: Int, _ width: CGFloat) -> CGFloat { inset + CGFloat(stop) * step(width) }
    func nearest(_ location: CGFloat, _ width: CGFloat) -> Int {
        min(max(Int(((location - inset) / step(width)).rounded()), 0), last)
    }
}
