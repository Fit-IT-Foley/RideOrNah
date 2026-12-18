import Foundation
import Testing

/// Checks on the built app bundle. These tests are hosted in the app, so `Bundle.main` is it.
struct AppBundleTests {
    // The App Store reads the minimum OS from the bundle to tell older devices the app needs
    // a newer iOS.
    // Scenario: app-platform: Unsupported OS
    @Test("Unsupported OS")
    func declaresIOS26Minimum() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "MinimumOSVersion") as? String == "26.0")
    }

    /// The Info.plists of the app and the three bundles embedded in it, by bundle ID suffix.
    static func bundles() throws -> [String: [String: Any]] {
        let app = Bundle.main.bundleURL
        let watch = app.appending(path: "Watch/RideOrNahWatch.app")
        let urls = [
            "": app,
            ".Widgets": app.appending(path: "PlugIns/RideOrNahWidgets.appex"),
            ".watchkitapp": watch,
            ".watchkitapp.Widgets": watch.appending(path: "PlugIns/RideOrNahWatchWidgets.appex"),
        ]
        return try urls.mapValues { url in
            let data = try Data(contentsOf: url.appending(path: "Info.plist"))
            return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        }
    }

    // Scenario: app-release: Bundle identifiers
    @Test("Bundle identifiers")
    func bundlesUseTheRealIdentity() throws {
        for (suffix, info) in try Self.bundles() {
            #expect(info["CFBundleIdentifier"] as? String == "com.rideornah.RideOrNah\(suffix)")
            #expect(info["RideOrNahAppGroup"] as? String == "group.com.rideornah.RideOrNah")
        }
        let watch = try #require(Self.bundles()[".watchkitapp"])
        #expect(watch["WKCompanionAppBundleIdentifier"] as? String == "com.rideornah.RideOrNah")
    }

    // App Store Connect rejects a build whose app or watch app has no icon.
    // Scenario: app-release: App icons
    @Test("App icons")
    func appAndWatchCarryTheirIcons() throws {
        let bundles = try Self.bundles()
        for suffix in ["", ".watchkitapp"] {
            let icons = try #require(bundles[suffix]?["CFBundleIcons"] as? [String: Any])
            let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
            #expect(primary["CFBundleIconName"] as? String == "AppIcon")
        }
        let app = Bundle.main.bundleURL
        for url in [app, app.appending(path: "Watch/RideOrNahWatch.app")] {
            #expect(FileManager.default.fileExists(atPath: url.appending(path: "Assets.car").path))
        }
    }

    // Scenario: app-release: Home Screen name
    @Test("Home Screen name")
    func homeScreenLabel() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == "Ride or Nah")
    }

    // App Store Connect rejects an upload whose extensions' versions differ from the app's.
    // Scenario: app-release: Matching versions
    @Test("Matching versions")
    func bundlesShareVersionAndBuild() throws {
        let bundles = try Self.bundles()
        let build = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        #expect(bundles.count == 4)
        for info in bundles.values {
            #expect(info["CFBundleShortVersionString"] as? String == "1.0")
            #expect(info["CFBundleVersion"] as? String == build)
        }
    }

    // Scenario: app-release: Encryption declaration
    @Test("Encryption declaration")
    func bundlesDeclareNoNonExemptEncryption() throws {
        for info in try Self.bundles().values {
            #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
        }
    }

    // Write-only access can add events but never read them; the app must never ask for more.
    // Scenario: ride-calendar: Write-only permission declared
    @Test("Write-only permission declared")
    func declaresWriteOnlyCalendarAccessOnly() throws {
        let purpose = try #require(
            Bundle.main.object(forInfoDictionaryKey: "NSCalendarsWriteOnlyAccessUsageDescription") as? String)
        #expect(purpose.contains("only add"))
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") == nil)
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSCalendarsUsageDescription") == nil)
    }

    // Debug and Release builds bundle the same manifest file.
    // Scenario: app-platform: Manifest present in build
    @Test("Manifest present in build")
    func privacyManifestDeclaresNoTrackingAndOnlyCoarseLocation() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let manifest = try #require(plist as? [String: Any])

        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyTrackingDomains"] as? [Any])?.isEmpty == true)
        // Radar map services can log the map area viewed: coarse location, not linked, not tracking.
        let collected = try #require(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        #expect(collected.count == 1)
        #expect(collected[0]["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataTypeCoarseLocation")
        #expect(collected[0]["NSPrivacyCollectedDataTypeLinked"] as? Bool == false)
        #expect(collected[0]["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
        #expect(
            collected[0]["NSPrivacyCollectedDataTypePurposes"] as? [String]
                == ["NSPrivacyCollectedDataTypePurposeAppFunctionality"])
    }
}
