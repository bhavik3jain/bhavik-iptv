import CatalogKit
import Core
import DownloadKit
import HouseholdKit
import LiveTVFeature
import PlayerKit
import SwiftUI

/// Every window's root: the launch screen while the stores open, a plain
/// failure screen if the household store can't (never a crash), the schema
/// ritual's screen, and once ready the platform's root with the services in
/// the environment. Sets the layout from the size class once, here
/// (`.compact` / `.sidebar`), and the dark scheme and amber tint.
struct AppRootView: View {
    let model: AppModel

    var body: some View {
        content
            .hearthLayoutFromSizeClass()
            .preferredColorScheme(.dark)
            .tint(HearthColor.accent)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .starting:
            LaunchScreen()
        case .failed(let message):
            StoreFailureView(message: message) { model.retry() }
        case .schemaInitializer(let status):
            SchemaInitializerView(status: status)
        case .ready:
            if let services = model.services {
                ReadyRoot(model: model, services: services)
                    .environment(services.catalog)
                    .environment(services.store)
                    .environment(services.session)
                    .environment(services.downloads)
            } else {
                LaunchScreen()
            }
        }
    }
}

/// The platform root, once the household exists.
private struct ReadyRoot: View {
    let model: AppModel
    let services: AppServices

    var body: some View {
        #if os(macOS)
        MacRootView(model: model, services: services)
        #elseif os(tvOS)
        TVRootView(model: model, services: services)
        #else
        PhoneRootView(model: model, services: services)
        #endif
    }
}

// MARK: - One window's presentations

/// What every main window presents on top of its content: a route opened in
/// a sheet, the stream-limit warning (HH-6), a play that couldn't start, the
/// player itself (full screen on iOS and the TV; over the whole window on the
/// Mac, as the owner asked, rather than a window of its own), multi-view
/// from the player, and a failed household invitation. Also gives the window
/// its `\.play` and `\.openRoute`, outermost so the sheets inherit them.
struct WindowPresentations: ViewModifier {
    let model: AppModel
    let services: AppServices
    let navigation: AppNavigation
    let sceneID: UUID

    @Environment(\.hearthLayout) private var layout

    private var playback: PlaybackCoordinator { services.playback }
    private var session: ProfileSession { services.session }

    func body(content: Content) -> some View {
        @Bindable var navigation = navigation
        content
            .overlay(alignment: backgroundBarAlignment) {
                if let item = playback.backgroundPlayback {
                    BackgroundPlaybackBar(
                        item: item,
                        onReturn: { playback.returnToBackground(sceneID: sceneID) },
                        onStop: { playback.stopBackground() }
                    )
                    .padding(backgroundBarPadding)
                    .transition(.opacity)
                }
            }
            .environment(playback.multiViewBackground)
            #if os(tvOS)
            // A tvOS sheet is a narrow card in the middle of the room, which
            // squeezes a page; the TV's pages fill the screen and Menu
            // closes them.
            .fullScreenCover(item: $navigation.sheet) { sheet in
                RouteSheet(navigation: navigation, root: sheet.root)
                    .environment(\.play, playAction)
            }
            #else
            .sheet(item: $navigation.sheet) { sheet in
                RouteSheet(navigation: navigation, root: sheet.root)
                    .environment(\.play, playAction)
            }
            #endif
            #if os(tvOS)
            .fullScreenCover(item: limitPrompt) { prompt in
                StreamLimitSheet(prompt: prompt) { decision in
                    playback.resolveLimitPrompt(decision)
                }
            }
            #else
            .sheet(item: limitPrompt) { prompt in
                StreamLimitSheet(prompt: prompt) { decision in
                    playback.resolveLimitPrompt(decision)
                }
            }
            #endif
            .alert(
                playback.notice?.title ?? "",
                isPresented: noticeShowing,
                presenting: playback.notice
            ) { _ in
                Button(String(localized: "OK"), role: .cancel) { playback.notice = nil }
            } message: { notice in
                Text(notice.message)
            }
            .alert(
                String(localized: "Couldn't join the household"),
                isPresented: shareErrorShowing
            ) {
                Button(String(localized: "OK"), role: .cancel) { model.shareAcceptError = nil }
            } message: {
                Text(model.shareAcceptError ?? "")
            }
            #if os(macOS)
            .overlay {
                if let playerSession = presentedPlayer.wrappedValue {
                    // Esc or the close button closes it (PlayerView); F or
                    // ⌃⌘F takes the window full screen.
                    PlayerView(model: playerSession.model)
                        .background(Color.black)
                        .preferredColorScheme(.dark)
                        .ignoresSafeArea()
                        .id(playerSession.id)
                        .transition(.opacity)
                }
            }
            .toolbar(presentedPlayer.wrappedValue == nil ? .automatic : .hidden, for: .windowToolbar)
            .animation(.easeInOut(duration: 0.2), value: presentedPlayer.wrappedValue?.id)
            #else
            .hearthFullScreenCover(item: presentedPlayer) { playerSession in
                PlayerView(model: playerSession.model)
                    .hearthStatusBarHidden()
                    .preferredColorScheme(.dark)
            }
            #endif
            .hearthFullScreenCover(isPresented: multiViewShowing) {
                MultiViewSheet(startingChannelKeys: playback.multiViewStartingChannelKeys) { playback.multiViewSceneID = nil }
                    .environment(services.catalog)
                    .environment(services.store)
                    .environment(services.session)
                    .environment(playback.multiViewBackground)
                    .environment(\.play, playAction)
                    .environment(\.hearthLayout, layout)
            }
            .confirmationDialog(
                String(localized: "Discard your changes?"),
                isPresented: heldSwitchShowing,
                titleVisibility: .visible
            ) {
                Button(String(localized: "Discard Changes"), role: .destructive) { navigation.discardChangesAndSwitch() }
                Button(String(localized: "Keep Editing"), role: .cancel) { navigation.heldSelection = nil }
            } message: {
                Text("You're leaving a source you haven't saved.")
            }
            .environment(\.unsavedChanges, navigation.unsavedChanges)
            .environment(\.download, DownloadAction { [playback, sceneID] request in
                playback.download(request, sceneID: sceneID)
            })
            .onAppear { playback.lastSceneID = sceneID }
            .onChange(of: session.currentProfile?.id) { _, _ in
                // A profile switch: nothing of the last profile's browsing
                // stays, nor anything of theirs still playing.
                navigation.reset()
                playback.stopBackground()
            }
            .task(id: model.pendingLaunchTab) {
                if let tab = model.pendingLaunchTab {
                    navigation.select(tab)
                    model.pendingLaunchTab = nil
                }
            }
            .task(id: model.pendingLaunchRoute) {
                if let route = model.pendingLaunchRoute {
                    navigation.open(route, gateShowing: session.needsProfileSelection)
                    model.pendingLaunchRoute = nil
                }
            }
            .environment(\.play, playAction)
            .environment(\.continueHere, ContinueHereAction { [playback, sceneID, layout] request in
                playback.continueHere(request, sceneID: sceneID, layout: layout)
            })
            .environment(\.openRoute, OpenRouteAction { [navigation, session] route in
                navigation.open(route, gateShowing: session.needsProfileSelection)
            })
    }

    private var playAction: PlayAction {
        let playback = playback
        let sceneID = sceneID
        let layout = layout
        return PlayAction { intent in
            playback.play(intent, sceneID: sceneID, layout: layout)
        }
    }

    // MARK: The way back to what's running

    /// Above the phone's tab bar; beside the TV's, where right from the last
    /// tab reaches it; in a corner otherwise.
    private var backgroundBarAlignment: Alignment {
        switch layout {
        case .compact: .bottom
        case .sidebar: .bottomTrailing
        case .tv: .topTrailing
        }
    }

    private var backgroundBarPadding: EdgeInsets {
        switch layout {
        case .compact: EdgeInsets(top: 0, leading: 12, bottom: 64, trailing: 12)
        case .sidebar: EdgeInsets(top: 0, leading: 0, bottom: 20, trailing: 20)
        case .tv: EdgeInsets()
        }
    }

    // MARK: Bindings scoped to this window

    private var limitPrompt: Binding<StreamLimitPrompt?> {
        Binding(
            get: { playback.limitPrompt.flatMap { playback.targets($0.sceneID, scene: sceneID) ? $0 : nil } },
            set: { newValue in
                // Swiped away: the same as Cancel.
                if newValue == nil, playback.limitPrompt != nil { playback.resolveLimitPrompt(.cancel) }
            }
        )
    }

    private var noticeShowing: Binding<Bool> {
        Binding(
            get: { playback.notice.map { playback.targets($0.sceneID, scene: sceneID) } ?? false },
            set: { if !$0 { playback.notice = nil } }
        )
    }

    private var shareErrorShowing: Binding<Bool> {
        Binding(
            get: { model.shareAcceptError != nil && playback.lastSceneID == sceneID },
            set: { if !$0 { model.shareAcceptError = nil } }
        )
    }

    private var presentedPlayer: Binding<PlayerSession?> {
        Binding(
            get: { playback.presentedSession(forScene: sceneID) },
            set: { newValue in
                if newValue == nil, playback.presentedSession(forScene: sceneID) != nil { playback.closeCurrent() }
            }
        )
    }

    private var heldSwitchShowing: Binding<Bool> {
        Binding(
            get: { navigation.heldSelection != nil },
            set: { if !$0 { navigation.heldSelection = nil } }
        )
    }

    private var multiViewShowing: Binding<Bool> {
        Binding(
            get: { playback.multiViewSceneID.map { playback.targets($0, scene: sceneID) } ?? false },
            set: { if !$0 { playback.multiViewSceneID = nil } }
        )
    }
}

extension View {
    func windowPresentations(model: AppModel, services: AppServices, navigation: AppNavigation, sceneID: UUID) -> some View {
        modifier(WindowPresentations(model: model, services: services, navigation: navigation, sceneID: sceneID))
    }
}

/// Multi-view opened from the player's top bar (PLY-9): Live TV's screen
/// with a way back. On the TV the way back is the remote's Menu, and the
/// screen draws its own bar.
private struct MultiViewSheet: View {
    let startingChannelKeys: [String]
    let onDone: () -> Void

    var body: some View {
        #if os(tvOS)
        MultiViewScreen(startingChannelKeys: startingChannelKeys, onClose: onDone)
        #else
        NavigationStack {
            MultiViewScreen()
                .navigationTitle(Text("Multi-view"))
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Done"), action: onDone)
                            .hearthCancelShortcut()
                            .accessibilityHint(Text("Closes multi-view and stops its channels"))
                    }
                }
        }
        .hearthScreenBackground()
        #endif
    }
}

// MARK: - Before the household is ready

/// The launch screen while the stores open. A first launch on a device
/// signed in to iCloud waits up to 15 s for the household to arrive, so
/// after a moment it says what it is waiting for.
struct LaunchScreen: View {
    @State private var showsWaitingNote = false

    var body: some View {
        VStack(spacing: HearthScale.length(18)) {
            HearthLogo(size: .launch)
            if showsWaitingNote {
                VStack(spacing: HearthScale.length(10)) {
                    HearthSpinner(color: HearthColor.textSecondary)
                    Text("Looking for your household in iCloud…")
                        .font(.hearthFootnote)
                        .foregroundStyle(HearthColor.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .transition(.opacity)
            }
        }
        .padding(HearthMetrics.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hearthScreenBackground()
        .task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { showsWaitingNote = true }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Hearth is starting"))
    }
}

/// The household store couldn't open (a damaged file, a full disk). Shown
/// instead of crashing, with the reason and a way to try again.
struct StoreFailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        EmptyStateView(
            systemName: "exclamationmark.icloud",
            title: String(localized: "Hearth couldn't open your household"),
            message: String(localized: "\(message)\n\nYour favorites and progress are safe in iCloud. Try again, or restart the device if it keeps happening."),
            actionTitle: String(localized: "Try again"),
            action: retry
        )
        .frame(maxWidth: HearthScale.length(520))
        .padding(HearthMetrics.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hearthScreenBackground()
    }
}

/// `-InitializeCloudKitSchema YES`: a plain screen while the schema goes to
/// iCloud Development; the script reads the result from stdout.
struct SchemaInitializerView: View {
    let status: String

    var body: some View {
        VStack(spacing: 16) {
            HearthLogoMark(size: 44)
            Text("CloudKit schema")
                .font(.hearthTitle)
                .foregroundStyle(HearthColor.textPrimary)
            Text(status)
                .font(.hearthBody)
                .foregroundStyle(HearthColor.textSecondary)
                .multilineTextAlignment(.center)
                .hearthTextSelectable()
        }
        .padding(HearthMetrics.screenPadding)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .hearthScreenBackground()
    }
}

/// iCloud as the shell words it: a device with no account keeps the
/// household on this device only — a fact, not an error (4b).
struct ICloudStatusNote: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let text = ICloudStatusText.text(store.syncStatus) {
            Label {
                Text(text)
            } icon: {
                Image(systemName: "icloud.slash")
            }
            .font(.hearthCaption)
            .foregroundStyle(HearthColor.textTertiary)
            .accessibilityElement(children: .combine)
        }
    }
}

enum ICloudStatusText {
    /// Only the no-account case is worth a line in the shell; Household
    /// shows the full sync state.
    static func text(_ status: HouseholdSyncStatus) -> String? {
        switch status {
        case .noAccount: String(localized: "iCloud: Not signed in — this device only")
        case .local, .syncing, .upToDate, .failed: nil
        }
    }
}
