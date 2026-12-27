import SwiftUI
import MapKit

/// Ægte Apple MapKit-kort med bilens live GPS-position, aktiv kørerute og offentlige ladestandere.
struct MapScreen: View {
    let store: EVStore

    @State private var camera: MapCameraPosition = .automatic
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
                                .background(EVColors.emerald, in: Capsule())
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
                                let isFast = (st.maxKw ?? 0) >= 100
                                HStack(spacing: 3) {
                                    Image(systemName: "ev.charger.fill")
                                        .font(.system(size: 11, weight: .bold))
                                    if let kw = st.maxKw, kw > 0 {
                                        Text("\(Int(kw.rounded()))")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .foregroundStyle(.white)
                                .background(isFast ? EVColors.cyan : EVColors.amber, in: Capsule())
                                .shadow(radius: 3)
                            }
                        }
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                    MapUserLocationButton()
                }
                .ignoresSafeArea(edges: .top)

                VStack(spacing: 10) {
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
                centerOnVehicle()
                Task { await loadNearbyChargers() }
            }
        }
    }

    private var bottomControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Søg ladestander eller by...", text: $searchText)
                        .submitLabel(.search)
                        .onSubmit { Task { await loadNearbyChargers() } }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))

                Button {
                    fastOnly.toggle()
                    Task { await loadNearbyChargers() }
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
                    Task { await loadNearbyChargers() }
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
    }

    private func stationCard(_ st: EVMapStation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(st.name)
                        .font(.headline)
                    if let op = st.operatorName, !op.isEmpty {
                        Text(op)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(EVColors.cyan)
                    }
                    if let addr = st.address, !addr.isEmpty {
                        Text(addr)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { selectedStation = nil } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                if let kw = st.maxKw {
                    Label("Op til \(Int(kw.rounded())) kW", systemImage: "bolt.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(EVColors.emerald)
                }
                if let cnt = st.connectors {
                    Label("\(cnt) udtag", systemImage: "ev.plug.dc.ccs2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    let item: MKMapItem
                    #if compiler(>=6.2) // MKMapItem(location:address:) findes først i Xcode 26-SDK'et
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
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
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
        camera = .region(MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: 0.14, longitudeDelta: 0.14)))
    }

    private func loadNearbyChargers() async {
        isLoadingChargers = true
        defer { isLoadingChargers = false }
        let c = vehicleCoord ?? CLLocationCoordinate2D(latitude: 56.15, longitude: 10.20)
        await store.refreshMapChargers(lat: c.latitude, lon: c.longitude, radiusKm: 30, fastOnly: fastOnly, query: searchText)
    }
}
