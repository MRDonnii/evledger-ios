import MapKit
import SwiftUI

/// Mørkt bilkort i stil med Teslas egen app med tre faner: bilen live med retning og kørerute, de kørte ture
/// dag for dag samt danske AFIR-ladestandere og Tesla Superchargers, der kan filtreres.
struct MapScreen: View {
    let store: EVStore

    @State private var model = LiveMapModel()
    @AppStorage("map.mode") private var mode: EVMapMode = .car
    @AppStorage("map.satellite") private var satellite = false
    @AppStorage("map.stationKind") private var kind: EVStationKind = .all
    @AppStorage("map.fastOnly") private var fastOnly = false

    @State private var searchText = ""
    @State private var activeQuery = ""
    @State private var visibleStations: [EVMapStation] = []
    @State private var isZoomedOut = false
    @State private var selectedStation: EVMapStation?
    @State private var isLoading = false
    @State private var fetchTask: Task<Void, Never>?
    @State private var fetchedCenter: CLLocationCoordinate2D?
    @State private var fetchedRadiusKm = 0.0
    /// Hvor langt ud stationerne faktisk rækker. Mindre end radius, når serveren kun sender de nærmeste.
    @State private var coverageKm = 0.0
    @State private var tripDays: [EVTripDay] = []
    @State private var tripsTask: Task<Void, Never>?
    @State private var chosenDay: Date?
    @State private var chosenTripID: String?
    @State private var mapAspect = 1.7

    private var vehicle: EVVehicle? { store.activeVehicle }
    private var isDriving: Bool { vehicle?.telemetry?.isDriving == true }
    private var showChargers: Bool { mode == .chargers }
    private var shownDay: EVTripDay? { tripDays.first { $0.id == chosenDay } ?? tripDays.first }

    var body: some View {
        ZStack {
            mapCanvas
            controls
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onAppear {
            model.update(vehicle: vehicle)
            refreshVisibleStations()
            if showChargers { loadStations() }
            if mode == .trips { loadTrips() }
        }
        .onDisappear {
            model.pause()
            tripsTask?.cancel()
        }
        .onChange(of: store.activeVehicle) { oldVehicle, newVehicle in
            model.update(vehicle: newVehicle)
            viewportSettled()
            if newVehicle?.id != oldVehicle?.id {
                chosenDay = nil
                chosenTripID = nil
                rebuildTripDays()
                frameTrips()
            }
        }
        .onChange(of: mode) { modeChanged() }
        // En ny tur er gemt på serveren, et par minutter efter at bilen er holdt op med at køre
        .onChange(of: vehicle?.activeTripRoute.isEmpty) {
            if mode == .trips { loadTrips() }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            if size.width > 0, size.height > 0 { mapAspect = size.height / size.width }
        }
        .onChange(of: kind) { filterChanged() }
        .onChange(of: fastOnly) { filterChanged() }
    }

    private var mapCanvas: some View {
        LiveMapCanvas(
            model: model,
            stations: visibleStations,
            trips: mode == .trips ? shownDay?.trips ?? [] : nil,
            selectedTripID: chosenTripID,
            compactPins: isZoomedOut,
            selectedID: selectedStation?.id,
            satellite: satellite,
            isLive: TelemetryAge.isLive(vehicle),
            carName: vehicle?.name ?? "Bil",
            carBadge: carBadge,
            hasHeading: vehicle?.telemetry?.heading != nil,
            onSelect: { station in
                Haptic.tap()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selectedStation = station }
            },
            onSettled: viewportSettled
        )
    }

    private var carBadge: String {
        guard let vehicle else { return "" }
        let soc = "\(vehicle.displaySoc) %"
        guard isDriving else { return soc }
        return "\(Int((vehicle.telemetry?.speedKmh ?? 0).rounded())) km/t · \(soc)"
    }

    // MARK: - Betjening oven på kortet

    private var controls: some View {
        VStack(spacing: 12) {
            MapModeBar(mode: $mode)
            if showChargers {
                MapFilterBar(
                    searchText: $searchText,
                    kind: $kind,
                    fastOnly: $fastOnly,
                    onSearch: { search(searchText) },
                    onClear: {
                        searchText = ""
                        search("")
                    }
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                if showChargers { stationStatus }
                Spacer()
                buttonColumn
            }
            bottomCard
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var buttonColumn: some View {
        VStack(spacing: 10) {
            MapRoundButton(
                symbol: satellite ? "map.fill" : "globe.europe.africa.fill",
                label: satellite ? "Skift til mørkt kort" : "Skift til satellit"
            ) {
                satellite.toggle()
            }
            FollowButton(model: model, isDriving: isDriving) {
                if model.isFollowing {
                    model.stopFollowing()
                } else if model.car == nil {
                    store.showToast("Bilen har ingen GPS-position endnu", isError: true)
                } else {
                    selectedStation = nil
                    model.startFollowing(driving: isDriving)
                }
            }
        }
    }

    private var stationStatus: some View {
        HStack(spacing: 6) {
            if isLoading { ProgressView().controlSize(.mini) }
            Text(stationStatusText)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(MapPalette.panel, in: Capsule())
    }

    private var stationStatusText: String {
        if store.mapError != nil { return "Ladestandere kunne ikke hentes" }
        let count = store.mapStations.count
        if store.mapTotalInRadius > count { return "De \(count) nærmeste af \(store.mapTotalInRadius)" }
        return "\(count) ladestandere"
    }

    @ViewBuilder
    private var bottomCard: some View {
        if mode == .trips {
            MapTripsCard(
                days: tripDays,
                shownDay: shownDay,
                selectedTripID: chosenTripID,
                isLoading: store.mapTrips == nil && !store.mapTripsFailed,
                hasFailed: store.mapTrips == nil && store.mapTripsFailed,
                onDay: { day in
                    chosenDay = day
                    chosenTripID = nil
                    frameTrips()
                },
                onTrip: { id in
                    chosenTripID = chosenTripID == id ? nil : id
                    frameTrips()
                }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let station = selectedStation {
            MapStationCard(station: station, currency: store.state?.currency ?? "DKK") {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selectedStation = nil }
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let vehicle {
            MapVehicleCard(vehicle: vehicle)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Faner og ture

    private func modeChanged() {
        selectedStation = nil
        chosenTripID = nil
        refreshVisibleStations()
        switch mode {
        case .car:
            model.startFollowing(driving: isDriving)
        case .chargers:
            model.startFollowing(driving: isDriving)
            loadStations()
        case .trips:
            rebuildTripDays()
            frameTrips()
            loadTrips()
        }
    }

    private func loadTrips() {
        tripsTask?.cancel()
        tripsTask = Task {
            await store.refreshMapTrips()
            // Uden svar prøves der igen, så længe fanen er åben
            while store.mapTrips == nil, mode == .trips {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { return }
                await store.refreshMapTrips()
            }
            if Task.isCancelled { return }
            let before = shownDay.map { ($0.id, $0.trips.count) }
            rebuildTripDays()
            let after = shownDay.map { ($0.id, $0.trips.count) }
            // Flyt kun kortet, når der faktisk er kommet noget nyt at vise
            if before?.0 != after?.0 || before?.1 != after?.1 { frameTrips() }
        }
    }

    private func rebuildTripDays() {
        tripDays = EVTripDay.group(store.mapTrips ?? [], vehicleID: vehicle?.id)
    }

    private func frameTrips() {
        guard mode == .trips, let day = shownDay else { return }
        let trips = chosenTripID == nil ? day.trips : day.trips.filter { $0.id == chosenTripID }
        model.show(trips: trips.flatMap(\.mapPoints), aspect: mapAspect)
    }

    // MARK: - Ladestandere

    private func filterChanged() {
        if let station = selectedStation, !station.matches(kind: kind, fastOnly: fastOnly) { selectedStation = nil }
        // Virker straks på det, der allerede er hentet, mens serveren finder resten af området
        refreshVisibleStations()
        if showChargers { loadStations() }
    }

    private func refreshVisibleStations() {
        isZoomedOut = model.span.latitudeDelta > 0.9
        guard showChargers else {
            visibleStations = []
            return
        }
        visibleStations = store.mapStations.filter { station in
            station.matches(kind: kind, fastOnly: fastOnly)
                && model.isNearViewport(latitude: station.lat, longitude: station.lon)
        }
    }

    private var viewportRadiusKm: Double {
        let height = model.span.latitudeDelta * 111
        let width = model.span.longitudeDelta * 111 * cos(model.center.latitude * .pi / 180)
        return hypot(height, width) / 2
    }

    /// Henter igen, når udsnittet når ud over det hentede område. Ikke under en tekstsøgning, så træfferne bliver stående.
    private func viewportSettled() {
        refreshVisibleStations()
        guard showChargers, activeQuery.isEmpty, fetchTask == nil else { return }
        if let fetchedCenter {
            let moved = LiveMapModel.meters(fetchedCenter, model.center) / 1000
            let radius = viewportRadiusKm
            let zoomedOut = radius > fetchedRadiusKm && fetchedRadiusKm < 199
            if !zoomedOut && moved < max(radius * 0.4, coverageKm - radius) { return }
        }
        loadStations()
    }

    private func search(_ text: String) {
        activeQuery = text.trimmingCharacters(in: .whitespacesAndNewlines)
        loadStations()
    }

    private func loadStations() {
        fetchTask?.cancel()
        let center = model.center
        let radius = min(200, max(8, viewportRadiusKm * 1.4))
        let query = activeQuery
        let wantedKind = kind
        let wantedFast = fastOnly
        fetchedCenter = center
        fetchedRadiusKm = radius
        coverageKm = radius
        isLoading = true
        fetchTask = Task {
            let response = await store.refreshMapChargers(
                lat: center.latitude,
                lon: center.longitude,
                radiusKm: Int(radius.rounded()),
                kind: wantedKind,
                fastOnly: wantedFast,
                query: query
            )
            guard !Task.isCancelled else { return }
            fetchTask = nil
            isLoading = false
            if let response, let total = response.totalInRadius, total > response.stations.count {
                coverageKm = response.stations.last?.distanceKm ?? radius
            }
            if !query.isEmpty, let response, response.resolvedPlace != nil,
               let lat = response.centerLat, let lon = response.centerLon {
                // Søgningen var et bynavn: flyt kortet derhen og vis alt omkring byen
                let place = CLLocationCoordinate2D(latitude: lat, longitude: lon)
                activeQuery = ""
                fetchedCenter = place
                model.show(place, spanDegrees: 0.14)
            }
            // Kan kortet være flyttet videre, mens svaret var undervejs?
            viewportSettled()
        }
    }
}

// MARK: - Fælles udseende

private enum MapPalette {
    static let panel = Color(red: 0.09, green: 0.094, blue: 0.102).opacity(0.95)
    static let tesla = Color(red: 0.89, green: 0.10, blue: 0.22)
    static let fast = Color(red: 0.01, green: 0.52, blue: 0.78)
    static let normal = Color(red: 0.08, green: 0.50, blue: 0.24)
    static let subtle = Color(white: 0.70)

    static func pin(_ station: EVMapStation) -> Color {
        if station.isSupercharger { return tesla }
        return station.isFastCharger ? fast : normal
    }
}

private enum Haptic {
    @MainActor static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private enum TelemetryAge {
    /// Live = bilen kører, og målingen er frisk. Ellers må kortet ikke påstå, at det er live.
    static func isLive(_ vehicle: EVVehicle?) -> Bool {
        guard let telemetry = vehicle?.telemetry, telemetry.isDriving,
              let updated = EVJSON.parseDate(telemetry.updatedAt) else { return false }
        return Date().timeIntervalSince(updated) < 90
    }
}

// MARK: - Selve kortet

private struct LiveMapCanvas: View {
    @Bindable var model: LiveMapModel
    let stations: [EVMapStation]
    /// Nil, når fanen Ture ikke er valgt.
    let trips: [EVTrip]?
    let selectedTripID: String?
    let compactPins: Bool
    let selectedID: String?
    let satellite: Bool
    let isLive: Bool
    let carName: String
    let carBadge: String
    let hasHeading: Bool
    let onSelect: (EVMapStation) -> Void
    let onSettled: () -> Void

    private var style: MapStyle {
        if satellite {
            return .hybrid(elevation: .flat, pointsOfInterest: .excludingAll, showsTraffic: false)
        }
        return .standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false)
    }

    var body: some View {
        Map(position: $model.camera) {
            if let trips {
                tripContent(trips)
            } else {
                routeContent
            }
            stationContent
            carContent
        }
        .mapStyle(style)
        .mapControlVisibility(.hidden)
        .onMapCameraChange(frequency: .continuous) { context in
            model.viewportChanged(context)
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            model.viewportChanged(context)
            onSettled()
        }
        // Slipper bilen, så snart brugeren selv flytter kortet
        .onChange(of: model.camera.positionedByUser) { _, byUser in
            if byUser { model.stopFollowing() }
        }
        .ignoresSafeArea(edges: .top)
    }

    @MapContentBuilder
    private var routeContent: some MapContent {
        if let line = model.routeLine {
            MapPolyline(line).stroke(EVColors.cyan.opacity(0.22), lineWidth: 15)
            MapPolyline(line).stroke(EVColors.cyan.opacity(0.45), lineWidth: 8)
            MapPolyline(line).stroke(Color(red: 0.65, green: 0.95, blue: 0.99), lineWidth: 3.5)
        }
        if let end = model.routeEnd, let car = model.car {
            MapPolyline(coordinates: [end, car]).stroke(EVColors.cyan.opacity(0.45), lineWidth: 8)
            MapPolyline(coordinates: [end, car]).stroke(Color(red: 0.65, green: 0.95, blue: 0.99), lineWidth: 3.5)
        }
    }

    /// Kørte ture. Er vejen ikke gemt, vises en stiplet linje fra start til slut.
    @MapContentBuilder
    private func tripContent(_ trips: [EVTrip]) -> some MapContent {
        ForEach(trips.filter { $0.id != selectedTripID }) { trip in
            tripLine(trip, isSelected: false, isFaded: selectedTripID != nil)
        }
        ForEach(trips.filter { $0.id == selectedTripID }) { trip in
            tripLine(trip, isSelected: true, isFaded: false)
        }
        ForEach(trips.filter { selectedTripID == nil || $0.id == selectedTripID }) { trip in
            tripEnds(trip)
        }
    }

    @MapContentBuilder
    private func tripLine(_ trip: EVTrip, isSelected: Bool, isFaded: Bool) -> some MapContent {
        let points = trip.mapPoints
        let dash: [CGFloat] = trip.hasRoute ? [] : [1, 10]
        let width: CGFloat = isSelected ? 5 : 4
        MapPolyline(coordinates: points)
            .stroke(EVColors.cyan.opacity(isFaded ? 0.1 : 0.28), style: StrokeStyle(lineWidth: width + 6, lineCap: .round, lineJoin: .round))
        MapPolyline(coordinates: points)
            .stroke(
                Color(red: 0.65, green: 0.95, blue: 0.99).opacity(isFaded ? 0.35 : 1),
                style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash)
            )
    }

    @MapContentBuilder
    private func tripEnds(_ trip: EVTrip) -> some MapContent {
        if let start = trip.mapPoints.first, let end = trip.mapPoints.last {
            Annotation("Start", coordinate: start, anchor: .center) {
                TripDot(fill: .white, ring: MapPalette.fast)
            }
            .annotationTitles(.hidden)
            Annotation("Slut", coordinate: end, anchor: .center) {
                TripDot(fill: EVColors.emerald, ring: .white)
            }
            .annotationTitles(.hidden)
        }
    }

    @MapContentBuilder
    private var stationContent: some MapContent {
        ForEach(stations) { station in
            Annotation(
                station.name,
                coordinate: CLLocationCoordinate2D(latitude: station.lat, longitude: station.lon),
                anchor: .center
            ) {
                StationPin(
                    station: station,
                    isSelected: station.id == selectedID,
                    isCompact: compactPins,
                    onTap: { onSelect(station) }
                )
            }
        }
        .annotationTitles(.hidden)
    }

    @MapContentBuilder
    private var carContent: some MapContent {
        if let car = model.car {
            Annotation(carName, coordinate: car, anchor: .center) {
                CarMarker(angle: model.angle, hasHeading: hasHeading, isLive: isLive, badge: carBadge)
            }
            .annotationTitles(.hidden)
        }
    }
}

private struct TripDot: View {
    let fill: Color
    let ring: Color

    var body: some View {
        Circle()
            .fill(fill)
            .overlay(Circle().strokeBorder(ring, lineWidth: 3))
            .frame(width: 15, height: 15)
            .allowsHitTesting(false)
    }
}

private struct StationPin: View {
    let station: EVMapStation
    let isSelected: Bool
    let isCompact: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            if isCompact && !isSelected {
                Circle()
                    .fill(MapPalette.pin(station))
                    .frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
                    .padding(8)
                    .contentShape(Circle())
            } else {
                pill
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(station.name)
    }

    private var pill: some View {
        HStack(spacing: 3.5) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 10.5, weight: .bold))
            if let kw = station.maxKw, kw > 0 {
                Text("\(Int(kw.rounded()))")
                    .font(.system(size: 11, weight: .bold))
            }
            if let price = station.price {
                Text(EVFormat.amount(price))
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 1)
                    .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(MapPalette.pin(station), in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(isSelected ? 1 : 0.7), lineWidth: isSelected ? 2.2 : 1))
        .scaleEffect(isSelected ? 1.18 : 1)
    }
}

// MARK: - Bilen

private struct CarMarker: View {
    let angle: Double
    let hasHeading: Bool
    let isLive: Bool
    let badge: String

    private var tint: Color { isLive ? EVColors.cyan : Color(white: 0.88) }

    var body: some View {
        ZStack {
            if isLive { PulsingHalo(color: EVColors.cyan, size: 96) }
            rotating
                .rotationEffect(.degrees(angle))
                .animation(.linear(duration: 0.6), value: angle)
            badgeView.offset(y: 42)
        }
        .frame(width: 96, height: 96)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bilen, \(badge)")
    }

    private var rotating: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.04, green: 0.07, blue: 0.13).opacity(0.75))
                .overlay(Circle().strokeBorder(tint, lineWidth: 2))
                .frame(width: 52, height: 52)
            if hasHeading {
                Image(systemName: "arrowtriangle.up.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(tint)
                    .offset(y: -35)
            }
            TopDownCar()
        }
    }

    private var badgeView: some View {
        Text(badge)
            .font(.system(size: 11, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.black.opacity(0.88), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 1))
    }
}

/// Lille bil set oppefra med fronten opad.
private struct TopDownCar: View {
    private let glass = Color(red: 0.12, green: 0.16, blue: 0.23)

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color(white: 0.94))
                .frame(width: 25, height: 3)
                .offset(y: -6)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(white: 0.95))
                .frame(width: 19, height: 38)
            UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5)
                .fill(glass)
                .frame(width: 14, height: 7)
                .offset(y: -6)
            RoundedRectangle(cornerRadius: 2)
                .fill(glass.opacity(0.85))
                .frame(width: 12.5, height: 9)
                .offset(y: 3.5)
            RoundedRectangle(cornerRadius: 2)
                .fill(glass)
                .frame(width: 13, height: 4)
                .offset(y: 11.5)
            lights(Color(red: 0.49, green: 0.83, blue: 0.99)).offset(y: -17)
            lights(EVColors.danger).offset(y: 17.5)
        }
    }

    private func lights(_ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 4.5, height: 2)
            Capsule().fill(color).frame(width: 4.5, height: 2)
        }
    }
}

private struct PulsingHalo: View {
    let color: Color
    let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false

    var body: some View {
        Circle()
            .fill(color.opacity(0.5))
            .frame(width: size, height: size)
            .scaleEffect(isExpanded ? 1.2 : 0.45)
            .opacity(isExpanded ? 0 : 0.8)
            .animation(.easeOut(duration: 1.9).repeatForever(autoreverses: false), value: isExpanded)
            .onAppear { isExpanded = !reduceMotion }
    }
}

// MARK: - Knapper og filtre

private struct MapRoundButton: View {
    let symbol: String
    let label: String
    var fill: Color? = nil
    var ring: Color? = nil
    let action: () -> Void

    var body: some View {
        Button {
            Haptic.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(ring ?? .white)
                .frame(width: 46, height: 46)
                .background(fill ?? MapPalette.panel, in: Circle())
                .overlay(Circle().strokeBorder(ring ?? .white.opacity(0.12), lineWidth: ring == nil ? 1 : 2.5))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 23))
        .accessibilityLabel(label)
    }
}

/// Egen visning, så kun knappen tegnes igen, når følg slås til eller fra.
private struct FollowButton: View {
    let model: LiveMapModel
    let isDriving: Bool
    let action: () -> Void

    var body: some View {
        MapRoundButton(
            symbol: model.isFollowing ? "location.fill" : "location",
            label: model.isFollowing ? "Slip bilen" : "Centrér og følg bilen",
            ring: model.isFollowing ? (isDriving ? EVColors.emerald : EVColors.cyan) : nil,
            action: action
        )
    }
}

/// Fanerne øverst: samme mørke panel og valgte felt som filtrene under.
private struct MapModeBar: View {
    @Binding var mode: EVMapMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(EVMapMode.allCases) { option in
                button(option)
            }
        }
        .padding(4)
        .frame(maxWidth: 460)
        .background(MapPalette.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func button(_ option: EVMapMode) -> some View {
        let isSelected = mode == option
        return Button {
            Haptic.tap()
            withAnimation(.easeInOut(duration: 0.22)) { mode = option }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: option.symbol)
                Text(option.title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(isSelected ? .white : MapPalette.subtle)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(isSelected ? Color.white.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct MapFilterBar: View {
    @Binding var searchText: String
    @Binding var kind: EVStationKind
    @Binding var fastOnly: Bool
    let onSearch: () -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            searchField
            HStack(spacing: 8) {
                kindPicker
                fastButton
            }
        }
        .foregroundStyle(.white)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(MapPalette.subtle)
            TextField("Søg by eller operatør", text: $searchText)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit(onSearch)
            if !searchText.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(MapPalette.subtle)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ryd søgning")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(MapPalette.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var kindPicker: some View {
        HStack(spacing: 2) {
            ForEach(EVStationKind.allCases) { option in
                kindButton(option)
            }
        }
        .padding(4)
        .background(MapPalette.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func kindButton(_ option: EVStationKind) -> some View {
        let isSelected = kind == option
        let selectedFill = option == .supercharger ? MapPalette.tesla : Color.white.opacity(0.2)
        return Button {
            Haptic.tap()
            kind = option
        } label: {
            Text(option.title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(isSelected ? .white : MapPalette.subtle)
                .padding(.horizontal, 11)
                .frame(height: 36)
                .background(isSelected ? selectedFill : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fastButton: some View {
        Button {
            Haptic.tap()
            fastOnly.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                Text("≥100 kW").lineLimit(1)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(fastOnly ? .white : MapPalette.subtle)
            .padding(.horizontal, 11)
            .frame(height: 44)
            .background(
                fastOnly ? MapPalette.fast : MapPalette.panel,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Kun lynladere på mindst 100 kW")
        .accessibilityAddTraits(fastOnly ? .isSelected : [])
    }
}

// MARK: - Kort i bunden

private struct MapPanel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MapPalette.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.1), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
    }
}

private struct MapTripsCard: View {
    let days: [EVTripDay]
    let shownDay: EVTripDay?
    let selectedTripID: String?
    let isLoading: Bool
    let hasFailed: Bool
    let onDay: (Date) -> Void
    let onTrip: (String) -> Void

    private let rowHeight: CGFloat = 50

    var body: some View {
        Group {
            if let shownDay {
                VStack(alignment: .leading, spacing: 10) {
                    dayPicker(shownDay)
                    Text(summary(shownDay))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(MapPalette.subtle)
                    tripList(shownDay)
                }
            } else {
                HStack(spacing: 10) {
                    if isLoading { ProgressView().controlSize(.small) }
                    Text(emptyText)
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.84))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .modifier(MapPanel())
    }

    private var emptyText: String {
        if isLoading { return "Henter ture…" }
        return hasFailed ? "Turene kunne ikke hentes. Prøv igen om lidt." : "Der er ingen ture med position endnu."
    }

    private func summary(_ day: EVTripDay) -> String {
        "\(day.trips.count) \(day.trips.count == 1 ? "tur" : "ture") · \(EVFormat.oneDecimal(day.kilometers)) km"
    }

    private func dayPicker(_ shown: EVTripDay) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(days) { day in
                    let isSelected = day.id == shown.id
                    Button {
                        Haptic.tap()
                        onDay(day.id)
                    } label: {
                        Text(day.label())
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(isSelected ? .white : MapPalette.subtle)
                            .padding(.horizontal, 13)
                            .frame(height: 44)
                            .background(
                                Color.white.opacity(isSelected ? 0.22 : 0.07),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func tripList(_ day: EVTripDay) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(day.trips) { trip in
                    row(trip)
                }
            }
        }
        .frame(height: min(CGFloat(day.trips.count), 3) * rowHeight)
    }

    private func row(_ trip: EVTrip) -> some View {
        let start = EVJSON.parseDate(trip.startedAt)
        let end = EVJSON.parseDate(trip.endedAt)
        let isSelected = trip.id == selectedTripID
        return Button {
            Haptic.tap()
            onTrip(trip.id)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text([start, end].compactMap { $0.map(EVFormat.time) }.joined(separator: "–"))
                        .font(.subheadline.weight(.semibold))
                    Text(trip.hasRoute ? EVFormat.duration(from: start, to: end) : "Kun start og slut er gemt")
                        .font(.caption2)
                        .foregroundStyle(MapPalette.subtle)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(EVFormat.oneDecimal(trip.distanceKm)) km")
                        .font(.subheadline.weight(.bold))
                    if let from = trip.startSoc, let to = trip.endSoc {
                        Text("\(Int(from.rounded())) → \(Int(to.rounded())) %")
                            .font(.caption2)
                            .foregroundStyle(MapPalette.subtle)
                    }
                }
            }
            .monospacedDigit()
            .padding(.horizontal, 10)
            .frame(height: rowHeight)
            .background(isSelected ? EVColors.cyan.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct MapVehicleCard: View {
    let vehicle: EVVehicle

    private var isLive: Bool { TelemetryAge.isLive(vehicle) }
    private var hasPosition: Bool { LiveMapModel.position(of: vehicle) != nil }

    private var statusText: String {
        guard hasPosition, let telemetry = vehicle.telemetry else { return "Ingen GPS-position endnu" }
        if telemetry.isDriving {
            return "Kører · \(Int((telemetry.speedKmh ?? 0).rounded())) km/t"
        }
        if let place = telemetry.locationName, !place.isEmpty { return place }
        return telemetry.isHome == true ? "Hjemme" : "Parkeret"
    }

    private var updatedText: String? {
        guard hasPosition, !isLive, let date = EVJSON.parseDate(vehicle.telemetry?.updatedAt) else { return nil }
        return "Opdateret kl. \(EVFormat.time(date))"
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(vehicle.name)
                    .font(.headline)
                    .lineLimit(1)
                statusLine
                if let updatedText {
                    Text(updatedText)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(MapPalette.subtle)
                }
            }
            Spacer(minLength: 0)
            batteryColumn
            if let position = LiveMapModel.position(of: vehicle), vehicle.telemetry?.isDriving != true {
                Button {
                    Haptic.tap()
                    MapDirections.open(to: position, name: vehicle.name)
                } label: {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 46, height: 46)
                        .background(MapPalette.fast, in: Circle())
                }
                .buttonStyle(EVPressButtonStyle(cornerRadius: 23))
                .accessibilityLabel("Find vej til bilen")
            }
        }
        .modifier(MapPanel())
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            if isLive {
                Circle()
                    .fill(EVColors.emerald)
                    .frame(width: 8, height: 8)
                    .background(PulsingHalo(color: EVColors.emerald, size: 20))
            }
            Text(statusText)
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(Color(white: 0.84))
        }
    }

    private var batteryColumn: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 7) {
                BatteryGlyph(soc: vehicle.displaySoc)
                Text(vehicle.soc == nil ? "–" : "\(vehicle.displaySoc) %")
                    .font(.headline)
                    .monospacedDigit()
            }
            if let range = vehicle.rangeKm {
                Text(EVFormat.km(range))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Color(white: 0.84))
            }
        }
        .fixedSize()
    }
}

private struct BatteryGlyph: View {
    let soc: Int

    private var fraction: CGFloat { CGFloat(min(100, max(0, soc))) / 100 }

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(.white.opacity(0.4), lineWidth: 1)
            RoundedRectangle(cornerRadius: 2.5)
                .fill(soc <= 20 ? EVColors.danger : EVColors.emerald)
                .frame(width: 24 * fraction)
                .padding(2)
        }
        .frame(width: 28, height: 14)
        .accessibilityHidden(true)
    }
}

private struct MapStationCard: View {
    let station: EVMapStation
    let currency: String
    let onClose: () -> Void

    private var subtitle: String {
        var parts: [String] = []
        if let name = station.operatorName, !name.isEmpty { parts.append(name) }
        if let km = station.distanceKm { parts.append("\(EVFormat.oneDecimal(km)) km") }
        return parts.joined(separator: " · ")
    }

    private var priceText: String {
        if let price = station.price { return EVFormat.price(price, currency: currency) }
        return station.isSupercharger ? "Se Tesla-appen" : "Ukendt"
    }

    private var powerText: String {
        guard let kw = station.maxKw, kw > 0 else { return "Ukendt" }
        return "\(Int(kw.rounded())) kW"
    }

    /// Superchargernes antal udtag er ikke kendt i datakilden, så der vises ikke et gæt.
    private var outletText: String {
        guard !station.isSupercharger, let count = station.connectors, count > 0 else { return "Ukendt" }
        return "\(count) udtag"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            header
            HStack(alignment: .top, spacing: 10) {
                fact("Pris nu", priceText)
                fact("Effekt", powerText)
                fact("Udtag", outletText)
            }
            if !station.plugs.isEmpty {
                Text(station.plugs.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(MapPalette.subtle)
            }
            navigateButton
        }
        .modifier(MapPanel())
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 17, weight: .bold))
                .frame(width: 40, height: 40)
                .background(MapPalette.pin(station), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(station.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(MapPalette.subtle)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MapPalette.subtle)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Luk")
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(MapPalette.subtle)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var navigateButton: some View {
        Button {
            Haptic.tap()
            MapDirections.open(to: CLLocationCoordinate2D(latitude: station.lat, longitude: station.lon), name: station.name)
        } label: {
            Label("Navigér", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(MapPalette.fast, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(EVPressButtonStyle(cornerRadius: 16))
    }
}

private enum MapDirections {
    @MainActor static func open(to coordinate: CLLocationCoordinate2D, name: String) {
        let item: MKMapItem
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            item = MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: nil)
        } else {
            item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        }
        #else
        item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        #endif
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
