import AppKit
import ApplicationServices
import AVFoundation
import EventKit
import Speech
import SwiftUI

/// What Nusy needs from macOS, in one place, so it's all asked once and not in the middle of a request.
final class NusyPermissions: ObservableObject {
    enum State { case granted, denied, ask }
    static let folders: [(key: String, dir: FileManager.SearchPathDirectory)] = [("downloads", .downloadsDirectory), ("desktop", .desktopDirectory), ("documents", .documentDirectory)]
    @Published private(set) var microphone = State.ask
    @Published private(set) var speech = State.ask
    @Published private(set) var accessibility = State.ask
    @Published private(set) var reminders = State.ask
    @Published private(set) var calendar = State.ask
    @Published private(set) var folder: [String: State] = [:]
    @Published private(set) var busy = false
    private let d = UserDefaults.standard
    private let queue = DispatchQueue(label: "nusy.permissions")

    private var granted: Set<String> {
        var g = Set(folder.filter { $0.value == .granted }.keys)
        for (k, s) in [("mic", microphone), ("speech", speech), ("ax", accessibility), ("rem", reminders), ("cal", calendar)] where s == .granted { g.insert(k) }
        return g
    }
    /// Asked from Settings: it stays in front after macOS gets its answer, whichever it was.
    private func answered() { DispatchQueue.main.async { self.refresh(); SettingsWindow.shared.comeBack() } }
    private var looked = false

    func refresh() {
        let before = granted, first = !looked
        looked = true
        // Allowed in macOS's own Settings meanwhile.
        defer { if !first, !granted.subtracting(before).isEmpty { SettingsWindow.shared.comeBack() } }
        switch AVCaptureDevice.authorizationStatus(for: .audio) { case .authorized: microphone = .granted; case .notDetermined: microphone = .ask; default: microphone = .denied }
        switch SFSpeechRecognizer.authorizationStatus() { case .authorized: speech = .granted; case .notDetermined: speech = .ask; default: speech = .denied }
        reminders = Self.state(.reminder); calendar = Self.state(.event)
        accessibility = AXIsProcessTrusted() ? .granted : .ask
        // Looking inside is what makes macOS ask: only for the ones already asked about.
        for f in Self.folders where d.bool(forKey: "nusyAsked_" + f.key) { look(f.key, f.dir) }
    }
    private func look(_ key: String, _ dir: FileManager.SearchPathDirectory, then: @escaping () -> Void = {}) {
        queue.async {
            let ok = FileManager.default.urls(for: dir, in: .userDomainMask).first.map { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) != nil } ?? false
            DispatchQueue.main.async {
                let newly = ok && self.folder[key] == .denied
                self.folder[key] = ok ? .granted : .denied
                if newly { SettingsWindow.shared.comeBack() }
                then()
            }
        }
    }
    /// The three folders, one question after the other.
    func askFolders() {
        SettingsWindow.shared.expectReturn()
        busy = true
        func next(_ i: Int) {
            guard i < Self.folders.count else { busy = false; return answered() }
            d.set(true, forKey: "nusyAsked_" + Self.folders[i].key)
            look(Self.folders[i].key, Self.folders[i].dir) { next(i + 1) }
        }
        next(0)
    }
    private static func state(_ type: EKEntityType) -> State {
        switch EKEventStore.authorizationStatus(for: type) { case .fullAccess: return .granted; case .notDetermined: return .ask; default: return .denied }
    }
    func askReminders() { SettingsWindow.shared.expectReturn(); NusyAgenda.ask(.reminder) { _ in self.answered() } }
    func askCalendar() { SettingsWindow.shared.expectReturn(); NusyAgenda.ask(.event) { _ in self.answered() } }
    func askMicrophone() { SettingsWindow.shared.expectReturn(); AVCaptureDevice.requestAccess(for: .audio) { _ in self.answered() } }
    func askSpeech() { SettingsWindow.shared.expectReturn(); SFSpeechRecognizer.requestAuthorization { _ in self.answered() } }
    func askAccessibility() { SettingsWindow.shared.expectReturn(); _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
    static func open(_ pane: String) {
        SettingsWindow.shared.expectReturn()
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + pane) { NSWorkspace.shared.open(u) }
    }
}

struct NusyPermissionsList: View {
    @StateObject private var p = NusyPermissions()
    @ObservedObject private var ai = NusyAI.shared
    @StateObject private var keyState = Box("")      // "", "keychain", "vault"
    @StateObject private var note = Box("")
    private let tick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    private var provider: NusyCloudProvider? { ai.cloud.flatMap(NusyCloudProvider.init(rawValue:)) }
    private func t(_ pt: String, _ en: String, _ es: String) -> String { SettingsCopy.text(pt, en, es) }

    var body: some View {
        VStack(spacing: 12) {
            row("folder.fill", t("Pastas: Transferências, Mesa e Documentos", "Folders: Downloads, Desktop and Documents", "Carpetas: Descargas, Escritorio y Documentos"),
                t("Para procurar, trazer e organizar arquivos. O macOS pergunta uma vez por pasta.", "To find, bring and tidy files. macOS asks once per folder.", "Para buscar, traer y ordenar archivos. macOS pregunta una vez por carpeta."), folders) {
                p.askFolders()
            } open: { NusyPermissions.open("Privacy_FilesAndFolders") }
            SettingsLine()
            row("mic.fill", t("Microfone", "Microphone", "Micrófono"), t("Para ouvir você.", "To hear you.", "Para oírte."), p.microphone) { p.askMicrophone() } open: { NusyPermissions.open("Privacy_Microphone") }
            SettingsLine()
            row("waveform", t("Reconhecimento de fala", "Speech recognition", "Reconocimiento de voz"), t("Para entender o que você fala, neste Mac.", "To understand what you say, on this Mac.", "Para entender lo que dices, en este Mac."), p.speech) { p.askSpeech() } open: { NusyPermissions.open("Privacy_SpeechRecognition") }
            SettingsLine()
            row("bell.badge.fill", t("Lembretes", "Reminders", "Recordatorios"), t("Para criar e mostrar lembretes. A Nusy não envia nada disso.", "To add and show reminders. Nusy sends them nowhere.", "Para crear y mostrar recordatorios. Nusy no envía nada de eso."), p.reminders) { p.askReminders() } open: { NusyPermissions.open("Privacy_Reminders") }
            SettingsLine()
            row("calendar", t("Agenda", "Calendar", "Calendario"), t("Para criar e mostrar compromissos. A Nusy não envia nada disso.", "To add and show events. Nusy sends them nowhere.", "Para crear y mostrar eventos. Nusy no envía nada de eso."), p.calendar) { p.askCalendar() } open: { NusyPermissions.open("Privacy_Calendars") }
            SettingsLine()
            row("heart.fill", t("Acessibilidade", "Accessibility", "Accesibilidad"), t("Só para curtir músicas no Spotify sem conectar a conta.", "Only to like songs on Spotify without connecting the account.", "Solo para dar me gusta en Spotify sin conectar la cuenta."), p.accessibility) { p.askAccessibility() } open: { NusyPermissions.open("Privacy_Accessibility") }
            if let provider, !keyState.value.isEmpty {
                SettingsLine()
                keyRow(provider)
            }
        }
        .onAppear { p.refresh(); readKey() }
        .onReceive(tick) { _ in p.refresh(); readKey() }
    }

    private var folders: NusyPermissions.State {
        let s = NusyPermissions.folders.map { p.folder[$0.key] ?? .ask }
        return s.contains(.denied) ? .denied : s.contains(.ask) ? .ask : .granted
    }
    private func readKey() {
        let now = provider.map { NusyKeychain.isQuiet($0) ? "vault" : NusyKeychain.has($0) ? "keychain" : "" } ?? ""
        if keyState.value != now { keyState.value = now }
    }

    @ViewBuilder private func keyRow(_ provider: NusyCloudProvider) -> some View {
        let quiet = keyState.value == "vault"
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                SettingsTile(symbol: "key.fill")
                VStack(alignment: .leading, spacing: 1) {
                    Text(t("Chave da IA", "AI key", "Clave de la IA") + " · " + provider.title).font(.system(size: 13, weight: .medium))
                    Text(quiet ? t("Guardada sem pedir senha, presa a este Mac.", "Kept without asking for the password, tied to this Mac.", "Guardada sin pedir la contraseña, ligada a este Mac.")
                               : t("Nas Chaves do macOS, que pedem sua senha a cada versão nova do app.", "In the macOS Keychain, which asks for your password after each new version.", "En el Llavero de macOS, que pide tu contraseña con cada versión nueva."))
                        .font(.system(size: 11.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if NusyVault.available {
                    Button(quiet ? t("Voltar às Chaves", "Back to Keychain", "Volver al Llavero") : t("Parar de pedir senha", "Stop asking for it", "Dejar de pedirla")) {
                        let ok = NusyKeychain.setQuiet(!quiet, for: provider)
                        note.value = ok ? "" : t("Não deu certo; nada mudou.", "It didn't work; nothing changed.", "No funcionó; nada cambió.")
                        readKey()
                    }.controlSize(.small)
                }
            }
            Text(t("Sem pedir senha, a chave fica cifrada pelo chip deste Mac e não serve em outro, mas outro programa aberto por você poderia usá-la. Nas Chaves, só o NotchUser pode.", "Without the password, the key is encrypted by this Mac's chip and is useless elsewhere, but another program you run could use it. In the Keychain, only NotchUser can.", "Sin contraseña, la clave queda cifrada por el chip de este Mac y no sirve en otro, pero otro programa que abras podría usarla. En el Llavero, solo NotchUser puede."))
                .font(.system(size: 11.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true).padding(.leading, 44)
            if !note.value.isEmpty { Text(note.value).font(.system(size: 11)).foregroundColor(.orange).padding(.leading, 44) }
        }
    }

    private func row(_ icon: String, _ title: String, _ hint: String, _ state: NusyPermissions.State, ask: @escaping () -> Void, open: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            SettingsTile(symbol: icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(hint).font(.system(size: 11.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            switch state {
            case .granted: SettingsAllowed()
            case .denied: Button(L("openSettings"), action: open).controlSize(.small)
            case .ask: Button(L("allow"), action: ask).buttonStyle(SettingsPillStyle(primary: true)).controlSize(.small).disabled(p.busy)
            }
        }
    }
}
