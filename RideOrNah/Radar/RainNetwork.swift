import CoreLocation
import Foundation
import LiveRain
import MapKit
import WeatherData

/// Fetches rain listings and tiles straight from the phone: no cookies, no shared URL cache (the
/// rain cache keeps frames itself), and a User-Agent naming the app and where to reach us.
struct URLSessionRainFetcher: RainFetching {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 10
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        return "RideOrNah/\(version) (+https://fit-it-foley.github.io/RideOrNah/)"
    }

    /// The request as sent: the URL alone, with the session's User-Agent and nothing else.
    static func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        return request
    }

    func data(from url: URL) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await Self.session.data(for: Self.request(for: url))
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// Names the place a storm is over, for Near you.
protocol PlaceNaming: Sendable {
    func name(for coordinate: GeoCoordinate) async -> String?
}

/// Apple Maps reverse geocoding: the town a storm cell is over.
struct MapPlaceNamer: PlaceNaming {
    func name(for coordinate: GeoCoordinate) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let request = MKReverseGeocodingRequest(location: location),
            let item = try? await request.mapItems.first
        else { return nil }
        return item.addressRepresentations?.cityName ?? item.name
    }
}

/// No names, for fixtures and tests.
struct NoPlaceNamer: PlaceNaming {
    func name(for coordinate: GeoCoordinate) async -> String? { nil }
}
