import Foundation

/// The permissions "Ei, Nusy" asks for when it's turned on: speech, then the microphone, then listening.
///
/// macOS answers each one later, maybe after the listener was turned off, suspended (sleep, lock, the
/// command bar's microphone) or on again. Each answer belongs to the attempt that asked: only the newest
/// one may ask the next thing, show a "no", or start hearing. Main thread only; the system's answers are
/// brought there by the asker.
final class NusyWakePermissions {
    enum Refused: Equatable { case speech, microphone }
    struct Asker {
        var speech: (@escaping (Bool) -> Void) -> Void
        var microphone: (@escaping (Bool) -> Void) -> Void
    }

    private let asker: Asker
    var onGranted: () -> Void = {}
    var onRefused: (Refused) -> Void = { _ in }
    private(set) var attempt = 0
    /// An attempt is waiting on macOS: another "ligar" meanwhile joins it instead of asking twice.
    private(set) var asking = false

    init(asker: Asker) { self.asker = asker }

    func start() {
        guard !asking else { return }
        attempt += 1
        let id = attempt
        asking = true
        asker.speech { [weak self] ok in
            guard let self, id == self.attempt else { return }
            guard ok else { self.asking = false; self.onRefused(.speech); return }
            self.asker.microphone { [weak self] ok in
                guard let self, id == self.attempt else { return }
                self.asking = false
                if ok { self.onGranted() } else { self.onRefused(.microphone) }
            }
        }
    }

    /// Off or suspended: whatever macOS answers later for the attempt in flight is dropped.
    func invalidate() {
        attempt += 1
        asking = false
    }
}
