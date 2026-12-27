import SwiftUI
import MapKit

/// Ægte Apple MapKit-ladekort med bilens live GPS-position, aktiv kørerute og alle danske AFIR-ladestandere + Tesla Superchargers med live kr/kWh-priser.
struct MapScreen: View {
    let store: EVStore

    @State private var camera: MapCameraPosition = .automatic
    @State private var visibleCenter: CLLocationCoordinate2D?
    @State private var visibleSpanLat: Double = 0.16
    @State private var lastFetchedCenter: CLLocationCoordinate2D?
    @State private var mapMovedNeedsFetch = false
    @State private var fastOnly = false
    @State private var searchText = ""
    @State private var selectedStation: EVMapStation?
    @State private var isLoadingChargers = false

    private var vehicleCoord: CLLocationCoordinate2D? {
        guard let lat = store.activeVehicle?.telemetry?.latitude,
              let lon = store.activeVehicle?.telemetry?.longitude,
              abs(lat) > 0.1 || abs(lon) > 0.1 else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private var activeRouteCoords: [CLLocationCoordinate2D] {
        (store.activeVehicle?.activeTripRoute ?? []).compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return CLLocationCoordinate2D(latitude: pair[0], longitude: pair[1])
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $camera) {
                    if let coord = vehicleCoord, let v = store.activeVehicle {
                        Annotation(v.name, coordinate: coord) {
                            VStack(spacing: 2) {
                                HStack(spacing: 4) {
                                    Image(systemName: v.telemetry?.isDriving == true ? "car.side.fill" : "bolt.car.fill")
                                        .font(.caption.weight(.bold))
                                    Text("\(v.displaySoc)%")
                                        .font(.caption.weight(.bold))
                                        .monospacedDigit()
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .foregroundStyle(.white)
                                .background(Color.black.opacity(0.88), in: Capsule())
                                .overlay(Capsule().strokeBorder(EVColors.emerald, lineWidth: 1.6))
                                .shadow(radius: 6)

                                Image(systemName: "arrowtriangle.down.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(EVColors.emerald)
                                    .offset(y: -3)
                            }
                        }
                    }

                    if activeRouteCoords.count >= 2 {
                        MapPolyline(coordinates: activeRouteCoords)
                            .stroke(EVColors.cyan, lineWidth: 4)
                    }

                    ForEach(store.mapStations) { st in
                        Annotation(st.name, coordinate: CLLocationCoordinate2D(latitude: st.lat, longitude: st.lon)) {
                            Button {
                                selectedStation = st
                            } label: {
                                stationPin(st)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .onMapCameraChange(frequency: .onEnd) { context in
                    let newCenter = context.region.center
                    visibleCenter = newCenter
                    visibleSpanLat = context.region.span.latitudeDelta
                    if let prev = lastFetchedCenter {
                        let distKm = hypot((newCenter.latitude - prev.latitude) * 111.0,
                                           (newCenter.longitude - prev.longitude) * 62.0)
                        if distKm > 3.5 {
                            mapMovedNeedsFetch = true
                        }
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                    MapUserLocationButton()
                }
                .ignoresSafeArea(edges: .top)

                // Top-overlay: antal ladestandere + "Søg i dette område" når kortet flyttes
                VStack {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            if isLoadingChargers {
                                ProgressView()
                                    .scaleEffect(0.75)
                            } else {
                                Image(systemName: "bolt.circle.fill")
                                    .foregroundStyle(EVColors.emerald)
                            }
                            Text("\(store.mapStations.count) ladestandere")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(radius: 4)

                        if mapMovedNeedsFetch {
                            Button {
                                Task { await loadChargersAtVisibleRegion() }
                            } label: {
                                Label("Søg her", systemImage: "arrow.clockwise")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .foregroundStyle(.white)
                                    .background(EVColors.emerald, in: Capsule())
                                    .shadow(radius: 4)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    Spacer()
                }

                VStack(spacing: 10) {
                    if let err = store.mapError, store.mapStations.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(EVColors.amber)
                            Text(err)
                                .font(.caption)
                                .lineLimit(2)
                            Spacer()
                            Button("Prøv igen") {
                                Task { await loadChargersAtVisibleRegion() }
                            }
                            .font(.caption.weight(.bold))
                        }
                        .padding(12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }

                    if let st = selectedStation {
                        stationCard(st)
                    }
                    bottomControls
                }
                .padding(14)
            }
            .navigationTitle("Kort & Ladere")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if visibleCenter == nil {
                    centerOnVehicle()
                }
                Task { await loadChargersAtVisibleRegion() }
            }
        }
    }

    private func stationPin(_ st: EVMapStation) -> some View {
        let isSC = st.kind == "supercharger" || st.operatorName?.lowercased() == "tesla"
        let isUltraFast = (st.maxKw ?? 0) >= 100 || st.fast
        let isSelected = selectedStation?.id == st.id
        let pinColor: Color = isSC ? EVColors.danger : (isUltraFast ? EVColors.cyan : EVColors.emerald)

        return HStack(spacing: 3.5) {
            Image(systemName: isSC ? "bolt.fill" : "ev.charger.fill")
                .font(.system(size: 10.5, weight: .bold))
            if let kw = st.maxKw, kw > 0 {
                Text("\(Int(kw.rounded()))")
                    .font(.system(size: 10.5, weight: .bold))
                    .monospacedDigit()
            }
            if let pr = st.price {
                Text(String(format: "%.2f", pr).replacingOccurrences(of: ".", with: ","))
                    .font(.system(size: 9.5, weight: .semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .foregroundStyle(.white)
        .background(pinColor, in: Capsule())
        .overlay(
            Capsule().strokeBorder(Color.white.opacity(isSelected ? 1.0 : 0.8), lineWidth: isSelected ? 2.2 : 1)
        )
        .scaleEffect(isSelected ? 1.18 : 1.0)
        .shadow(radius: isSelected ? 6 : 3)
    }

    private var bottomControls: some View {
        HStack(spacing: 8) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Søg by, operatør eller lader…", text: $searchText)
                    .submitLabel(.search)
                    .onSubmit { Task { await runSearch() } }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        Task { await loadChargersAtVisibleRegion() }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))

            Button {
                fastOnly.toggle()
                Task { await loadChargersAtVisibleRegion() }
            } label: {
                Label("Lyn", systemImage: "bolt.fill")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .foregroundStyle(fastOnly ? .white : .primary)
                    .background(fastOnly ? AnyShapeStyle(EVColors.cyan) : AnyShapeStyle(.ultraThinMaterial), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)

            Button {
                centerOnVehicle()
                Task { await loadChargersAtVisibleRegion() }
            } label: {
                Group {
                    if isLoadingChargers {
                        ProgressView()
                    } else {
                        Image(systemName: "location.fill")
                    }
                }
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
    }

    private func stationCard(_ st: EVMapStation) -> some View {
        let currency = store.state?.currency ?? "DKK"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(st.name)
                        .font(.headline)
                    HStack(spacing: 6) {
                        if let op = st.operatorName, !op.isEmpty {
                            Text(op)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(st.kind == "supercharger" ? EVColors.danger : EVColors.cyan)
                        }
                        if let dist = st.distanceKm {
                            Text("· \(EVFormat.oneDecimal(dist)) km")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Button { selectedStation = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                if let kw = st.maxKw, kw > 0 {
                    Label("Op til \(Int(kw.rounded())) kW", systemImage: "bolt.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EVColors.cyan)
                }
                if let pr = st.price {
                    Label(EVFormat.price(pr, currency: currency), systemImage: "tag.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(EVColors.emerald)
                }
                if let cnt = st.connectors, cnt > 0 {
                    Label("\(cnt) udtag", systemImage: "ev.plug.dc.ccs2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                if !st.plugs.isEmpty {
                    Text(st.plugs.joined(separator: " · "))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    let item: MKMapItem
                    #if compiler(>=6.2)
                    if #available(iOS 26.0, *) {
                        item = MKMapItem(location: CLLocation(latitude: st.lat, longitude: st.lon), address: nil)
                    } else {
                        let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: st.lat, longitude: st.lon))
                        item = MKMapItem(placemark: placemark)
                    }
                    #else
                    let placemark = MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: st.lat, longitude: st.lon))
                    item = MKMapItem(placemark: placemark)
                    #endif
                    item.name = st.name
                    item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
                } label: {
                    Label("Navigér", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .foregroundStyle(.white)
                        .background(EVColors.emerald, in: Capsule())
                }
            }
        }
        .padding(14)
        .evCard(cornerRadius: 18, accent: EVColors.cyan)
    }

    private func centerOnVehicle() {
        let center = vehicleCoord ?? CLLocationCoordinate2D(latitude: 56.15, longitude: 10.20)
        visibleCenter = center
        visibleSpanLat = 0.16
        camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.16, longitudeDelta: 0.16)))
    }

    private func currentRadiusKm() -> Int {
        let est = Int((visibleSpanLat * 111.0 * 0.75).rounded())
        return min(150, max(15, est))
    }

    private func loadChargersAtVisibleRegion() async {
        isLoadingChargers = true
        defer { isLoadingChargers = false }
        let c = visibleCenter ?? vehicleCoord ?? CLLocationCoordinate2D(latitude: 56.15, longitude: 10.20)
        let rad = currentRadiusKm()
        if let res = await store.refreshMapChargers(lat: c.latitude, lon: c.longitude, radiusKm: rad, fastOnly: fastOnly, query: searchText) {
            lastFetchedCenter = c
            mapMovedNeedsFetch = false
            if let rLat = res.centerLat, let rLon = res.centerLon, res.resolvedPlace != nil,
               abs(rLat - c.latitude) > 0.01 || abs(rLon - c.longitude) > 0.01 {
                let target = CLLocationCoordinate2D(latitude: rLat, longitude: rLon)
                visibleCenter = target
                lastFetchedCenter = target
                camera = .region(MKCoordinateRegion(center: target, span: MKCoordinateSpan(latitudeDelta: 0.14, longitudeDelta: 0.14)))
            }
        }
    }

    private func runSearch() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            await loadChargersAtVisibleRegion()
            return
        }
        await loadChargersAtVisibleRegion()
    }
}
