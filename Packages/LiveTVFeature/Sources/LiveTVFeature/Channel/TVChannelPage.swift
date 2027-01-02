import CatalogKit
import Core
import SwiftUI

/// A channel's page on the Apple TV: laid out as a movie's or a show's is,
/// with the logo in place of the poster — name, number and source, Watch
/// live, From the start and Favorite — then the guide's days as buttons over
/// that day's programmes. Today starts at what's on now, with what already
/// aired under it, so nobody scrolls past the night to reach it.
struct TVChannelPage: View {
    let channel: CatalogChannel
    let sourceName: String?
    let current: CatalogProgramme?
    let programmes: [CatalogProgramme]
    let days: [GuideDay]
    let selectedDay: GuideDay?
    /// nil where favorites aren't kept (a Guest).
    let isFavorite: Bool?
    let now: Date
    let onSelectDay: (GuideDay) -> Void
    let onToggleFavorite: () -> Void
    let onPlay: (ProgrammeAction, CatalogProgramme?) -> Void

    var body: some View {
        TVPage(spacing: 48) {
            header
            if days.count > 1 { dayRow }
            ForEach(ChannelDaySections.make(programmes, isToday: selectedDay?.isToday ?? true, now: now)) { section in
                VStack(alignment: .leading, spacing: 20) {
                    Text(section.title)
                        .font(.hearthTVSectionTitle)
                        .tracking(-0.4)
                        .foregroundStyle(HearthColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(section.programmes) { row($0) }
                }
                .hearthFocusSection()
            }
            if programmes.isEmpty {
                TVNoticeCard(
                    systemName: "calendar.badge.exclamationmark",
                    title: String(localized: "No guide information"),
                    message: String(localized: "The provider hasn't sent this channel's programmes for this day.")
                )
            }
        }
        // The page names itself; tvOS drew the title across the list.
        .toolbar(.hidden, for: .automatic)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 48) {
            ChannelLogo(name: channel.name, url: channel.logoURL, size: 200)
            VStack(alignment: .leading, spacing: 18) {
                Text(channel.name)
                    .font(.hearthTVLargeTitle)
                    .tracking(-0.8)
                    .foregroundStyle(HearthColor.textPrimary)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(metaLine)
                    .font(.hearthTVCallout)
                    .foregroundStyle(HearthColor.textSecondary)
                buttons
                    .padding(.vertical, 12)
                    .hearthFocusSection()
                if let current { onNow(current) }
            }
        }
        .padding(.top, 20)
    }

    private var metaLine: String {
        [
            channel.number.map(String.init),
            sourceName,
            channel.hasArchive ? String(localized: "Catch-up") : nil,
        ].compactMap { $0 }.joined(separator: " · ")
    }

    private var buttons: some View {
        let actions = ProgrammeActions.make(phase: current == nil ? nil : .onAir, channelHasArchive: channel.hasArchive, isPlayable: true)
        return TVButtonFlow {
            Button {
                onPlay(.watchLive, current)
            } label: {
                Label(ProgrammeAction.watchLive.title, systemImage: ProgrammeAction.watchLive.systemImage)
            }
            .buttonStyle(.hearthTV(isProminent: true))
            if actions.secondary == .fromTheStart, let current {
                Button {
                    onPlay(.fromTheStart, current)
                } label: {
                    Label(ProgrammeAction.fromTheStart.title, systemImage: ProgrammeAction.fromTheStart.systemImage)
                }
                .buttonStyle(.hearthTV)
                .accessibilityHint(Text("Plays the programme on now from its start"))
            }
            if let isFavorite {
                Button(action: onToggleFavorite) {
                    Label(String(localized: "Favorite"), systemImage: isFavorite ? "heart.fill" : "heart")
                }
                .buttonStyle(.hearthTV(isSelected: isFavorite))
                .accessibilityAddTraits(isFavorite ? .isSelected : [])
            }
        }
    }

    private func onNow(_ programme: CatalogProgramme) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                LiveBadge()
                Text(programme.title)
                    .font(.hearthTVHeadline)
                    .foregroundStyle(HearthColor.textPrimary)
                    .lineLimit(1)
            }
            HStack(spacing: 20) {
                HearthProgressBar(value: programme.progress(at: now), height: 8)
                    .frame(width: 420)
                Text(verbatim: HearthFormat.remaining(programme.end.timeIntervalSince(now)))
                    .font(.hearthTVCaption)
                    .foregroundStyle(HearthColor.textSecondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(ProgrammeText.spokenCell(title: programme.title, start: programme.start, end: programme.end, now: now, isPlayable: false)))
    }

    // MARK: Days and programmes

    private var dayRow: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 20) {
                    ForEach(days) { day in
                        PillChip(day.title, isSelected: day.start == selectedDay?.start) { onSelectDay(day) }
                            .accessibilityLabel(Text(day.spokenTitle))
                            .id(day.start)
                    }
                }
                .padding(.vertical, 18)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .hearthFocusSection()
            .onAppear {
                if let selectedDay { reader.scrollTo(selectedDay.start, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Days"))
    }

    private func row(_ programme: CatalogProgramme) -> some View {
        let phase = ProgrammePhase.of(start: programme.start, end: programme.end, now: now)
        let isPlayable = CatchupRules.isPlayable(programme, on: channel, now: now)
        let playsFromStart = phase == .aired && isPlayable
        // As a cell in the guide: an aired one the archive has plays from its
        // start, anything else plays the channel live.
        return Button {
            onPlay(playsFromStart ? .playFromStart : .watchLive, programme)
        } label: {
            HStack(spacing: 32) {
                Text(verbatim: HearthFormat.compactTimeRange(programme.start, programme.end))
                    .font(.hearthTVMono)
                    .foregroundStyle(phase == .onAir ? HearthColor.accent : HearthColor.textSecondary)
                    .lineLimit(1)
                    .frame(width: 330, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(programme.title)
                        .font(.hearthTVHeadline)
                        .foregroundStyle(phase == .aired && !isPlayable ? HearthColor.textSecondary : HearthColor.textPrimary)
                        .lineLimit(1)
                    if let summary = programme.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
                        Text(summary)
                            .font(.hearthTVCaption)
                            .foregroundStyle(HearthColor.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if phase == .onAir {
                    LiveBadge()
                } else if playsFromStart {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.hearthSymbol(28))
                        .foregroundStyle(HearthColor.textSecondary)
                }
            }
        }
        .buttonStyle(.hearthTVRow)
        .contextMenu {
            if phase == .onAir && isPlayable {
                Button {
                    onPlay(.fromTheStart, programme)
                } label: {
                    Label(ProgrammeAction.fromTheStart.title, systemImage: ProgrammeAction.fromTheStart.systemImage)
                }
            }
        }
        .accessibilityLabel(Text(ProgrammeText.spokenCell(title: programme.title, start: programme.start, end: programme.end, now: now, isPlayable: playsFromStart)))
        .accessibilityHint(Text(playsFromStart ? "Plays the programme from its start" : "Plays the channel live"))
    }
}

/// A day on the TV's channel page, in the order the remote reaches it.
struct ChannelDaySections {
    struct Section: Identifiable {
        enum Kind: Hashable { case onNow, earlier, wholeDay }
        let kind: Kind
        let programmes: [CatalogProgramme]
        var id: Kind { kind }

        var title: String {
            switch kind {
            case .onNow: String(localized: "On now and next")
            case .earlier: String(localized: "Earlier today")
            case .wholeDay: String(localized: "Programmes")
            }
        }
    }

    /// Today: what's on and still to come, then what has aired, the latest
    /// first. Any other day in its own order. No section is empty.
    static func make(_ programmes: [CatalogProgramme], isToday: Bool, now: Date) -> [Section] {
        let sorted = programmes.sorted { $0.start < $1.start }
        let sections: [Section] = isToday
            ? [Section(kind: .onNow, programmes: sorted.filter { $0.end > now }),
               Section(kind: .earlier, programmes: sorted.filter { $0.end <= now }.reversed())]
            : [Section(kind: .wholeDay, programmes: sorted)]
        return sections.filter { !$0.programmes.isEmpty }
    }
}
