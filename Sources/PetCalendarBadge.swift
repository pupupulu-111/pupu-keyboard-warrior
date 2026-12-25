import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class PetCalendarBadge: NSObject {
    private static let buttonSize: CGFloat = 42
    private let panel: NSPanel
    private let button: ReminderButton
    private let icon = CALayer()
    private let popover = NSPopover()
    private var items: [CalendarReminderWeek.Item] = []
    private var mouseMonitor: Any?
    private var pressBeganOnBadge = false

    init?(artworkURL: URL?) {
        guard let artworkURL, let image = NSImage(contentsOf: artworkURL) else { return nil }

        let frame = CGRect(x: 0, y: 0, width: Self.buttonSize, height: Self.buttonSize)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        button = ReminderButton(frame: frame)
        super.init()

        button.title = ""
        button.isBordered = false
        button.toolTip = "查看 DDL 提醒"
        button.setAccessibilityLabel("查看 DDL 提醒")
        button.target = self
        button.action = #selector(showRecords)
        button.wantsLayer = true
        button.layer?.backgroundColor = NSColor.systemPink.withAlphaComponent(0.06).cgColor
        button.layer?.cornerRadius = Self.buttonSize / 2
        icon.frame = frame.insetBy(dx: 4, dy: 4)
        icon.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        icon.contentsGravity = .resizeAspect
        icon.contentsScale = 2
        button.layer?.addSublayer(icon)

        panel.title = "DDL 提醒"
        panel.isOpaque = false
        panel.hasShadow = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = button
        popover.behavior = .transient
    }

    func update(items: [CalendarReminderWeek.Item], beside pet: NSWindow) {
        if self.items != items {
            self.items = items
            if popover.isShown, !items.isEmpty { updateRecords() }
        }
        synchronize(beside: pet)
    }

    func synchronize(beside pet: NSWindow) {
        guard pet.isVisible, !items.isEmpty else {
            hide()
            return
        }
        if panel.parent !== pet {
            let frame = pet.frame
            panel.setFrameOrigin(CGPoint(x: frame.maxX - 81, y: frame.maxY - 45))
            pet.addChildWindow(panel, ordered: .above)
            panel.orderFrontRegardless()
            monitorBadgeClicks()
        }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            icon.removeAnimation(forKey: "rotation")
        } else if icon.animation(forKey: "rotation") == nil {
            let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
            rotation.fromValue = 0
            rotation.toValue = 2 * Double.pi
            rotation.duration = 5
            rotation.repeatCount = .infinity
            icon.add(rotation, forKey: "rotation")
        }
    }

    private func hide() {
        popover.close()
        icon.removeAnimation(forKey: "rotation")
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        pressBeganOnBadge = false
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func monitorBadgeClicks() {
        // A borderless child panel can receive mouse events without becoming the key window.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            guard let self else { return event }
            guard event.window === self.panel else {
                self.pressBeganOnBadge = false
                return event
            }
            if event.type == .leftMouseUp {
                let clicked = self.pressBeganOnBadge
                self.pressBeganOnBadge = false
                if clicked { DispatchQueue.main.async { [weak self] in self?.showRecords() } }
            } else {
                self.pressBeganOnBadge = event.type == .leftMouseDown
            }
            return nil
        }
    }

    @objc private func showRecords() {
        if popover.isShown {
            popover.close()
            return
        }
        guard panel.isVisible, !items.isEmpty else { return }
        updateRecords()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
    }

    private func updateRecords() {
        let days = Set(items.map { Calendar.current.startOfDay(for: $0.date) })
        let height = min(CGFloat(440), 106 + CGFloat(days.count) * 36 + CGFloat(items.count) * 52)
        let records = ReminderRecordsView(items: items)
        popover.contentViewController = NSHostingController(rootView: records.frame(width: 350, height: height))
        popover.contentSize = CGSize(width: 350, height: height)
    }
}

private final class ReminderButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct ReminderRecordsView: View {
    let items: [CalendarReminderWeek.Item]
    @StateObject private var marks = DDLMarks()

    private var sources: [ReminderSource] {
        ReminderSource.allCases.filter { source in items.contains { $0.source == source } }
    }

    private var calendar: Calendar { Calendar.current }

    private var days: [Date] {
        Set(items.map { calendar.startOfDay(for: $0.date) }).sorted()
    }

    private func dayTitle(_ day: Date) -> String {
        let date = day.formatted(.dateTime.month(.defaultDigits).day().weekday(.wide).locale(Locale(identifier: "zh_CN")))
        return calendar.isDateInToday(day) ? "今天 · \(date)" : date
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("DDL 提醒")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(days, id: \.self) { day in
                        let rows = items.filter { calendar.isDate($0.date, inSameDayAs: day) }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(dayTitle(day))
                                .font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(rows, id: \.id) { item in
                                HStack(spacing: 8) {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        Text(item.isAllDay ? "全天" : item.date.formatted(date: .omitted, time: .shortened))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                            .frame(width: 67, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.title)
                                                .fixedSize(horizontal: false, vertical: true)
                                            Text(item.source.appName)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .accessibilityElement(children: .combine)
                                    DogCompletionButton(title: item.title, done: marks.contains(item)) {
                                        marks.toggle(item)
                                    }
                                }
                                .padding(.vertical, 8)
                                if item.id != rows.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
            .defaultScrollAnchor(.top)

            HStack {
                ForEach(sources, id: \.self) { source in
                    Button("打开\(source.appName)") { source.openApp() }
                }
            }
        }
        .padding(16)
    }
}
