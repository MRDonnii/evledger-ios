import CoreLocation
import Foundation
import MapKit

/// Fanerne øverst på kortet.
enum EVMapMode: String, CaseIterable, Identifiable {
    case car, trips, chargers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .car: "Bilen"
        case .trips: "Ture"
        case .chargers: "Ladestandere"
        }
    }

    var symbol: String {
        switch self {
        case .car: "car.fill"
        case .trips: "point.topleft.down.to.point.bottomright.curvepath.fill"
        case .chargers: "bolt.fill"
        }
    }
}

extension EVTrip {
    /// Er den kørte vej gemt, eller kendes kun start og slut?
    var hasRoute: Bool { route.count > 1 }

    /// Vejen, eller start og slut. Tom, når turen ingen positioner har.
    var mapPoints: [CLLocationCoordinate2D] {
        if hasRoute { return route.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) } }
        guard let a = startLat, let b = startLon, let c = endLat, let d = endLon,
              abs(a) > 0.1 || abs(b) > 0.1, abs(c) > 0.1 || abs(d) > 0.1 else { return [] }
        return [CLLocationCoordinate2D(latitude: a, longitude: b), CLLocationCoordinate2D(latitude: c, longitude: d)]
    }
}

/// Én dags ture for én bil, i den rækkefølge de blev kørt.
struct EVTripDay: Identifiable, Sendable {
    let id: Date
    let trips: [EVTrip]

    var kilometers: Double { trips.reduce(0) { $0 + $1.distanceKm } }

    /// Nyeste dag først. Ture uden position kan ikke vises på et kort og udelades.
    static func group(_ trips: [EVTrip], vehicleID: String?, calendar: Calendar = .current, limit: Int = 31) -> [EVTripDay] {
        var byDay: [Date: [(start: Date, trip: EVTrip)]] = [:]
        for trip in trips where trip.vehicleID == vehicleID && !trip.mapPoints.isEmpty {
            guard let start = EVJSON.parseDate(trip.startedAt) else { continue }
            byDay[calendar.startOfDay(for: start), default: []].append((start, trip))
        }
        return byDay.sorted { $0.key > $1.key }.prefix(limit).map { day, items in
            EVTripDay(id: day, trips: items.sorted { $0.start < $1.start }.map(\.trip))
        }
    }

    func label(now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: id, to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return "I dag" }
        if days == 1 { return "I går" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "da_DK")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE d. MMM"
        return formatter.string(from: id).replacingOccurrences(of: ".", with: "").replacingOccurrences(of: "  ", with: " ")
    }
}

enum EVTripFraming {
    /// Udsnittet, hvor alle punkter ligger i den frie plads mellem fanerne og listen. `aspect` er kortets højde/bredde.
    static func region(for points: [CLLocationCoordinate2D], aspect: Double) -> MKCoordinateRegion? {
        guard let first = points.first, aspect > 0 else { return nil }
        var south = first.latitude, north = first.latitude, west = first.longitude, east = first.longitude
        for p in points {
            south = min(south, p.latitude)
            north = max(north, p.latitude)
            west = min(west, p.longitude)
            east = max(east, p.longitude)
        }
        let middle = (south + north) / 2
        let shrink = max(0.1, cos(middle * .pi / 180))
        let height = max(north - south, 0.004)
        let width = max((east - west) * shrink, 0.004)
        let span = min(60, max(height / freeHeight, width / freeWidth * aspect))
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: middle - span * lift, longitude: (west + east) / 2),
            span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: min(120, span / aspect / shrink))
        )
    }

    // Fanerne fylder foroven og listen forneden. Bilens mærke er højere end selve punktet, så der skal også være luft til det.
    private static let freeHeight = 0.36
    private static let freeWidth = 0.66
    private static let lift = 0.12
}
