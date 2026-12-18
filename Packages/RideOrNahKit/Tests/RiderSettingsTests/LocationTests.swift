import Foundation
import Testing
import WeatherData

@testable import RiderSettings

struct LocationTests {
    // Scenario: ride-locations: Metric presets
    @Test("Metric presets")
    func metricPresets() {
        #expect(RadiusPreset.allCases.map { $0.label(in: .metric) } == ["Local", "16 km", "40 km", "80 km", "160 km"])
        #expect(
            RadiusPreset.allCases.map { $0.label(in: .imperial) } == ["Local", "10 mi", "25 mi", "50 mi", "100 mi"])
        #expect(RadiusPreset.km80.metres == SampleLayout.innerRingThreshold)
    }

    // Scenario: ride-locations: Switching units keeps the radius
    @Test("Switching units keeps the radius")
    func switchingUnitsKeepsTheRadius() {
        var preferences = SettingsFixtures.preferences()
        preferences.unitPreference = .metric
        #expect(preferences.activeProfile.radius.label(in: .metric) == "40 km")
        preferences.unitPreference = .imperial
        #expect(preferences.activeProfile.radius.label(in: preferences.unitPreference.resolved()) == "25 mi")
        #expect(preferences.activeProfile.radius.metres == 40_000)
    }

    // Scenario: ride-locations: Changing the radius in Settings
    @Test("Changing the radius in Settings")
    func changingTheRadiusInSettings() {
        var preferences = SettingsFixtures.preferences()
        let before = preferences.activeProfile.modifiedAt
        preferences.setRadius(.km160, now: SettingsFixtures.morning.addingTimeInterval(60))
        #expect(preferences.activeProfile.radius == .km160)
        #expect(preferences.radius == .km160)
        #expect(preferences.evaluationSettings.radius == .km160)
        // Saved with the profile, so it syncs like any other profile edit.
        #expect(preferences.activeProfile.modifiedAt > before)
    }

    // Scenario: ride-locations: Radius saved by an earlier version
    @Test("Radius saved by an earlier version")
    func radiusSavedByAnEarlierVersion() throws {
        let original = SettingsFixtures.preferences()
        var json = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        // Earlier versions kept a today-only radius; it's ignored now.
        json["todayRadius"] = ["day": "2026-06-08", "radius": RadiusPreset.km160.rawValue]
        let data = try JSONSerialization.data(withJSONObject: json)
        let loaded = try JSONDecoder().decode(Preferences.self, from: data)
        #expect(loaded == original)
        #expect(loaded.radius == .km40)
    }

    // Scenario: ride-locations: Adding Home by search
    @Test("Adding Home by search")
    func addingHomeBySearch() throws {
        var preferences = SettingsFixtures.preferences()
        let home = try preferences.addSavedLocation(named: "Home", at: SettingsFixtures.newYork)
        #expect(preferences.savedLocations.map(\.name) == ["Home"])
        #expect(home.location.coordinate == GeoCoordinate(latitude: 40.71, longitude: -74.01))
    }

    // Scenario: ride-locations: Limit reached
    @Test("Limit reached")
    func limitReached() throws {
        var preferences = SettingsFixtures.preferences()
        for index in 0..<10 { try preferences.addSavedLocation(named: "Place \(index)", at: SettingsFixtures.newYork) }
        #expect(!preferences.canAddSavedLocation)
        #expect(throws: LocationError.limitReached) {
            try preferences.addSavedLocation(named: "One more", at: SettingsFixtures.brooklyn)
        }
    }

    // Scenario: ride-locations: Checking work from home
    @Test("Checking work from home")
    func checkingWorkFromHome() throws {
        var preferences = SettingsFixtures.preferences()
        let work = try preferences.addSavedLocation(named: "Work", at: SettingsFixtures.brooklyn)
        preferences.choose(.saved(work.id))
        let here = LocationReading(coordinate: SettingsFixtures.newYork, isApproximate: false)
        #expect(preferences.evaluationPlace(current: here)?.name == "Work")
        #expect(preferences.evaluationLocation == .saved(work.id))
    }

    // Scenario: ride-locations: No location at all
    @Test("No location at all")
    func noLocationAtAll() {
        #expect(SettingsFixtures.preferences().evaluationPlace(current: nil) == nil)
    }

    // Scenario: ride-locations: Approximate location
    @Test("Approximate location")
    func approximateLocation() {
        let reading = LocationReading(
            coordinate: GeoCoordinate(latitude: 34.05223, longitude: -118.24368), isApproximate: true)
        let place = SettingsFixtures.preferences().evaluationPlace(current: reading)
        #expect(place?.coordinate == GeoCoordinate(latitude: 34.05, longitude: -118.24))
    }

    // Scenario: ride-locations: Default with Home saved
    @Test("Default with Home saved")
    func defaultWithHomeSaved() throws {
        var preferences = SettingsFixtures.preferences()
        try preferences.addSavedLocation(named: "Work", at: SettingsFixtures.brooklyn)
        let home = try preferences.addSavedLocation(named: "home", at: SettingsFixtures.newYork)
        #expect(preferences.effectiveBackgroundSource == .saved(home.id))
        #expect(preferences.backgroundPlace(lastSeen: SettingsFixtures.brooklyn)?.name == "home")
    }

    // Scenario: ride-locations: Last-seen location
    @Test("Last-seen location")
    func lastSeenLocation() {
        var preferences = SettingsFixtures.preferences()
        preferences.backgroundSource = .lastSeen
        let place = preferences.backgroundPlace(lastSeen: SettingsFixtures.brooklyn)
        #expect(place?.coordinate == GeoCoordinate(latitude: 40.68, longitude: -73.94))
    }

    // Scenario: ride-locations: No source available
    @Test("No source available")
    func noSourceAvailable() {
        var preferences = SettingsFixtures.preferences()
        preferences.backgroundSource = .lastSeen
        #expect(preferences.backgroundPlace(lastSeen: nil) == nil)
    }

    @Test func deletingTheBackgroundPlaceFallsBackToTheDefault() throws {
        var preferences = SettingsFixtures.preferences()
        let work = try preferences.addSavedLocation(named: "Work", at: SettingsFixtures.brooklyn)
        preferences.backgroundSource = .saved(work.id)
        preferences.choose(.saved(work.id))
        preferences.deleteSavedLocation(work.id)
        #expect(preferences.backgroundSource == nil)
        #expect(preferences.evaluationLocation == .current)
    }
}
