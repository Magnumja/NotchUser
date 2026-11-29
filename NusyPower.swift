import Foundation
import IOKit.ps

/// Hearing the name costs battery: someone can keep it for when the Mac is plugged in.
final class NusyPower: ObservableObject {
    static let shared = NusyPower()
    private var source: CFRunLoopSource?
    @Published private var plugged = true
    /// Told by macOS when the charger comes and goes; nothing is watched while the choice is off.
    var allowsListening: Bool {
        guard Settings.shared.nusyWakeOnPower else {
            if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes); source = nil }
            return true
        }
        if source == nil {
            let me = Unmanaged.passUnretained(self).toOpaque()
            if let s = IOPSNotificationCreateRunLoopSource({ ctx in
                guard let ctx else { return }
                Unmanaged<NusyPower>.fromOpaque(ctx).takeUnretainedValue().changed()
            }, me)?.takeRetainedValue() { CFRunLoopAddSource(CFRunLoopGetMain(), s, .commonModes); source = s }
            plugged = Battery.level()?.plugged ?? true
        }
        return plugged
    }
    /// It also comes with every percent: only the charger matters.
    private func changed() {
        let now = Battery.level()?.plugged ?? true
        guard now != plugged else { return }
        plugged = now
        NusyWake.shared.update()
    }
}
