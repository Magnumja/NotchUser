import Foundation
import AVFoundation
import Speech
import Darwin

/// A read-only, on-demand snapshot. No shell commands, file contents or network requests.
enum MacHealth {
    struct Snapshot {
        var thermal: ProcessInfo.ThermalState
        var freeDiskBytes: Int64?
        /// Optional macOS sysctl: dispatch flags (1 normal, 2 warning, 4 critical).
        var memoryPressure: Int32?
        var battery: (plugged: Bool, percent: Int)?
        /// nil when wake listening is disabled; this checks readiness, not microphone hardware.
        var voiceReady: Bool?
    }
    struct Report { var title: String; var detail: String; var ok: Bool }

    static func isRequest(_ input: String) -> Bool {
        var words = input.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let introductions: Set<String> = ["oi", "ola", "hello", "hi", "hey", "hola", "nusy", "nuzi", "nuse", "nusi"]
        while let first = words.first, introductions.contains(first) { words.removeFirst() }
        if words.isEmpty { return !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && input.contains(where: \.isLetter) }
        let requests: Set<String> = [
            "voce esta funcionando bem", "voce ta funcionando bem", "voce esta funcionando tudo ok", "voce ta funcionando tudo bem",
            "esta funcionando tudo bem", "ta funcionando tudo bem", "ta tudo funcionando bem", "esta tudo certo", "tudo certo",
            "tudo bem", "tudo bom", "tudo ok", "ta tudo bem", "esta tudo bem", "oi tudo bem",
            "voce esta bem", "voce ta bem", "como voce esta", "como voce ta", "como vai", "como vai voce",
            "tudo bem com voce", "tudo bem por ai", "esta bem", "ta bem", "voce esta funcionando", "voce ta funcionando",
            "esta funcionando", "ta funcionando", "esta funcionando tudo ok", "ta funcionando tudo ok", "esta tudo funcionando",
            "esta tudo funcionando bem", "esta tudo funcionando ok", "tudo funcionando", "tudo funcionando bem",
            "como esta meu mac", "como esta o mac", "como esta meu computador", "meu mac esta bem", "meu computador esta bem",
            "verifica meu mac", "verificar meu mac", "verifica o mac", "verifica meu computador", "diagnostico", "diagnostico do mac",
            "status do mac", "status do computador", "tem algum problema no mac", "tem algum problema no computador",
            "how are you", "are you okay", "are you ok", "is everything working", "how is my mac", "check my mac", "mac status",
            "todo bien", "como estas", "estas bien", "todo funciona bien", "como esta mi mac", "revisa mi mac"
        ]
        return requests.contains(words.joined(separator: " "))
    }

    static func capture() -> Snapshot {
        let disk = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        // XNU kern_memorystatus_notify.c exports dispatch flags, not its internal enum.
        // https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_memorystatus_notify.c
        // This optional sysctl is not a stable public API: failure/unknown values stay unavailable.
        var pressure: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let readPressure = sysctlbyname("kern.memorystatus_vm_pressure_level", &pressure, &size, nil, 0) == 0
        let memory: Int32? = readPressure && size == MemoryLayout<Int32>.size && [1, 2, 4].contains(pressure) ? pressure : nil
        var voice: Bool?
        if Settings.shared.nusyWake {
            let language = Settings.shared.resolved == "pt" ? "pt-BR" : Settings.shared.resolved == "es" ? "es-ES" : "en-US"
            let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language))
            voice = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
                && SFSpeechRecognizer.authorizationStatus() == .authorized
                && recognizer?.isAvailable == true && recognizer?.supportsOnDeviceRecognition == true
        }
        return Snapshot(thermal: ProcessInfo.processInfo.thermalState,
                        freeDiskBytes: disk?.volumeAvailableCapacityForImportantUsage,
                        memoryPressure: memory, battery: Battery.level(), voiceReady: voice)
    }

    static func report(_ snapshot: Snapshot) -> Report {
        var lines: [String] = []
        var warnings = false
        var incomplete = false
        switch snapshot.thermal {
        case .nominal: lines.append(L("healthThermalOK"))
        case .fair: lines.append(L("healthWarm"))
        case .serious, .critical: lines.append(L("healthHot")); warnings = true
        @unknown default: lines.append(L("healthUnavailable", L("healthThermal"))); incomplete = true
        }
        if let bytes = snapshot.freeDiskBytes, bytes >= 0 {
            let available = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            let low = bytes < 10_000_000_000
            lines.append(L(low ? "healthDiskLow" : "healthDiskOK", available))
            warnings = warnings || low
        } else { lines.append(L("healthUnavailable", L("healthDisk"))); incomplete = true }
        switch snapshot.memoryPressure {
        case 1?: lines.append(L("healthMemoryOK"))
        case 2?, 4?: lines.append(L("healthMemoryHigh")); warnings = true
        default: lines.append(L("healthUnavailable", L("healthMemory"))); incomplete = true
        }
        if let battery = snapshot.battery {
            let low = battery.percent <= 15 && !battery.plugged
            lines.append(L(low ? "healthBatteryLow" : "healthBatteryOK", battery.percent))
            warnings = warnings || low
        } else { lines.append(L("healthUnavailable", L("healthBattery"))) }
        if let ready = snapshot.voiceReady {
            lines.append(L(ready ? "healthVoiceOK" : "healthVoiceProblem"))
            warnings = warnings || !ready
        } else { lines.append(L("healthVoiceOff")) }
        lines.append(L("healthScope"))
        return Report(title: L(warnings ? "healthWarning" : incomplete ? "healthPartial" : "healthOK"),
                      detail: lines.joined(separator: "\n"), ok: !warnings && !incomplete)
    }
}
