import MapKit
import Observation
import SwiftUI
import UIKit

/// Bilens live-position på kortet: glider mellem GPS-målinger, samler køresporet og lader kameraet følge med.
/// Ligger for sig selv, så kun selve kortet tegnes igen, mens bilen glider.
@MainActor @Observable
final class LiveMapModel {
    var camera: MapCameraPosition = .automatic

    /// Hvor bilen tegnes lige nu (mellem to målinger).
    private(set) var car: CLLocationCoordinate2D?
    /// Sammenlagt drejning i grader, så 359° → 1° ikke drejer hele vejen rundt.
    private(set) var angle: Double = 0
    private(set) var isFollowing = true
    /// Den kørte rute frem til sidste passerede punkt. Stykket hen til bilen tegnes for sig.
    private(set) var routeLine: MKPolyline?
    private(set) var routeEnd: CLLocationCoordinate2D?

    // Kortets aktuelle udsnit. Observeres ikke, da det ændrer sig hele tiden.
    @ObservationIgnored private(set) var center = CLLocationCoordinate2D(latitude: 56.15, longitude: 10.20)
    @ObservationIgnored private(set) var span = MKCoordinateSpan(latitudeDelta: 0.16, longitudeDelta: 0.16)
    @ObservationIgnored private var viewDistance: Double = 6000
    @ObservationIgnored private var followDistance: Double = 5000
    @ObservationIgnored private var hasPlacedCamera = false

    @ObservationIgnored private var vehicleID = ""
    @ObservationIgnored private var target: CLLocationCoordinate2D?
    @ObservationIgnored private var lastFixAt = Date.distantPast
    @ObservationIgnored private var trail: [CLLocationCoordinate2D] = []
    @ObservationIgnored private var glide: Task<Void, Never>?

    // MARK: - Nye målinger

    func update(vehicle: EVVehicle?) {
        if vehicle?.id != vehicleID {
            vehicleID = vehicle?.id ?? ""
            stopGlide()
            car = nil
            target = nil
            trail = []
            isFollowing = true
        }
        guard let vehicle, let fix = Self.position(of: vehicle) else {
            stopGlide()
            car = nil
            target = nil
            setRoute([])
            if !hasPlacedCamera {
                // Ingen GPS endnu: vis Danmark, indtil bilen melder sin position
                hasPlacedCamera = true
                camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 3.4, longitudeDelta: 3.4)))
            }
            return
        }
        if let heading = vehicle.telemetry?.heading {
            let next = Self.turned(from: angle, to: heading)
            if next != angle { angle = next }
        }
        let driving = vehicle.telemetry?.isDriving == true
        updateTrail(fix, driving: driving)

        // Serveren kender hele turen. Appens eget spor bruges kun, hvis serveren ikke har et.
        let server = vehicle.activeTripRoute.compactMap { pair -> CLLocationCoordinate2D? in
            guard pair.count >= 2 else { return nil }
            return CLLocationCoordinate2D(latitude: pair[0], longitude: pair[1])
        }
        setRoute(server.isEmpty ? trail : server, upTo: fix)
        move(to: fix, driving: driving)
    }

    private func updateTrail(_ fix: CLLocationCoordinate2D, driving: Bool) {
        guard driving else {
            trail = []
            return
        }
        if let last = trail.last, Self.meters(last, fix) < 15 { return }
        trail.append(fix)
        if trail.count > 500 { trail.removeFirst(trail.count - 500) }
    }

    private func setRoute(_ points: [CLLocationCoordinate2D], upTo fix: CLLocationCoordinate2D? = nil) {
        var passed = points
        // Nyeste punkt er dér, bilen er på vej hen. Linjen skal ikke løbe foran bilen.
        if let fix, let last = passed.last, Self.meters(last, fix) < 20 { passed.removeLast() }
        guard let end = passed.last else {
            if routeEnd != nil {
                routeEnd = nil
                routeLine = nil
            }
            return
        }
        if let old = routeEnd, old.latitude == end.latitude, old.longitude == end.longitude { return }
        routeEnd = end
        routeLine = passed.count >= 2 ? MKPolyline(coordinates: passed, count: passed.count) : nil
    }

    private func move(to fix: CLLocationCoordinate2D, driving: Bool) {
        let now = Date()
        let gap = now.timeIntervalSince(lastFixAt)
        if let target, Self.meters(target, fix) < 0.5 { return }
        target = fix
        lastFixAt = now
        stopGlide()

        // Første måling og store spring vises med det samme
        guard let from = car, gap < 30, Self.meters(from, fix) < 1500, !UIAccessibility.isReduceMotionEnabled else {
            car = fix
            if !hasPlacedCamera { followDistance = driving ? 2500 : 5000 }
            if isFollowing { follow(fix) }
            return
        }
        let duration = min(5.5, max(0.8, gap))
        glide = Task { [weak self] in
            while !Task.isCancelled {
                let progress = min(1, Date().timeIntervalSince(now) / duration)
                self?.step(from: from, to: fix, progress: progress)
                if progress >= 1 { return }
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
    }

    private func step(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D, progress: Double) {
        let next = CLLocationCoordinate2D(
            latitude: from.latitude + (to.latitude - from.latitude) * progress,
            longitude: from.longitude + (to.longitude - from.longitude) * progress
        )
        car = next
        if isFollowing { follow(next) }
    }

    private func stopGlide() {
        glide?.cancel()
        glide = nil
    }

    /// Kortet er ikke fremme længere. Næste måling placerer bilen forfra.
    func pause() {
        stopGlide()
        target = nil
    }

    // MARK: - Kamera

    private func follow(_ coordinate: CLLocationCoordinate2D) {
        hasPlacedCamera = true
        center = coordinate
        camera = .camera(MapCamera(centerCoordinate: coordinate, distance: followDistance))
    }

    func startFollowing(driving: Bool) {
        isFollowing = true
        guard let car else { return }
        // Behold brugerens zoom, medmindre kortet er zoomet så langt ud, at bilen er svær at følge
        followDistance = viewDistance > 9000 ? (driving ? 2500 : 5000) : viewDistance
        withAnimation(.easeInOut(duration: 0.5)) { follow(car) }
    }

    func stopFollowing() {
        if isFollowing { isFollowing = false }
    }

    func show(_ coordinate: CLLocationCoordinate2D, spanDegrees: Double) {
        stopFollowing()
        center = coordinate
        span = MKCoordinateSpan(latitudeDelta: spanDegrees, longitudeDelta: spanDegrees)
        withAnimation(.easeInOut(duration: 0.5)) {
            camera = .region(MKCoordinateRegion(center: coordinate, span: span))
        }
    }

    /// Viser de valgte ture i den frie plads mellem fanerne og listen.
    func show(trips points: [CLLocationCoordinate2D], aspect: Double) {
        guard let region = EVTripFraming.region(for: points, aspect: aspect) else { return }
        stopFollowing()
        hasPlacedCamera = true
        center = region.center
        span = region.span
        withAnimation(.easeInOut(duration: 0.5)) { camera = .region(region) }
    }

    func viewportChanged(_ context: MapCameraUpdateContext) {
        center = context.region.center
        span = context.region.span
        viewDistance = context.camera.distance
    }

    /// Ligger punktet i udsnittet plus en god margen? Resten behøver kortet ikke tegne.
    func isNearViewport(latitude: Double, longitude: Double) -> Bool {
        abs(latitude - center.latitude) < span.latitudeDelta && abs(longitude - center.longitude) < span.longitudeDelta
    }

    // MARK: - Hjælpere

    nonisolated static func position(of vehicle: EVVehicle) -> CLLocationCoordinate2D? {
        guard let lat = vehicle.telemetry?.latitude, let lon = vehicle.telemetry?.longitude,
              abs(lat) > 0.1 || abs(lon) > 0.1 else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    nonisolated static func meters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    /// Lægger den korteste drejning mod `heading` til den nuværende vinkel.
    nonisolated static func turned(from angle: Double, to heading: Double) -> Double {
        let delta = (heading - angle).remainder(dividingBy: 360)
        return angle + delta
    }
}
