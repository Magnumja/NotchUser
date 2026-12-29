import AppKit
import SwiftUI

/// Small, local copy table for the new native preferences chrome.
enum SettingsCopy {
    static func text(_ pt: String, _ en: String, _ es: String) -> String {
        switch Settings.shared.resolved { case "pt": return pt; case "es": return es; default: return en }
    }
}

/// One look for the whole window: black, like the notch, with a warm light only where something is on.
enum SettingsInk {
    static let page = Color.black
    static let card = Color(red: 0.078, green: 0.074, blue: 0.072).opacity(0.84)
    static let line = Color.white.opacity(0.075)
    static let accent = Color(red: 1, green: 0.56, blue: 0.42)
    static let hint = Color.white.opacity(0.6)
}

/// On or off at a glance, also while another app is in front (macOS's own one loses its color then).
struct SettingsSwitch: View {
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button { isOn.toggle() } label: {
            Capsule(style: .continuous).fill(isOn ? SettingsInk.accent : Color.white.opacity(0.17))
                .frame(width: 38, height: 22)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(Color.white.opacity(isOn ? 1 : 0.85)).padding(2.5).shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                }
                // Not only by color.
                .overlay(alignment: .leading) { if isOn { Capsule().fill(Color.white.opacity(0.85)).frame(width: 1.5, height: 7).padding(.leading, 9) } }
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.55)
        .animation(still ? nil : .spring(response: 0.26, dampingFraction: 0.8), value: isOn)
    }
}

/// The name on the left, the switch at the right end: every row lines up.
struct SettingsSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            SettingsSwitch(isOn: configuration.$isOn)
        }
        .frame(minHeight: 24)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch) }
    }
}

/// A place to write, seen as one on black.
struct SettingsFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration.textFieldStyle(.plain)
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

struct SettingsPillStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View { Pill(configuration: configuration, primary: primary) }
    private struct Pill: View {
        let configuration: ButtonStyle.Configuration
        let primary: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.controlSize) private var size
        @StateObject private var hover = Box(false)
        var body: some View {
            let small = size == .small || size == .mini
            configuration.label
                .font(.system(size: small ? 12 : 13, weight: .medium))
                .lineLimit(1)
                .foregroundColor(primary ? SettingsInk.accent : configuration.role == .destructive ? Color(red: 1, green: 0.45, blue: 0.42) : .white.opacity(0.92))
                .padding(.horizontal, small ? 12 : 14).frame(height: size == .mini ? 22 : small ? 26 : 30)
                .background(Capsule(style: .continuous).fill(primary ? SettingsInk.accent.opacity(hover.value ? 0.26 : 0.16) : Color.white.opacity(hover.value ? 0.16 : 0.1)))
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.55)
                .onHover { hover.value = $0 }
                .animation(.easeOut(duration: 0.12), value: hover.value)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

/// What macOS already allowed.
struct SettingsAllowed: View {
    @StateObject private var shown = Box(false)
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).symbolEffect(.bounce, value: shown.value)
            Text(L("allowed")).font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(Color(red: 0.45, green: 0.85, blue: 0.55))
        .padding(.horizontal, 10).frame(height: 24)
        .background(Capsule().fill(Color.green.opacity(0.13)))
        .scaleEffect(shown.value || !SettingsMotion.on ? 1 : 0.7)
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { shown.value = true } }
        .accessibilityElement(children: .combine)
    }
}

/// Between rows, from where the text starts.
struct SettingsLine: View {
    var body: some View { Rectangle().fill(SettingsInk.line).frame(height: 1).padding(.leading, 44) }
}

/// A symbol on its own small tile, the same size everywhere.
struct SettingsTile: View {
    let symbol: String
    @StateObject private var beat = Box(0)
    var body: some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundColor(.white.opacity(0.85))
            .symbolEffect(.bounce, options: .speed(1.2), value: beat.value)
            .onHover { if $0, SettingsMotion.on { beat.value += 1 } }
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
            .accessibilityHidden(true)
    }
}

struct SettingsSectionCard<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.white.opacity(0.72)).shadow(color: .black, radius: 5)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 12) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SettingsInk.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SettingsInk.line, lineWidth: 1))
        }
        .modifier(SettingsRise())
    }
}

struct SettingsToggleRow: View {
    let title: String
    var detail: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13))
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            SettingsSwitch(isOn: $isOn)
                .accessibilityRepresentation { Toggle(title, isOn: $isOn).toggleStyle(.switch) }
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

struct SettingsNavigationRow: View {
    let title: String
    let detail: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SettingsTile(symbol: symbol)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundColor(.primary)
                    Text(detail).font(.system(size: 12)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
            }
            .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Pills side by side, as the notch's own tabs.
struct SettingsTabs<T: Hashable & Identifiable>: View {
    let all: [T]
    @Binding var selection: T
    let title: (T) -> String
    var height: CGFloat = 28
    @Environment(\.isEnabled) private var enabled
    @Namespace private var glide
    var body: some View {
        HStack(spacing: 2) {
            ForEach(all) { t in
                let on = t == selection
                Button { selection = t } label: {
                    Text(title(t)).font(.system(size: 12.5, weight: on ? .semibold : .medium))
                        .foregroundColor(.white.opacity(on ? 0.95 : 0.6))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity).frame(height: height)
                        .background { if on { Capsule(style: .continuous).fill(Color.white.opacity(0.17)).matchedGeometryEffect(id: "on", in: glide) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(3)
        .animation(SettingsMotion.on ? .spring(response: 0.32, dampingFraction: 0.8) : nil, value: selection)
        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.075)))
        .background(Capsule(style: .continuous).fill(Color.black.opacity(0.55)))
        // macOS already dims the labels of disabled buttons; a second fade made them unreadable.
        .opacity(enabled ? 1 : 0.85)
    }
}

/// A question with a few answers: its name above, all of them in sight.
struct SettingsChoice<T: Hashable & Identifiable>: View {
    let name: String
    let all: [T]
    @Binding var selection: T
    let title: (T) -> String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !name.isEmpty { Text(name).font(.system(size: 13)) }
            SettingsTabs(all: all, selection: $selection, title: title).accessibilityElement(children: .contain).accessibilityLabel(name)
        }
    }
}

/// The tabs of the paged notch, in their order, each with arrows to move it.
struct PageOrderRow: View {
    @Binding var order: [String]
    private var pages: [NotchState.Page] { NotchState.Page.allCases.sorted { $0.rank < $1.rank } }
    private func symbol(_ p: NotchState.Page) -> String {
        switch p {
        case .main: return "music.note"
        case .shelf: return "tray.full.fill"
        case .activities: return "bolt.fill"
        case .launcher: return "square.grid.2x2.fill"
        }
    }
    private func move(_ p: NotchState.Page, by step: Int) {
        var list = pages.map(\.rawValue)
        guard let i = list.firstIndex(of: p.rawValue), list.indices.contains(i + step) else { return }
        list.swapAt(i, i + step)
        order = list
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("pageOrder")).font(.system(size: 13))
            HStack(spacing: 8) {
                ForEach(Array(pages.enumerated()), id: \.element) { i, p in
                    let name = L("page." + p.rawValue)
                    HStack(spacing: 4) {
                        Button { move(p, by: -1) } label: { Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold)) }
                            .buttonStyle(.plain).disabled(i == 0).opacity(i == 0 ? 0.25 : 0.8)
                            .accessibilityLabel(L("moveLeft", name))
                        Label(name, systemImage: symbol(p)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Button { move(p, by: 1) } label: { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)) }
                            .buttonStyle(.plain).disabled(i == pages.count - 1).opacity(i == pages.count - 1 ? 0.25 : 0.8)
                            .accessibilityLabel(L("moveRight", name))
                    }
                    .padding(.horizontal, 8).frame(height: 28)
                    .background(Capsule(style: .continuous).fill(Color.white.opacity(0.08)))
                }
            }
            .animation(.easeOut(duration: 0.18), value: order)
            Text(L("pageOrderHint")).font(.system(size: 12)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}
