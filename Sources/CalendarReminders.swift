import AppKit
import CryptoKit
import EventKit
import UserNotifications

enum ReminderSource: String, CaseIterable {
    case calendar, reminders

    var menuTitle: String { self == .calendar ? "DDL 提醒 · 日历" : "DDL 提醒 · 提醒事项" }
    var permissionTitle: String { self == .calendar ? "日历权限…" : "提醒事项权限…" }
    var appName: String { self == .calendar ? "日历" : "提醒事项" }
    var bundleIdentifier: String { self == .calendar ? "com.apple.iCal" : "com.apple.reminders" }

    fileprivate var settingsAnchor: String { self == .calendar ? "Privacy_Calendars" : "Privacy_Reminders" }
    fileprivate var entity: EKEntityType { self == .calendar ? .event : .reminder }
    fileprivate var isAuthorized: Bool { EKEventStore.authorizationStatus(for: entity) == .fullAccess }

    @MainActor func openApp() {
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return }
        workspace.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }
}

struct CalendarReminderWeek {
    struct Item: Equatable {
        let source: ReminderSource
        let identifier: String
        let occurrence: Date?
        let title: String
        let date: Date
        let isAllDay: Bool

        var id: String {
            let occurrenceKey = occurrence.map { String($0.timeIntervalSinceReferenceDate) } ?? ""
            let key = Data(SHA256.hash(data: Data("\(identifier)\n\(occurrenceKey)".utf8))).base64EncodedString()
            return source == .calendar ? key : "reminder-\(key)"
        }
    }

    let interval: DateInterval
    let today: DateInterval
    let key: String
    let timeZone: TimeZone
    private let morning: Date

    init?(at now: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let today = calendar.dateInterval(of: .day, for: now),
              let end = calendar.date(byAdding: .day, value: 8, to: today.start),
              let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: today.start) else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: today.start)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        self.today = today
        // Include today and the following seven calendar dates.
        self.interval = DateInterval(start: today.start, end: end)
        self.timeZone = timeZone
        self.morning = morning
        key = String(format: "%04d-%02d-%02d", year, month, day)
    }

    func itemsInWindow(_ items: [Item]) -> [Item] {
        var seen = Set<String>()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return items.filter { item in
            item.date >= interval.start && item.date < interval.end && seen.insert(item.id).inserted
        }.sorted { lhs, rhs in
            if lhs.date != rhs.date && !calendar.isDate(lhs.date, inSameDayAs: rhs.date) { return lhs.date < rhs.date }
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    func isDue(_ item: Item, at now: Date) -> Bool {
        // Listing upcoming items must not send their alerts before their own date.
        guard item.date >= today.start, item.date < today.end else { return false }
        if item.isAllDay { return now >= morning }
        return now >= (item.source == .calendar ? min(item.date, morning) : item.date)
    }

    func reminder(identifier: String, title: String?, due: DateComponents?, isCompleted: Bool) -> Item? {
        guard !isCompleted, var due, due.year != nil, due.month != nil, due.day != nil else { return nil }
        let isAllDay = due.hour == nil && due.minute == nil && due.second == nil
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = isAllDay ? timeZone : (due.timeZone ?? timeZone)
        due.timeZone = calendar.timeZone
        guard let date = calendar.date(from: due), date >= interval.start, date < interval.end else { return nil }
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Item(source: .reminders, identifier: identifier, occurrence: nil,
                    title: title.isEmpty ? "未命名提醒事项" : title, date: date, isAllDay: isAllDay)
    }
}

private actor CalendarReader {
    private let store = EKEventStore()

    func requestAccess(to source: ReminderSource) async -> Bool {
        switch source {
        case .calendar: return (try? await store.requestFullAccessToEvents()) == true
        case .reminders: return (try? await store.requestFullAccessToReminders()) == true
        }
    }

    func events(on day: CalendarReminderWeek) -> [CalendarReminderWeek.Item] {
        guard ReminderSource.calendar.isAuthorized else { return [] }
        let predicate = store.predicateForEvents(withStart: day.interval.start, end: day.interval.end, calendars: nil)
        return store.events(matching: predicate).compactMap { event in
            guard event.status != .canceled, let identifier = event.eventIdentifier, let start = event.startDate else { return nil }
            let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return CalendarReminderWeek.Item(
                source: .calendar, identifier: identifier, occurrence: event.occurrenceDate,
                title: title.isEmpty ? "未命名日程" : title, date: start, isAllDay: event.isAllDay
            )
        }
    }

    func reminders(on day: CalendarReminderWeek) async -> [CalendarReminderWeek.Item] {
        guard ReminderSource.reminders.isAuthorized else { return [] }
        // EventKit may anchor all-day dates in a different time zone. The day filters them again locally.
        let datePadding: TimeInterval = 48 * 60 * 60
        let predicate = store.predicateForIncompleteReminders(
            withDueDateStarting: day.interval.start.addingTimeInterval(-datePadding),
            ending: day.interval.end.addingTimeInterval(datePadding), calendars: nil
        )
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                let items = (reminders ?? []).compactMap { reminder in
                    day.reminder(identifier: reminder.calendarItemIdentifier, title: reminder.title,
                                 due: reminder.dueDateComponents, isCompleted: reminder.isCompleted)
                }
                continuation.resume(returning: items)
            }
        }
    }
}

final class CalendarReminders: NSObject, UNUserNotificationCenterDelegate {
    private static let deliveredKey = "CalendarRemindersDelivered"
    private let defaults = UserDefaults.standard
    private let notifications = UNUserNotificationCenter.current()
    private lazy var reader = CalendarReader()
    private var timer: Timer?
    private var isRefreshing = false
    private var needsRefresh = false
    private var isRequestingPermission = false

    var onPermissionChange: (([ReminderSource], Bool) -> Void)?
    var onUpcomingItemsChange: (([CalendarReminderWeek.Item]) -> Void)?

    private func enabledKey(for source: ReminderSource) -> String {
        source == .calendar ? "CalendarRemindersEnabled" : "TaskRemindersEnabled"
    }

    func isEnabled(_ source: ReminderSource) -> Bool {
        defaults.bool(forKey: enabledKey(for: source))
    }

    func start() {
        notifications.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(systemDidChange(_:)), name: .EKEventStoreChanged, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(systemDidChange(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        let minute: TimeInterval = 60
        let nextMinute = (floor(Date().timeIntervalSinceReferenceDate / minute) + 1) * minute
        let timer = Timer(fire: Date(timeIntervalSinceReferenceDate: nextMinute), interval: minute, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        timer.tolerance = 2
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func setEnabled(_ enabled: Bool, for source: ReminderSource) {
        defaults.set(enabled, forKey: enabledKey(for: source))
        refresh()
        if enabled { requestPermissions(for: source) }
    }

    func requestPermissions(for source: ReminderSource? = nil) {
        guard !isRequestingPermission else { return }
        isRequestingPermission = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.isRequestingPermission = false
                self.refresh()
            }
            if let source {
                guard self.isEnabled(source) else { return }
                switch EKEventStore.authorizationStatus(for: source.entity) {
                case .fullAccess: break
                case .notDetermined, .writeOnly:
                    guard await self.reader.requestAccess(to: source) else { return }
                default:
                    self.openSettings("com.apple.settings.PrivacySecurity.extension?\(source.settingsAnchor)")
                    return
                }
            }
            guard !self.readableSources.isEmpty else { return }
            let settings = await self.notifications.notificationSettings()
            guard !self.readableSources.isEmpty else { return }
            if settings.authorizationStatus == .notDetermined {
                _ = try? await self.notifications.requestAuthorization(options: [.alert, .sound])
            } else if !self.canShowAlerts(settings) {
                self.openSettings("com.apple.Notifications-Settings.extension")
            }
        }
    }

    @objc private func systemDidChange(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    private var readableSources: [ReminderSource] {
        ReminderSource.allCases.filter { isEnabled($0) && $0.isAuthorized }
    }

    func refresh() {
        guard timer != nil else { return }
        if isRefreshing {
            needsRefresh = true
            return
        }
        isRefreshing = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            repeat {
                self.needsRefresh = false
                await self.refreshUpcoming()
            } while self.needsRefresh && self.timer != nil
            self.isRefreshing = false
        }
    }

    @MainActor private func refreshUpcoming() async {
        let sources = readableSources
        let missing = ReminderSource.allCases.filter { isEnabled($0) && !$0.isAuthorized }
        guard !sources.isEmpty else {
            onPermissionChange?(missing, false)
            onUpcomingItemsChange?([])
            return
        }
        let now = Date()
        guard let day = CalendarReminderWeek(at: now) else { return }
        var items: [CalendarReminderWeek.Item] = []
        if sources.contains(.calendar) { items = await reader.events(on: day) }
        if sources.contains(.reminders) { items += await reader.reminders(on: day) }
        let refreshedAt = Date()
        guard timer != nil, !needsRefresh, TimeZone.current == day.timeZone,
              refreshedAt < day.today.end, refreshedAt >= now else { return }
        let readable = readableSources
        let upcoming = day.itemsInWindow(items.filter { readable.contains($0.source) })
        let due = upcoming.filter { day.isDue($0, at: refreshedAt) }
        onUpcomingItemsChange?(upcoming)

        let settings = await notifications.notificationSettings()
        guard timer != nil, !needsRefresh else { return }
        let canNotify = canShowAlerts(settings)
        onPermissionChange?(missing, !readableSources.isEmpty && !canNotify)
        guard canNotify else { return }
        for source in sources {
            let current = Date()
            guard timer != nil, !needsRefresh, TimeZone.current == day.timeZone,
                  current >= now, current < day.today.end else { return }
            if isEnabled(source), source.isAuthorized {
                await deliverDueItems(due.filter { $0.source == source }, from: source, on: day)
            }
        }
    }

    @MainActor private func deliverDueItems(_ due: [CalendarReminderWeek.Item], from source: ReminderSource, on day: CalendarReminderWeek) async {
        var history = defaults.dictionary(forKey: Self.deliveredKey) as? [String: [String]] ?? [:]
        let delivered = Set(history[day.key] ?? [])
        let items = due.filter { !delivered.contains($0.id) }
        guard let first = items.first else { return }

        let content = UNMutableNotificationContent()
        let title = "DDL 提醒 · \(source.appName)"
        content.title = items.count == 1 ? title : "\(title) · \(items.count) 项"
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.timeZone = day.timeZone
        var lines = items.prefix(3).map { "\($0.isAllDay ? "全天" : formatter.string(from: $0.date))  \($0.title)" }
        if items.count > lines.count { lines.append("还有 \(items.count - lines.count) 项，点按打开「\(source.appName)」") }
        content.body = lines.joined(separator: "\n")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "\(source.rawValue)-\(day.key)-\(first.id)", content: content, trigger: nil)
        do {
            try await notifications.add(request)
            history[day.key] = delivered.union(items.map(\.id)).sorted()
            let recentDays = Set(history.keys.sorted().suffix(7))
            defaults.set(history.filter { recentDays.contains($0.key) }, forKey: Self.deliveredKey)
        } catch {
            // Keep these items eligible for the next refresh if delivery failed.
        }
    }

    private func canShowAlerts(_ settings: UNNotificationSettings) -> Bool {
        settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
    }

    private func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let prefix = response.notification.request.identifier.split(separator: "-").first,
              let source = ReminderSource(rawValue: String(prefix)) else { return }
        await source.openApp()
    }
}
