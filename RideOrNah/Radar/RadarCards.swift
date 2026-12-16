import LiveRain
import Presentation
import SwiftUI
import VerdictEngine

/// The view switch over the map.
struct RadarModePicker: View {
    @Binding var mode: RainController.Mode

    var body: some View {
        Picker("Radar view", selection: $mode) {
            Text("Quick glance").tag(RainController.Mode.glance)
            Text("Live radar").tag(RainController.Mode.live)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("radar.mode")
    }
}

/// The map's layer checkboxes, as glass chips along its top.
struct MapLayerChips: View {
    let mode: RainController.Mode
    @Binding var layers: RainController.Layers

    var body: some View {
        HStack(spacing: 6) {
            if mode == .live { chip("Ride areas", isOn: $layers.areas, id: "areas") }
            chip("Storm paths", isOn: $layers.paths, id: "paths")
        }
    }

    func chip(_ title: String, isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
        }
        .toggleStyle(ChipToggleStyle())
        .accessibilityIdentifier("radar.layer.\(id)")
    }
}

/// A checkbox drawn as a glass chip: a check mark when on.
private struct ChipToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(configuration.isOn ? Theme.accent : Theme.inkSecondary)
                configuration.label
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .adaptiveSurface(in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

/// The amber chip under the layers when the radar is old or paused.
struct RadarStatusChip: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "clock.arrow.circlepath")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.ground)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(Theme.stale, in: .capsule)
            .accessibilityIdentifier("radar.status")
    }
}

/// The card in the middle of the map when Live radar has nothing to show.
struct RadarNoDataCard: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.headline).foregroundStyle(Theme.ink)
            Text(detail).font(.subheadline).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
        }
        .padding(18)
        .frame(maxWidth: 280)
        .adaptiveSurface(in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("radar.noData")
    }
}

/// The verdict key, on the map under its layer chips whenever it shows ride areas: what Ride,
/// Maybe, Nah and Can't tell look like. Part of the map, so it never moves the map or its panel.
struct VerdictKey: View {
    static let verdicts: [Verdict] = [.ride, .maybe, .nah, .unknown]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Self.verdicts, id: \.self) { verdict in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.areaFill(verdict))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2).stroke(
                                Theme.areaEdge(verdict), style: Theme.areaEdgeStyle(verdict))
                        )
                        .frame(width: 11, height: 11)
                    Text(VerdictPill.spoken(verdict))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .adaptiveSurface(in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Key: \(Self.verdicts.map(VerdictPill.spoken).joined(separator: ", "))")
        .accessibilityIdentifier("radar.key")
    }
}

/// Quick glance's timeline key, under the map: the hour strip's marks.
struct HourKeyCard: View {
    var body: some View {
        Card {
            SectionLabel(text: "Timeline key")
            ViewThatFits {
                HStack(spacing: 14) { HourScrubber.legendItems }
                VStack(alignment: .leading, spacing: 6) { HourScrubber.legendItems }
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.inkSecondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("radar.hourKey")
    }
}

/// Live radar's key: the scale, rain rates at its edges, what each strength means, and storm paths.
struct RainKeyCard: View {
    let key: RainKeyContent

    var body: some View {
        Card {
            SectionLabel(text: "Rain key")
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(1...8, id: \.self) { band in
                        Rectangle().fill(Theme.rainBand(UInt8(band))).frame(height: 12)
                    }
                }
                .clipShape(.capsule)
                GeometryReader { proxy in
                    // Edges at 20, 30, 40, 50 and 60 dBZ fall after bands 1, 2, 4, 6 and 7 of the 8 segments.
                    let positions: [CGFloat] = [1, 2, 4, 6, 7]
                    ZStack(alignment: .topLeading) {
                        ForEach(key.edges.indices, id: \.self) { index in
                            Text(key.edges[index])
                                .fixedSize()
                                .alignmentGuide(.leading) { $0.width / 2 }
                                .offset(x: proxy.size.width * positions[index] / 8)
                        }
                    }
                }
                .frame(height: 14)
                .font(.caption2)
                .foregroundStyle(Theme.inkTertiary)
                Text(key.unit).font(.caption2).foregroundStyle(Theme.inkTertiary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rain rates from \(key.edges.first ?? "") to \(key.edges.last ?? "") \(key.unit)")
            ForEach(key.rows, id: \.strength) { row in
                HStack(alignment: .top, spacing: 12) {
                    HStack(spacing: 0) {
                        ForEach(Array(row.bands), id: \.self) { band in Rectangle().fill(Theme.rainBand(band)) }
                    }
                    .frame(width: 28, height: 14)
                    .clipShape(.rect(cornerRadius: 4))
                    .accessibilityHidden(true)
                    Text(
                        "\(Text("\(row.strength.word).").fontWeight(.semibold).foregroundStyle(Theme.ink)) \(row.meaning)"
                    )
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            HStack(alignment: .top, spacing: 12) {
                Path { path in
                    path.move(to: CGPoint(x: 3, y: 8))
                    path.addLine(to: CGPoint(x: 26, y: 2))
                    path.addLine(to: CGPoint(x: 26, y: 14))
                    path.closeSubpath()
                }
                .stroke(Theme.ink, lineWidth: 1.3)
                .frame(width: 28, height: 16)
                .accessibilityHidden(true)
                Text("\(Text("Storm path.").fontWeight(.semibold).foregroundStyle(Theme.ink)) \(key.stormPath)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("radar.rainKey")
    }
}

/// Live radar's list of storms near the rider. Rows and the map share one selection.
struct NearYouCard: View {
    let rows: [NearYouRow]
    let empty: String?
    @Binding var selected: String?

    var body: some View {
        Card {
            SectionLabel(text: "Near you")
            if rows.isEmpty, let empty {
                Text(empty).foregroundStyle(Theme.inkSecondary)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button {
                    selected = selected == row.id ? nil : row.id
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.rainBand(row.band)).frame(width: 6, height: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                            Text(row.detail).font(.subheadline).foregroundStyle(Theme.inkSecondary)
                        }
                        Spacer(minLength: 0)
                        if selected == row.id {
                            Image(systemName: "scope").foregroundStyle(Theme.accent)
                        }
                    }
                    .padding(.vertical, 6)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.spoken)
                .accessibilityAddTraits(selected == row.id ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("radar.near.\(index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("radar.nearYou")
    }
}

/// The credit of the rain service in use, with the licence link where it asks for one.
struct RainCreditLine: View {
    let credit: String
    let link: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(credit)
                .font(.footnote)
                .foregroundStyle(Theme.inkTertiary)
                .accessibilityIdentifier("radar.credit")
            if let link {
                Link("Licence", destination: link)
                    .font(.footnote)
                    .accessibilityIdentifier("radar.credit.link")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
