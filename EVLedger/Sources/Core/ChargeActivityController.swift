import ActivityKit
import AppIntents
import BackgroundTasks
import Foundation

/// Starter, opdaterer og lukker ladningen på låseskærmen og i Dynamic Island.
///
/// Uden push (gratis Apple-konto) må appen kun starte visningen, mens den er åben, eller fra en genvej.
/// En senere start bestilles hos iOS på forhånd, og i baggrunden kan en visning kun opdateres og lukkes.
@MainActor
final class ChargeActivityController {
    static let shared = ChargeActivityController()
    nonisolated static let refreshTaskID = "dk.evledger.app.refresh"

    private typealias ChargeActivity = Activity<EVChargeAttributes>
    private static let shownKey = "ev.chargeActivityShown"

    private var chain: Task<Void, Never>?
    private var lastItem: EVChargePresence.Item?

    /// `state` skal være hentet fra serveren lige nu, aldrig fra lageret på telefonen.
    /// - canStart: appen er åben, eller kaldet kommer fra en genvej
    /// - force: brugeren har selv bedt om visningen, så den må komme igen, selv om den er fjernet
    func sync(_ state: EVState, canStart: Bool, force: Bool = false) async {
        let previous = chain
        let task = Task {
            await previous?.value
            await self.apply(state, canStart: canStart, force: force)
        }
        chain = task
        await task.value
    }

    func endAll() async {
        let previous = chain
        let task = Task {
            await previous?.value
            for activity in ChargeActivity.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            self.lastItem = nil
            Self.shown = nil
        }
        chain = task
        await task.value
    }

    private func apply(_ state: EVState, canStart: Bool, force: Bool) async {
        guard EVSharedSettings.isConfigured, EVSharedSettings.liveActivityEnabled, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let now = Date()
        let item = EVChargePresence.current(in: state, now: now)
        lastItem = item

        var live = ChargeActivity.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        for activity in live where activity.attributes.vehicleID != item?.vehicleID {
            await finish(activity, state: state, now: now)
        }
        live.removeAll { $0.attributes.vehicleID != item?.vehicleID }
        // Nyeste først: den lever længst
        live.sort { $0.attributes.startedAt > $1.attributes.startedAt }

        let planned = EVChargePresence.nextPlanned(in: state, now: now)
        guard let item else {
            await cancelScheduled(except: nil)
            Self.shown = nil
            return
        }

        let content = ActivityContent(
            state: item.story,
            staleDate: EVChargePresence.staleDate(item.story, now: now),
            relevanceScore: item.story.phase == .charging ? 100 : 60
        )
        if let current = live.first, canStart, now.timeIntervalSince(current.attributes.startedAt) > EVChargePresence.renewAfter,
           await start(item, content: content, now: now) {
            for old in live { await old.end(nil, dismissalPolicy: .immediate) }
        } else if let current = live.first {
            await clearExpired()
            for extra in live.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            // Går den fra planlagt til i gang, folder Dynamic Island sig ud
            let started = current.content.state.phase == .planned && item.story.phase == .charging
            if started || Self.differs(current.content.state, item.story) {
                await current.update(content, alertConfiguration: started ? Self.alert(item) : nil)
            }
            Self.shown = .init(vehicleID: item.vehicleID, phase: item.story.phase, at: current.attributes.startedAt)
        } else if canStart, force || EVChargePresence.mayShow(item, last: Self.shown, now: now) {
            _ = await start(item, content: content, now: now)
        }
        // Fjernet af brugeren midt i ladningen: så skal næste ladeblok heller ikke poppe op
        let dismissed = !force && Self.shown?.phase == .charging && Self.shown?.vehicleID == planned?.vehicleID
            && visible(planned?.vehicleID) == nil
            && !(planned.map { EVChargePresence.mayShow($0, last: Self.shown, now: now) } ?? true)
        await schedule(dismissed ? nil : planned, canStart: canStart, now: now)
    }

    private func visible(_ vehicleID: String?) -> ChargeActivity? {
        ChargeActivity.activities
            .filter { $0.attributes.vehicleID == vehicleID && ($0.activityState == .active || $0.activityState == .stale) }
            .max { $0.attributes.startedAt < $1.attributes.startedAt }
    }

    /// En udløbet visning kan blive liggende på låseskærmen i timevis: ryd den, så der kun er én
    private func clearExpired() async {
        for old in ChargeActivity.activities where old.activityState == .ended {
            await old.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func start(_ item: EVChargePresence.Item, content: ActivityContent<EVChargeStory>, now: Date) async -> Bool {
        await clearExpired()
        let attributes = EVChargeAttributes(vehicleID: item.vehicleID, vehicleName: item.vehicleName, startedAt: now)
        // iOS kan sige nej (for mange visninger på én gang). Så prøves der igen ved næste opdatering.
        guard (try? ChargeActivity.request(attributes: attributes, content: content, pushType: nil)) != nil else { return false }
        Self.shown = .init(vehicleID: item.vehicleID, phase: item.story.phase, at: now)
        return true
    }

    /// Bilen lader eller venter ikke mere: vis resultatet eller fejlen en time, ellers luk.
    private func finish(_ activity: ChargeActivity, state: EVState, now: Date) async {
        guard let v = state.vehicles[activity.attributes.vehicleID] else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        let story = EVChargeStory(vehicle: v, charger: state.charger(for: v), currency: state.currency, now: now)
        guard story.phase == .finished || story.phase == .fault else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        await activity.end(ActivityContent(state: story, staleDate: nil), dismissalPolicy: .after(now.addingTimeInterval(3600)))
    }

    // MARK: - Bestilt visning: iOS viser den selv ved ladestart

    private func schedule(_ item: EVChargePresence.Item?, canStart: Bool, now: Date) async {
        #if compiler(>=6.2)
        guard #available(iOS 26.0, *) else { return }
        guard let item else {
            await cancelScheduled(except: nil)
            return
        }
        let start = item.story.start ?? .distantPast
        let pending = ChargeActivity.activities.filter { $0.activityState == .pending }
        let match = pending.first {
            $0.attributes.vehicleID == item.vehicleID && abs(($0.content.state.start ?? .distantPast).timeIntervalSince(start)) < (canStart ? 60 : 1800)
        }
        // I baggrunden kan der ikke bestilles en ny. Behold den gamle, så længe tiden nogenlunde passer.
        guard canStart else {
            await cancelScheduled(except: match?.id)
            return
        }
        let visibleSince = visible(item.vehicleID)?.attributes.startedAt
        let needed = EVChargePresence.needsScheduledStart(item.story, visibleSince: visibleSince, now: now)
        let keep = needed && match?.content.state.design == item.story.design ? match : nil
        await cancelScheduled(except: keep?.id)
        guard needed, keep == nil else { return }
        var story = item.story
        story.updatedAt = now
        _ = try? ChargeActivity.request(
            attributes: EVChargeAttributes(vehicleID: item.vehicleID, vehicleName: item.vehicleName, startedAt: start),
            // Forældet med det samme ved start: visningen siger "skulle lade nu", til serveren er spurgt
            content: ActivityContent(state: story, staleDate: start, relevanceScore: 100),
            pushType: nil,
            style: .standard,
            alertConfiguration: AlertConfiguration(
                title: "Planlagt ladestart",
                body: "\(item.vehicleName) skal efter planen begynde at lade nu.",
                sound: .default
            ),
            start: start
        )
        #endif
    }

    private func cancelScheduled(except id: String?) async {
        #if compiler(>=6.2)
        guard #available(iOS 26.0, *) else { return }
        for activity in ChargeActivity.activities where activity.activityState == .pending && activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        #endif
    }

    // MARK: - Baggrund

    func scheduleBackgroundRefresh() {
        guard EVSharedSettings.liveActivityEnabled, let lastItem else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = EVChargePresence.nextBackgroundRefresh(lastItem.story, now: Date())
        try? BGTaskScheduler.shared.submit(request)
    }

    func backgroundRefresh() async {
        // Bed om næste gang først, så kæden ikke knækker, hvis serveren ikke svarer
        if lastItem == nil, let story = ChargeActivity.activities.first(where: { $0.activityState != .ended && $0.activityState != .dismissed }) {
            lastItem = .init(vehicleID: story.attributes.vehicleID, vehicleName: story.attributes.vehicleName, story: story.content.state)
        }
        scheduleBackgroundRefresh()
        guard let state = await Self.fetchState() else { return }
        await sync(state, canStart: false)
    }

    /// Kun friske tal: `fetchFresh` giver de gemte, når serveren ikke kan nås.
    static func fetchState() async -> EVState? {
        let asked = Date()
        guard let snapshot = await EVWidgetStore.fetchFresh(timeout: 8), snapshot.fetchedAt >= asked else { return nil }
        return snapshot.state
    }

    // MARK: - Hjælpere

    private static func alert(_ item: EVChargePresence.Item) -> AlertConfiguration {
        AlertConfiguration(
            title: "\(item.vehicleName) lader",
            body: "Tryk for at se ladningen i EV Ledger.",
            sound: .default
        )
    }

    private static func differs(_ old: EVChargeStory, _ new: EVChargeStory) -> Bool {
        var a = old
        a.updatedAt = new.updatedAt
        return a != new || new.updatedAt.timeIntervalSince(old.updatedAt) > 5 * 60
    }

    private static var shown: EVChargePresence.Shown? {
        get { EVShared.defaults.data(forKey: shownKey).flatMap { try? JSONDecoder().decode(EVChargePresence.Shown.self, from: $0) } }
        set { EVShared.defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: shownKey) }
    }
}

// MARK: - Genvej: vis ladningen uden at åbne appen

/// Kan bruges i en automatisering i Genveje, f.eks. hver aften kl. 21 eller når et NFC-mærke ved laderen scannes.
struct ShowChargeActivityIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Vis bilens ladning"
    static let description = IntentDescription("Viser ladningen på låseskærmen og i Dynamic Island, hvis bilen lader eller er sat til at lade.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard EVSharedSettings.isConfigured, let state = await ChargeActivityController.fetchState() else {
            throw EVIntentError.noServer
        }
        guard EVSharedSettings.liveActivityEnabled, ActivityAuthorizationInfo().areActivitiesEnabled else {
            return .result(dialog: "Visningen er slået fra i EV Ledger eller i telefonens indstillinger.")
        }
        guard let item = EVChargePresence.current(in: state, now: Date()) else {
            await ChargeActivityController.shared.sync(state, canStart: true)
            return .result(dialog: "Bilen lader ikke og er ikke sat til at lade.")
        }
        await ChargeActivityController.shared.sync(state, canStart: true, force: true)
        ChargeActivityController.shared.scheduleBackgroundRefresh()
        return .result(dialog: "\(item.story.sentence(name: item.vehicleName)).")
    }
}

struct EVLedgerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShowChargeActivityIntent(),
            phrases: ["Vis ladning i \(.applicationName)"],
            shortTitle: "Vis ladning",
            systemImageName: "bolt.car.fill"
        )
    }
}
