import Presentation
import RiderSettings
import SwiftUI

enum AppTab: Hashable {
    case today, week, radar, alerts
}

/// What covers the tabs: setup until it's done, then the paywall when it's asked for.
enum Cover: String, Identifiable {
    case firstRun, paywall
    var id: String { rawValue }
}

/// The app's tabs. First-run setup covers everything until it's done.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(ForecastController.self) private var forecast
    @Environment(AccessController.self) private var access
    @Environment(RideCalendar.self) private var calendar
    @Environment(RainController.self) private var rain
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
        @State private var showsWeatherDebug = UserDefaults.standard.bool(forKey: "openWeatherDebug")
        /// `-watchPreview YES` shows the watch app's screen with this iPhone's results.
        @State private var showsWatchPreview = UserDefaults.standard.bool(forKey: "watchPreview")
    #endif

    /// The tabs and what covers them. Kept apart from `body`'s handlers so the chain stays small
    /// enough for every supported compiler to type-check quickly.
    var tabs: some View {
        @Bindable var model = model
        return TabView(selection: $model.selectedTab) {
            Tab("Today", systemImage: "gauge.open.with.lines.needle.33percent", value: AppTab.today) {
                TodayView(tab: $model.selectedTab)
            }
            Tab("Week", systemImage: "calendar", value: AppTab.week) {
                WeekView()
            }
            Tab("Radar", systemImage: "scope", value: AppTab.radar) {
                RadarView()
            }
            Tab("Alerts", systemImage: "bell", value: AppTab.alerts) {
                AlertsView()
            }
        }
        .tint(Theme.accent)
        .background(Theme.ground)
        .fullScreenCover(item: cover) { cover in
            switch cover {
            case .firstRun: FirstRunView()
            case .paywall: PaywallView { access.showsPaywall = false }
            }
        }
        .onOpenURL { model.open($0) }
        .sheet(item: calendarDraft) { draft in
            CalendarEditor(draft: draft) { saved in calendar.finish(saved: saved) }
                .ignoresSafeArea()
        }
    }

    var body: some View {
        tabs
            .onChange(of: model.needsFirstRun) { wasRunning, isRunning in
                if wasRunning, !isRunning, !access.access.isActive { access.showsPaywall = true }
            }
            .task(id: model.preferences?.activeProfileID) { await forecast.refresh(.foreground) }
            .modifier(
                RainVisibility(
                    rain: rain, tab: model.selectedTab, phase: scenePhase, settings: model.preferences?.radar)
            )
            .onChange(of: scenePhase) { _, phase in
                // Access first, so a launch refresh skipped while the subscription was unknown
                // runs now. Within 30 minutes of a fetch it reuses the cache and asks for nothing.
                if phase == .active {
                    Task {
                        await access.refresh()
                        await forecast.refresh(.foreground)
                    }
                }
            }
            // On screen: refresh when the forecast went stale while away, then every 30 minutes.
            .task(id: scenePhase == .active) { if scenePhase == .active { await forecast.keepFresh() } }
            .onChange(of: model.preferences?.activeProfile) { _, _ in forecast.evaluate() }
            #if DEBUG
                .sheet(isPresented: $showsWeatherDebug) { WeatherDebugView() }
                .sheet(isPresented: $showsWatchPreview) { WatchPreviewScreen() }
            #endif
    }

    var calendarDraft: Binding<CalendarDraft?> {
        Binding(get: { calendar.draft }, set: { if $0 == nil, calendar.draft != nil { calendar.finish(saved: false) } })
    }

    var cover: Binding<Cover?> {
        Binding(
            get: { model.needsFirstRun ? .firstRun : access.showsPaywall ? .paywall : nil },
            set: { if $0 == nil { access.showsPaywall = false } })
    }
}

/// Tells the rain controller whether Radar is on screen and the app is in the foreground, so
/// rain is fetched only then, and passes on the rider's Radar choices from Settings.
private struct RainVisibility: ViewModifier {
    let rain: RainController
    let tab: AppTab
    let phase: ScenePhase
    let settings: RadarSettings?

    func body(content: Content) -> some View {
        content
            .onChange(of: tab, initial: true, showRadar)
            .onChange(of: phase, initial: true, activate)
            .onChange(of: settings) { _, settings in if let settings { rain.apply(settings) } }
    }

    func showRadar(_: AppTab, _ tab: AppTab) { rain.setOnScreen(tab == .radar) }

    func activate(_: ScenePhase, _ phase: ScenePhase) { rain.setActive(phase == .active) }
}

#if DEBUG
    #Preview {
        let model = AppModel.preview()
        let forecast = ForecastController.live(app: model)
        let rain = RainController.live(defaults: .standard, forecast: forecast)
        RootView()
            .environment(model)
            .environment(forecast)
            .environment(NotificationCoordinator.live(app: model, forecast: forecast))
            .environment(
                AccessController(store: StubStore(active: true), container: .current())
            )
            .environment(RideCalendar.live(app: model, forecast: forecast))
            .environment(rain)
    }
#endif
