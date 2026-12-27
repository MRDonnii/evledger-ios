import SwiftUI

@main
struct EVLedgerApp: App {
    @State private var store = EVStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootContentView(store: store)
                .preferredColorScheme(store.preferredColorScheme)
                .onAppear {
                    store.lock.start()
                    store.start()
                }
                .onOpenURL { url in
                    store.handleDeepLink(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    store.lock.scenePhase(newPhase)
                    switch newPhase {
                    case .active:
                        store.consumePendingTab()
                        if store.isConfigured {
                            Task { await store.connectAndRefresh(full: false) }
                        }
                    case .background:
                        store.stopLiveStreams()
                        ChargeActivityController.shared.scheduleBackgroundRefresh()
                    default:
                        break
                    }
                }
        }
        .backgroundTask(.appRefresh(ChargeActivityController.refreshTaskID)) {
            await ChargeActivityController.shared.backgroundRefresh()
        }
    }
}

struct RootContentView: View {
    @Bindable var store: EVStore

    var body: some View {
        ZStack(alignment: .top) {
            if store.isConfigured {
                MainTabShell(store: store)
            } else {
                OnboardingView(store: store)
            }

            if let toast = store.toastMessage {
                HStack(spacing: 10) {
                    Image(systemName: store.toastIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(store.toastIsError ? EVColors.danger : EVColors.emerald)
                    Text(toast)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
                .padding(.top, 10)
                .padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(50)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.85), value: store.toastMessage)
    }
}

struct MainTabShell: View {
    @Bindable var store: EVStore

    var body: some View {
        TabView(selection: $store.selectedTab) {
            OverviewScreen(store: store)
                .tabItem {
                    Label(EVTab.overview.title, systemImage: EVTab.overview.symbol)
                }
                .tag(EVTab.overview)

            MapScreen(store: store)
                .tabItem {
                    Label(EVTab.map.title, systemImage: EVTab.map.symbol)
                }
                .tag(EVTab.map)

            LedgerScreen(store: store)
                .tabItem {
                    Label(EVTab.ledger.title, systemImage: EVTab.ledger.symbol)
                }
                .tag(EVTab.ledger)

            DevicesScreen(store: store)
                .tabItem {
                    Label(EVTab.devices.title, systemImage: EVTab.devices.symbol)
                }
                .tag(EVTab.devices)

            SettingsScreen(store: store)
                .tabItem {
                    Label(EVTab.settings.title, systemImage: EVTab.settings.symbol)
                }
                .tag(EVTab.settings)
        }
        .tint(EVColors.emerald)
    }
}
