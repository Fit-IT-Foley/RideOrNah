import RiderSettings
import SharedContainer
import SwiftUI
import UserNotifications

@main
struct RideOrNahApp: App {
    @State private var model: AppModel
    @State private var forecast: ForecastController
    @State private var notifications: NotificationCoordinator
    @State private var access: AccessController
    @State private var calendar: RideCalendar
    @State private var rain: RainController
    private let router: NotificationRouter

    init() {
        let model = AppModel.live()
        let forecast = ForecastController.live(app: model)
        let notifications = NotificationCoordinator.live(app: model, forecast: forecast)
        notifications.watch = WatchSender(session: LiveWatchSession())
        let access = AccessController.live()
        access.connect(forecast: forecast, notifications: notifications)
        Task { await access.start() }
        let calendar = RideCalendar.live(app: model, forecast: forecast)
        let group = Bundle.main.object(forInfoDictionaryKey: SharedContainer.infoPlistKey) as? String
        let rain = RainController.live(
            defaults: group.flatMap(UserDefaults.init(suiteName:)) ?? .standard, forecast: forecast,
            settings: model.preferences?.radar ?? RadarSettings())
        router = NotificationRouter(app: model)
        router.addToCalendar = { calendar.open($0) }
        UNUserNotificationCenter.current().delegate = router
        _model = State(initialValue: model)
        _forecast = State(initialValue: forecast)
        _notifications = State(initialValue: notifications)
        _access = State(initialValue: access)
        _calendar = State(initialValue: calendar)
        _rain = State(initialValue: rain)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(forecast)
                .environment(notifications)
                .environment(access)
                .environment(calendar)
                .environment(rain)
                .preferredColorScheme(.dark)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            // Access first, so a lapsed subscription stops notifications before the morning.
            await access.refresh()
            await notifications.backgroundRefresh()
        }
    }
}
