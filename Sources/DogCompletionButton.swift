import SwiftUI

// Keep each occurrence independent, even when a repeating reminder reuses its ID.
final class DDLMarks: ObservableObject {
    private static let key = "ddl.localMarks"
    @Published private(set) var entries: [String: Double]

    init(defaults: UserDefaults = .standard) {
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSinceReferenceDate
        let stored = defaults.dictionary(forKey: Self.key) as? [String: Double] ?? [:]
        entries = stored.filter { $0.value >= today }
        if entries.count != stored.count { defaults.set(entries, forKey: Self.key) }
    }

    func contains(_ item: CalendarReminderWeek.Item) -> Bool {
        entries[item.id] == item.date.timeIntervalSinceReferenceDate
    }

    func toggle(_ item: CalendarReminderWeek.Item, defaults: UserDefaults = .standard) {
        entries[item.id] = contains(item) ? nil : item.date.timeIntervalSinceReferenceDate
        defaults.set(entries, forKey: Self.key)
    }
}

struct DogCompletionButton: View {
    let title: String
    let done: Bool
    let toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            DogStamp(done: done)
                .frame(width: 42, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(StampPress())
        .help(done ? "取消本地完成标记" : "在本机标为完成")
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(done ? "已完成" : "未完成"))
        .accessibilityHint(Text(done ? "取消完成标记" : "标为完成"))
    }
}

private struct StampPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.91 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.26, bounce: 0.32), value: configuration.isPressed)
    }
}

private struct DogStamp: View {
    let done: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var glass: LinearGradient {
        let tint = done ? Color(red: 0.39, green: 0.87, blue: 0.50) : Color.gray
        return LinearGradient(colors: [
            tint.opacity(done ? 0.31 : 0.16),
            tint.opacity(done ? 0.19 : 0.06)
        ], startPoint: .top, endPoint: .bottom)
    }

    private func inset<S: Shape>(_ shape: S) -> some View {
        shape.fill(.ultraThinMaterial)
            .opacity(0.45)
            .overlay(shape.fill(glass))
            .overlay {
                shape.stroke(LinearGradient(colors: [
                    .black.opacity(scheme == .dark ? 0.55 : 0.24), .clear,
                    .white.opacity(scheme == .dark ? 0.42 : 1)
                ], startPoint: .top, endPoint: .bottom), lineWidth: 1.6)
                .blur(radius: 0.38)
                .clipShape(shape)
            }
    }

    var body: some View {
        let ink = done ? (scheme == .dark ? Color.mint : Color(red: 0.13, green: 0.50, blue: 0.20)) : Color.primary.opacity(0.35)
        ZStack {
            ForEach([-1, 1], id: \.self) { side in
                inset(Ellipse())
                    .frame(width: 7.4, height: 13)
                    .phaseAnimator([0.0, 14.0, -5.0, 0.0], trigger: done) { ear, angle in
                        ear.rotationEffect(.degrees(Double(side) * (-31 - (done && !reduceMotion ? angle : 0))), anchor: .top)
                    } animation: { _ in .easeInOut(duration: 0.10) }
                    .offset(x: CGFloat(side) * 10.6, y: 0.4)
            }
            inset(Ellipse()).frame(width: 26, height: 24).offset(y: -1.8)
            ForEach([-1, 1], id: \.self) { side in
                inset(Ellipse()).frame(width: 14.5, height: 10.8)
                    .mask(LinearGradient(colors: [.clear, .white, .white], startPoint: .top, endPoint: .center))
                    .offset(x: CGFloat(side) * 6.3, y: 7.7)
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 1.1))
                    p.addQuadCurve(to: CGPoint(x: 3.2, y: 1.1), control: CGPoint(x: 1.6, y: 0.15))
                }
                .stroke(ink, style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                .frame(width: 3.2, height: 2).offset(x: CGFloat(side) * 6, y: 1)
            }
            Path { p in
                p.move(to: CGPoint(x: 0.4, y: 1.8))
                p.addCurve(to: CGPoint(x: 5.6, y: 1.8), control1: CGPoint(x: -0.4, y: -0.4), control2: CGPoint(x: 6.4, y: -0.4))
                p.addQuadCurve(to: CGPoint(x: 3, y: 4), control: CGPoint(x: 4, y: 4))
                p.addQuadCurve(to: CGPoint(x: 0.4, y: 1.8), control: CGPoint(x: 2, y: 4))
            }
            .fill(ink.opacity(0.8)).frame(width: 6, height: 4).offset(y: 3.8)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: done)
    }
}
