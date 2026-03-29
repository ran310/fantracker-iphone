import Foundation

enum WeatherServiceError: Error {
    case invalidURL
    case badResponse
    case noResults
}

/// Geocoding + current conditions via Open-Meteo (no API key).
/// Note: queries like `"Portland OR USA"` return **zero** hits on Open-Meteo; we search by **city** + optional **countryCode**, then pick a result using **admin1** vs ESPN state.
final class WeatherService {
    static let shared = WeatherService()

    private let session: URLSession

    private init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        session = URLSession(configuration: c)
    }

    func weather(forCity city: String, state: String?, country: String?) async throws -> VenueWeather {
        let trimmedCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCity.isEmpty else { throw WeatherServiceError.noResults }

        let geoRoot = try await fetchGeocodeResults(city: trimmedCity, country: country)
        guard let raw = geoRoot.results, !raw.isEmpty else { throw WeatherServiceError.noResults }

        let picked = pickGeocodeResult(results: raw, stateAbbrev: state, country: country)
        let label = locationLabel(city: trimmedCity, state: state)

        var wx = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        wx.queryItems = [
            URLQueryItem(name: "latitude", value: "\(picked.latitude)"),
            URLQueryItem(name: "longitude", value: "\(picked.longitude)"),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,wind_speed_10m"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh"),
            URLQueryItem(name: "temperature_unit", value: "celsius")
        ]
        guard let wxURL = wx.url else { throw WeatherServiceError.invalidURL }
        let (wxData, wxResp) = try await session.data(from: wxURL)
        guard (wxResp as? HTTPURLResponse)?.statusCode == 200 else { throw WeatherServiceError.badResponse }
        let wxRoot = try JSONDecoder().decode(WeatherResponse.self, from: wxData)
        guard let cur = wxRoot.current else { throw WeatherServiceError.badResponse }

        return VenueWeather(
            locationLabel: label,
            temperatureC: cur.temperature_2m,
            windKph: cur.wind_speed_10m,
            conditionDescription: Self.describe(code: cur.weather_code)
        )
    }

    private func fetchGeocodeResults(city: String, country: String?) async throws -> GeoResponse {
        var geo = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "name", value: city),
            URLQueryItem(name: "count", value: "10"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        if let cc = isoCountryCode(fromESPNCountry: country) {
            items.append(URLQueryItem(name: "countryCode", value: cc))
        }
        geo.queryItems = items
        guard let geoURL = geo.url else { throw WeatherServiceError.invalidURL }
        let (geoData, geoResp) = try await session.data(from: geoURL)
        guard (geoResp as? HTTPURLResponse)?.statusCode == 200 else { throw WeatherServiceError.badResponse }
        return try JSONDecoder().decode(GeoResponse.self, from: geoData)
    }

    private func pickGeocodeResult(results: [GeoResult], stateAbbrev: String?, country: String?) -> GeoResult {
        guard results.count > 1, let abbr = stateAbbrev?.trimmingCharacters(in: .whitespacesAndNewlines), !abbr.isEmpty else {
            return results[0]
        }
        let upper = abbr.uppercased()

        if isoCountryCode(fromESPNCountry: country) == "US", let want = USState.abbrToAdmin1Name[upper] {
            if let m = results.first(where: { $0.admin1?.localizedCaseInsensitiveCompare(want) == .orderedSame }) {
                return m
            }
        }
        if isoCountryCode(fromESPNCountry: country) == "CA", let want = CanadianProvince.abbrToAdmin1Name[upper] {
            if let m = results.first(where: { $0.admin1?.localizedCaseInsensitiveCompare(want) == .orderedSame }) {
                return m
            }
        }
        return results[0]
    }

    private func locationLabel(city: String, state: String?) -> String {
        [city, state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Maps ESPN venue `country` strings to ISO-3166 alpha2 for `countryCode` filter.
    private func isoCountryCode(fromESPNCountry country: String?) -> String? {
        guard let c = country?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty else { return nil }
        let u = c.uppercased()
        if u == "USA" || u == "US" || u == "UNITED STATES" { return "US" }
        if u == "CANADA" || u == "CA" { return "CA" }
        if u.count == 2 { return u }
        return nil
    }

    private static func describe(code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1, 2, 3: return "Mainly clear to overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55: return "Drizzle"
        case 56, 57: return "Freezing drizzle"
        case 61, 63, 65: return "Rain"
        case 66, 67: return "Freezing rain"
        case 71, 73, 75: return "Snow"
        case 77: return "Snow grains"
        case 80, 81, 82: return "Rain showers"
        case 85, 86: return "Snow showers"
        case 95: return "Thunderstorm"
        case 96, 99: return "Thunderstorm with hail"
        default: return "Weather code \(code)"
        }
    }
}

// MARK: - US / CA region names (Open-Meteo `admin1` is usually the full state/province name)

private enum USState {
    static let abbrToAdmin1Name: [String: String] = [
        "AL": "Alabama", "AK": "Alaska", "AZ": "Arizona", "AR": "Arkansas", "CA": "California",
        "CO": "Colorado", "CT": "Connecticut", "DE": "Delaware", "FL": "Florida", "GA": "Georgia",
        "HI": "Hawaii", "ID": "Idaho", "IL": "Illinois", "IN": "Indiana", "IA": "Iowa",
        "KS": "Kansas", "KY": "Kentucky", "LA": "Louisiana", "ME": "Maine", "MD": "Maryland",
        "MA": "Massachusetts", "MI": "Michigan", "MN": "Minnesota", "MS": "Mississippi", "MO": "Missouri",
        "MT": "Montana", "NE": "Nebraska", "NV": "Nevada", "NH": "New Hampshire", "NJ": "New Jersey",
        "NM": "New Mexico", "NY": "New York", "NC": "North Carolina", "ND": "North Dakota", "OH": "Ohio",
        "OK": "Oklahoma", "OR": "Oregon", "PA": "Pennsylvania", "RI": "Rhode Island", "SC": "South Carolina",
        "SD": "South Dakota", "TN": "Tennessee", "TX": "Texas", "UT": "Utah", "VT": "Vermont",
        "VA": "Virginia", "WA": "Washington", "WV": "West Virginia", "WI": "Wisconsin", "WY": "Wyoming",
        "DC": "District of Columbia"
    ]
}

private enum CanadianProvince {
    static let abbrToAdmin1Name: [String: String] = [
        "AB": "Alberta", "BC": "British Columbia", "MB": "Manitoba", "NB": "New Brunswick",
        "NL": "Newfoundland and Labrador", "NS": "Nova Scotia", "NT": "Northwest Territories",
        "NU": "Nunavut", "ON": "Ontario", "PE": "Prince Edward Island", "QC": "Quebec",
        "SK": "Saskatchewan", "YT": "Yukon"
    ]
}

private struct GeoResponse: Decodable {
    let results: [GeoResult]?
}

private struct GeoResult: Decodable {
    let latitude: Double
    let longitude: Double
    let name: String?
    let admin1: String?
    let country_code: String?
}

private struct WeatherResponse: Decodable {
    let current: CurrentWX?
}

private struct CurrentWX: Decodable {
    let temperature_2m: Double
    let weather_code: Int
    let wind_speed_10m: Double
}
