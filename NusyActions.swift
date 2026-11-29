import AppKit
import SwiftUI

/// Something to do about an answer, as a button under it. What it runs is fixed here, never text.
struct NusyAction: Equatable, Identifiable {
    enum Kind: String { case confirm, cancel, undo, others, open }
    let kind: Kind
    let title: String
    let run: () -> Void
    var id: String { kind.rawValue }
    var primary: Bool { kind == .confirm || kind == .others || kind == .open }
    static func == (a: Self, b: Self) -> Bool { a.kind == b.kind && a.title == b.title }
}

struct NusyActionRow: View {
    let actions: [NusyAction]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(actions) { a in NusyActionButton(action: a) }
        }
    }
}

private struct NusyActionButton: View {
    let action: NusyAction
    @StateObject private var hover = Box(false)
    var body: some View {
        Button(action: action.run) {
            Text(action.title).font(.system(size: 12, weight: .semibold))
                .foregroundColor(action.primary ? .black : .white.opacity(0.9))
                .padding(.horizontal, 13).frame(height: 28)
                .background(Capsule(style: .continuous).fill(action.primary ? Color.white.opacity(hover.value ? 1 : 0.92) : Color.white.opacity(hover.value ? 0.2 : 0.13)))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(hover: false))
        .onHover { hover.value = $0 }
        .animation(.easeOut(duration: 0.12), value: hover.value)
    }
}
