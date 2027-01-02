import Core
import SwiftUI

/// HH-6: before playing on a source at its limit, say so and name who is
/// using it; "Watch anyway" stays possible. Uses Core's stream bar and
/// grouped card, as Household's stream rows do.
struct StreamLimitSheet: View {
    let prompt: StreamLimitPrompt
    let onDecision: (PlaybackCoordinator.LimitDecision) -> Void

    var body: some View {
        #if os(tvOS)
        tvBody
        #else
        sheetBody
        #endif
    }

    #if os(tvOS)
    /// The question and its answers on the left, who is watching on the
    /// right. As the phone's one column at the TV's sizes, the buttons fall
    /// below the screen: nothing has focus, so the remote can't scroll to them.
    private var tvBody: some View {
        HStack(alignment: .center, spacing: 96) {
            VStack(alignment: .leading, spacing: 40) {
                header
                usageBar
                actions
            }
            .frame(maxWidth: 800)
            if !prompt.watchers.isEmpty {
                GroupedCard(
                    title: String(localized: "Watching now"),
                    footer: prompt.outsideHousehold > 0 ? outsideText : nil
                ) {
                    ForEach(prompt.watchers.prefix(6)) { row($0) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hearthScreenBackground()
    }
    #endif

    private var usageBar: some View {
        StreamBar(
            prompt.sourceName,
            usage: StreamBarUsage(inUse: prompt.inUse, limit: prompt.limit),
            caption: usageCaption
        )
    }

    private func row(_ watcher: StreamLimitPrompt.Watcher) -> some View {
        CardRow(watcher.title.isEmpty ? watcher.profileName : watcher.title,
                subtitle: String(localized: "\(watcher.profileName) · \(watcher.deviceName)")) {
            AvatarCircle(name: watcher.profileName, palette: watcher.palette, size: HearthScale.length(36))
        }
    }

    private var sheetBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HearthMetrics.sectionSpacing) {
                header
                usageBar
                if !prompt.watchers.isEmpty {
                    GroupedCard(title: String(localized: "Watching now")) {
                        ForEach(prompt.watchers) { watcher in
                            row(watcher)
                                .padding(.horizontal, HearthMetrics.groupedRowInset)
                        }
                    }
                }
                if prompt.outsideHousehold > 0 {
                    Text(outsideText)
                        .font(.hearthFootnote)
                        .foregroundStyle(HearthColor.textSecondary)
                }
                actions
            }
            .padding(HearthMetrics.screenPadding)
            .frame(maxWidth: HearthScale.length(520))
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .hearthScreenBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #if os(macOS)
        // A Mac sheet sizes to its content; a scroll view has none of its own.
        .frame(minWidth: 460, idealWidth: 520, minHeight: 420, idealHeight: 520)
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: HearthScale.length(10)) {
            Image(systemName: "person.2.wave.2")
                .font(.system(size: HearthScale.length(22), weight: .semibold))
                .foregroundStyle(HearthColor.accent)
                .frame(width: HearthScale.length(48), height: HearthScale.length(48))
                .background(Circle().fill(HearthColor.surface))
                .accessibilityHidden(true)
            Text("\(prompt.sourceName) is at its limit")
                .font(.hearthTitle)
                .tracking(HearthMetrics.titleTracking)
                .foregroundStyle(HearthColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Starting \(prompt.intent.title) may stop someone else's stream — the provider decides which.")
                .font(.hearthBody)
                .foregroundStyle(HearthColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var usageCaption: String {
        String(localized: "\(prompt.inUse) of \(prompt.limit) streams in use")
    }

    private var outsideText: String {
        String(localized: "The provider counts \(prompt.outsideHousehold) more outside this household, or on a device that hasn't synced yet.")
    }

    private var actions: some View {
        VStack(spacing: HearthScale.length(10)) {
            Button {
                onDecision(.watchAnyway)
            } label: {
                Text("Watch anyway").frame(maxWidth: .infinity)
            }
            .buttonStyle(.hearthPrimary(shape: .rounded, size: .large))
            .hearthDefaultActionShortcut()

            if let alternative = prompt.alternative {
                Button {
                    onDecision(.useAlternative)
                } label: {
                    Text("Watch on \(alternative.sourceName) instead").frame(maxWidth: .infinity)
                }
                .buttonStyle(.hearthSecondary(shape: .rounded, size: .large))
                .accessibilityHint(Text("Plays the same channel from another source"))
            }

            Button {
                onDecision(.cancel)
            } label: {
                Text("Cancel").frame(maxWidth: .infinity)
            }
            .buttonStyle(.hearthSecondary(shape: .rounded, size: .large))
            .hearthCancelShortcut()
        }
        .padding(.top, 4)
    }
}
