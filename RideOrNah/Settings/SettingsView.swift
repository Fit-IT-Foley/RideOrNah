import Entitlements
import RiderSettings
import StoreKit
import SwiftUI

/// What Today and Radar use (profile, location, radius), notifications, profiles, saved
/// places, the Radar's choices, units, iCloud sync and the subscription. Today and Radar
/// only show the first three.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ForecastController.self) private var forecast
    @Environment(AccessController.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    @State private var redeeming = false
    @State private var showsPlans = false

    var body: some View {
        NavigationStack {
            List {
                if let preferences = model.preferences {
                    riding(preferences)
                    Section {
                        NavigationLink {
                            AlertsView().navigationTitle("Notifications").navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Label("Notifications", systemImage: "bell")
                        }
                        .accessibilityIdentifier("settings.notifications")
                    } footer: {
                        Text("Your daily call: time, days and where it checks the weather.")
                    }
                    Section("Profiles") {
                        ForEach(preferences.profiles) { profile in
                            NavigationLink {
                                ProfileEditorView(profile: profile)
                            } label: {
                                HStack {
                                    Text(profile.name)
                                    Spacer()
                                    if profile.id == preferences.activeProfileID {
                                        Text("Active").font(.subheadline).foregroundStyle(Theme.accent)
                                    }
                                }
                            }
                            .accessibilityIdentifier("settings.profile")
                            .swipeActions {
                                if preferences.canDeleteProfiles {
                                    Button("Delete", role: .destructive) {
                                        try? model.update { try $0.deleteProfile(profile.id) }
                                    }
                                }
                            }
                        }
                        Button("Add profile") { model.update { $0.addProfile(named: "New Bike") } }
                            .accessibilityIdentifier("settings.addProfile")
                    }
                    Section("Places") {
                        NavigationLink("Saved places and background location") { LocationsView() }
                            .accessibilityIdentifier("settings.places")
                    }
                    Section {
                        Picker("Radar default view", selection: deviceBinding(\.radar.defaultView)) {
                            Text("Live radar").tag(RadarSettings.View.live)
                            Text("Quick glance").tag(RadarSettings.View.glance)
                        }
                        .accessibilityIdentifier("settings.radarView")
                        Picker("Time steps", selection: deviceBinding(\.radar.liveStep)) {
                            Text("15 min").tag(RadarSettings.Step.minutes15)
                            Text("30 min").tag(RadarSettings.Step.minutes30)
                            Text("1 hour").tag(RadarSettings.Step.hour)
                        }
                        .accessibilityIdentifier("settings.radarStep")
                    } header: {
                        Text("Live radar")
                    } footer: {
                        Text(
                            "Radar opens on the default view. Live radar steps through the last hour at this interval.")
                    }
                    Section {
                        Picker("Units", selection: binding(\.unitPreference)) {
                            Text("Automatic").tag(UnitPreference.automatic)
                            Text("Imperial (mi, °F)").tag(UnitPreference.imperial)
                            Text("Metric (km, °C)").tag(UnitPreference.metric)
                        }
                        .accessibilityIdentifier("settings.units")
                        Toggle("Sync with iCloud", isOn: binding(\.syncEnabled))
                            .tint(Theme.accent)
                    } footer: {
                        Text("Profiles and places sync through your own iCloud. Nothing goes to us.")
                    }
                    Section {
                        LabeledContent("Plan", value: Self.planText(store.access))
                            .accessibilityIdentifier("settings.plan")
                        if store.access.isActive {
                            Button("Manage subscription") { managing = true }
                        } else {
                            Button("See plans") { showsPlans = true }
                                .accessibilityIdentifier("settings.seePlans")
                        }
                        Button("Restore Purchases") { Task { await store.restore() } }
                        Button("Redeem code") { redeeming = true }
                    } header: {
                        Text("Subscription")
                    } footer: {
                        if let message = store.message { Text(message) }
                    }
                    #if DEBUG
                        Section("Developer") {
                            NavigationLink("Weather pipeline") { WeatherDebugView() }
                                .accessibilityIdentifier("settings.weatherDebug")
                        }
                    #endif
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ground)
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
            .manageSubscriptionsSheet(isPresented: $managing)
            .offerCodeRedemption(isPresented: $redeeming) { _ in Task { await store.refresh() } }
            .fullScreenCover(isPresented: $showsPlans) { PaywallView { showsPlans = false } }
            .onChange(of: store.access.isActive) { _, active in if active { showsPlans = false } }
        }
        .accessibilityIdentifier("settings.screen")
    }

    /// The profile, location and radius every verdict uses. Only here, not on Today or Radar.
    func riding(_ preferences: Preferences) -> some View {
        let units = preferences.unitPreference.resolved()
        return Section {
            Picker("Profile", selection: choice(\.activeProfileID) { try? $0.activate($1) }) {
                ForEach(preferences.profiles) { Text($0.name).tag($0.id) }
            }
            .accessibilityIdentifier("settings.riding.profile")
            Picker("Location", selection: choice(\.evaluationLocation) { $0.choose($1) }) {
                Text("Current location").tag(EvaluationLocation.current)
                ForEach(preferences.savedLocations) { Text($0.name).tag(EvaluationLocation.saved($0.id)) }
            }
            .accessibilityIdentifier("settings.riding.location")
            Picker("Radius", selection: choice(\.radius) { $0.setRadius($1) }) {
                ForEach(RadiusPreset.allCases, id: \.self) { Text($0.label(in: units)).tag($0) }
            }
            .accessibilityIdentifier("settings.riding.radius")
        } header: {
            Text("Riding")
        } footer: {
            Text("Today, Radar and the week use these. The radius is saved with the profile.")
        }
    }

    /// Reads `keyPath` and writes through `set`, then checks the weather for the new choice.
    func choice<Value>(_ keyPath: KeyPath<Preferences, Value>, set: @escaping (inout Preferences, Value) -> Void)
        -> Binding<Value>
    {
        Binding(
            get: { model.preferences![keyPath: keyPath] },
            set: { value in
                model.update { set(&$0, value) }
                Task { await forecast.refresh(.foreground) }
            })
    }

    static func planText(_ access: Access) -> String {
        switch access {
        case .inactive: "Not subscribed"
        case .active(let plan, let inTrial, let renews):
            [plan == .annual ? "Annual" : "Monthly", inTrial ? "free trial" : nil, renews ? nil : "not renewing"]
                .compactMap { $0 }.joined(separator: ", ")
        }
    }

    /// A choice kept on this device only, so it doesn't count as a change to sync.
    func deviceBinding<Value>(_ keyPath: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(
            get: { model.preferences![keyPath: keyPath] },
            set: { value in model.update { $0[keyPath: keyPath] = value } })
    }

    func binding<Value>(_ keyPath: WritableKeyPath<Preferences, Value>) -> Binding<Value> {
        Binding(
            get: { model.preferences![keyPath: keyPath] },
            set: { value in
                model.update {
                    $0[keyPath: keyPath] = value
                    $0.sharedModifiedAt = Date()
                }
            })
    }
}
