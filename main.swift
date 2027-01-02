import AppKit
import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers
import QuickLookThumbnailing
import AVFoundation
import Combine
import CoreAudio
import Vision
import Carbon.HIToolbox
import os
import ScreenCaptureKit
import AudioToolbox
import IOKit.hid
import IOKit.ps
import IOKit.pwr_mgt
import CoreImage
import ImageIO
import CryptoKit
import Speech

// MARK: - Settings & language

final class Settings: ObservableObject {
    static let shared = Settings()
    static let screensChanged = Notification.Name("NotchUser.screensSettingChanged")

    enum Language: String, CaseIterable, Identifiable {
        case system, en, pt, es
        var id: String { rawValue }
        var title: String {
            switch self {
            case .system: return L("langSystem")
            case .en: return "English"
            case .pt: return "Português"
            case .es: return "Español"
            }
        }
    }

    private let d = UserDefaults.standard
    @Published var language: Language { didSet { d.set(language.rawValue, forKey: "language") } }
    /// Open the notch for a moment when the song changes. Off by default: while listening, it
    /// opening at every song gets in the way (the closed notch still gives a small hop).
    @Published var peekOnTrackChange: Bool { didSet { d.set(peekOnTrackChange, forKey: "openOnTrackChange") } }
    /// Pill at the top of displays without a notch (external monitors).
    @Published var showOnAllScreens: Bool {
        didSet {
            d.set(showOnAllScreens, forKey: "showOnAllScreens")
            NotificationCenter.default.post(name: Self.screensChanged, object: nil)
        }
    }
    @Published var showFoco: Bool { didSet { d.set(showFoco, forKey: "showFoco") } }
    /// Keep the built-in mic as input so Bluetooth headphones never drop to call quality.
    @Published var keepHeadphonesHQ: Bool {
        didSet {
            d.set(keepHeadphonesHQ, forKey: "keepHeadphonesHQ")
            NotificationCenter.default.post(name: Self.audioChanged, object: nil)
        }
    }
    static let audioChanged = Notification.Name("NotchUser.audioSettingChanged")
    // Add-ons: the app ships with music and the shelf; these are off until turned on.
    /// Copy text from the screen (⌘⇧2).
    @Published var ocrEnabled: Bool {
        didSet {
            d.set(ocrEnabled, forKey: "ocrEnabled")
            NotificationCenter.default.post(name: Self.ocrChanged, object: nil)
        }
    }
    /// Camera mirror in the notch.
    @Published var mirrorEnabled: Bool { didSet { d.set(mirrorEnabled, forKey: "mirrorEnabled") } }
    /// Builds, deploys and AI agents in the notch (also read by the command-line tool).
    @Published var activitiesEnabled: Bool {
        didSet {
            d.set(activitiesEnabled, forKey: "activitiesEnabled")
            NotificationCenter.default.post(name: Self.activitiesChanged, object: nil)
        }
    }
    static let activitiesChanged = Notification.Name("NotchUser.activitiesSettingChanged")
    static let ocrChanged = Notification.Name("NotchUser.ocrSettingChanged")

    /// How the notch looks: as plain as the hardware, lifted with depth, or see-through glass.
    enum Style: String, CaseIterable, Identifiable {
        case basic, elevated, glass
        var id: String { rawValue }
        var title: String { L("style." + rawValue) }
    }
    @Published var style: Style { didSet { d.set(style.rawValue, forKey: "style") } }

    /// How alive the notch feels: from plain fades to a jelly that oozes out of the bezel.
    enum Motion: String, CaseIterable, Identifiable {
        case minimal, calm, fluid, lively
        var id: String { rawValue }
        var title: String { L("motion." + rawValue) }
    }
    @Published var motion: Motion { didSet { d.set(motion.rawValue, forKey: "motion") } }

    /// What's behind the open notch.
    enum Backdrop: String, CaseIterable, Identifiable {
        case album, black, aurora
        var id: String { rawValue }
        var title: String { L("backdrop." + rawValue) }
    }
    @Published var backdrop: Backdrop { didSet { d.set(backdrop.rawValue, forKey: "backdrop") } }
    /// How the music player is organized (Studio, Cinematic or the classic one): see PlayerLayout.
    @Published var playerLayout: PlayerLayout { didSet { d.set(playerLayout.rawValue, forKey: PlayerLayout.key) } }
    /// The color of the waves, halo and highlights: nil follows the album.
    @Published var settingsScene: Scene { didSet { d.set(settingsScene.rawValue, forKey: "settingsScene") } }
    @Published var accentHex: String? { didSet { d.set(accentHex, forKey: "accentHex") } }
    var fixedAccent: Color? { accentHex.flatMap(Color.init(hex:)) }
    /// What the closed notch shows on each side while music plays.
    enum ClosedSlot: String, CaseIterable, Identifiable {
        case cover, wave, clock, none
        var id: String { rawValue }
        var title: String { L("slot." + rawValue) }
    }
    /// Nusy, the little one who lives beside the camera.
    enum NusyTheme: String, CaseIterable, Identifiable {
        case dark, light
        var id: String { rawValue }
        var title: String { L("nusy." + rawValue) }
    }
    enum NusySide: String, CaseIterable, Identifiable {
        case left, right, auto
        var id: String { rawValue }
        var title: String { L("side." + rawValue) }
    }
    enum NusyMotion: String, CaseIterable, Identifiable {
        case off, soft, normal
        var id: String { rawValue }
        var title: String { L("nmotion." + rawValue) }
    }
    @Published var nusyEnabled: Bool { didSet { d.set(nusyEnabled, forKey: "nusyEnabled"); if !nusyEnabled { NusySound.shared.stop(); NusyAI.shared.forgetConversation() } else if nusySounds { NusySound.shared.prepare() }; NusyWake.shared.update() } }
    @Published var nusyTheme: NusyTheme { didSet { d.set(nusyTheme.rawValue, forKey: "nusyTheme") } }
    @Published var nusySide: NusySide { didSet { d.set(nusySide.rawValue, forKey: "nusySide") } }
    @Published var nusyMotion: NusyMotion { didSet { d.set(nusyMotion.rawValue, forKey: "nusyMotion") } }
    @Published var nusyFollow: Bool { didSet { d.set(nusyFollow, forKey: "nusyFollow") } }
    /// In the notch, or a little pill you can put anywhere on the screen.
    enum NusyPlace: String, CaseIterable, Identifiable {
        case notch, floating
        var id: String { rawValue }
        var title: String { L("nplace." + rawValue) }
    }
    @Published var nusyPlace: NusyPlace { didSet { d.set(nusyPlace.rawValue, forKey: "nusyPlace") } }
    /// A click on Nusy opens the command bar.
    @Published var nusyClick: Bool { didSet { d.set(nusyClick, forKey: "nusyClick") } }
    /// Says "Nusy" and it listens: keeps the microphone on, so it's off until turned on.
    /// After an answer, a moment to go on without saying the name.
    @Published var nusyFollowUp: Bool { didSet { d.set(nusyFollowUp, forKey: "nusyFollowUp"); if !nusyFollowUp { NusySimpleWake.shared.stopFollowing() } } }
    /// Hear the name only while the Mac is plugged in.
    /// Learn by itself how the recognizer writes the person's call, when it misses it and then hears it.
    @Published var nusyAutoLearn: Bool { didSet { d.set(nusyAutoLearn, forKey: "nusyAutoLearn") } }
    @Published var nusyWakeOnPower: Bool { didSet { d.set(nusyWakeOnPower, forKey: "nusyWakeOnPower"); NusyWake.shared.update() } }
    @Published var nusyWake: Bool { didSet { d.set(nusyWake, forKey: "nusyWake"); NusyWake.shared.update() } }
    @Published var nusySounds: Bool { didSet { d.set(nusySounds, forKey: "nusySounds"); if nusySounds && nusyEnabled { NusySound.shared.prepare() } else { NusySound.shared.stop() } } }
    @Published var nusySoundVolume: Double { didSet { d.set(nusySoundVolume, forKey: "nusySoundVolume"); if nusySoundVolume <= 0 { NusySound.shared.stop() } } }
    @Published var nusyWeatherCity: String { didSet { d.set(nusyWeatherCity, forKey: "nusyWeatherCity") } }
    var nusyInNotch: Bool { nusyEnabled && nusyPlace == .notch }
    static let sideRange = 0.7...1.6
    /// The closed notch at its narrowest has no room for Nusy's face: it steps out, and still hears and
    /// answers there. A hair above the minimum counts too, since a slider rarely stops right on it.
    var sidesTooNarrow: Bool { sideScale < Self.sideRange.lowerBound + 0.02 }
    var nusyFaceInNotch: Bool { nusyInNotch && !sidesTooNarrow }
    @Published var closedLeft: ClosedSlot { didSet { d.set(closedLeft.rawValue, forKey: "closedLeft") } }
    @Published var closedRight: ClosedSlot { didSet { d.set(closedRight.rawValue, forKey: "closedRight") } }
    /// How round the open notch's bottom corners are, 0.4 ... 1.5.
    @Published var roundness: Double { didSet { d.set(roundness, forKey: "roundness") } }
    /// Light running around the notch when an agent or a command finishes, and a pulse while one waits.
    @Published var eventEffects: Bool { didSet { d.set(eventEffects, forKey: "eventEffects") } }
    /// Keep what's asked of the agents and their answers out of the notch (also read by the agents' hooks).
    @Published var privateAgents: Bool { didSet { d.set(privateAgents, forKey: "privateAgents") } }
    /// The music dips while an agent waits for you, and comes back once you answer.
    @Published var duckForAgents: Bool { didSet { d.set(duckForAgents, forKey: "duckForAgents") } }
    /// The agent's row says what it's doing this second ("Editing main.swift").
    @Published var agentActions: Bool { didSet { d.set(agentActions, forKey: "agentActions") } }
    /// 0.6 (slow) ... 1.6 (snappy).
    @Published var motionSpeed: Double { didSet { d.set(motionSpeed, forKey: "motionSpeed") } }
    /// The closed notch leans toward the cursor as it gets close.
    @Published var magnetism: Bool { didSet { d.set(magnetism, forKey: "magnetism") } }
    /// Something in full screen (a film, a game) on the notch's display: the closed notch is only black.
    @Published var quietInFullscreen: Bool { didSet { d.set(quietInFullscreen, forKey: "quietInFullscreen") } }
    /// Put away by hand: the closed notch is only black, as in full screen, until it's brought back.
    @Published var minimized: Bool { didSet { d.set(minimized, forKey: "minimized") } }
    /// The pointer alone doesn't open the notch: a click on it does.
    @Published var openOnClick: Bool { didSet { d.set(openOnClick, forKey: "openOnClick") } }
    /// Size of the open notch, 0.85 ... 1.25 (the closed one always matches the hardware).
    @Published var notchScale: Double { didSet { d.set(notchScale, forKey: "notchScale") } }
    /// Width of the pieces that stick out of the closed notch, 0.7 ... 1.6.
    @Published var sideScale: Double { didSet { d.set(sideScale, forKey: "sideScale") } }

    // More add-ons, also off until turned on (haptics and the edge glow only react to events).
    /// Scroll on the notch for volume, swipe sideways to change the song.
    @Published var gesturesEnabled: Bool { didSet { d.set(gesturesEnabled, forKey: "gesturesEnabled") } }
    /// Show when the microphone is in use; ⌃⌥M mutes it everywhere.
    @Published var micEnabled: Bool {
        didSet {
            d.set(micEnabled, forKey: "micEnabled")
            NotificationCenter.default.post(name: Self.micChanged, object: nil)
        }
    }
    static let micChanged = Notification.Name("NotchUser.micSettingChanged")
    /// A short note in the notch when the charger goes in or out, and when the battery runs low.
    /// About ten minutes before a Calendar event, the notch says so. Only once the Calendar is allowed (it never asks by itself).
    /// The last 10 texts and links copied, in the notch's menu. Off unless chosen; only in memory.
    @Published var clipboardHistory: Bool { didSet { d.set(clipboardHistory, forKey: "clipboardHistory"); ClipboardHistory.shared.update() } }
    @Published var nextEventEnabled: Bool { didSet { d.set(nextEventEnabled, forKey: "nextEventEnabled") } }
    @Published var batteryEnabled: Bool {
        didSet {
            d.set(batteryEnabled, forKey: "batteryEnabled")
            NotificationCenter.default.post(name: Self.batteryChanged, object: nil)
        }
    }
    static let batteryChanged = Notification.Name("NotchUser.batterySettingChanged")
    /// ⌃⌥N opens the notch from the keyboard (and closes it again).
    @Published var openKeyEnabled: Bool {
        didSet {
            d.set(openKeyEnabled, forKey: "openKeyEnabled")
            NotificationCenter.default.post(name: Self.openKeyChanged, object: nil)
        }
    }
    static let openKeyChanged = Notification.Name("NotchUser.openKeySettingChanged")
    /// Favorite sites, apps and Shortcuts, plus quick buttons, at the bottom of the open notch.
    @Published var launcherEnabled: Bool { didSet { d.set(launcherEnabled, forKey: "launcherEnabled") } }
    /// ⌃⌥K opens the command bar.
    @Published var commandBarEnabled: Bool {
        didSet {
            d.set(commandBarEnabled, forKey: "commandBarEnabled")
            NotificationCenter.default.post(name: Self.openKeyChanged, object: nil)
        }
    }
    /// Pause the music (and mute the mic) when the lid is lowered.
    @Published var lidPauseEnabled: Bool {
        didSet {
            d.set(lidPauseEnabled, forKey: "lidPauseEnabled")
            NotificationCenter.default.post(name: Self.lidChanged, object: nil)
        }
    }
    @Published var lidThreshold: Double { didSet { d.set(lidThreshold, forKey: "lidThreshold") } }
    static let lidChanged = Notification.Name("NotchUser.lidSettingChanged")
    /// Pulses in the trackpad for things that happen (a command finished, a file arrived).
    @Published var hapticsEnabled: Bool { didSet { d.set(hapticsEnabled, forKey: "hapticsEnabled") } }
    /// A soft light around the screen edges when a command finishes.
    @Published var edgeGlowEnabled: Bool { didSet { d.set(edgeGlowEnabled, forKey: "edgeGlowEnabled") } }
    /// Synced lyrics: the closed notch stretches to each line as it's sung.
    @Published var lyricsEnabled: Bool {
        didSet {
            d.set(lyricsEnabled, forKey: "lyricsEnabled")
            NotificationCenter.default.post(name: Self.lyricsChanged, object: nil)
        }
    }
    /// Also sing in the closed notch (off unless chosen; the player's lyrics button is enough for most).
    @Published var lyricsClosed: Bool {
        didSet {
            d.set(lyricsClosed, forKey: "lyricsClosed")
            NotificationCenter.default.post(name: Self.lyricsChanged, object: nil)
        }
    }
    static let lyricsChanged = Notification.Name("NotchUser.lyricsSettingChanged")
    /// When the open notch would get too tall, its sections become pages with dots.
    @Published var pagesEnabled: Bool { didSet { d.set(pagesEnabled, forKey: "pagesEnabled") } }
    /// The order of the tabs when the notch is in pages (music, shelf, agents, shortcuts).
    @Published var pageOrder: [String] { didSet { d.set(pageOrder, forKey: "pageOrder") } }
    /// Ask GitHub once a day whether a newer NotchUser is out.
    @Published var checkUpdates: Bool {
        didSet {
            d.set(checkUpdates, forKey: "checkUpdates")
            NotificationCenter.default.post(name: Self.updatesChanged, object: nil)
        }
    }
    static let updatesChanged = Notification.Name("NotchUser.updatesSettingChanged")

    /// Asks the notch to open for a moment, to try the animation settings.
    static let previewRequested = Notification.Name("NotchUser.previewRequested")

    /// Asking macOS is a round trip to a system service, too slow to do on every redraw of the
    /// notch (its menu is rebuilt each time), so it's read once and kept here.
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != oldValue else { return }
            try? launchAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        }
    }

    var onboarded: Bool {
        get { d.bool(forKey: "onboarded") }
        set { d.set(newValue, forKey: "onboarded") }
    }

    private init() {
        language = Language(rawValue: d.string(forKey: "language") ?? "") ?? .system
        peekOnTrackChange = d.bool(forKey: "openOnTrackChange")
        showOnAllScreens = d.object(forKey: "showOnAllScreens") as? Bool ?? true
        showFoco = d.object(forKey: "showFoco") as? Bool ?? true
        keepHeadphonesHQ = d.bool(forKey: "keepHeadphonesHQ")
        ocrEnabled = d.bool(forKey: "ocrEnabled")
        mirrorEnabled = d.bool(forKey: "mirrorEnabled")
        activitiesEnabled = d.bool(forKey: "activitiesEnabled")
        style = Style(rawValue: d.string(forKey: "style") ?? "") ?? .basic
        motion = Motion(rawValue: d.string(forKey: "motion") ?? "") ?? .fluid
        motionSpeed = d.object(forKey: "motionSpeed") as? Double ?? 1
        magnetism = d.object(forKey: "magnetism") as? Bool ?? true
        quietInFullscreen = d.object(forKey: "quietInFullscreen") as? Bool ?? true
        minimized = d.bool(forKey: "minimized")
        openOnClick = d.bool(forKey: "openOnClick")
        notchScale = d.object(forKey: "notchScale") as? Double ?? 1
        sideScale = d.object(forKey: "sideScale") as? Double ?? 1
        gesturesEnabled = d.bool(forKey: "gesturesEnabled")
        micEnabled = d.bool(forKey: "micEnabled")
        batteryEnabled = d.object(forKey: "batteryEnabled") as? Bool ?? true
        nextEventEnabled = d.object(forKey: "nextEventEnabled") as? Bool ?? true
        clipboardHistory = d.bool(forKey: "clipboardHistory")
        openKeyEnabled = d.bool(forKey: "openKeyEnabled")
        launcherEnabled = d.object(forKey: "launcherEnabled") as? Bool ?? true
        commandBarEnabled = d.object(forKey: "commandBarEnabled") as? Bool ?? true
        lidPauseEnabled = d.bool(forKey: "lidPauseEnabled")
        lidThreshold = d.object(forKey: "lidThreshold") as? Double ?? 40
        hapticsEnabled = d.object(forKey: "hapticsEnabled") as? Bool ?? true
        edgeGlowEnabled = d.object(forKey: "edgeGlowEnabled") as? Bool ?? true
        lyricsEnabled = d.bool(forKey: "lyricsEnabled")
        lyricsClosed = d.bool(forKey: "lyricsClosed")
        pagesEnabled = d.object(forKey: "pagesEnabled") as? Bool ?? true
        pageOrder = d.stringArray(forKey: "pageOrder") ?? NotchState.Page.defaultOrder
        checkUpdates = d.object(forKey: "checkUpdates") as? Bool ?? true
        backdrop = Backdrop(rawValue: d.string(forKey: "backdrop") ?? "") ?? .album
        // Nothing stored (or something this version doesn't know): Studio, without writing anything.
        playerLayout = PlayerLayout.stored(d.string(forKey: PlayerLayout.key))
        accentHex = d.string(forKey: "accentHex")
        // The earlier mascot lived in a side slot: whoever had it on gets Nusy on that side.
        let hadMascot = (left: d.string(forKey: "closedLeft") == "mascot", right: d.string(forKey: "closedRight") == "mascot")
        nusyEnabled = d.object(forKey: "nusyEnabled") as? Bool ?? (hadMascot.left || hadMascot.right)
        nusyTheme = NusyTheme(rawValue: d.string(forKey: "nusyTheme") ?? "") ?? .dark
        nusySide = NusySide(rawValue: d.string(forKey: "nusySide") ?? "") ?? (hadMascot.left ? .left : hadMascot.right ? .right : .auto)
        nusyMotion = NusyMotion(rawValue: d.string(forKey: "nusyMotion") ?? "") ?? .soft
        nusyFollow = d.object(forKey: "nusyFollow") as? Bool ?? true
        nusyPlace = NusyPlace(rawValue: d.string(forKey: "nusyPlace") ?? "") ?? .notch
        nusyClick = d.object(forKey: "nusyClick") as? Bool ?? true
        nusyWake = d.bool(forKey: "nusyWake")
        nusyWakeOnPower = d.bool(forKey: "nusyWakeOnPower")
        nusyAutoLearn = d.object(forKey: "nusyAutoLearn") as? Bool ?? true
        settingsScene = Scene(rawValue: d.string(forKey: "settingsScene") ?? "") ?? .aurora
        nusyFollowUp = d.object(forKey: "nusyFollowUp") as? Bool ?? true
        nusyWeatherCity = d.string(forKey: "nusyWeatherCity") ?? ""
        nusySounds = d.object(forKey: "nusySounds") as? Bool ?? true
        let savedSoundVolume = d.object(forKey: "nusySoundVolume") as? Double ?? 0.35
        nusySoundVolume = savedSoundVolume.isFinite ? min(1, max(0, savedSoundVolume)) : 0.35
        DispatchQueue.main.async { CommandReader.refresh() }
        closedLeft = ClosedSlot(rawValue: d.string(forKey: "closedLeft") ?? "") ?? .cover
        closedRight = ClosedSlot(rawValue: d.string(forKey: "closedRight") ?? "") ?? .wave
        roundness = d.object(forKey: "roundness") as? Double ?? 1
        eventEffects = d.object(forKey: "eventEffects") as? Bool ?? true
        privateAgents = d.bool(forKey: "privateAgents")
        duckForAgents = d.object(forKey: "duckForAgents") as? Bool ?? true
        agentActions = d.object(forKey: "agentActions") as? Bool ?? true
    }

    /// The motion actually used: Reduce Motion in Accessibility always wins.
    var effectiveMotion: Motion {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .minimal : motion
    }

    /// The language actually used: the chosen one, or the Mac's if it is one we have.
    var resolved: String {
        if language != .system { return language.rawValue }
        let mac = Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "en"
        return Strings.supported.contains(mac) ? mac : "en"
    }
}

extension Color {
    init?(hex: String) {
        guard hex.hasPrefix("#"), hex.count == 7, let v = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    var hex: String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}

/// Localized string for `key`, formatted with `args` (%ld for numbers, %@ for text).
func L(_ key: String, _ args: CVarArg...) -> String {
    let table = Strings.all[key]
    let s = table?[Settings.shared.resolved] ?? table?["en"] ?? key
    return args.isEmpty ? s : String(format: s, arguments: args)
}

enum Strings {
    static let supported = ["en", "pt", "es"]
    static let all: [String: [String: String]] = [
        // Notch
        "nothingPlaying": ["en": "Nothing playing", "pt": "Nada tocando", "es": "No suena nada"],
        "dragHint": ["en": "Drag files, links or text here", "pt": "Arraste arquivos, links ou texto até aqui", "es": "Arrastra archivos, enlaces o texto aquí"],
        "dropHere": ["en": "Drop here to keep it", "pt": "Solte aqui pra guardar", "es": "Suelta aquí para guardarlo"],
        "alreadyOnShelf": ["en": "%ld already on the shelf", "pt": "%ld já na prateleira", "es": "%ld ya en el estante"],
        "clearShelf": ["en": "Clear shelf", "pt": "Limpar prateleira", "es": "Vaciar estante"],
        "removeSelected": ["en": "Remove the %ld selected", "pt": "Tirar os %ld selecionados", "es": "Quitar los %ld seleccionados"],
        "planProgress": ["en": "%ld of %ld", "pt": "%ld de %ld", "es": "%ld de %ld"],
        "seePlan": ["en": "See the plan", "pt": "Ver o plano", "es": "Ver el plan"],
        "dropShortcut": ["en": "Make a shortcut", "pt": "Criar atalho", "es": "Crear atajo"],
        "shelfTarget": ["en": "Shelf", "pt": "Prateleira", "es": "Estante"],
        "shelfIdle": ["en": "Files, links and text", "pt": "Arquivos, links e textos", "es": "Archivos, enlaces y textos"],
        "dropOnShelf": ["en": "Drop on the shelf", "pt": "Soltar na prateleira", "es": "Soltar en el estante"],
        "shortcutIdle": ["en": "Links and apps", "pt": "Links e apps", "es": "Enlaces y apps"],
        "dropToShortcut": ["en": "Drop to make a shortcut", "pt": "Soltar para criar atalho", "es": "Soltar para crear atajo"],
        "shortcutRemoved": ["en": "Shortcut removed", "pt": "Atalho removido", "es": "Atajo eliminado"],
        "shortcutExists": ["en": "Already in your shortcuts", "pt": "Já está nos atalhos", "es": "Ya está en tus atajos"],
        "shortcutAdded": ["en": "Shortcut added", "pt": "Atalho adicionado", "es": "Atajo añadido"],
        "shortcutsFull": ["en": "The shortcuts are full (8)", "pt": "Os atalhos estão cheios (8)", "es": "Los atajos están llenos (8)"],
        "shortcutRefused": ["en": "Only a web link or an app can be a shortcut", "pt": "Só um link de site ou um app vira atalho", "es": "Solo un enlace web o una app puede ser un atajo"],
        "shortcutRunning": ["en": "Running Shortcut", "pt": "Rodando Atalho", "es": "Ejecutando Atajo"],
        "shortcutMissing": ["en": "That Shortcut is gone (renamed?)", "pt": "Esse Atalho não existe mais (renomeado?)", "es": "Ese Atajo ya no existe (¿renombrado?)"],
        "shortcutFailed": ["en": "The Shortcut didn't run", "pt": "O Atalho não rodou", "es": "El Atajo no se ejecutó"],
        "keepAwakeOn": ["en": "Keeping the Mac awake", "pt": "Mantendo o Mac acordado", "es": "Manteniendo el Mac despierto"],
        "addonLauncher": ["en": "Shortcuts and quick buttons", "pt": "Atalhos e botões rápidos", "es": "Atajos y botones rápidos"],
        "launcherShow": ["en": "Show at the bottom of the open notch", "pt": "Mostrar embaixo do notch aberto", "es": "Mostrar abajo del notch abierto"],
        "launcherHint": ["en": "Drag a link or an app onto the notch to add it; hold an icon and pull it away to remove it. Up to 8 sites and apps as icons, and up to 6 of your Shortcuts as buttons, next to Keep awake, Lock and a quick note.",
                         "pt": "Arraste um link ou app para o notch para adicionar; segure um ícone e puxe para fora para tirar. Até 8 sites e apps como ícones, e até 6 dos seus Atalhos como botões, ao lado de Manter acordado, Bloquear e uma nota rápida.",
                         "es": "Arrastra un enlace o una app al notch para añadirlo; mantén pulsado un icono y sácalo para quitarlo. Hasta 8 sitios y apps como iconos, y hasta 6 de tus Atajos como botones, junto a Mantener despierto, Bloquear y una nota rápida."],
        "launcherSitePlaceholder": ["en": "A site, like github.com", "pt": "Um site, como github.com", "es": "Un sitio, como github.com"],
        "launcherBadSite": ["en": "That isn't a web address (or the list is full).", "pt": "Isso não é um endereço de site (ou a lista está cheia).", "es": "Eso no es una dirección web (o la lista está llena)."],
        "launcherAddApp": ["en": "Add app…", "pt": "Adicionar app…", "es": "Añadir app…"],
        "launcherAddShortcut": ["en": "Add a Shortcut", "pt": "Adicionar um Atalho", "es": "Añadir un Atajo"],
        "launcherNoShortcuts": ["en": "No Shortcuts found", "pt": "Nenhum Atalho encontrado", "es": "No se encontraron Atajos"],
        "launcherAdd": ["en": "Add sites and apps", "pt": "Adicionar sites e apps", "es": "Añadir sitios y apps"],
        "add": ["en": "Add", "pt": "Adicionar", "es": "Añadir"],
        "kind.app": ["en": "App", "pt": "App", "es": "App"],
        "kind.shortcut": ["en": "Shortcut", "pt": "Atalho", "es": "Atajo"],
        "kind.site": ["en": "Site", "pt": "Site", "es": "Sitio"],
        "keepAwake": ["en": "Keep awake", "pt": "Manter acordado", "es": "Mantener despierto"],
        "keepAwakeStop": ["en": "Stop keeping awake", "pt": "Parar de manter acordado", "es": "Dejar de mantener despierto"],
        "forHours": ["en": "For %ld h", "pt": "Por %ld h", "es": "Durante %ld h"],
        "untilOff": ["en": "Until I turn it off", "pt": "Até eu desligar", "es": "Hasta que lo apague"],
        "lockScreen": ["en": "Lock screen", "pt": "Bloquear tela", "es": "Bloquear pantalla"],
        "quickNote": ["en": "Quick note", "pt": "Nota rápida", "es": "Nota rápida"],
        "chip.awake": ["en": "Awake", "pt": "Acordado", "es": "Despierto"],
        "chip.lock": ["en": "Lock", "pt": "Bloquear", "es": "Bloquear"],
        "chip.note": ["en": "Note", "pt": "Nota", "es": "Nota"],
        "planNext": ["en": "Plan", "pt": "Plano", "es": "Plan"],
        "quickNoteHint": ["en": "Write here… it's saved as you type. Esc closes.", "pt": "Escreva aqui… salva enquanto você digita. Esc fecha.", "es": "Escribe aquí… se guarda mientras escribes. Esc cierra."],
        "notesFailed": ["en": "Couldn't create the note", "pt": "Não consegui criar a nota", "es": "No pude crear la nota"],
        "notesRefused": ["en": "Allow Notes in Privacy & Security → Automation", "pt": "Libere o Notas em Privacidade e Segurança → Automação", "es": "Permite Notas en Privacidad y seguridad → Automatización"],
        "notesKept": ["en": "Your text is still in the quick note", "pt": "Seu texto continua na nota rápida", "es": "Tu texto sigue en la nota rápida"],
        "toNotes": ["en": "To Notes", "pt": "Para o Notas", "es": "A Notas"],
        "clear": ["en": "Clear", "pt": "Limpar", "es": "Borrar"],
        "runShortcut": ["en": "Run “%@”", "pt": "Rodar “%@”", "es": "Ejecutar “%@”"],
        "shareShelfAll": ["en": "Share all (%ld)…", "pt": "Compartilhar todos (%ld)…", "es": "Compartir todos (%ld)…"],
        "shareShelfSelected": ["en": "Share selection (%ld)…", "pt": "Compartilhar seleção (%ld)…", "es": "Compartir selección (%ld)…"],
        "shareShelf": ["en": "AirDrop or share", "pt": "AirDrop ou compartilhar", "es": "AirDrop o compartir"],
        "addonCommand": ["en": "Command bar (⌃⌥K)", "pt": "Barra de comandos (⌃⌥K)", "es": "Barra de comandos (⌃⌥K)"],
        "addonCommandHint": ["en": "Type or say what you want: “open spotify”, “timer 10 min”, “next”, “note call John”. ⌃⌥K twice to speak.",
                             "pt": "Digite ou fale o que quer: “abre spotify”, “timer 10 min”, “próxima”, “nota ligar pro João”. ⌃⌥K duas vezes para falar.",
                             "es": "Escribe o di lo que quieras: “abre spotify”, “timer 10 min”, “siguiente”, “nota llamar a Juan”. ⌃⌥K dos veces para hablar."],
        "nusyOn": ["en": "Nusy, the little one in the notch", "pt": "Nusy, o pequeno do notch", "es": "Nusy, el pequeño del notch"],
        "nusyHint": ["en": "Two eyes that live beside the camera: they blink, glance around, follow your cursor a little and rest when you're away. Nusy steps aside for music, timers and agents.",
                     "pt": "Dois olhos que moram ao lado da câmera: piscam, olham em volta, acompanham um pouco o cursor e descansam quando você se afasta. A Nusy dá lugar à música, aos timers e aos agentes.",
                     "es": "Dos ojos que viven junto a la cámara: parpadean, miran alrededor, siguen un poco el cursor y descansan cuando te alejas. Nusy deja sitio a la música, los temporizadores y los agentes."],
        "nusyWake": ["en": "Listen for “Ei, Nusy”", "pt": "Ouvir quando chamo “Ei, Nusy”", "es": "Escuchar cuando digo “Ei, Nusy”"],
        "hearState_off": ["en": "Listening off", "pt": "Escuta desligada", "es": "Escucha desactivada"],
        "aiAsk": ["en": "Ask Nusy", "pt": "Perguntar à Nusy", "es": "Preguntar a Nusy"],
        "aiThinking": ["en": "Let me think…", "pt": "Estou pensando…", "es": "Déjame pensar…"],
        "aiUnavailable": ["en": "Local AI is unavailable. Direct commands still work.", "pt": "A IA local não está disponível. Os comandos diretos continuam funcionando.", "es": "La IA local no está disponible. Los comandos directos siguen funcionando."],
        "aiTryAgain": ["en": "I couldn’t interpret that. Could you say it another way?", "pt": "Não consegui interpretar esse pedido. Pode dizer de outro jeito?", "es": "No pude interpretar eso. ¿Puedes decirlo de otra forma?"],
        "aiTimeout": ["en": "That took too long. Could you try again?", "pt": "Esse pedido demorou demais. Pode tentar de novo?", "es": "Eso tardó demasiado. ¿Puedes intentarlo de nuevo?"],
        "aiMathClarify": ["en": "Could you say the calculation with numbers, for example: 12 times 8?", "pt": "Pode dizer a conta com números, por exemplo: 12 vezes 8?", "es": "¿Puedes decir la cuenta con números, por ejemplo: 12 por 8?"],
        "aiClarify": ["en": "Which app or action did you mean?", "pt": "Pode dizer qual app ou o que você quer fazer?", "es": "¿Qué app o acción querías?"],
        "filesTerminal": ["en": "What's running", "pt": "O que está rodando", "es": "Qué se está ejecutando"],
        "filesTerminalIdle": ["en": "Nothing I follow is running now.", "pt": "Nada rodando que eu acompanhe agora.", "es": "Nada en marcha que yo siga ahora."],
        "filesTerminalNow": ["en": "Following %d now", "pt": "Acompanhando %d agora", "es": "Siguiendo %d ahora"],
        "filesOpenFolder": ["en": "Open folder %@", "pt": "Abrir a pasta %@", "es": "Abrir la carpeta %@"],
        "filesNoFolder": ["en": "I couldn't find the folder %@.", "pt": "Não achei a pasta %@.", "es": "No encontré la carpeta %@."],
        "filesBring": ["en": "Bring %@ to the shelf", "pt": "Trazer %@ pra prateleira", "es": "Traer %@ a la bandeja"],
        "filesLooking": ["en": "Looking for %@…", "pt": "Procurando %@…", "es": "Buscando %@…"],
        "source": ["en": "Source:", "pt": "Fonte:", "es": "Fuente:"],
        "sources": ["en": "Sources:", "pt": "Fontes:", "es": "Fuentes:"],
        "menuNow": ["en": "Do now", "pt": "Fazer agora", "es": "Hacer ahora"],
        "menuInside": ["en": "In the notch", "pt": "No notch", "es": "En el notch"],
        "menuPersonal": ["en": "Make it yours", "pt": "Deixar do seu jeito", "es": "A tu manera"],
        "menuShelf": ["en": "Files on the shelf (%ld)", "pt": "Arquivos na prateleira (%ld)", "es": "Archivos en la bandeja (%ld)"],
        "menuMore": ["en": "and %ld more", "pt": "e mais %ld", "es": "y %ld más"],
        "menuShuffle": ["en": "Shuffle", "pt": "Aleatório", "es": "Aleatorio"],
        "menuNusyPlace": ["en": "Where Nusy stays", "pt": "Onde a Nusy fica", "es": "Dónde está Nusy"],
        "menuNusyHidden": ["en": "Hidden", "pt": "Escondida", "es": "Oculta"],
        "menuNusyColor": ["en": "Color", "pt": "Cor", "es": "Color"],
        "lastReplyShow": ["en": "Show Last Answer", "pt": "Mostrar última resposta", "es": "Mostrar última respuesta"],
        "lastReplyHide": ["en": "Close Answer", "pt": "Fechar resposta", "es": "Cerrar respuesta"],
        "lastReplyClose": ["en": "Close", "pt": "Fechar", "es": "Cerrar"],
        "lastReplyExpired": ["en": "That answer is gone: I only keep it for 15 minutes.", "pt": "Essa resposta já se foi: eu só guardo por 15 minutos.", "es": "Esa respuesta ya no está: solo la guardo 15 minutos."],
        "lastReplyNone": ["en": "There’s no recent answer to show.", "pt": "Não tenho uma resposta recente para mostrar.", "es": "No tengo una respuesta reciente para mostrar."],
        "discoveryMenu": ["en": "What Can I Ask?", "pt": "O que posso pedir?", "es": "¿Qué puedo pedir?"],
        "discoveryTitle": ["en": "What can I ask right now?", "pt": "O que posso pedir agora?", "es": "¿Qué puedo pedir ahora?"],
        "discoveryHint": ["en": "Pick one, edit it if you like, then press Enter to send.", "pt": "Escolha uma, edite se quiser e aperte Enter para enviar.", "es": "Elige una, edítala si quieres y pulsa Enter para enviar."],
        "discoveryRowHint": ["en": "Puts this phrase in the field. Nothing happens until you send it.", "pt": "Coloca a frase no campo. Nada acontece até você enviar.", "es": "Pone la frase en el campo. No pasa nada hasta que la envíes."],
        "discoveryOpened": ["en": "%ld ideas below the field. Use the arrow keys to choose.", "pt": "%ld ideias abaixo do campo. Use as setas para escolher.", "es": "%ld ideas debajo del campo. Usa las flechas para elegir."],
        "discoveryChosen": ["en": "In the field: %@. Edit it or press Enter to send.", "pt": "No campo: %@. Edite ou aperte Enter para enviar.", "es": "En el campo: %@. Edítala o pulsa Enter para enviar."],
        "menuBehaviorNote": ["en": "Opening, pages, screens", "pt": "Abertura, páginas, telas", "es": "Apertura, páginas, pantallas"],
        "menuAddonsNote": ["en": "%ld of %ld on", "pt": "%ld de %ld ligados", "es": "%ld de %ld activos"],
        "agendaTooOften": ["en": "Mac reminders can't repeat by hours or minutes. I can do every day, week or month.", "pt": "Os lembretes do Mac não repetem por horas ou minutos. Posso fazer todo dia, semana ou mês.", "es": "Los recordatorios del Mac no se repiten por horas o minutos. Puedo cada día, semana o mes."],
        "agendaEveryDay": ["en": "every day", "pt": "todo dia", "es": "cada día"],
        "agendaEveryWeek": ["en": "every week", "pt": "toda semana", "es": "cada semana"],
        "agendaEveryMonth": ["en": "every month", "pt": "todo mês", "es": "cada mes"],
        "agendaWorkdays": ["en": "Monday to Friday", "pt": "de segunda a sexta", "es": "de lunes a viernes"],
        "agendaEveryDays": ["en": "every %ld days", "pt": "a cada %ld dias", "es": "cada %ld días"],
        "agendaEveryWeeks": ["en": "every %ld weeks", "pt": "a cada %ld semanas", "es": "cada %ld semanas"],
        "agendaEveryMonths": ["en": "every %ld months", "pt": "a cada %ld meses", "es": "cada %ld meses"],
        "cmd.stopAll": ["en": "Stop", "pt": "Parar", "es": "Parar"],
        "agendaReminder": ["en": "Reminder", "pt": "Lembrete", "es": "Recordatorio"],
        "agendaRemind": ["en": "Remind: %@", "pt": "Lembrar: %@", "es": "Recordar: %@"],
        "agendaRemindAt": ["en": "I'll remind you: %@", "pt": "Te lembro: %@", "es": "Te lo recuerdo: %@"],
        "agendaRemindKept": ["en": "Kept in Reminders, with no time", "pt": "Guardado nos Lembretes, sem horário", "es": "Guardado en Recordatorios, sin hora"],
        "agendaEvent": ["en": "Add to calendar: %@", "pt": "Pôr na agenda: %@", "es": "Añadir a la agenda: %@"],
        "agendaEventAt": ["en": "In your calendar: %@", "pt": "Na sua agenda: %@", "es": "En tu agenda: %@"],
        "agendaRead": ["en": "See your calendar", "pt": "Ver sua agenda", "es": "Ver tu agenda"],
        "agendaReminders": ["en": "See your reminders", "pt": "Ver seus lembretes", "es": "Ver tus recordatorios"],
        "agendaLooking": ["en": "One moment…", "pt": "Um instante…", "es": "Un momento…"],
        "agendaFailed": ["en": "I couldn't do that in Reminders or Calendar.", "pt": "Não consegui fazer isso nos Lembretes ou na Agenda.", "es": "No pude hacerlo en Recordatorios o Calendario."],
        "agendaNoNext": ["en": "Nothing coming up in the next 30 days", "pt": "Nada marcado nos próximos 30 dias", "es": "Nada en los próximos 30 días"],
        "agendaNoReminders": ["en": "No reminders left", "pt": "Nenhum lembrete pendente", "es": "No quedan recordatorios"],
        "agendaRemindersTitle": ["en": "Reminders left: %ld", "pt": "Lembretes pendentes: %ld", "es": "Recordatorios pendientes: %ld"],
        "agendaNeedsReminders": ["en": "I need your permission for Reminders.", "pt": "Preciso da sua permissão para os Lembretes.", "es": "Necesito tu permiso para Recordatorios."],
        "agendaNeedsCalendar": ["en": "I need your permission for Calendar.", "pt": "Preciso da sua permissão para a Agenda.", "es": "Necesito tu permiso para Calendario."],
        "agendaUndone": ["en": "Taken back", "pt": "Desfeito", "es": "Deshecho"],
        "agendaWeek": ["en": "the next 7 days", "pt": "próximos 7 dias", "es": "los próximos 7 días"],
        "agendaFree": ["en": "Nothing on: %@", "pt": "Nada marcado: %@", "es": "Nada: %@"],
        "agendaAllDay": ["en": "all day", "pt": "dia todo", "es": "todo el día"],
        "agendaTitle": ["en": "%@: %ld on", "pt": "%@: %ld na agenda", "es": "%@: %ld en la agenda"],
        "agendaToday": ["en": "today", "pt": "hoje", "es": "hoy"],
        "agendaTomorrow": ["en": "tomorrow", "pt": "amanhã", "es": "mañana"],
        "severalDoing": ["en": "%ld things, one at a time…", "pt": "%ld coisas, uma de cada vez…", "es": "%ld cosas, una a la vez…"],
        "severalPartly": ["en": "I couldn't do:", "pt": "Não consegui:", "es": "No pude:"],
        "routineSave": ["en": "Save routine: %@", "pt": "Salvar rotina: %@", "es": "Guardar rutina: %@"],
        "routineSaved": ["en": "Routine “%@” saved", "pt": "Rotina “%@” salva", "es": "Rutina “%@” guardada"],
        "routineRenewed": ["en": "Routine “%@” updated", "pt": "Rotina “%@” atualizada", "es": "Rutina “%@” actualizada"],
        "routineCall": ["en": "Just say “%@ mode”.", "pt": "É só dizer “modo %@”.", "es": "Solo di “modo %@”."],
        "routineBadStep": ["en": "I don't know how to do “%@” in a routine.", "pt": "Não sei fazer “%@” numa rotina.", "es": "No sé hacer “%@” en una rutina."],
        "routineStepHint": ["en": "Each step is a direct request, like “open Safari”.", "pt": "Cada passo é um pedido direto, como “abre o Safari”.", "es": "Cada paso es una orden directa, como “abre Safari”."],
        "routineFull": ["en": "There are already 20 routines.", "pt": "Já existem 20 rotinas.", "es": "Ya hay 20 rutinas."],
        "routineList": ["en": "Your routines", "pt": "Suas rotinas", "es": "Tus rutinas"],
        "routineNone": ["en": "No routines yet", "pt": "Nenhuma rotina ainda", "es": "Aún no hay rutinas"],
        "routineExample": ["en": "Say: “create routine study: open Notion, timer 25 min”.", "pt": "Diga: “cria a rotina estudo: abre o Notion, timer 25 min”.", "es": "Di: “crea la rutina estudio: abre Notion, timer 25 min”."],
        "routineRemove": ["en": "Delete routine: %@", "pt": "Apagar rotina: %@", "es": "Borrar rutina: %@"],
        "routineRemoved": ["en": "Routine “%@” deleted", "pt": "Rotina “%@” apagada", "es": "Rutina “%@” borrada"],
        "routineRun": ["en": "Routine: %@", "pt": "Rotina: %@", "es": "Rutina: %@"],
        "routineRunning": ["en": "Getting “%@” ready…", "pt": "Preparando “%@”…", "es": "Preparando “%@”…"],
        "routineDone": ["en": "All set: %@", "pt": "Tudo pronto: %@", "es": "Todo listo: %@"],
        "routinePartly": ["en": "“%@” was done, except:", "pt": "“%@” feita, menos:", "es": "“%@” hecha, salvo:"],
        "axClose": ["en": "Close", "pt": "Fechar", "es": "Cerrar"],
        "axMirror": ["en": "Mirror", "pt": "Espelho", "es": "Espejo"],
        "actConfirm": ["en": "Confirm", "pt": "Confirmar", "es": "Confirmar"],
        "actCancel": ["en": "Cancel", "pt": "Cancelar", "es": "Cancelar"],
        "actUndo": ["en": "Undo", "pt": "Desfazer", "es": "Deshacer"],
        "actOthers": ["en": "Bring the others", "pt": "Trazer os outros", "es": "Traer los otros"],
        "actAll": ["en": "Bring them", "pt": "Trazer", "es": "Traer"],
        "stillListening": ["en": "Still listening: go on without saying Nusy", "pt": "Ainda ouvindo: pode continuar sem dizer Nusy", "es": "Sigo escuchando: puedes seguir sin decir Nusy"],
        "menuOpen": ["en": "Menu", "pt": "Menu", "es": "Menú"],
        "bubbleClose": ["en": "Click to close", "pt": "Clique para fechar", "es": "Haz clic para cerrar"],
        "likeSong": ["en": "Like", "pt": "Curtir", "es": "Me gusta"],
        "unlikeSong": ["en": "Remove from liked", "pt": "Descurtir", "es": "Quitar de me gusta"],
        "shuffleOn": ["en": "Turn shuffle on", "pt": "Ativar aleatório", "es": "Activar aleatorio"],
        "shuffleOff": ["en": "Turn shuffle off", "pt": "Desativar aleatório", "es": "Desactivar aleatorio"],
        "repeatOn": ["en": "Repeat", "pt": "Repetir", "es": "Repetir"],
        "repeatOne": ["en": "Repeat this song", "pt": "Repetir esta música", "es": "Repetir esta canción"],
        "repeatOff": ["en": "Stop repeating", "pt": "Parar de repetir", "es": "Dejar de repetir"],
        "spotifyLikeSent": ["en": "Like sent to Spotify.", "pt": "Curtida enviada ao Spotify.", "es": "Me gusta enviado a Spotify."],
        "spotifyClosed": ["en": "Spotify is minimized. Leave its window open behind the others to like.", "pt": "O Spotify está minimizado. Deixe a janela aberta atrás das outras para curtir.", "es": "Spotify está minimizado. Deja su ventana abierta detrás de las otras."],
        "spotifyNeedsAccess": ["en": "Allow NotchUser in System Settings → Privacy → Accessibility and try again.", "pt": "Permita o NotchUser em Ajustes do Sistema → Privacidade → Acessibilidade e tente de novo.", "es": "Permite NotchUser en Ajustes del Sistema → Privacidad → Accesibilidad e inténtalo de nuevo."],
        "spotifyBlocked": ["en": "Spotify doesn't allow this in the current queue", "pt": "O Spotify não permite isso nesta fila", "es": "Spotify no lo permite en esta cola"],
        "spotifyConnectFirst": ["en": "To unlike, connect Spotify in Settings → Add-ons.", "pt": "Para descurtir, conecte o Spotify em Ajustes → Complementos.", "es": "Para quitarlo, conecta Spotify en Ajustes → Complementos."],
        "spotifyNoDevice": ["en": "Spotify isn't playing on any device now. Press play and try again.", "pt": "O Spotify não está tocando em nenhum aparelho agora. Dê play e tente de novo.", "es": "Spotify no está sonando en ningún dispositivo. Dale a reproducir e inténtalo de nuevo."],
        "spotifyIgnored": ["en": "Spotify didn't accept it in this queue.", "pt": "O Spotify não aceitou isso nesta fila.", "es": "Spotify no lo aceptó en esta cola."],
        "playerIgnored": ["en": "The player didn't accept that now.", "pt": "O player não aceitou isso agora.", "es": "El reproductor no lo aceptó ahora."],
        "spotifyExpired": ["en": "Spotify asked to sign in again.", "pt": "O Spotify pediu para entrar de novo.", "es": "Spotify pidió iniciar sesión de nuevo."],
        "spotifyDenied": ["en": "Spotify refused. Check that the app's owner is Premium and your account is in its user list.", "pt": "O Spotify recusou. Veja se o dono do app é Premium e se sua conta está na lista de usuários dele.", "es": "Spotify lo rechazó. Comprueba que el dueño de la app sea Premium y que tu cuenta esté en su lista."],
        "spotifyLikeFailed": ["en": "Spotify didn't answer as expected. Try again.", "pt": "O Spotify não respondeu como esperado. Tente de novo.", "es": "Spotify no respondió como se esperaba. Inténtalo de nuevo."],
        "spotifyBadID": ["en": "The Client ID has 32 letters (a–f) and numbers.", "pt": "O Client ID tem 32 letras (a–f) e números.", "es": "El Client ID tiene 32 letras (a–f) y números."],
        "spotifyWaiting": ["en": "Waiting for you to allow it in the browser…", "pt": "Esperando você permitir no navegador…", "es": "Esperando que lo permitas en el navegador…"],
        "spotifyBack": ["en": "Done. You can close this tab.", "pt": "Pronto. Pode fechar esta aba.", "es": "Listo. Puedes cerrar esta pestaña."],
        "filesOrganize": ["en": "Tidy %@ (shows first)", "pt": "Organizar %@ (mostra antes)", "es": "Ordenar %@ (muestra antes)"],
        "filesOrganizePlan": ["en": "%@: %ld files into folders", "pt": "%@: %ld arquivos para pastas", "es": "%@: %ld archivos a carpetas"],
        "filesDuplicates": ["en": "Find duplicates in %@", "pt": "Achar repetidos em %@", "es": "Buscar duplicados en %@"],
        "filesDuplicatesPlan": ["en": "%ld repeated copies (%@) in %@. One of each stays; these go to the Trash:", "pt": "%ld cópias repetidas (%@) em %@. Fica uma de cada; estas vão para o Lixo:", "es": "%ld copias repetidas (%@) en %@. Queda una de cada; estas van a la Papelera:"],
        "filesDuplicatesNone": ["en": "No repeated files in %@.", "pt": "Nenhum arquivo repetido em %@.", "es": "Ningún archivo repetido en %@."],
        "filesTrash": ["en": "To the Trash: %@", "pt": "Para o Lixo: %@", "es": "A la Papelera: %@"],
        "filesTrashPlan": ["en": "%ld files (%@) to the Trash:", "pt": "%ld arquivos (%@) para o Lixo:", "es": "%ld archivos (%@) a la Papelera:"],
        "filesTrashed": ["en": "In the Trash: %ld files. Nothing was deleted for good.", "pt": "No Lixo: %ld arquivos. Nada foi apagado de vez.", "es": "En la Papelera: %ld archivos. Nada se borró del todo."],
        "filesTrashLeft": ["en": "%ld stayed where they were.", "pt": "%ld ficaram onde estavam.", "es": "%ld se quedaron donde estaban."],
        "filesTrashMany": ["en": "That's more than 200 files. Say a smaller part of “%@”.", "pt": "São mais de 200 arquivos. Diga uma parte menor de “%@”.", "es": "Son más de 200 archivos. Di una parte menor de “%@”."],
        "filesTrashBack": ["en": "I couldn't take them out of the Trash: it was emptied, or macOS didn't allow it. If they're still there, right-click and choose Put Back.", "pt": "Não consegui tirar do Lixo: foi esvaziado ou o macOS não deixou. Se ainda estiver lá, clique com o botão direito e escolha Devolver.", "es": "No pude sacarlos de la Papelera: se vació o macOS no lo permitió. Si siguen allí, clic derecho y Volver a poner."],
        "filesOrganizeAsk": ["en": "Or say “confirm”. It can be undone.", "pt": "Ou diga “confirma”. Dá para desfazer.", "es": "O di “confirmar”. Se puede deshacer."],
        "filesOrganizeNothing": ["en": "Nothing to tidy in %@.", "pt": "Nada para organizar em %@.", "es": "Nada que ordenar en %@."],
        "filesOrganizeProject": ["en": "“%@” looks like a project: moving its files could break it, so I left it alone.", "pt": "“%@” parece um projeto: mover os arquivos poderia quebrá-lo, então não mexi.", "es": "“%@” parece un proyecto: mover sus archivos podría romperlo, así que no lo toqué."],
        "filesOrganizeDenied": ["en": "I have no access to “%@”. macOS may have asked: allow it and try again.", "pt": "Não tenho acesso a “%@”. O macOS pode ter pedido: permita e tente de novo.", "es": "No tengo acceso a “%@”. macOS puede haberlo pedido: permítelo e inténtalo de nuevo."],
        "filesOrganizeDo": ["en": "Move the files", "pt": "Mover os arquivos", "es": "Mover los archivos"],
        "filesOrganizing": ["en": "Tidying…", "pt": "Organizando…", "es": "Ordenando…"],
        "filesOrganized": ["en": "Done: %ld files in place.", "pt": "Pronto: %ld arquivos no lugar.", "es": "Listo: %ld archivos en su sitio."],
        "filesOrganizeLeft": ["en": "%ld stayed: the name was taken or the file is in use.", "pt": "%ld ficaram: nome já usado ou arquivo ocupado.", "es": "%ld quedaron: nombre ocupado o archivo en uso."],
        "filesOrganizeFailed": ["en": "Nothing was moved.", "pt": "Nada foi movido.", "es": "No se movió nada."],
        "filesOrganizeUndoHint": ["en": "To go back later: “undo”.", "pt": "Para voltar depois: “desfaz”.", "es": "Para volver después: “deshacer”."],
        "filesUndo": ["en": "Undo the tidying", "pt": "Desfazer a organização", "es": "Deshacer el orden"],
        "filesUndoing": ["en": "Putting it back…", "pt": "Devolvendo…", "es": "Devolviendo…"],
        "filesUndoBusy": ["en": "I'm still putting the last one back.", "pt": "Ainda estou devolvendo a última.", "es": "Todavía estoy devolviendo la última."],
        "filesUndoNothing": ["en": "There's nothing left to undo.", "pt": "Não há mais nada para desfazer.", "es": "No queda nada por deshacer."],
        "filesUndoPending1": ["en": "1 stayed: its old place is taken, and I never replace a file.", "pt": "1 ficou: o lugar antigo está ocupado, e eu nunca substituo um arquivo.", "es": "1 se quedó: su lugar está ocupado, y nunca reemplazo un archivo."],
        "filesUndoKept1": ["en": "1 new folder stayed: it still holds your files.", "pt": "1 pasta nova ficou: ainda guarda arquivos seus.", "es": "1 carpeta nueva se quedó: aún guarda archivos tuyos."],
        "filesUndoMissing1": ["en": "1 was no longer where I put it.", "pt": "1 já não estava onde eu deixei.", "es": "1 ya no estaba donde lo dejé."],
        "filesUndoPending": ["en": "%ld stayed: their old place is taken, and I never replace a file.", "pt": "%ld ficaram: o lugar antigo está ocupado, e eu nunca substituo um arquivo.", "es": "%ld se quedaron: su lugar está ocupado, y nunca reemplazo un archivo."],
        "filesUndoKept": ["en": "%ld new folders stayed: they still hold your files.", "pt": "%ld pastas novas ficaram: ainda guardam arquivos seus.", "es": "%ld carpetas nuevas se quedaron: aún guardan archivos tuyos."],
        "filesUndoMissing": ["en": "%ld were no longer where I put them.", "pt": "%ld já não estavam onde eu deixei.", "es": "%ld ya no estaban donde los dejé."],
        "filesUndoAgain": ["en": "Once there's room, say \"undo\" again and I'll bring back only those.", "pt": "Quando liberar, diga \u{201C}desfaz\u{201D} de novo e eu devolvo só esses.", "es": "Cuando haya lugar, di \u{201C}deshacer\u{201D} otra vez y devuelvo solo esos."],
        "filesUndone": ["en": "%ld of %ld files are back where they were.", "pt": "%ld de %ld arquivos voltaram ao lugar.", "es": "%ld de %ld archivos volvieron a su sitio."],
        "filesOpen": ["en": "Open %@", "pt": "Abrir %@", "es": "Abrir %@"],
        "filesOthers": ["en": "Bring the others", "pt": "Trazer os outros", "es": "Traer los otros"],
        "filesInside": ["en": "Not by name, but it's written in:", "pt": "Pelo nome não achei, mas aparece escrito em:", "es": "Por el nombre no, pero aparece escrito en:"],
        "filesInsideAsk": ["en": "Say “bring all” to put them on the shelf.", "pt": "Peça “traz todos” para pôr na prateleira.", "es": "Pide “trae todos” para ponerlos en la bandeja."],
        "filesMore": ["en": "Also: %@. Say “the others”.", "pt": "Tem também: %@. Peça “traz os outros”.", "es": "También: %@. Pide “trae los otros”."],
        "filesMove": ["en": "Move %@ to %@", "pt": "Mover %@ para %@", "es": "Mover %@ a %@"],
        "filesMovePlan": ["en": "Move %ld to %@", "pt": "Mover %ld para %@", "es": "Mover %ld a %@"],
        "filesRename": ["en": "Rename %@ to %@", "pt": "Renomear %@ para %@", "es": "Renombrar %@ a %@"],
        "filesRenamePlan": ["en": "Rename: %@", "pt": "Renomear: %@", "es": "Renombrar: %@"],
        "filesCreate": ["en": "Create folder %@", "pt": "Criar pasta %@", "es": "Crear carpeta %@"],
        "filesCreating": ["en": "Creating %@…", "pt": "Criando %@…", "es": "Creando %@…"],
        "filesCreated": ["en": "Folders created: %ld", "pt": "Pastas criadas: %ld", "es": "Carpetas creadas: %ld"],
        "filesUncreated": ["en": "%ld of %ld new folders removed (the ones still empty).", "pt": "%ld de %ld pastas novas removidas (as que seguiam vazias).", "es": "%ld de %ld carpetas nuevas quitadas (las vacías)."],
        "filesNewFolders": ["en": "New: %@", "pt": "Novas: %@", "es": "Nuevas: %@"],
        "filesAndMore": ["en": " and %ld more", "pt": " e mais %ld", "es": " y %ld más"],
        "filesBadName": ["en": "I can't use “%@” as a folder there.", "pt": "Não consigo usar “%@” como pasta ali.", "es": "No puedo usar “%@” como carpeta ahí."],
        "filesTaken": ["en": "“%@” already exists there.", "pt": "“%@” já existe ali.", "es": "“%@” ya existe ahí."],
        "filesWhich": ["en": "From which folder? Say, for example, “move the PDFs from Downloads to…”.", "pt": "De qual pasta? Diga, por exemplo, “move os PDFs de Downloads para…”.", "es": "¿De qué carpeta? Di, por ejemplo, “mueve los PDF de Descargas a…”."],
        "filesLarge": ["en": "Largest files", "pt": "Maiores arquivos", "es": "Archivos más grandes"],
        "filesLargeTitle": ["en": "Taking the most space:", "pt": "O que mais ocupa espaço:", "es": "Lo que más ocupa:"],
        "filesLargeNone": ["en": "No file over 200 MB there.", "pt": "Nenhum arquivo acima de 200 MB ali.", "es": "Ningún archivo de más de 200 MB ahí."],
        "filesList": ["en": "What's in %@", "pt": "O que tem em %@", "es": "Qué hay en %@"],
        "filesListTitle": ["en": "%@: %ld items", "pt": "%@: %ld itens", "es": "%@: %ld elementos"],
        "filesListFolders": ["en": "Folders (%ld): %@", "pt": "Pastas (%ld): %@", "es": "Carpetas (%ld): %@"],
        "filesNone": ["en": "I couldn't find “%@” on this Mac.", "pt": "Não achei “%@” neste Mac.", "es": "No encontré “%@” en este Mac."],
        "filesNoneHint": ["en": "Try another part of the name, or say the folder.", "pt": "Tente outro pedaço do nome ou diga a pasta.", "es": "Prueba otra parte del nombre o di la carpeta."],
        "filesNoShelf": ["en": "The shelf isn't available now.", "pt": "A prateleira não está disponível agora.", "es": "La bandeja no está disponible ahora."],
        "filesBrought": ["en": "On the shelf (%d):", "pt": "Está na prateleira (%d):", "es": "En la bandeja (%d):"],
        "aiStatus_needsKey": ["en": "Paste your API key to use it", "pt": "Cole sua chave de API para usar", "es": "Pega tu clave de API para usarla"],
        "cloudBadKey": ["en": "The API key wasn't accepted. Check Settings → Nusy → Services.", "pt": "A chave de API não foi aceita. Confira em Ajustes → Nusy → Serviços.", "es": "No se aceptó la clave de API. Revisa Ajustes → Nusy → Servicios."],
        "cloudNoCredit": ["en": "Your API account is out of credit or has a billing issue.", "pt": "Sua conta de API está sem crédito ou com pagamento pendente.", "es": "Tu cuenta de API no tiene crédito o tiene un pago pendiente."],
        "cloudBusy": ["en": "The provider is limiting requests. Try again shortly.", "pt": "O provedor limitou os pedidos. Tente daqui a pouco.", "es": "El proveedor limitó las peticiones. Prueba en un rato."],
        "cloudModel": ["en": "The chosen model isn't available to your account.", "pt": "O modelo escolhido não está disponível na sua conta.", "es": "El modelo elegido no está disponible en tu cuenta."],
        "cloudServer": ["en": "The provider is having trouble now.", "pt": "O provedor está com problema agora.", "es": "El proveedor tiene problemas ahora."],
        "cloudOffline": ["en": "No internet to reach the AI. Direct commands still work.", "pt": "Sem internet para falar com a IA. Os comandos diretos continuam funcionando.", "es": "Sin internet para usar la IA. Los comandos directos siguen funcionando."],
        "cloudRefused": ["en": "The model declined this request.", "pt": "O modelo não quis responder a esse pedido.", "es": "El modelo no quiso responder a esta petición."],
        "cloudLimit": ["en": "You reached today's request limit. Change it in Settings → Nusy → Services.", "pt": "Chegou no seu limite de pedidos de hoje. Mude em Ajustes → Nusy → Serviços.", "es": "Llegaste al límite de hoy. Cámbialo en Ajustes → Nusy → Servicios."],
        "cloudOK": ["en": "Connection and model working.", "pt": "Conexão e modelo funcionando.", "es": "Conexión y modelo funcionando."],
        "aiStatus_available": ["en": "Local AI is ready", "pt": "IA local pronta", "es": "IA local lista"],
        "ollamaOffline": ["pt":"O Ollama está desligado. Abra o Ollama ou execute ollama serve.", "en":"Start Ollama or run ollama serve.", "es":"Abre Ollama o ejecuta ollama serve."],
        "ollamaMissing": ["pt":"Modelo ausente no Ollama. Execute ollama pull llama3.2:3b.", "en":"Model missing. Run ollama pull llama3.2:3b.", "es":"Falta el modelo. Ejecuta ollama pull llama3.2:3b."],
        "ollamaReady": ["pt":"Llama 3.2 3B disponível neste Mac.", "en":"Llama 3.2 3B available on this Mac.", "es":"Llama 3.2 3B disponible en este Mac."],
        "ollamaChecking": ["pt":"Verificando o Ollama…", "en":"Checking Ollama…", "es":"Verificando Ollama…"],
        "aiStatus_off": ["en": "Local AI is off", "pt": "IA local desativada", "es": "IA local desactivada"],
        "aiStatus_olderSystem": ["en": "Requires macOS 26 or later", "pt": "Requer macOS 26 ou posterior", "es": "Requiere macOS 26 o posterior"],
        "aiStatus_incompatible": ["en": "This Mac does not support the local model", "pt": "Este Mac não é compatível com o modelo local", "es": "Este Mac no es compatible con el modelo local"],
        "aiStatus_notEnabled": ["en": "Enable Apple Intelligence in System Settings", "pt": "Ative o Apple Intelligence nos Ajustes do Sistema", "es": "Activa Apple Intelligence en Ajustes del Sistema"],
        "aiStatus_downloading": ["en": "Apple’s model is not ready yet", "pt": "O modelo da Apple ainda não está pronto", "es": "El modelo de Apple aún no está listo"],
        "aiStatus_unsupportedLanguage": ["en": "This language is unavailable for the local model", "pt": "Este idioma não está disponível no modelo local", "es": "Este idioma no está disponible en el modelo local"],
        "hearState_starting": ["en": "Starting microphone…", "pt": "Iniciando microfone…", "es": "Iniciando micrófono…"],
        "hearState_listening": ["en": "Listening for “Ei, Nusy”", "pt": "Esperando você chamar “Ei, Nusy”", "es": "Esperando que llames a “Ei, Nusy”"],
        "hearState_paused": ["en": "Listening paused", "pt": "Escuta pausada", "es": "Escucha en pausa"],
        "hearState_recovering": ["en": "Recovering audio…", "pt": "Recuperando o áudio…", "es": "Recuperando el audio…"],
        "hearState_unavailable": ["en": "Listening unavailable", "pt": "Escuta indisponível", "es": "Escucha no disponible"],
        "hearRetrying": ["en": "Reconnecting the microphone and speech recognition.", "pt": "Reconectando o microfone e o reconhecimento de fala.", "es": "Reconectando el micrófono y el reconocimiento de voz."],
        "hearRestart": ["en": "Restart listening", "pt": "Reiniciar escuta", "es": "Reiniciar escucha"],
        "hearTest": ["en": "Test hearing for 20 seconds", "pt": "Testar escuta por 20 segundos", "es": "Probar escucha durante 20 segundos"],
        "hearStopTest": ["en": "Stop test", "pt": "Encerrar teste", "es": "Terminar prueba"],
        "hearLevel": ["en": "Microphone level", "pt": "Nível do microfone", "es": "Nivel del micrófono"],
        "hearNoAudio": ["en": "No audio arriving from the microphone. Try restarting listening.", "pt": "Não está chegando áudio do microfone. Tente reiniciar a escuta.", "es": "No llega audio del micrófono. Intenta reiniciar la escucha."],
        "hearTestHint": ["en": "Say “Ei, Nusy”. This shows what recognition hears; nothing is recorded or saved.", "pt": "Diga “Ei, Nusy”. Aqui aparece o que o reconhecedor entendeu; nada é gravado ou salvo.", "es": "Di “Ei, Nusy”. Aquí aparece lo que entiende el reconocedor; no se graba ni se guarda nada."],
        "hearUnderstood": ["en": "Recognized:", "pt": "Ela está entendendo:", "es": "Está entendiendo:"],
        "nusySounds": ["en": "Nusy’s soft sounds", "pt": "Sons suaves da Nusy", "es": "Sonidos suaves de Nusy"],
        "nusySoundVolume": ["en": "Nusy volume", "pt": "Volume da Nusy", "es": "Volumen de Nusy"],
        "nusySoundCall": ["en": "Called", "pt": "Ao chamar", "es": "Al llamar"],
        "nusySoundComplete": ["en": "Completed", "pt": "Ao concluir", "es": "Al completar"],
        "nusySoundClarify": ["en": "Did not understand", "pt": "Não entendeu", "es": "No entendió"],
        "unitCommand": ["en": "Convert units", "pt": "Converter medidas", "es": "Convertir medidas"],
        "unitInvalid": ["en": "I could not convert those units.", "pt": "Não consegui converter essas medidas.", "es": "No pude convertir esas medidas."],
        "unitHint": ["en": "Try: convert 5 km to meters, or convert 25 Celsius to Fahrenheit.", "pt": "Tente: converter 5 km para metros ou converter 25 Celsius para Fahrenheit.", "es": "Prueba: convertir 5 km a metros o convertir 25 Celsius a Fahrenheit."],
        "randomCommand": ["en": "Draw a number", "pt": "Sortear um número", "es": "Sortear un número"],
        "randomRange": ["en": "From %d to %d", "pt": "De %d a %d", "es": "De %d a %d"],
        "coinCommand": ["en": "Flip a coin", "pt": "Cara ou coroa", "es": "Cara o cruz"],
        "coinHeads": ["en": "Heads", "pt": "Cara", "es": "Cara"],
        "coinTails": ["en": "Tails", "pt": "Coroa", "es": "Cruz"],
        "everydayCommand": ["en": "Talk to Nusy", "pt": "Conversar com a Nusy", "es": "Hablar con Nusy"],
        "everydayGreeting": ["en": "Hi! I’m Nusy. Want to chat, check your Mac or do something?", "pt": "Oi! Sou a Nusy. Quer conversar, ver como está o Mac ou pedir alguma coisa?", "es": "¡Hola! Soy Nusy. ¿Quieres conversar, revisar tu Mac o pedir algo?"],
        "everydayIdentity": ["en": "I’m Nusy, your little companion in the notch.", "pt": "Sou a Nusy, sua companhia aqui no notch.", "es": "Soy Nusy, tu compañía aquí en el notch."],
        "everydayCalling": ["en": "You can call me Nusy — pronounced noo-zee. Say “Ei, Nusy”, then your request.", "pt": "Pode me chamar de Nusy — fala-se núzi. Diga “Ei, Nusy” e depois o que você quer.", "es": "Puedes llamarme Nusy — se pronuncia núsi. Di “Ei, Nusy” y luego lo que necesitas."],
        "everydayGoodbye": ["en": "See you! I’ll be here when you need me.", "pt": "Até mais! Vou ficar por aqui quando precisar de mim.", "es": "¡Hasta luego! Estaré aquí cuando me necesites."],
        "weatherCommand": ["en": "Check the weather", "pt": "Consultar previsão do tempo", "es": "Consultar el tiempo"],
        "weatherCityLabel": ["en": "City for weather", "pt": "Cidade para a previsão do tempo", "es": "Ciudad para el pronóstico"],
        "weatherCityPlaceholder": ["en": "City, state, country (e.g. São Paulo, SP, BR)", "pt": "Cidade, estado, país (ex.: São Paulo, SP, BR)", "es": "Ciudad, región, país (ej.: Madrid, ES)"],
        "weatherPrivacy": ["en": "Only when you ask about weather, the city and its coordinates are sent to Open-Meteo. Your speech and precise device location are not sent.", "pt": "Só quando você pergunta sobre o tempo, a cidade e suas coordenadas são consultadas no Open-Meteo. Sua fala e a localização precisa do aparelho não são enviadas.", "es": "Solo al preguntar por el tiempo se consultan la ciudad y sus coordenadas en Open-Meteo. No se envían tu voz ni la ubicación precisa del dispositivo."],
        "weatherNeedCity": ["en": "Which city should I check?", "pt": "De qual cidade você quer saber?", "es": "¿Qué ciudad quieres consultar?"],
        "weatherNeedCityHint": ["en": "Say: weather in São Paulo, SP, BR. Or: my city is São Paulo, SP, BR.", "pt": "Diga: “previsão do tempo em São Paulo, SP, BR”. Ou: “minha cidade é São Paulo, SP, BR”.", "es": "Di: pronóstico del tiempo en Madrid, ES. O: mi ciudad es Madrid, ES."],
        "weatherSaveCommand": ["en": "Set my weather city", "pt": "Salvar minha cidade para a previsão", "es": "Guardar mi ciudad para el pronóstico"],
        "weatherSaved": ["en": "I’ll use %@ for your weather questions.", "pt": "Vou usar %@ quando você perguntar sobre o tempo.", "es": "Usaré %@ cuando preguntes por el tiempo."],
        "weatherCityHint": ["en": "Include the city, state/region and country code to distinguish places with the same name.", "pt": "Informe cidade, estado e país para diferenciar lugares com o mesmo nome. Ex.: Campo Grande, MS, BR.", "es": "Indica ciudad, región y país para diferenciar lugares con el mismo nombre."],
        "weatherLoading": ["en": "Checking the weather for %@…", "pt": "Consultando a previsão para %@…", "es": "Consultando el pronóstico para %@…"],
        "weatherAmbiguous": ["en": "I found more than one city. Which one?", "pt": "Encontrei mais de uma cidade. Qual delas?", "es": "Encontré más de una ciudad. ¿Cuál?"],
        "weatherCityMissing": ["en": "I could not find the city %@.", "pt": "Não encontrei a cidade %@.", "es": "No encontré la ciudad %@."],
        "weatherUnavailable": ["en": "I could not get the weather right now.", "pt": "Não consegui consultar a previsão agora.", "es": "No pude consultar el pronóstico ahora."],
        "weatherTryLater": ["en": "Check your connection and try again. I won’t guess the weather.", "pt": "Verifique a conexão e tente de novo. Não vou adivinhar o tempo.", "es": "Revisa la conexión e inténtalo otra vez. No voy a adivinar el tiempo."],
        "weatherNow": ["en": "Now: %@ °C.", "pt": "Agora: %@ °C.", "es": "Ahora: %@ °C."],
        "weatherRange": ["en": "Low %@ °C; high %@ °C.", "pt": "Mínima de %@ °C e máxima de %@ °C.", "es": "Mínima de %@ °C y máxima de %@ °C."],
        "weatherTemperatureMissing": ["en": "Temperature forecast unavailable.", "pt": "Previsão de temperatura indisponível.", "es": "Pronóstico de temperatura no disponible."],
        "weatherRain": ["en": "Chance of rain: %@%%. It’s a forecast, not a certainty.", "pt": "Chance de chuva: %@%%. É uma previsão, pode mudar.", "es": "Probabilidad de lluvia: %@%%. Es un pronóstico, puede cambiar."],
        "weatherRainMissing": ["en": "Rain probability unavailable.", "pt": "Probabilidade de chuva indisponível.", "es": "Probabilidad de lluvia no disponible."],
        "weatherSource": ["en": "Open-Meteo · checked at %@.", "pt": "Open-Meteo · consultado às %@.", "es": "Open-Meteo · consultado a las %@."],
        "weatherDay": ["en": "%@ in %@", "pt": "%@ em %@", "es": "%@ en %@"],
        "weatherWeek": ["en": "Next %ld days in %@", "pt": "Próximos %ld dias em %@", "es": "Próximos %ld días en %@"],
        "weatherWeekend": ["en": "Weekend in %@", "pt": "Fim de semana em %@", "es": "Fin de semana en %@"],
        "weatherNextWeek": ["en": "Next week in %@", "pt": "Semana que vem em %@", "es": "Próxima semana en %@"],
        "weatherWeekDry": ["en": "No day with much chance of rain.", "pt": "Nenhum dia com muita chance de chuva.", "es": "Ningún día con mucha probabilidad de lluvia."],
        "weatherWeekAllRain": ["en": "Rain is likely every day.", "pt": "Deve chover todos os dias.", "es": "Es probable que llueva todos los días."],
        "weatherWeekRain": ["en": "Rain is more likely: %@.", "pt": "Mais chance de chuva: %@.", "es": "Más probabilidad de lluvia: %@."],
        "weatherWeekChance": ["en": "rain %@", "pt": "chuva %@", "es": "lluvia %@"],
        "weatherTooFar": ["en": "That day is too far for a forecast.", "pt": "Esse dia está longe demais para uma previsão.", "es": "Ese día está demasiado lejos para un pronóstico."],
        "weatherToday": ["en": "Today in %@", "pt": "Hoje em %@", "es": "Hoy en %@"],
        "weatherTomorrow": ["en": "Tomorrow in %@", "pt": "Amanhã em %@", "es": "Mañana en %@"],
        "nusyWakeHint": ["en": "Say “Ei, Nusy (noo-zee), open Spotify” in any voice, deep or high. The microphone stays on (its orange dot shows) and uses some battery; what you say is understood on your Mac and never sent anywhere.",
                         "pt": "Diga “Ei, Nusy (núzi), abre o Spotify”, com qualquer voz, grave ou aguda. O microfone fica ligado (a bolinha laranja aparece) e gasta um pouco de bateria; o que você fala é entendido no seu Mac e nunca é enviado.",
                         "es": "Di “Ei, Nusy (núsi), abre Spotify”, con cualquier voz, grave o aguda. El micrófono queda encendido (se ve el punto naranja) y usa algo de batería; lo que dices se entiende en tu Mac y nunca se envía."],
        "nusyExpression.idle": ["en": "Nusy, resting", "pt": "Nusy, em repouso", "es": "Nusy, en reposo"],
        "nusyExpression.listening": ["en": "Nusy, listening", "pt": "Nusy, ouvindo", "es": "Nusy, escuchando"],
        "nusyExpression.thinking": ["en": "Nusy, processing", "pt": "Nusy, processando", "es": "Nusy, procesando"],
        "nusyExpression.answering": ["en": "Nusy, answering", "pt": "Nusy, respondendo", "es": "Nusy, respondiendo"],
        "nusyExpression.happy": ["en": "Nusy, happy", "pt": "Nusy, feliz", "es": "Nusy, feliz"],
        "nusyExpression.confused": ["en": "Nusy, needs attention", "pt": "Nusy, precisa de atenção", "es": "Nusy, necesita atención"],
        "teachManage": ["en": "Manage learned forms", "pt": "Gerenciar jeitos ensinados", "es": "Gestionar formas enseñadas"],
        "teachDelete": ["en": "Delete “%@”", "pt": "Excluir “%@”", "es": "Eliminar “%@”"],
        "teachAmbiguous": ["en": "If Nusy is heard as “no”, say the name, pause, then give the command. Deleting a learned form keeps the default name working.", "pt": "Se Nusy for entendido como “não”, diga o nome, faça uma pausa e só então dê o comando. Excluir um jeito ensinado mantém o nome padrão funcionando.", "es": "Si Nusy se entiende como “no”, di el nombre, haz una pausa y después da la orden. Eliminar una forma conserva el nombre predeterminado."],
        "teachInterrupted": ["en": "Teaching was interrupted by sleep, session lock or an audio change. Try again.", "pt": "O treino foi interrompido por repouso, bloqueio da sessão ou mudança no áudio. Tente de novo.", "es": "El aprendizaje se interrumpió por reposo, bloqueo o cambio de audio. Inténtalo de nuevo."],
        "healthCommand": ["en": "Check how my Mac is doing", "pt": "Ver como está meu Mac", "es": "Ver cómo está mi Mac"],
        "healthOK": ["en": "Hi! I’m responding, and I found no alerts in this quick Mac check.", "pt": "Oi! Por aqui estou respondendo, e não vi alertas nesta checagem rápida do Mac.", "es": "¡Hola! Estoy respondiendo y no vi alertas en esta revisión rápida del Mac."],
        "healthWarning": ["en": "I’m responding, but I noticed something on your Mac that needs attention:", "pt": "Por aqui estou respondendo, mas vi algo no Mac que merece atenção:", "es": "Estoy respondiendo, pero vi algo en el Mac que necesita atención:"],
        "healthPartial": ["en": "I’m responding, but I couldn’t check all the Mac indicators.", "pt": "Estou respondendo, mas não consegui consultar todos os indicadores do Mac.", "es": "Estoy respondiendo, pero no pude consultar todos los indicadores del Mac."],
        "healthThermal": ["en": "Temperature", "pt": "Temperatura", "es": "Temperatura"],
        "healthDisk": ["en": "Disk space", "pt": "Espaço em disco", "es": "Espacio en disco"],
        "healthMemory": ["en": "Memory pressure", "pt": "Pressão de memória", "es": "Presión de memoria"],
        "healthBattery": ["en": "Battery", "pt": "Bateria", "es": "Batería"],
        "healthUnavailable": ["en": "%@: unavailable.", "pt": "%@: indisponível.", "es": "%@: no disponible."],
        "healthThermalOK": ["en": "Temperature: within normal limits.", "pt": "Temperatura: dentro do normal.", "es": "Temperatura: dentro de lo normal."],
        "healthWarm": ["en": "Temperature: slightly elevated.", "pt": "Temperatura: um pouco elevada.", "es": "Temperatura: algo elevada."],
        "healthHot": ["en": "Temperature: high; let the Mac cool down.", "pt": "Temperatura: alta; deixe o Mac esfriar.", "es": "Temperatura: alta; deja enfriar el Mac."],
        "healthDiskOK": ["en": "Disk: %@ available on your user volume.", "pt": "Disco: %@ disponíveis no volume do usuário.", "es": "Disco: %@ disponibles en el volumen del usuario."],
        "healthDiskLow": ["en": "Disk: only %@ available; consider freeing space.", "pt": "Disco: só %@ disponíveis; vale liberar espaço.", "es": "Disco: solo %@ disponibles; conviene liberar espacio."],
        "healthMemoryOK": ["en": "Memory pressure: normal.", "pt": "Pressão de memória: normal.", "es": "Presión de memoria: normal."],
        "healthMemoryHigh": ["en": "Memory pressure: high; consider closing unused apps.", "pt": "Pressão de memória: alta; considere fechar apps sem uso.", "es": "Presión de memoria: alta; considera cerrar apps sin uso."],
        "healthBatteryOK": ["en": "Battery: %ld%%.", "pt": "Bateria: %ld%%.", "es": "Batería: %ld%%."],
        "healthBatteryLow": ["en": "Battery: %ld%%; connect the charger.", "pt": "Bateria: %ld%%; conecte o carregador.", "es": "Batería: %ld%%; conecta el cargador."],
        "healthVoiceOK": ["en": "Listening: permissions and local recognition available.", "pt": "Escuta: permissões e reconhecimento local disponíveis.", "es": "Escucha: permisos y reconocimiento local disponibles."],
        "healthVoiceProblem": ["en": "Listening: check microphone/speech permissions and local Dictation.", "pt": "Escuta: confira as permissões de microfone/fala e o Ditado local.", "es": "Escucha: revisa los permisos de micrófono/voz y el Dictado local."],
        "healthVoiceOff": ["en": "Listening for the name is disabled.", "pt": "A escuta pelo nome está desligada.", "es": "La escucha del nombre está desactivada."],
        "healthScope": ["en": "Quick check only; it does not test hardware or scan for malware.", "pt": "Checagem rápida; não testa hardware nem procura malware.", "es": "Revisión rápida; no prueba hardware ni busca malware."],
        "teachStart": ["en": "Teach it how I say “Ei, Nusy”", "pt": "Ensinar meu jeito de falar “Ei, Nusy”", "es": "Enseñarle cómo digo “Ei, Nusy”"],
        "teachAuthorizing": ["en": "Allow microphone and speech access to begin.", "pt": "Permita o microfone e o reconhecimento de fala para começar.", "es": "Permite el micrófono y el reconocimiento de voz para empezar."],
        "teachRetry": ["en": "Try again", "pt": "Tentar de novo", "es": "Intentar de nuevo"],
        "teachSay": ["en": "Say “Ei, Nusy” (%ld of %ld)", "pt": "Diga “Ei, Nusy” (%ld de %ld)", "es": "Di “Ei, Nusy” (%ld de %ld)"],
        "teachHint": ["en": "Say only “Ei, Nusy” (noo-zee), then pause. Repeat five times. Only the transcriptions are saved on this Mac.", "pt": "Diga só “Ei, Nusy” (núzi) e faça uma pausa. Repita cinco vezes. Só as transcrições ficam salvas neste Mac.", "es": "Di solo “Ei, Nusy” (núsi) y haz una pausa. Repite cinco veces. Solo se guardan las transcripciones en este Mac."],
        "teachMissed": ["en": "Didn't hear it — once more", "pt": "Não ouvi — de novo", "es": "No lo oí — otra vez"],
        "teachDone": ["en": "Learned your way of saying it", "pt": "Aprendi seu jeito de falar", "es": "Aprendí tu forma de decirlo"],
        "teachLearned": ["en": "It will now also answer to:", "pt": "Agora também atende por:", "es": "Ahora también responde a:"],
        "teachAgain": ["en": "Teach more", "pt": "Ensinar mais", "es": "Enseñar más"],
        "teachKnown": ["en": "%ld ways learned", "pt": "%ld jeitos aprendidos", "es": "%ld formas aprendidas"],
        "teachForget": ["en": "Forget all", "pt": "Esquecer todos", "es": "Olvidar todas"],
        "youtubeSearchCommand": ["en": "Search YouTube for %@", "pt": "Pesquisar %@ no YouTube", "es": "Buscar %@ en YouTube"],
        "ytMusicSearch": ["en": "Search YouTube Music for %@", "pt": "Buscar %@ no YouTube Music", "es": "Buscar %@ en YouTube Music"],
        "ytMusicOpened": ["en": "Opened in YouTube Music. Pick it there to play.", "pt": "Aberto no YouTube Music. Escolha lá para tocar.", "es": "Abierto en YouTube Music. Elígelo ahí para reproducir."],
        "youtubeSearchOpened": ["en": "YouTube search opened.", "pt": "Pesquisa aberta no YouTube.", "es": "Búsqueda abierta en YouTube."],
        "mathCommand": ["en": "Calculate %@", "pt": "Calcular %@", "es": "Calcular %@"],
        "mathZero": ["en": "You cannot divide by zero.", "pt": "Não dá para dividir por zero.", "es": "No se puede dividir por cero."],
        "mathInvalid": ["en": "I couldn’t calculate that expression.", "pt": "Não consegui calcular essa expressão.", "es": "No pude calcular esa expresión."],
        "agendaConfirmRemind": ["en": "Make a reminder: “%@”?", "pt": "Criar o lembrete “%@”?", "es": "¿Crear el recordatorio “%@”?"],
        "agendaCreateReminder": ["en": "Make reminder", "pt": "Criar lembrete", "es": "Crear recordatorio"],
        "mathRoot": ["en": "A negative number has no real square root.", "pt": "Número negativo não tem raiz quadrada real.", "es": "Un número negativo no tiene raíz cuadrada real."],
        "mathHint": ["en": "Try “12 × 8”, “2 to the power of 10”, “square root of 144” or “15% of 200”.", "pt": "Tente “12 vezes 8”, “2 elevado a 10”, “raiz quadrada de 144” ou “15% de 200”.", "es": "Prueba “12 × 8”, “2 elevado a 10”, “raíz cuadrada de 144” o “15% de 200”."],
        "appNotFound": ["en": "I couldn’t find %@.", "pt": "Não encontrei %@.", "es": "No encontré %@."],
        "appNameHint": ["en": "Use the app name shown in Applications, or the name of one of your launcher items.", "pt": "Use o nome que aparece em Aplicativos ou o nome de um atalho do seu lançador.", "es": "Usa el nombre de Aplicaciones o el de un acceso de tu lanzador."],
        "cmd.help": ["en": "More examples", "pt": "Mais exemplos", "es": "Más ejemplos"],
        "commandHelpTitle": ["en": "Try asking naturally:", "pt": "Pode pedir do seu jeito:", "es": "Puedes pedirlo así:"],
        "commandHelpBody": ["en": "• Play on Spotify\n• Open Safari\n• Open YouTube and search guitar lessons\n• Search Beyoncé on Spotify\n• Calculate 12 × 8\n• 15% de 200\nSpotify play resumes its queue; song searches show results to choose from.", "pt": "• Dá play no Spotify\n• Abrir o aplicativo Safari\n• Abrir YouTube e pesquisar aulas de violão\n• Pesquisar Beyoncé no Spotify\n• Faça uma conta de 12 vezes 8\n• Quanto é 15% de 200\n• Converter 25 Celsius para Fahrenheit\n• Sortear número de 1 a 10\n• Cara ou coroa\n• Qual seu nome?\n• Vai chover amanhã em São Paulo, SP, BR?\nPlay retoma a fila do Spotify; buscas por música mostram resultados para escolher.", "es": "• Play en Spotify\n• Abrir Safari\n• Abrir YouTube y buscar clases de guitarra\n• Buscar Beyoncé en Spotify\n• 12 × 8\n• 15% de 200\nPlay reanuda la cola; las búsquedas muestran resultados para elegir."],
        "commandOpened": ["en": "Opened %@.", "pt": "%@ aberto.", "es": "%@ abierto."],
        "commandOpenFailed": ["en": "Could not open %@.", "pt": "Não consegui abrir %@.", "es": "No pude abrir %@."],
        "webSearchOpened": ["en": "Google search opened.", "pt": "Pesquisa aberta no Google.", "es": "Búsqueda abierta en Google."],
        "commandSearchFailed": ["en": "Could not open the search.", "pt": "Não consegui abrir a pesquisa.", "es": "No pude abrir la búsqueda."],
        "commandUnsupported": ["en": "Please repeat the request", "pt": "Repita o pedido, por favor", "es": "Repite la petición, por favor"],
        "musicPlay": ["en": "Play %@", "pt": "Tocar %@", "es": "Poner %@"],
        "musicLooking": ["en": "Looking for %@…", "pt": "Procurando %@…", "es": "Buscando %@…"],
        "musicPlaying": ["en": "Playing: %@", "pt": "Tocando: %@", "es": "Suena: %@"],
        "musicSearchInstead": ["en": "I couldn't play “%@” directly, so I opened its search in Spotify.", "pt": "Não consegui tocar “%@” direto, então abri a busca no Spotify.", "es": "No pude poner “%@” directamente y abrí la búsqueda en Spotify."],
        "spotifySearchCommand": ["en": "Search Spotify for %@", "pt": "Pesquisar %@ no Spotify", "es": "Buscar %@ en Spotify"],
        "spotifySearchOpened": ["en": "Spotify search opened.", "pt": "Pesquisa aberta no Spotify.", "es": "Búsqueda abierta en Spotify."],
        "spotifyChooseTrack": ["en": "Choose a track in the results to play it.", "pt": "Escolha uma faixa nos resultados para tocar.", "es": "Elige una canción en los resultados para reproducirla."],
        "spotifyPlayCommand": ["en": "Open Spotify and resume playback", "pt": "Abrir Spotify e retomar a reprodução", "es": "Abrir Spotify y reanudar la reproducción"],
        "spotifyMissing": ["en": "Spotify is not installed on this Mac.", "pt": "O Spotify não está instalado neste Mac.", "es": "Spotify no está instalado en este Mac."],
        "spotifyStarting": ["en": "Starting Spotify…", "pt": "Iniciando o Spotify…", "es": "Iniciando Spotify…"],
        "spotifyPlayFailed": ["en": "Could not start playback.\nChoose a track in Spotify.", "pt": "Não consegui iniciar a reprodução.\nEscolha uma faixa no Spotify.", "es": "No pude iniciar la reproducción.\nElige una canción en Spotify."],
        "spotifyPlaying": ["en": "Playing: %@", "pt": "Reproduzindo: %@", "es": "Reproduciendo: %@"],
        "spotifyAutomationDenied": ["en": "Allow NotchUser to control Spotify in System Settings → Privacy → Automation.", "pt": "Permita ao NotchUser controlar o Spotify em Ajustes do Sistema → Privacidade → Automação.", "es": "Permite a NotchUser controlar Spotify en Ajustes del Sistema → Privacidad → Automatización."],
        "wakeOK": ["en": "OK, on it", "pt": "Ok, executando", "es": "Vale, en ello"],
        "wakeUnknown": ["en": "I didn’t quite understand.\nCould you repeat that?", "pt": "Não entendi muito bem.\nPoderia repetir?", "es": "No entendí bien.\n¿Puedes repetir?"],
        "wakeNoDevice": ["en": "Listening for “Ei, Nusy” needs speech on this Mac for your language (System Settings → Keyboard → Dictation).",
                         "pt": "Ouvir “Ei, Nusy” precisa do reconhecimento de fala no Mac para o seu idioma (Ajustes do Sistema → Teclado → Ditado).",
                         "es": "Escuchar “Ei, Nusy” necesita el reconocimiento de voz en el Mac para tu idioma (Ajustes del Sistema → Teclado → Dictado)."],
        "nusyShow": ["en": "Show Nusy", "pt": "Mostrar a Nusy", "es": "Mostrar a Nusy"],
        "nusyPlace": ["en": "Where", "pt": "Onde", "es": "Dónde"],
        "nplace.notch": ["en": "In the notch", "pt": "No notch", "es": "En el notch"],
        "nplace.floating": ["en": "Anywhere on screen", "pt": "Solto na tela", "es": "Libre en la pantalla"],
        "nusyClick": ["en": "Click Nusy to give a command", "pt": "Clicar na Nusy para dar um comando", "es": "Clic en Nusy para dar una orden"],
        "nusyClickHelp": ["en": "Click to give a command", "pt": "Clique para dar um comando", "es": "Haz clic para dar una orden"],
        "nusyFloatHelp": ["en": "Drag to move · click to give a command", "pt": "Arraste para mover · clique para dar um comando", "es": "Arrastra para mover · haz clic para dar una orden"],
        "nusyFloatHint": ["en": "A small pill above your windows: drag it anywhere, it remembers where.", "pt": "Uma pilulazinha por cima das janelas: arraste para onde quiser, ela lembra o lugar.", "es": "Una pastillita sobre tus ventanas: arrástrala a donde quieras, recuerda el sitio."],
        "nusyNarrowHint": ["en": "At the minimum there's no room for Nusy, so it leaves the closed notch.", "pt": "No tamanho mínimo não cabe a Nusy, e ela sai do notch fechado.", "es": "En el tamaño mínimo Nusy no cabe y sale del notch cerrado."],
        "nusyNarrowOut": ["en": "The side pieces are at the minimum, so Nusy left the closed notch. It still hears and answers you. Make them a little bigger to bring it back.", "pt": "As abas estão no mínimo, então a Nusy saiu do notch fechado. Ela continua ouvindo e respondendo. Aumente um pouco para ela voltar.", "es": "Los lados están al mínimo, así que Nusy salió del notch cerrado. Sigue escuchando y respondiendo. Agrándalos un poco para que vuelva."],
        "nusySide": ["en": "Side", "pt": "Lado", "es": "Lado"],
        "nusyMotion": ["en": "Animation", "pt": "Animação", "es": "Animación"],
        "nusyFollow": ["en": "Follow the cursor", "pt": "Acompanhar o cursor", "es": "Seguir el cursor"],
        "nusy.dark": ["en": "Nusy Dark", "pt": "Nusy Dark", "es": "Nusy Dark"],
        "nusy.light": ["en": "Nusy Light", "pt": "Nusy Light", "es": "Nusy Light"],
        "side.left": ["en": "Left", "pt": "Esquerda", "es": "Izquierda"],
        "side.right": ["en": "Right", "pt": "Direita", "es": "Derecha"],
        "side.auto": ["en": "Automatic", "pt": "Automático", "es": "Automático"],
        "nmotion.off": ["en": "Off", "pt": "Desligada", "es": "Desactivada"],
        "nmotion.soft": ["en": "Gentle", "pt": "Suave", "es": "Suave"],
        "nmotion.normal": ["en": "Normal", "pt": "Normal", "es": "Normal"],
        "voiceListening": ["en": "Listening…", "pt": "Ouvindo…", "es": "Escuchando…"],
        "voiceHelp": ["en": "Speak (or press ⌃⌥K again)", "pt": "Falar (ou aperte ⌃⌥K de novo)", "es": "Hablar (o pulsa ⌃⌥K otra vez)"],
        "voiceNoSpeech": ["en": "Speech recognition isn't allowed: turn it on for NotchUser in System Settings → Privacy.", "pt": "O reconhecimento de fala não está permitido: ligue para o NotchUser em Ajustes do Sistema → Privacidade.", "es": "El reconocimiento de voz no está permitido: actívalo para NotchUser en Ajustes del Sistema → Privacidad."],
        "voiceNoMic": ["en": "The microphone isn't allowed: turn it on for NotchUser in System Settings → Privacy.", "pt": "O microfone não está permitido: ligue para o NotchUser em Ajustes do Sistema → Privacidade.", "es": "El micrófono no está permitido: actívalo para NotchUser en Ajustes del Sistema → Privacidad."],
        "voiceUnavailable": ["en": "Speech recognition isn't available right now for this language.", "pt": "O reconhecimento de fala não está disponível agora para este idioma.", "es": "El reconocimiento de voz no está disponible ahora para este idioma."],
        "cmd.menu": ["en": "Command…", "pt": "Comando…", "es": "Comando…"],
        "cmd.send": ["en": "Send", "pt": "Enviar", "es": "Enviar"],
        "cmd.placeholder": ["en": "Open an app, calculate… or type ?", "pt": "Peça um app, uma conta… ou digite ?", "es": "Abre una app, calcula… o escribe ?"],
        "cmd.close": ["en": "Quit %@", "pt": "Fechar %@", "es": "Cerrar %@"],
        "cmd.date": ["en": "Today's date", "pt": "Que dia é hoje", "es": "La fecha de hoy"],
        "cmd.time": ["en": "The time", "pt": "Que horas são", "es": "La hora"],
        "cmd.song": ["en": "What's playing", "pt": "O que está tocando", "es": "Qué suena"],
        "cmd.battery": ["en": "Battery", "pt": "Bateria", "es": "Batería"],
        "cmd.timeLeft": ["en": "Time left on the timer", "pt": "Quanto falta no timer", "es": "Cuánto falta"],
        "cmd.thanks": ["en": "You're welcome", "pt": "De nada", "es": "De nada"],
        "cmd.welcome": ["en": "Anytime!", "pt": "Por nada!", "es": "¡Cuando quieras!"],
        "cmd.louder": ["en": "Louder", "pt": "Aumentar o volume", "es": "Subir el volumen"],
        "cmd.quieter": ["en": "Quieter", "pt": "Abaixar o volume", "es": "Bajar el volumen"],
        "cmd.nothingPlaying": ["en": "Nothing is playing", "pt": "Nada tocando", "es": "No suena nada"],
        "cmd.noBattery": ["en": "No battery on this Mac", "pt": "Este Mac não tem bateria", "es": "Este Mac no tiene batería"],
        "cmd.noTimer": ["en": "No timer running", "pt": "Nenhum timer rodando", "es": "Ningún temporizador"],
        "cmd.left": ["en": "left", "pt": "restantes", "es": "restantes"],
        "cmd.open": ["en": "Open %@", "pt": "Abrir %@", "es": "Abrir %@"],
        "cmd.runShortcut": ["en": "Run the Shortcut “%@”", "pt": "Rodar o Atalho “%@”", "es": "Ejecutar el Atajo “%@”"],
        "cmd.timer": ["en": "Timer for %@", "pt": "Timer de %@", "es": "Temporizador de %@"],
        "cmd.awake": ["en": "Keep awake: %@", "pt": "Manter acordado: %@", "es": "Mantener despierto: %@"],
        "cmd.next": ["en": "Next song", "pt": "Próxima música", "es": "Siguiente canción"],
        "cmd.previous": ["en": "Previous song", "pt": "Música anterior", "es": "Canción anterior"],
        "cmd.pause": ["en": "Pause the music", "pt": "Pausar a música", "es": "Pausar la música"],
        "cmd.play": ["en": "Play the music", "pt": "Tocar a música", "es": "Reproducir la música"],
        "cmd.volume": ["en": "Volume %ld%%", "pt": "Volume %ld%%", "es": "Volumen %ld%%"],
        "cmd.note": ["en": "Note: %@", "pt": "Anotar: %@", "es": "Anotar: %@"],
        "cmd.noted": ["en": "Added to your note", "pt": "Anotado na nota rápida", "es": "Añadido a tu nota"],
        "cmd.search": ["en": "Search “%@”", "pt": "Pesquisar “%@”", "es": "Buscar “%@”"],
        "timerOther": ["en": "Other…", "pt": "Outro tempo…", "es": "Otro tiempo…"],
        "timerOtherTitle": ["en": "How long?", "pt": "Quanto tempo?", "es": "¿Cuánto tiempo?"],
        "timerOtherHint": ["en": "Minutes, or something like 90s, 1h30m, 2:30.", "pt": "Em minutos, ou algo como 90s, 1h30m, 2:30.", "es": "En minutos, o algo como 90s, 1h30m, 2:30."],
        "cancel": ["en": "Cancel", "pt": "Cancelar", "es": "Cancelar"],
        "timerStart": ["en": "Start", "pt": "Começar", "es": "Empezar"],
        "timerAgain": ["en": "Again: %@", "pt": "De novo: %@", "es": "Otra vez: %@"],
        "styleTitle": ["en": "Style", "pt": "Estilo", "es": "Estilo"],
        "color.red": ["en": "Red", "pt": "Vermelho", "es": "Rojo"],
        "color.orange": ["en": "Orange", "pt": "Laranja", "es": "Naranja"],
        "color.yellow": ["en": "Yellow", "pt": "Amarelo", "es": "Amarillo"],
        "color.green": ["en": "Green", "pt": "Verde", "es": "Verde"],
        "color.teal": ["en": "Teal", "pt": "Ciano", "es": "Cian"],
        "color.blue": ["en": "Blue", "pt": "Azul", "es": "Azul"],
        "color.purple": ["en": "Purple", "pt": "Roxo", "es": "Morado"],
        "color.pink": ["en": "Pink", "pt": "Rosa", "es": "Rosa"],
        "color.white": ["en": "White", "pt": "Branco", "es": "Blanco"],
        "groupScreen": ["en": "Screen", "pt": "Tela", "es": "Pantalla"],
        "groupWork": ["en": "Work", "pt": "Trabalho", "es": "Trabajo"],
        "groupSound": ["en": "Sound", "pt": "Som", "es": "Sonido"],
        "groupSystem": ["en": "System", "pt": "Sistema", "es": "Sistema"],
        "checkNow": ["en": "Check for updates", "pt": "Verificar atualizações", "es": "Buscar actualizaciones"],
        "upToDate": ["en": "You're up to date", "pt": "Você está na versão mais recente", "es": "Estás al día"],
        "checkFailed": ["en": "Couldn't check for updates", "pt": "Não deu para verificar atualizações", "es": "No se pudo buscar actualizaciones"],
        "timer": ["en": "Timer", "pt": "Timer", "es": "Temporizador"],
        "timerMinutes": ["en": "%ld minutes", "pt": "%ld minutos", "es": "%ld minutos"],
        "timerCancel": ["en": "Cancel the timer", "pt": "Cancelar o timer", "es": "Cancelar el temporizador"],
        "timerDone": ["en": "Time's up", "pt": "Tempo esgotado", "es": "Se acabó el tiempo"],
        "batteryCharging": ["en": "Charging", "pt": "Carregando", "es": "Cargando"],
        "batteryUnplugged": ["en": "On battery", "pt": "Na bateria", "es": "Con batería"],
        "batteryLow": ["en": "Battery low", "pt": "Bateria fraca", "es": "Batería baja"],
        "batteryFull": ["en": "Fully charged", "pt": "Bateria carregada", "es": "Batería cargada"],
        "addonBattery": ["en": "Battery and charger notes", "pt": "Avisos de bateria e carregador", "es": "Avisos de batería y cargador"],
        "addonBatteryHint": ["en": "A short note when the charger goes in or out, at 20% and 10%, and when it's full.",
                             "pt": "Um aviso curto ao plugar ou desplugar o carregador, em 20% e 10%, e quando carrega tudo.",
                             "es": "Un aviso corto al conectar o quitar el cargador, al 20 % y 10 %, y cuando está llena."],
        "addonOpenKey": ["en": "Open the notch from the keyboard (⌃⌥N)", "pt": "Abrir o notch pelo teclado (⌃⌥N)", "es": "Abrir el notch con el teclado (⌃⌥N)"],
        "addonOpenKeyHint": ["en": "⌃⌥N opens the notch without the mouse; press it again to close.",
                             "pt": "⌃⌥N abre o notch sem o mouse; aperte de novo para fechar.",
                             "es": "⌃⌥N abre el notch sin el ratón; púlsalo de nuevo para cerrar."],
        "break": ["en": "Break", "pt": "Pausa", "es": "Descanso"],
        "focusCycle": ["en": "Focus · cycle %ld of %ld", "pt": "Foco · ciclo %ld de %ld", "es": "Enfoque · ciclo %ld de %ld"],
        "openFoco": ["en": "Open Foco", "pt": "Abrir o Foco", "es": "Abrir Foco"],
        "openApp": ["en": "Open %@", "pt": "Abrir %@", "es": "Abrir %@"],
        "showApp": ["en": "Show %@", "pt": "Mostrar %@", "es": "Mostrar %@"],
        "openToControl": ["en": "Open %@ to control it", "pt": "Abra %@ para controlar", "es": "Abre %@ para controlarlo"],
        // Shelf item menu
        "text": ["en": "Text", "pt": "Texto", "es": "Texto"],
        "shelfLinkNamed": ["en": "Link: %@, on %@", "pt": "Link: %@, em %@", "es": "Enlace: %@, en %@"],
        "shelfLinkSite": ["en": "Link: %@", "pt": "Link: %@", "es": "Enlace: %@"],
        "open": ["en": "Open", "pt": "Abrir", "es": "Abrir"],
        "openN": ["en": "Open %ld items", "pt": "Abrir %ld itens", "es": "Abrir %ld elementos"],
        "copyText": ["en": "Copy text", "pt": "Copiar texto", "es": "Copiar texto"],
        "showInFinder": ["en": "Show in Finder", "pt": "Mostrar no Finder", "es": "Mostrar en Finder"],
        "copy": ["en": "Copy", "pt": "Copiar", "es": "Copiar"],
        "copyN": ["en": "Copy %ld items", "pt": "Copiar %ld itens", "es": "Copiar %ld elementos"],
        "airdrop": ["en": "AirDrop…", "pt": "AirDrop…", "es": "AirDrop…"],
        "selectAll": ["en": "Select all", "pt": "Selecionar tudo", "es": "Seleccionar todo"],
        "deselect": ["en": "Deselect", "pt": "Desmarcar", "es": "Deseleccionar"],
        "removeFromShelf": ["en": "Remove from shelf", "pt": "Tirar da prateleira", "es": "Quitar del estante"],
        "removeN": ["en": "Remove %ld from shelf", "pt": "Tirar %ld da prateleira", "es": "Quitar %ld del estante"],
        // Notch right-click menu
        "settings": ["en": "Settings…", "pt": "Ajustes…", "es": "Ajustes…"],
        "quit": ["en": "Quit NotchUser", "pt": "Sair do NotchUser", "es": "Salir de NotchUser"],
        "peekOnTrack": ["en": "Show when the song changes", "pt": "Mostrar ao trocar de música", "es": "Mostrar al cambiar de canción"],
        "otherScreens": ["en": "Show on other displays", "pt": "Mostrar em outras telas", "es": "Mostrar en otras pantallas"],
        "headphonesHQ": ["en": "Keep Bluetooth headphones in high quality", "pt": "Manter o fone Bluetooth em alta qualidade",
                         "es": "Mantener los auriculares Bluetooth en alta calidad"],
        "headphonesHQHint": ["en": "Uses the MacBook's mic, so headphones never drop to call quality. Turn off to talk through the headphones' mic.",
                             "pt": "Usa o microfone do MacBook, pra o fone não cair pra qualidade de ligação. Desligue se quiser falar pelo microfone do fone.",
                             "es": "Usa el micrófono del MacBook para que los auriculares no bajen a calidad de llamada. Desactívalo para hablar por el micrófono de los auriculares."],
        "showFoco": ["en": "Show the Foco timer", "pt": "Mostrar o timer do Foco", "es": "Mostrar el temporizador de Foco"],
        "launchAtLogin": ["en": "Open at login", "pt": "Abrir ao iniciar sessão", "es": "Abrir al iniciar sesión"],
        "checkUpdates": ["en": "Tell me when there's an update", "pt": "Avisar quando sair atualização", "es": "Avisarme cuando haya una actualización"],
        "updateAvailable": ["en": "NotchUser %@ is out", "pt": "Saiu o NotchUser %@", "es": "Ya salió NotchUser %@"],
        "updateHint": ["en": "Click to update now", "pt": "Clique pra atualizar agora", "es": "Haz clic para actualizar ahora"],
        "updateBrew": ["en": "Click to see what's new · brew upgrade notchuser", "pt": "Clique pra ver as novidades · brew upgrade notchuser", "es": "Haz clic para ver las novedades · brew upgrade notchuser"],
        "moveTitle": ["en": "Move NotchUser to Applications?", "pt": "Mover o NotchUser para Aplicativos?", "es": "¿Mover NotchUser a Aplicaciones?"],
        "moveBody": ["en": "It's running from Downloads, as a temporary copy made by macOS. In Applications your AI agents, the notch command and opening at login keep working.", "pt": "Ele está rodando de Transferências, numa cópia temporária feita pelo macOS. Em Aplicativos, seus agentes de IA, o comando notch e abrir ao iniciar continuam funcionando.", "es": "Se está ejecutando desde Descargas, como una copia temporal hecha por macOS. En Aplicaciones, tus agentes de IA, el comando notch y abrir al iniciar siguen funcionando."],
        "moveConfirm": ["en": "Move to Applications", "pt": "Mover para Aplicativos", "es": "Mover a Aplicaciones"],
        "moveLater": ["en": "Not now", "pt": "Agora não", "es": "Ahora no"],
        "theme": ["en": "Theme", "pt": "Tema", "es": "Tema"],
        "accentColor": ["en": "Highlight color", "pt": "Cor de destaque", "es": "Color de resalte"],
        "accentAlbum": ["en": "From the album", "pt": "Do álbum", "es": "Del álbum"],
        "accentFixed": ["en": "Always this one", "pt": "Sempre esta", "es": "Siempre este"],
        "backdropTitle": ["en": "Background", "pt": "Fundo", "es": "Fondo"],
        "backdrop.album": ["en": "Album", "pt": "Álbum", "es": "Álbum"],
        "backdrop.black": ["en": "Pure black", "pt": "Preto puro", "es": "Negro puro"],
        "backdrop.aurora": ["en": "Aurora", "pt": "Aurora", "es": "Aurora"],
        "closedLayout": ["en": "Closed notch", "pt": "Notch fechado", "es": "Notch cerrado"],
        "closedLeft": ["en": "Left side", "pt": "Lado esquerdo", "es": "Lado izquierdo"],
        "closedRight": ["en": "Right side", "pt": "Lado direito", "es": "Lado derecho"],
        "closedHint": ["en": "While an agent or a build is running, it takes the right side.", "pt": "Enquanto um agente ou build está rodando, ele ocupa o lado direito.", "es": "Mientras un agente o una compilación se ejecuta, ocupa el lado derecho."],
        "slot.cover": ["en": "Cover", "pt": "Capa", "es": "Portada"],
        "slot.wave": ["en": "Waves", "pt": "Ondas", "es": "Ondas"],
        "slot.clock": ["en": "Clock", "pt": "Relógio", "es": "Reloj"],
        "slot.none": ["en": "Nothing", "pt": "Nada", "es": "Nada"],
        "roundness": ["en": "Roundness", "pt": "Arredondamento", "es": "Redondez"],
        "eventEffects": ["en": "Light around the notch when something finishes or waits for you", "pt": "Luz em volta do notch quando algo termina ou espera você", "es": "Luz alrededor del notch cuando algo termina o te espera"],
        "agentPrefs": ["en": "AI agents", "pt": "Agentes de IA", "es": "Agentes de IA"],
        "agentActions": ["en": "Show what the agent is doing right now", "pt": "Mostrar o que o agente está fazendo agora", "es": "Mostrar lo que el agente está haciendo ahora"],
        "agentWaiting": ["en": "%@ is waiting for you", "pt": "%@ está esperando você", "es": "%@ te está esperando"],
        "compacting": ["en": "Compacting the conversation", "pt": "Compactando a conversa", "es": "Compactando la conversación"],
        "subagents": ["en": "%ld helpers", "pt": "%ld subagentes", "es": "%ld subagentes"],
        "act.run": ["en": "Running %@", "pt": "Rodando %@", "es": "Ejecutando %@"],
        "act.edit": ["en": "Editing %@", "pt": "Editando %@", "es": "Editando %@"],
        "act.write": ["en": "Writing %@", "pt": "Escrevendo %@", "es": "Escribiendo %@"],
        "act.read": ["en": "Reading %@", "pt": "Lendo %@", "es": "Leyendo %@"],
        "act.search": ["en": "Searching %@", "pt": "Procurando %@", "es": "Buscando %@"],
        "act.web": ["en": "Looking on the web", "pt": "Pesquisando na web", "es": "Buscando en la web"],
        "act.agent": ["en": "Helper: %@", "pt": "Subagente: %@", "es": "Subagente: %@"],
        "act.agentPlain": ["en": "Starting a helper", "pt": "Abrindo um subagente", "es": "Abriendo un subagente"],
        "act.tool": ["en": "Using %@", "pt": "Usando %@", "es": "Usando %@"],
        "duckForAgents": ["en": "Lower the music while an agent waits for you", "pt": "Abaixar a música enquanto um agente espera sua resposta", "es": "Bajar la música mientras un agente espera tu respuesta"],
        "privateAgents": ["en": "Private mode: don't show prompts and answers in the notch", "pt": "Modo privado: não mostrar pedidos e respostas no notch", "es": "Modo privado: no mostrar peticiones y respuestas en el notch"],
        "approveKeys": ["en": "⌃⌥↩ allows · ⌃⌥⌫ denies", "pt": "⌃⌥↩ permite · ⌃⌥⌫ nega", "es": "⌃⌥↩ permite · ⌃⌥⌫ deniega"],
        "newRequest": ["en": "New request", "pt": "Pedido novo", "es": "Solicitud nueva"],
        "answerWhenReady": ["en": "answer when you’re ready", "pt": "responda quando quiser", "es": "responde cuando quieras"],
        "answerIt": ["en": "Answer", "pt": "Responder", "es": "Responder"],
        "agentWants": ["en": "%@ asks for permission: %@", "pt": "%@ pede permissão: %@", "es": "%@ pide permiso: %@"],
        "agentAsks": ["en": "%@ asks: %@", "pt": "%@ pergunta: %@", "es": "%@ pregunta: %@"],
        "alwaysAllow": ["en": "Always allow exactly this command in this folder", "pt": "Sempre permitir exatamente este comando nesta pasta", "es": "Permitir siempre exactamente este comando en esta carpeta"],
        "alwaysAllowed": ["en": "Always allowed", "pt": "Sempre permitidos", "es": "Siempre permitidos"],
        "remove": ["en": "Remove", "pt": "Remover", "es": "Quitar"],
        "verifyAgents": ["en": "Check agents", "pt": "Verificar agentes", "es": "Comprobar agentes"],
        "agentOK": ["en": "working", "pt": "funcionando", "es": "funciona"],
        "agentBroken": ["en": "the hook didn't run", "pt": "o hook não rodou", "es": "el hook no se ejecutó"],
        "agentOff": ["en": "not connected", "pt": "não conectado", "es": "no conectado"],
        "copyError": ["en": "Copy the error", "pt": "Copiar o erro", "es": "Copiar el error"],
        "whatsNew": ["en": "What's new", "pt": "Novidades", "es": "Novedades"],
        "updateDownloading": ["en": "Downloading…", "pt": "Baixando…", "es": "Descargando…"],
        "updateFailed": ["en": "Couldn't update here: opening the release page", "pt": "Não deu pra atualizar aqui: abrindo a página da versão", "es": "No se pudo actualizar aquí: abriendo la página de la versión"],
        "updateTo": ["en": "Update to %@", "pt": "Atualizar para %@", "es": "Actualizar a %@"],
        // Camera mirror
        "copyTextFromScreen": ["en": "Copy text from screen", "pt": "Copiar texto da tela", "es": "Copiar texto de la pantalla"],
        "textCopied": ["en": "Text copied", "pt": "Texto copiado", "es": "Texto copiado"],
        "noTextFound": ["en": "No text found", "pt": "Nenhum texto encontrado", "es": "No se encontró texto"],
        "noTextHint": ["en": "Try selecting a bigger or sharper area.", "pt": "Tente selecionar uma área maior ou mais nítida.",
                       "es": "Prueba a seleccionar un área más grande o más nítida."],
        "screenPermissionNeeded": ["en": "Allow Screen Recording for NotchUser", "pt": "Permita a Gravação de Tela pro NotchUser",
                                   "es": "Permite la Grabación de pantalla para NotchUser"],
        "screenPermissionHint": ["en": "Then quit and reopen NotchUser.", "pt": "Depois feche e abra o NotchUser de novo.",
                                 "es": "Luego cierra y vuelve a abrir NotchUser."],
        "screenRecording": ["en": "Screen Recording", "pt": "Gravação de Tela", "es": "Grabación de pantalla"],
        "screenRecordingHint": ["en": "Only to copy text from the screen; the image is deleted right after reading.",
                                "pt": "Só pra copiar texto da tela; a imagem é apagada logo depois da leitura.",
                                "es": "Solo para copiar texto de la pantalla; la imagen se borra justo después de leerla."],
        "addons": ["en": "Add-ons", "pt": "Complementos", "es": "Complementos"],
        "agents": ["en": "Agents", "pt": "Agentes", "es": "Agentes"],
        "addonsSub": ["en": "Optional extras. Turn them on now or anytime in Settings or the notch menu.",
                      "pt": "Extras opcionais. Ligue agora ou quando quiser, nos Ajustes ou no menu do notch.",
                      "es": "Extras opcionales. Actívalos ahora o cuando quieras en Ajustes o en el menú del notch."],
        "addonOCR": ["en": "Copy text from the screen (⌘⇧2)", "pt": "Copiar texto da tela (⌘⇧2)", "es": "Copiar texto de la pantalla (⌘⇧2)"],
        "addonMirror": ["en": "Camera mirror", "pt": "Espelho de câmera", "es": "Espejo de cámara"],
        "cameraMirror": ["en": "Camera mirror", "pt": "Espelho de câmera", "es": "Espejo de cámara"],
        "camera": ["en": "Camera", "pt": "Câmera", "es": "Cámara"],
        "cameraDenied": ["en": "Allow camera access in System Settings to use the mirror.",
                         "pt": "Permita o acesso à câmera nos Ajustes do Sistema para usar o espelho.",
                         "es": "Permite el acceso a la cámara en Ajustes del Sistema para usar el espejo."],
        "noCamera": ["en": "No camera found", "pt": "Nenhuma câmera encontrada", "es": "No se encontró ninguna cámara"],
        "cameraHint": ["en": "The camera is only used by the notch mirror, and only while it's open.",
                       "pt": "A câmera só é usada pelo espelho do notch, e só enquanto ele está aberto.",
                       "es": "La cámara solo la usa el espejo del notch, y solo mientras está abierto."],
        // Lyrics
        "addonClipboard": ["en": "Recently copied", "pt": "Copiados recentemente", "es": "Copiado recientemente"],
        "addonClipboardHint": ["en": "The last 10 texts and links you copied, in the notch's right-click menu, to copy again. Only in memory, gone when NotchUser quits; what password managers mark as secret is never kept.",
                               "pt": "Os últimos 10 textos e links que você copiou, no menu do botão direito do notch, para copiar de novo. Só na memória, some quando o NotchUser fecha; o que gerenciadores de senha marcam como secreto nunca é guardado.",
                               "es": "Los últimos 10 textos y enlaces que copiaste, en el menú del clic derecho del notch, para copiarlos otra vez. Solo en memoria, se borra al cerrar NotchUser; lo que los gestores de contraseñas marcan como secreto nunca se guarda."],
        "menuCopied": ["en": "Recently copied", "pt": "Copiados recentemente", "es": "Copiado recientemente"],
        "menuCopiedClear": ["en": "Forget them", "pt": "Esquecer todos", "es": "Olvidarlos"],
        "addonNextEvent": ["en": "Next event", "pt": "Próximo compromisso", "es": "Próximo evento"],
        "addonNextEventHint": ["en": "About 10 minutes before a Calendar event, the notch shows it. Only if NotchUser can read your Calendar; it stays on this Mac.",
                               "pt": "Uns 10 minutos antes de um evento do Calendário, o notch mostra. Só se o NotchUser puder ler seu Calendário; nada sai deste Mac.",
                               "es": "Unos 10 minutos antes de un evento del Calendario, el notch lo muestra. Solo si NotchUser puede leer tu Calendario; nada sale de este Mac."],
        "nextEventIn": ["en": "In %d min · %@", "pt": "Em %d min · %@", "es": "En %d min · %@"],
        "agendaCompleted": ["en": "Done ✓", "pt": "Feito ✓", "es": "Hecho ✓"],
        "agendaChange": ["en": "Change your calendar", "pt": "Mudar sua agenda", "es": "Cambiar tu agenda"],
        "agendaMoveWhen": ["en": "To when? Say, for example, “move the meeting to 4pm”.", "pt": "Para quando? Diga, por exemplo, “adia a reunião para as 16h”.", "es": "¿Para cuándo? Di, por ejemplo, “aplaza la reunión para las 16h”."],
        "agendaNoSuchEvent": ["en": "I didn't find that event in your calendar.", "pt": "Não achei esse compromisso na sua agenda.", "es": "No encontré ese evento en tu agenda."],
        "agendaWhichEvent": ["en": "Which one? Say it again with the day and time.", "pt": "Qual deles? Repita com o dia e a hora.", "es": "¿Cuál? Repítelo con el día y la hora."],
        "agendaHasGuests": ["en": "This event has guests, so change it in Calendar: they may be notified.", "pt": "Esse compromisso tem convidados. Mude no Calendário, porque eles podem ser avisados.", "es": "Este evento tiene invitados. Cámbialo en Calendario: podrían recibir un aviso."],
        "agendaReadOnly": ["en": "This calendar can't be changed from here.", "pt": "Esse calendário não pode ser mudado por aqui.", "es": "Este calendario no se puede cambiar desde aquí."],
        "agendaOpenCalendar": ["en": "Open Calendar", "pt": "Abrir Calendário", "es": "Abrir Calendario"],
        "agendaOnlyThis": ["en": "Only this time; the others stay.", "pt": "Só desta vez; os outros continuam.", "es": "Solo esta vez; los demás siguen."],
        "agendaCancelAsk": ["en": "Cancel this event?", "pt": "Cancelar este compromisso?", "es": "¿Cancelar este evento?"],
        "agendaCancelEvent": ["en": "Cancel event", "pt": "Cancelar compromisso", "es": "Cancelar evento"],
        "agendaKeep": ["en": "Keep it", "pt": "Deixar como está", "es": "Dejarlo así"],
        "agendaCancelled": ["en": "Event cancelled", "pt": "Compromisso cancelado", "es": "Evento cancelado"],
        "agendaMovePast": ["en": "That time has already passed.", "pt": "Esse horário já passou.", "es": "Esa hora ya pasó."],
        "agendaMoveSame": ["en": "It's already at that time.", "pt": "Já está nesse horário.", "es": "Ya está a esa hora."],
        "agendaMoveAsk": ["en": "Move “%@”?", "pt": "Mudar “%@”?", "es": "¿Mover “%@”?"],
        "agendaMoveEvent": ["en": "Move", "pt": "Mudar", "es": "Mover"],
        "agendaMoved": ["en": "Event moved", "pt": "Horário mudado", "es": "Evento movido"],
        "agendaNoSuchReminder": ["en": "No open reminder called “%@”.", "pt": "Não achei um lembrete aberto chamado “%@”.", "es": "No encontré un recordatorio abierto llamado “%@”."],
        "agendaWhichReminder": ["en": "Which one? Say its full name.", "pt": "Qual deles? Diga o nome completo.", "es": "¿Cuál? Di su nombre completo."],
        "cmd.joinCall": ["en": "Join the call", "pt": "Entrar na reunião", "es": "Entrar a la reunión"],
        "joinUnanswered": ["en": "You haven't answered this invitation. Join anyway?", "pt": "Você ainda não respondeu a este convite. Entrar mesmo assim?", "es": "Aún no has respondido a esta invitación. ¿Entrar igualmente?"],
        "joinFrom": ["en": "From: %@", "pt": "De: %@", "es": "De: %@"],
        "joinFromUnknown": ["en": "unknown sender", "pt": "remetente desconhecido", "es": "remitente desconocido"],
        "joinOpens": ["en": "Opens: %@", "pt": "Abre: %@", "es": "Abre: %@"],
        "joiningCall": ["en": "Opening the call", "pt": "Abrindo a reunião", "es": "Abriendo la reunión"],
        "agendaNoCall": ["en": "No call on now or in the next 15 minutes.", "pt": "Nenhuma reunião com link agora nem nos próximos 15 minutos.", "es": "Ninguna reunión con enlace ahora ni en los próximos 15 minutos."],
        "joinCall": ["en": "Join", "pt": "Entrar", "es": "Unirse"],
        "eventMinutes": ["en": "%d min", "pt": "%d min", "es": "%d min"],
        "joinNextCall": ["en": "Join %@", "pt": "Entrar em %@", "es": "Unirse a %@"],
        "nextEventNow": ["en": "Now · %@", "pt": "Agora · %@", "es": "Ahora · %@"],
        "addonLyrics": ["en": "Synced lyrics", "pt": "Letras sincronizadas", "es": "Letras sincronizadas"],
        "addonLyricsHint": ["en": "A lyrics button in the player. Lyrics come from LRCLIB, a free database, only when you open them: just the song's title, artist and length are sent.",
                            "pt": "Um botão de letra no player. As letras vêm do LRCLIB, um banco gratuito, só quando você abre: apenas o nome da música, o artista e a duração são enviados.",
                            "es": "Un botón de letras en el reproductor. Las letras vienen de LRCLIB, una base gratuita, solo cuando las abres: se envían el título, el artista y la duración."],
        "lyricsClosed": ["en": "Also in the closed notch", "pt": "Também no notch fechado", "es": "También en el notch cerrado"],
        "lyrics": ["en": "Lyrics", "pt": "Letra", "es": "Letra"],
        "lyricsLoading": ["en": "Looking for the lyrics…", "pt": "Procurando a letra…", "es": "Buscando la letra…"],
        "pageOrder": ["en": "Order of the pages", "pt": "Ordem das páginas", "es": "Orden de las páginas"],
        "pageOrderHint": ["en": "How the tabs line up when the notch is in pages. Use the arrows to move one.", "pt": "Como as abas ficam quando o notch está em páginas. Use as setas para mover uma.", "es": "Cómo quedan las pestañas cuando el notch está en páginas. Usa las flechas para mover una."],
        "moveLeft": ["en": "Move %@ left", "pt": "Mover %@ para a esquerda", "es": "Mover %@ a la izquierda"],
        "moveRight": ["en": "Move %@ right", "pt": "Mover %@ para a direita", "es": "Mover %@ a la derecha"],
        "pages": ["en": "Use pages when the notch gets full", "pt": "Usar páginas quando o notch encher", "es": "Usar páginas cuando el notch se llene"],
        "page.focus": ["en": "Focus", "pt": "Foco", "es": "Enfoque"],
        "page.launcher": ["en": "Shortcuts", "pt": "Atalhos", "es": "Atajos"],
        "page.main": ["en": "Music", "pt": "Música", "es": "Música"],
        "page.shelf": ["en": "Files", "pt": "Arquivos", "es": "Archivos"],
        "page.activities": ["en": "Agents", "pt": "Agentes", "es": "Agentes"],
        "agentsTotalOne": ["en": "%ld activity", "pt": "%ld atividade", "es": "%ld actividad"],
        "agentsTotalMany": ["en": "%ld activities", "pt": "%ld atividades", "es": "%ld actividades"],
        "agentsPendingOne": ["en": "%ld waiting for your answer", "pt": "%ld aguardando sua resposta", "es": "%ld esperando tu respuesta"],
        "agentsPendingMany": ["en": "%ld waiting for your answer", "pt": "%ld aguardando sua resposta", "es": "%ld esperando tu respuesta"],
        "volume": ["en": "Volume", "pt": "Volume", "es": "Volumen"],
        "lyricsPlain": ["en": "Not synced", "pt": "Sem sincronia", "es": "Sin sincronizar"],
        "lyricsMissing": ["en": "No synced lyrics for this song", "pt": "Sem letra sincronizada pra esta música", "es": "No hay letra sincronizada para esta canción"],
        // Live activities
        "addonActivities": ["en": "Live activities (builds, AI agents)", "pt": "Atividades ao vivo (builds, agentes de IA)",
                            "es": "Actividades en vivo (builds, agentes de IA)"],
        "activitiesHint": ["en": "Commands and agents show up in the notch while they run, ask for approval there and tell you when they finish.",
                           "pt": "Comandos e agentes aparecem no notch enquanto rodam, pedem aprovação por ali e avisam quando terminam.",
                           "es": "Los comandos y agentes aparecen en el notch mientras se ejecutan, piden aprobación ahí y avisan al terminar."],
        "agentHint.claude": ["en": "Working, waiting for your approval, finished. Approve right from the notch.",
                           "pt": "Trabalhando, esperando sua aprovação, terminou. Aprove direto pelo notch.",
                           "es": "Trabajando, esperando tu aprobación, terminado. Aprueba desde el notch."],
        "connect": ["en": "Connect", "pt": "Conectar", "es": "Conectar"],
        "disconnect": ["en": "Disconnect", "pt": "Desconectar", "es": "Desconectar"],
        "connected": ["en": "Connected", "pt": "Conectado", "es": "Conectado"],
        "claudeRestart": ["en": "Sessions already open pick it up after a restart.", "pt": "Sessões já abertas passam a usar depois de reiniciar.",
                          "es": "Las sesiones ya abiertas lo usan tras reiniciarlas."],
        "agentSettingsError": ["en": "Couldn't read %@. Fix the file and try again.",
                               "pt": "Não deu pra ler o %@. Corrija o arquivo e tente de novo.",
                               "es": "No se pudo leer %@. Corrige el archivo e inténtalo de nuevo."],
        "agentHint.codex": ["en": "The Codex app and CLI: working, waiting for your approval, finished.",
                            "pt": "O app e a CLI do Codex: trabalhando, esperando sua aprovação, terminou.",
                            "es": "La app y la CLI de Codex: trabajando, esperando tu aprobación, terminado."],
        "agentHint.copilot": ["en": "GitHub Copilot's agent in VS Code and the Copilot CLI: working and finished.",
                              "pt": "O agente do GitHub Copilot no VS Code e a CLI do Copilot: trabalhando e terminou.",
                              "es": "El agente de GitHub Copilot en VS Code y la CLI de Copilot: trabajando y terminado."],
        "codexTrust": ["en": "Codex asks to trust new hooks once: approve NotchUser's in /hooks.",
                       "pt": "O Codex pede pra confiar em hooks novos uma vez: aprove os do NotchUser em /hooks.",
                       "es": "Codex pide confiar en hooks nuevos una vez: aprueba los de NotchUser en /hooks."],
        "autoTasks": ["en": "Builds, tests, installs and deploys", "pt": "Builds, testes, instalações e deploys",
                      "es": "Builds, tests, instalaciones y deploys"],
        "autoTasksHint": ["en": "Show up on their own, wherever they were started: npm, Xcode, cargo, docker, brew, git push…",
                          "pt": "Aparecem sozinhos, de onde quer que tenham começado: npm, Xcode, cargo, docker, brew, git push…",
                          "es": "Aparecen solos, se inicien donde se inicien: npm, Xcode, cargo, docker, brew, git push…"],
        "connecting": ["en": "Connecting…", "pt": "Conectando…", "es": "Conectando…"],
        "disconnecting": ["en": "Disconnecting…", "pt": "Desconectando…", "es": "Desconectando…"],
        "deny": ["en": "Deny", "pt": "Negar", "es": "Denegar"],
        "inTerminal": ["en": "Answer in the terminal", "pt": "Responder no terminal", "es": "Responder en la terminal"],
        "send": ["en": "Send", "pt": "Enviar", "es": "Enviar"],
        "ok": ["en": "OK", "pt": "OK", "es": "OK"],
        "activityDone": ["en": "Done", "pt": "Terminou", "es": "Terminado"],
        "activityFailed": ["en": "Failed", "pt": "Falhou", "es": "Falló"],
        "activityWaiting": ["en": "Waiting for you", "pt": "Esperando você", "es": "Esperándote"],
        // Settings window
        "welcomeTitle": ["en": "Welcome to NotchUser", "pt": "Bem-vindo ao NotchUser", "es": "Bienvenido a NotchUser"],
        "welcomeSub": ["en": "Your music, your AI agents, your shortcuts and a shelf for files, all in the notch.",
                       "pt": "Sua música, seus agentes de IA, seus atalhos e uma prateleira de arquivos, tudo no notch.",
                       "es": "Tu música, tus agentes de IA, tus atajos y un estante para archivos, todo en el notch."],
        "featAgents": ["en": "AI agents", "pt": "Agentes de IA", "es": "Agentes de IA"],
        "featAgentsDesc": ["en": "Claude Code, Codex and Copilot: see what they're doing, their plan, and approve from the notch.",
                           "pt": "Claude Code, Codex e Copilot: veja o que estão fazendo, o plano, e aprove pelo notch.",
                           "es": "Claude Code, Codex y Copilot: mira qué hacen, su plan, y aprueba desde el notch."],
        "featLauncher": ["en": "Shortcuts", "pt": "Atalhos", "es": "Atajos"],
        "featLauncherDesc": ["en": "Your sites and apps one click away, plus keep awake, lock and a quick note.",
                             "pt": "Seus sites e apps a um clique, e mais manter acordado, bloquear e nota rápida.",
                             "es": "Tus sitios y apps a un clic, y además mantener despierto, bloquear y nota rápida."],
        "addonsTitle": ["en": "Pick your extras", "pt": "Escolha os complementos", "es": "Elige los complementos"],
        "tipDrag": ["en": "Drag a file to the notch to keep it; a link or app onto “Make a shortcut” to pin it",
                    "pt": "Arraste um arquivo pro notch pra guardar; um link ou app em “Criar atalho” pra fixar",
                    "es": "Arrastra un archivo al notch para guardarlo; un enlace o app a “Crear atajo” para fijarlo"],
        "tipAgents": ["en": "⌃⌥↩ allows and ⌃⌥⌫ denies what an agent asks", "pt": "⌃⌥↩ permite e ⌃⌥⌫ nega o que um agente pede",
                      "es": "⌃⌥↩ permite y ⌃⌥⌫ deniega lo que pide un agente"],
        "welcomeAgain": ["en": "Show the welcome again", "pt": "Ver as boas-vindas de novo", "es": "Ver la bienvenida otra vez"],
        "settingsTitle": ["en": "NotchUser Settings", "pt": "Ajustes do NotchUser", "es": "Ajustes de NotchUser"],
        "language": ["en": "Language", "pt": "Idioma", "es": "Idioma"],
        "langSystem": ["en": "System", "pt": "Sistema", "es": "Sistema"],
        "permissions": ["en": "Permissions", "pt": "Permissões", "es": "Permisos"],
        "permHint": ["en": "Needed to show and control Spotify and Apple Music. Music in the browser works without it.",
                     "pt": "Necessário para mostrar e controlar o Spotify e o Apple Music. A música do navegador funciona sem isso.",
                     "es": "Necesario para mostrar y controlar Spotify y Apple Music. La música del navegador funciona sin esto."],
        "allowed": ["en": "Allowed", "pt": "Permitido", "es": "Permitido"],
        "allow": ["en": "Allow", "pt": "Permitir", "es": "Permitir"],
        "openSettings": ["en": "Open Settings", "pt": "Abrir Ajustes", "es": "Abrir Ajustes"],
        "notInstalled": ["en": "Not installed", "pt": "Não instalado", "es": "No instalado"],
        "behavior": ["en": "Behavior", "pt": "Comportamento", "es": "Comportamiento"],
        "general": ["en": "General", "pt": "Geral", "es": "General"],
        "tip": ["en": "Hover the notch to open it. Right-click it for options and Settings.",
                "pt": "Passe o mouse no notch pra abrir. Clique com o botão direito pra ver opções e Ajustes.",
                "es": "Pasa el ratón por el notch para abrirlo. Haz clic derecho para ver opciones y Ajustes."],
        "next": ["en": "Continue", "pt": "Continuar", "es": "Continuar"],
        "back": ["en": "Back", "pt": "Voltar", "es": "Atrás"],
        "seeAllActivities": ["en": "See all %ld activities", "pt": "Ver as %ld atividades", "es": "Ver las %ld actividades"],
        "featuresTitle": ["en": "What it does", "pt": "O que ele faz", "es": "Qué hace"],
        "featMusic": ["en": "Music in the notch", "pt": "Música no notch", "es": "Música en el notch"],
        "featMusicDesc": ["en": "Hover the notch: cover, progress and controls for Spotify, Apple Music and the browser.",
                          "pt": "Passe o mouse no notch: capa, progresso e controles do Spotify, Apple Music e navegador.",
                          "es": "Pasa el ratón por el notch: portada, progreso y controles de Spotify, Apple Music y el navegador."],
        "featShelf": ["en": "Shelf", "pt": "Prateleira", "es": "Estante"],
        "featShelfDesc": ["en": "Drag files, links or text to the notch and drop them anywhere later.",
                          "pt": "Arraste arquivos, links ou texto até o notch e solte onde quiser depois.",
                          "es": "Arrastra archivos, enlaces o texto al notch y suéltalos donde quieras después."],
        "featOCR": ["en": "Copy text from the screen", "pt": "Copiar texto da tela", "es": "Copiar texto de la pantalla"],
        "featOCRDesc": ["en": "Press ⌘⇧2, select an area and its text goes to the clipboard.",
                        "pt": "Aperte ⌘⇧2, selecione uma área e o texto vai pra área de transferência.",
                        "es": "Pulsa ⌘⇧2, selecciona un área y su texto va al portapapeles."],
        "featMirror": ["en": "Camera mirror", "pt": "Espelho de câmera", "es": "Espejo de cámara"],
        "featMirrorDesc": ["en": "Click the notch to check yourself before a call.",
                           "pt": "Clique no notch pra se conferir antes de uma chamada.",
                           "es": "Haz clic en el notch para verte antes de una llamada."],
        "permissionsSub": ["en": "Give them now and just use the app later. All optional — you can change them anytime in Settings.",
                           "pt": "Dê agora e depois é só usar. Tudo é opcional, e dá pra mudar quando quiser nos Ajustes.",
                           "es": "Dalos ahora y luego solo úsala. Todo es opcional y puedes cambiarlo cuando quieras en Ajustes."],
        "readyTitle": ["en": "You're all set!", "pt": "Tudo pronto!", "es": "¡Todo listo!"],
        "tipHover": ["en": "Hover the notch to open it", "pt": "Passe o mouse no notch pra abrir", "es": "Pasa el ratón por el notch para abrirlo"],
        "tipOCR": ["en": "⌘⇧2 copies text from anywhere on the screen", "pt": "⌘⇧2 copia texto de qualquer lugar da tela",
                   "es": "⌘⇧2 copia texto de cualquier lugar de la pantalla"],
        "tipMenu": ["en": "Right-click the notch for options and Settings", "pt": "Botão direito no notch: opções e Ajustes",
                    "es": "Clic derecho en el notch: opciones y Ajustes"],
        "relaunchNote": ["en": "NotchUser will reopen to turn on Screen Recording.",
                         "pt": "O NotchUser vai reabrir pra ativar a Gravação de Tela.",
                         "es": "NotchUser se volverá a abrir para activar la Grabación de pantalla."],
        "getStarted": ["en": "Get started", "pt": "Começar", "es": "Empezar"],
        "done": ["en": "Done", "pt": "Pronto", "es": "Listo"],
        // Appearance
        "appearance": ["en": "Appearance", "pt": "Aparência", "es": "Apariencia"],
        "style.basic": ["en": "Basic", "pt": "Básico", "es": "Básico"],
        "playerLayout": ["en": "Player layout", "pt": "Layout do player", "es": "Diseño del reproductor"],
        "layout.studio": ["en": "Studio", "pt": "Studio", "es": "Studio"],
        "layout.cinematic": ["en": "Cinematic", "pt": "Cinematic", "es": "Cinematic"],
        "layout.classic": ["en": "Classic", "pt": "Clássico", "es": "Clásico"],
        "layoutHint.studio": ["en": "Cover up front, compact controls and a wave for progress.",
                              "pt": "Capa em destaque, controles compactos e progresso em onda.",
                              "es": "Portada destacada, controles compactos y progreso en onda."],
        "layoutHint.cinematic": ["en": "A wide picture and the playback controls up front.",
                                 "pt": "Imagem panorâmica e controles de reprodução em destaque.",
                                 "es": "Imagen panorámica y controles de reproducción destacados."],
        "layoutHint.classic": ["en": "The player as it always was: small cover, title and controls in a pill.",
                               "pt": "O player de sempre: capa pequena, título e controles numa cápsula.",
                               "es": "El reproductor de siempre: portada pequeña, título y controles en una cápsula."],
        "layoutWaveNote": ["en": "The wave is drawn from the song's name, not from its audio.",
                           "pt": "A onda é desenhada a partir do nome da música, não do áudio.",
                           "es": "La onda se dibuja a partir del nombre de la canción, no del audio."],
        "progress": ["en": "Song position", "pt": "Posição da música", "es": "Posición de la canción"],
        "progressOf": ["en": "of", "pt": "de", "es": "de"],
        "demoTrack": ["en": "Example song", "pt": "Música de exemplo", "es": "Canción de ejemplo"],
        "style.elevated": ["en": "Elevated", "pt": "Elevado", "es": "Elevado"],
        "style.glass": ["en": "Glass", "pt": "Vidro", "es": "Cristal"],
        "styleHint.basic": ["en": "The simplest look: clean, with no depth or extra glow.",
                            "pt": "O visual mais simples: limpo, sem profundidade nem brilhos extras.",
                            "es": "El aspecto más simple: limpio, sin profundidad ni brillos extra."],
        "styleHint.elevated": ["en": "Depth, a glow under the notch and a cover that tilts toward the mouse.",
                               "pt": "Profundidade, um brilho sob o notch e a capa que inclina na direção do mouse.",
                               "es": "Profundidad, un brillo bajo el notch y una portada que se inclina hacia el ratón."],
        "styleHint.glass": ["en": "Liquid Glass, with waves that follow the music.",
                            "pt": "Liquid Glass, com ondas que seguem a música.",
                            "es": "Liquid Glass, con ondas que siguen la música."],
        // Motion and size
        "motion": ["en": "Motion", "pt": "Movimento", "es": "Movimiento"],
        "motion.minimal": ["en": "Minimal", "pt": "Mínima", "es": "Mínima"],
        "motion.calm": ["en": "Calm", "pt": "Suave", "es": "Suave"],
        "motion.fluid": ["en": "Fluid", "pt": "Fluida", "es": "Fluida"],
        "motion.lively": ["en": "Lively", "pt": "Viva", "es": "Viva"],
        "motionHint.minimal": ["en": "Only short fades, nothing slides or bounces.",
                               "pt": "Só transições curtas: nada desliza nem balança.",
                               "es": "Solo fundidos cortos: nada se desliza ni rebota."],
        "motionHint.calm": ["en": "Gentle movement, with almost no bounce.",
                            "pt": "Movimento delicado, quase sem balanço.",
                            "es": "Movimiento delicado, casi sin rebote."],
        "motionHint.fluid": ["en": "The notch spreads out of the bezel, then drops down, and slips back in when it closes.",
                             "pt": "O notch se espalha pra fora da borda, depois desce, e volta pra dentro quando fecha.",
                             "es": "El notch se extiende fuera del borde, luego baja, y vuelve a entrar al cerrarse."],
        "motionHint.lively": ["en": "Like Fluid, with more bounce and a ripple when something arrives.",
                              "pt": "Como a Fluida, com mais elasticidade e uma onda quando algo chega.",
                              "es": "Como Fluida, con más rebote y una onda cuando llega algo."],
        "motionSpeed": ["en": "Speed", "pt": "Velocidade", "es": "Velocidad"],
        "slower": ["en": "Slower", "pt": "Mais lento", "es": "Más lento"],
        "faster": ["en": "Faster", "pt": "Mais rápido", "es": "Más rápido"],
        "quietInFullscreen": ["en": "Discreet in full screen", "pt": "Discreto em tela cheia", "es": "Discreto en pantalla completa"],
        "quietInFullscreenHint": ["en": "Closed, the notch goes all black. Hovering still opens it.",
                                  "pt": "Fechado, o notch fica todo preto. Passar o mouse ainda abre.",
                                  "es": "Cerrado, el notch queda todo negro. Pasar el ratón aún lo abre."],
        "minimize": ["en": "Minimize the notch", "pt": "Minimizar o notch", "es": "Minimizar el notch"],
        "minimizeOff": ["en": "Show everything in the notch again", "pt": "Mostrar tudo no notch de novo", "es": "Mostrar todo en el notch otra vez"],
        "minimizeHint": ["en": "It hides in the black of the camera and appears when you move the mouse there. Notices, like an agent's request, still show.",
                         "pt": "Ele se esconde no preto da câmera e aparece quando você leva o mouse até lá. Avisos, como o pedido de um agente, ainda aparecem.",
                         "es": "Se esconde en el negro de la cámara y aparece cuando llevas el ratón hasta ahí. Los avisos, como la petición de un agente, aún aparecen."],
        "openOnClick": ["en": "Open only with a click", "pt": "Abrir só com clique", "es": "Abrir solo con un clic"],
        "openOnClickHint": ["en": "Moving the mouse over the notch doesn't open it: click it to open.",
                            "pt": "Passar o mouse no notch não abre: clique nele para abrir.",
                            "es": "Pasar el ratón por el notch no lo abre: haz clic en él para abrirlo."],
        "notchShows": ["en": "How the notch shows", "pt": "Como o notch aparece", "es": "Cómo aparece el notch"],
        "openNotch": ["en": "Open the notch", "pt": "Abrir o notch", "es": "Abrir el notch"],
        "moveUp": ["en": "Move up", "pt": "Mover para cima", "es": "Subir"],
        "moveDown": ["en": "Move down", "pt": "Mover para baixo", "es": "Bajar"],
        "magnetism": ["en": "The notch leans toward the cursor as it gets close", "pt": "O notch se estica na direção do mouse quando ele chega perto",
                      "es": "El notch se estira hacia el ratón cuando se acerca"],
        "reduceMotionOn": ["en": "Reduce Motion is on in Accessibility, so the notch only fades.",
                           "pt": "A opção Reduzir Movimento está ligada na Acessibilidade, então o notch só aparece e some.",
                           "es": "Reducir movimiento está activado en Accesibilidad, así que el notch solo aparece y desaparece."],
        "size": ["en": "Size", "pt": "Tamanho", "es": "Tamaño"],
        "notchSize": ["en": "Open notch", "pt": "Notch aberto", "es": "Notch abierto"],
        "sideSize": ["en": "Side pieces of the closed notch", "pt": "Abas do notch fechado", "es": "Lados del notch cerrado"],
        "sizeHint": ["en": "The closed notch always matches the hardware; only what sticks out of it changes.",
                     "pt": "O notch fechado sempre acompanha o do hardware; só muda o que sai dele.",
                     "es": "El notch cerrado siempre coincide con el del hardware; solo cambia lo que sale de él."],
        "reset": ["en": "Reset", "pt": "Restaurar", "es": "Restablecer"],
        "tryIt": ["en": "Try it", "pt": "Testar", "es": "Probar"],
        // More add-ons
        "addonGestures": ["en": "Gestures on the notch (volume and songs)", "pt": "Gestos no notch (volume e músicas)",
                          "es": "Gestos en el notch (volumen y canciones)"],
        "addonGesturesHint": ["en": "Scroll up or down over the notch for volume, swipe sideways to change the song.",
                              "pt": "Role pra cima ou pra baixo sobre o notch pro volume, deslize de lado pra trocar de música.",
                              "es": "Desplaza arriba o abajo sobre el notch para el volumen, desliza de lado para cambiar de canción."],
        "addonMic": ["en": "Microphone indicator and mute (⌃⌥M)", "pt": "Indicador e mudo do microfone (⌃⌥M)",
                     "es": "Indicador y silencio del micrófono (⌃⌥M)"],
        "addonMicHint": ["en": "A dot in the notch shows when an app is using the mic; ⌃⌥M mutes it in every app.",
                         "pt": "Um ponto no notch mostra quando algum app está usando o microfone; ⌃⌥M silencia em todos os apps.",
                         "es": "Un punto en el notch muestra cuándo una app usa el micrófono; ⌃⌥M lo silencia en todas."],
        "addonLid": ["en": "Pause when the lid is lowered", "pt": "Pausar ao baixar a tampa", "es": "Pausar al bajar la tapa"],
        "addonLidHint": ["en": "Lower the lid past the angle below and the music pauses and the mic mutes; raise it to resume.",
                         "pt": "Baixe a tampa além do ângulo abaixo e a música pausa e o microfone silencia; levante pra voltar.",
                         "es": "Baja la tapa más allá del ángulo de abajo y la música se pausa y el micrófono se silencia; súbela para seguir."],
        "lidAngle": ["en": "Pause below %ld°", "pt": "Pausar abaixo de %ld°", "es": "Pausar por debajo de %ld°"],
        "lidNow": ["en": "Lid now: %ld°", "pt": "Tampa agora: %ld°", "es": "Tapa ahora: %ld°"],
        "lidUnavailable": ["en": "This Mac doesn't report the lid angle.", "pt": "Este Mac não informa o ângulo da tampa.",
                           "es": "Este Mac no informa el ángulo de la tapa."],
        "addonHaptics": ["en": "Haptic pulses in the trackpad", "pt": "Pulsos táteis no trackpad", "es": "Pulsos táctiles en el trackpad"],
        "addonHapticsHint": ["en": "Felt while a finger rests on the trackpad: one tap when a file arrives, two when a command works, three when it fails.",
                             "pt": "Sentidos com o dedo apoiado no trackpad: um toque quando chega um arquivo, dois quando um comando dá certo, três quando falha.",
                             "es": "Se sienten con un dedo en el trackpad: un toque al llegar un archivo, dos cuando un comando funciona, tres cuando falla."],
        "addonGlow": ["en": "Glow at the screen edges", "pt": "Brilho nas bordas da tela", "es": "Brillo en los bordes de la pantalla"],
        "addonGlowHint": ["en": "Green or red around the screen when a command run with notch finishes.",
                          "pt": "Verde ou vermelho em volta da tela quando um comando rodado com notch termina.",
                          "es": "Verde o rojo alrededor de la pantalla cuando termina un comando ejecutado con notch."],
        "terminalActivities": ["en": "Activities from the Terminal", "pt": "Atividades do Terminal", "es": "Actividades desde la Terminal"],
        "terminalHint": ["en": "Run any command as notch run <command> and follow it in the notch until it finishes. To install the notch command, paste this in the Terminal:",
                           "pt": "Rode qualquer comando como notch run <comando> e acompanhe no notch até terminar. Pra instalar o comando notch, cole isto no Terminal:",
                           "es": "Ejecuta cualquier comando como notch run <comando> y síguelo en el notch hasta que termine. Para instalar el comando notch, pega esto en la Terminal:"],
        "copyCommand": ["en": "Copy", "pt": "Copiar", "es": "Copiar"],
        "copied": ["en": "Copied", "pt": "Copiado", "es": "Copiado"],
        // Microphone, lid, activities
        "micMuted": ["en": "Microphone muted", "pt": "Microfone silenciado", "es": "Micrófono silenciado"],
        "micLive": ["en": "Microphone on", "pt": "Microfone ligado", "es": "Micrófono activado"],
        "micMutedHint": ["en": "In every app. ⌃⌥M turns it back on.", "pt": "Em todos os apps. ⌃⌥M liga de novo.",
                         "es": "En todas las apps. ⌃⌥M lo vuelve a activar."],
        "micMuteFailed": ["en": "This microphone can't be muted", "pt": "Não dá pra silenciar este microfone",
                          "es": "Este micrófono no se puede silenciar"],
        "muteMic": ["en": "Mute microphone", "pt": "Silenciar microfone", "es": "Silenciar micrófono"],
        "unmuteMic": ["en": "Turn microphone on", "pt": "Ligar microfone", "es": "Activar micrófono"],
        "lidPaused": ["en": "Lid lowered: paused", "pt": "Tampa abaixada: pausado", "es": "Tapa bajada: en pausa"],
        // Shelf quick actions
        "quickActions": ["en": "Quick actions", "pt": "Ações rápidas", "es": "Acciones rápidas"],
        "toJPEG": ["en": "Convert to JPEG", "pt": "Converter para JPEG", "es": "Convertir a JPEG"],
        "toPNG": ["en": "Convert to PNG", "pt": "Converter para PNG", "es": "Convertir a PNG"],
        "halfSize": ["en": "Make it half the size", "pt": "Reduzir pela metade", "es": "Reducir a la mitad"],
        "imageText": ["en": "Copy text from image", "pt": "Copiar texto da imagem", "es": "Copiar texto de la imagen"],
        "compressVideo": ["en": "Compress video (1080p)", "pt": "Comprimir vídeo (1080p)", "es": "Comprimir vídeo (1080p)"],
        "zip": ["en": "Compress to ZIP", "pt": "Compactar em ZIP", "es": "Comprimir en ZIP"],
        "zipN": ["en": "Compress %ld items to ZIP", "pt": "Compactar %ld itens em ZIP", "es": "Comprimir %ld elementos en ZIP"],
        "working": ["en": "Working on it…", "pt": "Trabalhando nisso…", "es": "Trabajando en ello…"],
        "actionDone": ["en": "Ready", "pt": "Pronto", "es": "Listo"],
        "actionDoneHint": ["en": "%@ is on the shelf.", "pt": "%@ está na prateleira.", "es": "%@ está en el estante."],
        "actionFailed": ["en": "Couldn't finish", "pt": "Não deu pra concluir", "es": "No se pudo completar"],
        "suffix.converted": ["en": "converted", "pt": "convertido", "es": "convertido"],
        "suffix.half": ["en": "half", "pt": "metade", "es": "mitad"],
        "suffix.compressed": ["en": "compressed", "pt": "comprimido", "es": "comprimido"],
        "archive": ["en": "Archive", "pt": "Arquivo", "es": "Archivo"],
    ]
}

// MARK: - Now playing
//
// Two inputs feed a list of sources (one per app):
// - helper.dylib inside /usr/bin/perl reads the system-wide Now Playing, which only
//   ever reports ONE app (the last one that changed state), browsers included.
// - AppleScript polls Spotify and Apple Music directly, so they stay visible even
//   when the system is reporting another app.
// The notch shows the source that most recently started playing, or the one the
// user picked in the switcher.

enum Player: String, CaseIterable {
    case music = "Music", spotify = "Spotify"
    var bundleID: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
    init?(bundleID: String) {
        guard let p = Player.allCases.first(where: { $0.bundleID == bundleID }) else { return nil }
        self = p
    }
}

enum RepeatMode: String { case off, all, one }

struct Source {
    let bundleID: String
    var title = ""
    var artist = ""
    var duration: Double = 0
    var position: Double = 0
    var positionDate = Date()
    var playing = false
    var favorited = false
    var shuffle: Bool?               // nil: not known, or the player doesn't have it
    var repeating: RepeatMode?
    var modesAllowed = true          // Spotify blocks shuffle and repeat in some queues
    var trackURI: String?            // Spotify's own address of this song
    var saved: Bool?                 // in Liked Songs; nil until Spotify says
    var artwork: NSImage?
    var cover = CoverKeeper()
    var accent: Color = .white
    var artRequested = ""            // AppleScript artwork already fetched for this track
    var lastSeen = Date()
    var startedAt = Date.distantPast // last paused -> playing transition
    var player: Player? { Player(bundleID: bundleID) }
}

func appURL(_ bundleID: String) -> URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
// Looked up once per app: the open notch asks for them on every redraw.
private var appNames: [String: String] = [:]
private var appIcons: [String: NSImage?] = [:]

func appName(_ bundleID: String) -> String {
    if let n = appNames[bundleID] { return n }
    let n = lookUpAppName(bundleID)
    appNames[bundleID] = n
    return n
}
func appIcon(_ bundleID: String) -> NSImage? {
    if let i = appIcons[bundleID] { return i }
    let i = appURL(bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) }
    appIcons[bundleID] = i
    return i
}
private func lookUpAppName(_ bundleID: String) -> String {
    appURL(bundleID).map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundleID
}

final class NowPlaying: ObservableObject {
    @Published private(set) var sources: [String: Source] = [:]
    @Published private(set) var selectedID: String?
    private var pin: (id: String, at: Date)?
    /// Set by play/pause: players (browsers especially) take a moment to report the new state,
    /// and a late report of the old one would flip the button back and forth.
    private var expectPlaying: (id: String, value: Bool, until: Date)?
    /// Browsers often report "nothing" for an instant between two songs; that only counts if it lasts.
    private var pendingClear: DispatchWorkItem?
    private var mrCurrent: String?          // app the system Now Playing reports right now
    private var helperIn: FileHandle?
    private var helperFailures = 0
    private var lineBuffer = Data()
    private let queue = DispatchQueue(label: "notch.applescript")
    private var scripts: [String: NSAppleScript] = [:]
    private var timer: Timer?
    var onTrackChange: (() -> Void)?

    // What the views show: the selected source.
    var current: Source? { selectedID.flatMap { sources[$0] } }
    var hasMedia: Bool { current != nil }
    var bundleID: String? { current?.bundleID }
    var title: String { current?.title ?? "" }
    var artist: String { current?.artist ?? "" }
    var duration: Double { current?.duration ?? 0 }
    var isPlaying: Bool { current?.playing ?? false }
    var favorited: Bool { current?.favorited ?? false }
    var artwork: NSImage? { current?.artwork }
    var accent: Color { Settings.shared.fixedAccent ?? current?.accent ?? .white }
    var isMusicApp: Bool { current?.player == .music }
    /// Spotify/Music are always controllable; other apps only while the system reports them.
    var canControl: Bool { current.map { $0.player != nil || $0.bundleID == mrCurrent } ?? false }
    var switchable: [Source] { sources.values.sorted { $0.bundleID < $1.bundleID } }

    func start() {
        _ = startHelper()
        refresh()
        // Spotify and Music say when they play, pause or change song, so a paused player only
        // needs a look now and then (it may have been closed).
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
                self?.refreshModes()
            }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.quietTicks = self.scriptedPlaying ? 0 : self.quietTicks + 1
            if self.scriptedPlaying || self.quietTicks % 5 == 0 { self.refresh() }
        }
        timer?.tolerance = 0.5
    }
    /// Whether a player followed by AppleScript was playing at the last look.
    private var scriptedPlaying = true
    private var quietTicks = 0

    func currentPosition(at date: Date) -> Double {
        guard let c = current, c.duration > 0 else { return 0 }
        let p = c.playing ? c.position + date.timeIntervalSince(c.positionDate) : c.position
        return min(max(p, 0), c.duration)
    }

    // MARK: Sources

    private func upsert(_ id: String, title: String, artist: String, duration: Double, position: Double, playing reported: Bool) {
        let now = Date()
        var playing = reported
        if let e = expectPlaying, e.id == id {
            if now < e.until && reported != e.value { playing = e.value } else { expectPlaying = nil }
        }
        var s = sources[id] ?? Source(bundleID: id)
        let newTrack = s.title != title || s.artist != artist
        let hadTrack = !s.title.isEmpty
        // The views advance the position on their own, so the same state reported again is
        // skipped: every write to `sources` redraws the notch. Only a real jump (seek) counts.
        let predicted = s.playing ? s.position + now.timeIntervalSince(s.positionDate) : s.position
        let changed = sources[id] == nil || newTrack || s.playing != playing
            || abs(s.duration - duration) > 0.5 || abs(predicted - position) > 1.5
        guard changed else { return }
        if playing && !s.playing { s.startedAt = now }
        s.title = title
        s.artist = artist
        s.duration = duration
        s.position = position
        s.positionDate = now
        s.playing = playing
        s.lastSeen = now
        if newTrack { s.artRequested = ""; s.trackURI = nil; s.saved = nil }
        sources[id] = s
        if newTrack && id == selectedID { refreshModes() }
        if newTrack && s.player == .music { refreshFavorite() }
        if newTrack && hadTrack && id == selectedID { onTrackChange?() }
    }

    private typealias Cover = (image: NSImage, accent: Color, bytes: String)
    private func setArtwork(_ id: String, _ art: Cover?) {
        guard var s = sources[id] else { return }
        guard let art else {
            // Players report a new song first and its cover a moment later. Clearing right away
            // would flash the placeholder and a white glow in between, so the old cover and color
            // stay a little longer, and only go if no cover arrives for this song.
            guard s.artwork != nil else { return }
            let asked = s.cover.gone()
            sources[id] = s
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self, var now = self.sources[id], now.cover.expired(asked) else { return }
                now.artwork = nil
                now.accent = .white   // the color was the old cover's
                self.sources[id] = now
            }
            return
        }
        if s.cover.arrived(art.bytes) { s.artwork = art.image; s.accent = art.accent }
        sources[id] = s
    }

    /// Decoding a cover and finding its color takes a few milliseconds: not on the main thread.
    private static func decode(_ data: Data?) -> Cover? {
        guard let data, let img = NSImage(data: data) else { return nil }
        return (img, averageColor(img), SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }

    private func remove(_ id: String) {
        if sources[id] != nil { sources[id] = nil }
    }

    private func prune() {
        let now = Date()
        for (id, s) in sources {
            let running = !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
            // Apps the system no longer reports can't be refreshed; drop them once they've gone quiet.
            let forgotten = s.player == nil && id != mrCurrent && !s.playing && now.timeIntervalSince(s.lastSeen) > 600
            if !running || forgotten { sources[id] = nil }
        }
    }

    private func reselect(manual: Bool = false) {
        prune()
        let old = selectedID
        // A pin lasts until it disappears or something else starts playing after it.
        if let p = pin, sources[p.id] == nil || sources.values.contains(where: { $0.bundleID != p.id && $0.startedAt > p.at }) {
            pin = nil
        }
        var next = old
        if let p = pin {
            next = p.id
        } else if let latest = sources.values.filter(\.playing).max(by: { $0.startedAt < $1.startedAt }) {
            next = latest.bundleID
        } else if old == nil || sources[old!] == nil {
            next = mrCurrent.flatMap { sources[$0] != nil ? $0 : nil } ?? switchable.first?.bundleID
        }
        if next != old { selectedID = next; refreshModes() }  // assigning the same value would still redraw
        if !manual, old != nil, selectedID != old, selectedID != nil { onTrackChange?() }
    }

    func select(_ id: String) {
        guard sources[id] != nil else { return }
        pin = (id, Date())
        reselect(manual: true)
    }

    // MARK: MediaRemote helper

    private static let perlLoader = #"use DynaLoader; my $h = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error(); my $s = DynaLoader::dl_find_symbol($h, "np_run") or die "np_run missing"; DynaLoader::dl_install_xsub("main::np_run", $s); main::np_run();"#

    private func startHelper() -> Bool {
        guard let lib = Bundle.main.path(forResource: "helper", ofType: "dylib") else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", Self.perlLoader, lib]
        let input = Pipe(), output = Pipe()
        p.standardInput = input
        p.standardOutput = output
        p.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.consume(d) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.helperIn = nil
                self.lineBuffer.removeAll()
                // What it was reporting can't be updated any more.
                if let id = self.mrCurrent, self.sources[id]?.player == nil { self.remove(id) }
                self.mrCurrent = nil
                self.reselect()
                // It can stop (e.g. around sleep); start it again so browsers keep showing up.
                // Waits longer after each failure in a row, up to a minute.
                let delay = min(60, 3 * pow(2, Double(self.helperFailures)))
                self.helperFailures += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    if self?.helperIn == nil { _ = self?.startHelper() }
                }
            }
        }
        do { try p.run() } catch { return false }
        helperIn = input.fileHandleForWriting
        return true
    }

    private func consume(_ d: Data) {
        helperFailures = 0
        lineBuffer.append(d)
        while let nl = lineBuffer.firstIndex(of: 10) {
            let line = lineBuffer.subdata(in: lineBuffer.startIndex..<nl)
            lineBuffer.removeSubrange(lineBuffer.startIndex...nl)
            if let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { applyHelper(o) }
        }
    }

    private func applyHelper(_ o: [String: Any]) {
        guard let t = o["title"] as? String else {
            guard pendingClear == nil else { return }
            let clear = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingClear = nil
                if let id = self.mrCurrent, self.sources[id]?.player == nil { self.remove(id) }
                self.mrCurrent = nil
                self.reselect()
            }
            pendingClear = clear
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: clear)
            return
        }
        pendingClear?.cancel()
        pendingClear = nil
        let id = (o["bundle"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
        mrCurrent = id
        upsert(id, title: t, artist: o["artist"] as? String ?? "",
               duration: (o["duration"] as? NSNumber)?.doubleValue ?? 0,
               position: (o["elapsed"] as? NSNumber)?.doubleValue ?? 0,
               playing: o["playing"] as? Bool ?? false)
        // Only present when the artwork changed.
        if let b64 = o["artwork"] as? String {
            if b64.isEmpty {
                setArtwork(id, nil)
            } else {
                let track = t + "|" + (o["artist"] as? String ?? "")
                DispatchQueue.global(qos: .userInitiated).async {
                    let art = Self.decode(Data(base64Encoded: b64))
                    DispatchQueue.main.async { [weak self] in
                        // Skipped ahead meanwhile: this cover belongs to a song that's gone.
                        guard let self, let now = self.sources[id], now.title + "|" + now.artist == track else { return }
                        self.setArtwork(id, art)
                        // Here already: no need to ask the player for it too.
                        if art != nil { self.sources[id]?.artRequested = track }
                    }
                }
            }
        }
        reselect()
    }

    // MARK: AppleScript (Spotify + Apple Music)

    private static let queries: [Player: String] = [
        .music: """
        tell application "Music"
          if player state is stopped then return ""
          set t to current track
          set fav to "false"
          try
            set fav to (favorited of t) as text
          end try
          if player state is playing then
            set s to "playing"
          else
            set s to "paused"
          end if
          return (name of t) & "||" & (artist of t) & "||" & ((duration of t) as text) & "||" & ((player position) as text) & "||" & s & "||" & fav & "||"
        end tell
        """,
        .spotify: """
        tell application "Spotify"
          if player state is stopped then return ""
          set t to current track
          if player state is playing then
            set s to "playing"
          else
            set s to "paused"
          end if
          set art to ""
          try
            set art to (artwork url of t) as text
          end try
          return (name of t) & "||" & (artist of t) & "||" & (((duration of t) / 1000) as text) & "||" & ((player position) as text) & "||" & s & "||false||" & art
        end tell
        """,
    ]

    // MARK: Ducking: the music steps back while an agent waits for you

    /// Only touched on `queue`: where the volume was, and where it was put.
    private var ducked: (player: Player, from: Int, to: Int)?

    /// Down to about a third while something waits for an answer; back up, gently, once answered.
    /// Only the player's own volume (Spotify or Music), never the Mac's, and never back over a
    /// volume you changed in the meantime.
    func duck(_ on: Bool) {
        let player = on && isPlaying ? current?.player : nil
        queue.async { [self] in
            if on {
                guard ducked == nil, let p = player,
                      let v = run("tell application \"\(p.rawValue)\" to get sound volume")?.int32Value, v > 15 else { return }
                let to = max(10, Int(Double(v) * 0.35))
                for step in 1...3 {
                    _ = run("tell application \"\(p.rawValue)\" to set sound volume to \(Int(v) - (Int(v) - to) * step / 3)")
                    usleep(40_000)
                }
                ducked = (p, Int(v), to)
            } else {
                guard let d = ducked else { return }
                ducked = nil
                guard let now = run("tell application \"\(d.player.rawValue)\" to get sound volume")?.int32Value,
                      abs(Int(now) - d.to) <= 2 else { return }
                for step in 1...8 {
                    _ = run("tell application \"\(d.player.rawValue)\" to set sound volume to \(d.to + (d.from - d.to) * step / 8)")
                    usleep(70_000)
                }
            }
        }
    }

    /// Quitting while the music is down: put it back first, right away.
    func restoreVolumeNow() {
        queue.sync {
            guard let d = ducked else { return }
            ducked = nil
            _ = run("tell application \"\(d.player.rawValue)\" to set sound volume to \(d.from)")
        }
    }

    // Runs on `queue` only.
    private func run(_ source: String) -> NSAppleEventDescriptor? {
        let script = scripts[source] ?? NSAppleScript(source: source)!
        scripts[source] = script
        var err: NSDictionary?
        return script.executeAndReturnError(&err)
    }

    func refresh() {
        // The app the system reports as Now Playing already comes from the helper.
        let covered = helperIn != nil ? mrCurrent : nil
        queue.async { [self] in
            var results: [(Player, [String]?)] = []
            // Checking first so AppleScript never launches a closed app.
            for p in Player.allCases where p.bundleID != covered
                && !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty {
                let f = run(Self.queries[p]!)?.stringValue.map { $0.components(separatedBy: "||") }
                results.append((p, f.flatMap { $0.count >= 7 ? $0 : nil }))
            }
            DispatchQueue.main.async { self.applyScripts(results) }
        }
    }

    private func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    private func applyScripts(_ results: [(Player, [String]?)]) {
        scriptedPlaying = results.contains { $0.1?[4] == "playing" }
        for (p, f) in results {
            let id = p.bundleID
            guard let f else {
                if id != mrCurrent { remove(id) }
                continue
            }
            // While the system reports this app the helper already keeps it up to date.
            if id != mrCurrent {
                upsert(id, title: f[0], artist: f[1], duration: num(f[2]), position: num(f[3]), playing: f[4] == "playing")
            }
            let fav = f[5] == "true"
            if p == .music, sources[id]?.favorited != fav { sources[id]?.favorited = fav }
            let trackKey = f[0] + "|" + f[1]
            // Once per song (artRequested is reset when the song changes).
            if sources[id]?.artRequested != trackKey {
                sources[id]?.artRequested = trackKey
                loadArtwork(p, url: f[6], trackKey: trackKey)
            }
        }
        reselect()
    }

    private func refreshFavorite() {
        queue.async { [self] in
            let fav = run("tell application \"Music\" to get favorited of current track")?.booleanValue ?? false
            DispatchQueue.main.async {
                let id = Player.music.bundleID
                if self.sources[id] != nil, self.sources[id]?.favorited != fav { self.sources[id]?.favorited = fav }
            }
        }
    }

    private func loadArtwork(_ p: Player, url: String, trackKey: String) {
        let done: (Data?) -> Void = { data in
            let art = Self.decode(data)
            DispatchQueue.main.async {
                guard let s = self.sources[p.bundleID], s.title + "|" + s.artist == trackKey else { return }
                self.setArtwork(p.bundleID, art)
            }
        }
        if p == .spotify, let u = URL(string: url), u.scheme == "https" {
            URLSession.shared.dataTask(with: u) { data, _, _ in done(data) }.resume()
        } else if p == .music {
            queue.async { [self] in
                let d = run("tell application \"Music\" to get raw data of artwork 1 of current track")?.data
                done(d)
            }
        }
    }

    // MARK: Controls (always aimed at the selected source)

    private func command(_ helperLine: String, appleScript: String) {
        guard let c = current else { return }
        if c.bundleID == mrCurrent, let h = helperIn,
           (try? h.write(contentsOf: Data((helperLine + "\n").utf8))) != nil { return }
        guard let p = c.player else { return }
        let src = "tell application \"\(p.rawValue)\" to \(appleScript)"
        queue.async { [self] in
            _ = run(src)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.refresh() }
        }
    }

    func playPause() {
        guard let id = selectedID, var s = sources[id] else { return }
        s.position = currentPosition(at: Date())
        s.positionDate = Date()
        s.playing.toggle()
        if s.playing { s.startedAt = Date() }
        sources[id] = s
        expectPlaying = (id, s.playing, Date().addingTimeInterval(1.5))
        command("toggle", appleScript: "playpause")
    }
    func next() { command("next", appleScript: "next track") }
    func previous() { command("prev", appleScript: "previous track") }
    func seek(to seconds: Double) {
        guard let id = selectedID else { return }
        sources[id]?.position = seconds
        sources[id]?.positionDate = Date()
        command("seek \(seconds)", appleScript: "set player position to \(seconds)")
    }
    func toggleFavorite() {
        guard isMusicApp, let id = selectedID else { return }
        sources[id]?.favorited.toggle()
        let src = "tell application \"Music\" to set favorited of current track to \(favorited)"
        queue.async { [self] in _ = run(src) }
    }
    // MARK: Shuffle, repeat and like

    private static let modeQueries: [Player: String] = [
        .spotify: """
        tell application "Spotify"
          set t to current track
          return ((shuffling) as text) & "||" & ((repeating) as text) & "||" & (id of t) & "||" & (shuffling enabled as text) & "||" & (name of t)
        end tell
        """,
        .music: """
        tell application "Music"
          set n to ""
          try
            set n to name of current track
          end try
          return ((shuffle enabled) as text) & "||" & ((song repeat) as text) & "||" & "||true||" & n
        end tell
        """,
    ]

    /// Read from the player itself, so the buttons show what it's really doing.
    func refreshModes(retry: Bool = true) {
        // A song change arrives five or six times within a second: read once.
        modesSoon?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.readModes(retry: retry) }
        modesSoon = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }
    /// Read off the main thread, on `queue` only.
    private var lastModesLine = ""
    private func readModes(retry: Bool) {
        guard let p = current?.player else { return }
        // Connected, Spotify's own answer counts (its AppleScript can say "off" when it isn't).
        if p == .spotify { Task { @MainActor in await self.readSpotifyModes() } }
        queue.async { [self] in
            // Never launches a closed app.
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty,
                  let f = run(Self.modeQueries[p]!)?.stringValue?.components(separatedBy: "||"), f.count >= 5 else {
                modeLog.notice("player: modes not read")
                return
            }
            // Only when it changes: read at every song, it filled the log.
            let line = "\(f[0]) \(f[1]) \(SpotifyWire.validTrack(f[2]))"
            if line != self.lastModesLine { self.lastModesLine = line; modeLog.notice("player: shuffle \(f[0], privacy: .public) repeat \(f[1], privacy: .public) address \(SpotifyWire.validTrack(f[2]), privacy: .public)") }
            DispatchQueue.main.async { self.applyModes(p, f, retry: retry) }
        }
    }

    private func applyModes(_ p: Player, _ f: [String], retry: Bool) {
        let id = p.bundleID
        guard let s = sources[id] else { return }
        let shuffle = f[0] == "true"
        let mode = p == .spotify ? (f[1] == "true" ? RepeatMode.all : .off) : RepeatMode(rawValue: f[1]) ?? .off
        let online = p == .spotify && MainActor.assumeIsolated { SpotifyAccount.shared.connected }
        if !online || s.shuffle == nil {
            if s.shuffle != shuffle { sources[id]?.shuffle = shuffle }
            if s.repeating != mode { sources[id]?.repeating = mode }
        }
        let allowed = online || f[3] == "true"
        if s.modesAllowed != allowed { sources[id]?.modesAllowed = allowed }
        // Asked for and not done: said, instead of a button that quietly goes back.
        if let e = expectMode, e.id == id {
            expectMode = nil
            if !online && ((e.shuffle != nil && e.shuffle != shuffle) || (e.mode != nil && e.mode != mode)) {
                CommandBar.shared.onResult?(.init(icon: "exclamationmark.triangle", title: L(p == .spotify ? "spotifyIgnored" : "playerIgnored"), detail: nil, ok: false))
            }
        }
        guard p == .spotify else { return }
        // Changing songs, the player and the system can be a moment apart: only this song's address counts.
        guard f[4...].joined(separator: "||") == s.title else {
            if retry { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.refreshModes(retry: false) } }
            return
        }
        let uri = SpotifyWire.validTrack(f[2]) ? f[2] : nil
        if s.trackURI != uri { sources[id]?.trackURI = uri; sources[id]?.saved = nil }
        guard let uri, sources[id]?.saved == nil, checkingSaved != uri else { return }
        Task { @MainActor in
            guard SpotifyAccount.shared.connected else { return }
            checkingSaved = uri
            let saved = try? await SpotifyAccount.shared.isSaved(uri)
            checkingSaved = nil
            if let saved, sources[id]?.trackURI == uri, sources[id]?.saved == nil { sources[id]?.saved = saved }
        }
    }
    private var checkingSaved: String?
    private var modesSoon: DispatchWorkItem?
    private let modeLog = Logger(subsystem: "io.github.notchuser", category: "player")

    private var expectMode: (id: String, shuffle: Bool?, mode: RepeatMode?)?
    private var modesChanged = Date.distantPast
    private var modesRead = Date.distantPast

    @MainActor private func readSpotifyModes() async {
        guard SpotifyAccount.shared.connected else { return }
        let asked = Date()
        guard asked.timeIntervalSince(modesRead) > 1 else { return }   // a song change reports itself several times
        modesRead = asked
        guard let m = try? await SpotifyAccount.shared.modes() else { return }
        // Clicked meanwhile: this answer is older than the click.
        guard modesChanged < asked else { return }
        let id = Player.spotify.bundleID
        if sources[id] != nil, sources[id]?.shuffle != m.shuffle { sources[id]?.shuffle = m.shuffle }
        if sources[id] != nil, sources[id]?.repeating != m.mode { sources[id]?.repeating = m.mode }
    }

    /// Through Spotify's API when connected, AppleScript otherwise.
    private func apply(_ p: Player, shuffle: Bool? = nil, mode: RepeatMode? = nil, script: String) {
        let id = p.bundleID
        let before = (sources[id]?.shuffle, sources[id]?.repeating)
        if let shuffle { sources[id]?.shuffle = shuffle }
        if let mode { sources[id]?.repeating = mode }
        modesChanged = Date()
        Task { @MainActor in
            guard p == .spotify, SpotifyAccount.shared.connected else {
                tell(p, script, expecting: (id, shuffle, mode))
                return
            }
            do {
                if let shuffle { try await SpotifyAccount.shared.set(shuffle: shuffle) }
                if let mode { try await SpotifyAccount.shared.set(mode: mode) }
            } catch {
                if sources[id] != nil { sources[id]?.shuffle = before.0; sources[id]?.repeating = before.1 }
                CommandBar.shared.onResult?(.init(icon: "exclamationmark.triangle", title: L((error as? SpotifyAccount.Problem ?? .failed).key), detail: nil, ok: false))
            }
        }
    }

    private func tell(_ p: Player, _ what: String, expecting: (id: String, shuffle: Bool?, mode: RepeatMode?)) {
        queue.async { [self] in
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty else { return }
            _ = run("tell application \"\(p.rawValue)\" to \(what)")
            // What it really became: some songs and accounts don't allow it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.expectMode = expecting; self.refreshModes() }
        }
    }

    func setShuffle(_ on: Bool? = nil) {
        guard let c = current, let p = c.player else { return }
        let value = on ?? !(c.shuffle ?? false)
        apply(p, shuffle: value, script: p == .spotify ? "set shuffling to \(value)" : "set shuffle enabled to \(value)")
    }
    /// Without a connection, Spotify has only on and off; Music always repeats one song too.
    func setRepeat(_ wanted: RepeatMode? = nil) {
        guard let c = current, let p = c.player else { return }
        let now = c.repeating ?? .off
        var mode = wanted ?? (!repeatsOne ? (now == .off ? .all : .off) : now == .off ? .all : now == .all ? .one : .off)
        if !repeatsOne && mode == .one { mode = .all }
        apply(p, mode: mode, script: p == .spotify ? "set repeating to \(mode != .off)" : "set song repeat to \(mode.rawValue)")
    }

    var repeatsOne: Bool { isMusicApp || MainActor.assumeIsolated { SpotifyAccount.shared.connected } }
    var liked: Bool { current?.player == .spotify ? current?.saved ?? false : favorited }
    /// Music keeps favorites itself; Spotify's live on the account (podcasts and local files have none).
    var canLike: Bool { isMusicApp || current?.trackURI != nil }
    func setLiked(_ on: Bool? = nil) {
        if isMusicApp { if on != favorited { toggleFavorite() }; return }
        guard let c = current, c.player == .spotify, let uri = c.trackURI else { return }
        let id = c.bundleID
        Task { @MainActor in
            func fail(_ key: String) { CommandBar.shared.onResult?(.init(icon: "heart.slash", title: L(key), detail: nil, ok: false)) }
            guard SpotifyAccount.shared.connected else {
                // Its shortcut only toggles, and there's no telling which way: "unlike" isn't guessed.
                guard on != false else { fail("spotifyConnectFirst"); return }
                SpotifyShortcut.like { r in
                    let ok = r == .sent
                    let key = ok ? "spotifyLikeSent" : r == .needsAccess ? "spotifyNeedsAccess" : r == .closed ? "spotifyClosed" : "spotifyLikeFailed"
                    CommandBar.shared.onResult?(.init(icon: ok ? "heart.fill" : "heart.slash", title: L(key), detail: nil, ok: ok))
                }
                return
            }
            let before = sources[id]?.saved
            do {
                // Unknown yet: asked first, so a click never unlikes by accident.
                var known = before
                if known == nil { known = try await SpotifyAccount.shared.isSaved(uri) }
                let value = on ?? !known!
                if sources[id]?.trackURI == uri { sources[id]?.saved = value }
                if value != known { try await SpotifyAccount.shared.set(uri, saved: value) }
            } catch {
                if sources[id]?.trackURI == uri { sources[id]?.saved = before }
                fail((error as? SpotifyAccount.Problem ?? .failed).key)
            }
        }
    }

    func openPlayer(_ id: String? = nil) {
        guard let url = (id ?? bundleID).flatMap(appURL) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

func averageColor(_ img: NSImage) -> Color {
    guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .white }
    var px = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .medium
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let c = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
    // Brighten so it stays visible on the black notch.
    return Color(hue: c.hueComponent, saturation: min(c.saturationComponent * 1.3, 1), brightness: max(c.brightnessComponent, 0.8))
}

// MARK: - Foco (study timer)

/// Mirrors the session the Foco app saves in its own preferences, so its timer
/// shows in the notch without Foco having to know about NotchUser.
final class FocoTimer: ObservableObject {
    struct Session: Codable, Equatable {
        var intention: String
        var cycle: Int
        var totalCycles: Int
        var isBreak: Bool
        var phaseStart: Date
        var phaseEnd: Date
    }

    static let bundleID = "local.foco.app"
    @Published private(set) var session: Session?
    var onPhaseChange: (() -> Void)?
    private var timer: Timer?

    // A countdown of the notch's own (the menu, `notch timer 25m`): no other app needed.
    static weak var current: FocoTimer?
    static let presets = [5, 10, 15, 25, 45, 60]
    private(set) var own: Session?
    private var ownEnd: Timer?
    /// The countdown reached zero (not cancelled); with its label.
    var onFinished: ((String) -> Void)?
    var isOwn: Bool { own != nil && session == own }

    func startOwn(seconds: TimeInterval, label: String = "") {
        let length = min(max(seconds, 1), 24 * 3600)
        own = Session(intention: String(label.prefix(60)), cycle: 1, totalCycles: 1, isBreak: false,
                      phaseStart: Date(), phaseEnd: Date().addingTimeInterval(length))
        UserDefaults.standard.set(length, forKey: "lastTimer")
        saveOwn()
        refresh()
    }

    /// "25" and "25m" are minutes; "90s", "1h", "1h30m" and "1:30" (minutes:seconds) work too.
    static func parse(_ text: String) -> TimeInterval? {
        let t = text.lowercased().filter { !$0.isWhitespace }
        if t.contains(":") {
            let parts = t.split(separator: ":").map { Double($0) }
            guard parts.count == 2, let m = parts[0], let s = parts[1] else { return nil }
            return m * 60 + s > 0 ? m * 60 + s : nil
        }
        if let minutes = Double(t) { return minutes > 0 ? minutes * 60 : nil }
        let re = try? NSRegularExpression(pattern: #"^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s)?$"#)
        guard let m = re?.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        func part(_ i: Int) -> Double { Range(m.range(at: i), in: t).flatMap { Double(t[$0]) } ?? 0 }
        let total = part(1) * 3600 + part(2) * 60 + part(3)
        return total > 0 ? total : nil
    }

    /// What `parse` reads back exactly: "5400s".
    static func compact(_ seconds: TimeInterval) -> String { "\(Int(seconds))s" }

    /// "25 min", "1 h 30 min", "1 min 30 s"
    static func spoken(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        if s < 60 { return "\(s) s" }
        let h = s / 3600, m = s % 3600 / 60, rest = h == 0 ? s % 60 : 0
        return [h > 0 ? "\(h) h" : nil, m > 0 ? "\(m) min" : nil, rest > 0 ? "\(rest) s" : nil].compactMap { $0 }.joined(separator: " ")
    }

    /// "Other…" in the menu: a small question for the length.
    func askLength() {
        let ask = NSAlert()
        ask.messageText = L("timerOtherTitle")
        ask.informativeText = L("timerOtherHint")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "25"
        ask.accessoryView = field
        ask.addButton(withTitle: L("timerStart"))
        ask.addButton(withTitle: L("cancel"))
        ask.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard ask.runModal() == .alertFirstButtonReturn else { return }
        guard let seconds = Self.parse(field.stringValue) else { NSSound.beep(); return }
        startOwn(seconds: seconds)
    }

    func stopOwn() {
        guard own != nil else { return }
        own = nil
        saveOwn()
        refresh()
    }

    private func saveOwn() {
        ownEnd?.invalidate()
        ownEnd = nil
        let d = UserDefaults.standard
        guard let own else { d.removeObject(forKey: "ownTimer"); return }
        d.set(try? JSONEncoder().encode(own), forKey: "ownTimer")
        // The end is a moment in time, so sleeping through it still ends it on waking.
        let t = Timer(fire: own.phaseEnd, interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        ownEnd = t
    }

    func start() {
        Self.current = self
        // A countdown survives restarting the app.
        if let data = UserDefaults.standard.data(forKey: "ownTimer"), let saved = try? JSONDecoder().decode(Session.self, from: data) {
            // One that ended while the app was closed has nothing left to say.
            own = saved.phaseEnd > Date() ? saved : nil
            saveOwn()
        }
        refresh()
        // Without Foco installed there is nothing to follow; check rarely in case it gets installed.
        let interval: TimeInterval = appURL(Self.bundleID) != nil ? 2 : 60
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = interval * 0.25
    }

    func refresh() {
        // A session left behind by a Foco that is no longer running is stale.
        let running = Settings.shared.showFoco && !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
        // Its preferences are only read while it runs: this happens every two seconds.
        var data: Data?
        if running && own == nil {
            let domain = Self.bundleID as CFString
            CFPreferencesAppSynchronize(domain)  // pick up what Foco wrote since the last read
            data = CFPreferencesCopyAppValue("foco.activeSession" as CFString, domain) as? Data
        }
        if let o = own, o.phaseEnd <= Date() {
            own = nil
            saveOwn()
            onFinished?(o.intention)
        }
        let new = own ?? (running ? data.flatMap { try? JSONDecoder().decode(Session.self, from: $0) } : nil)
        guard new != session else { return }
        let phaseChanged = session != nil && new != nil && new?.isBreak != session?.isBreak
        session = new
        if phaseChanged { onPhaseChange?() }
    }

    func remaining(at d: Date) -> TimeInterval { max(0, (session?.phaseEnd ?? d).timeIntervalSince(d)) }

    func progress(at d: Date) -> Double {
        guard let s = session else { return 0 }
        let total = s.phaseEnd.timeIntervalSince(s.phaseStart)
        return total > 0 ? min(1, max(0, d.timeIntervalSince(s.phaseStart) / total)) : 0
    }

    /// The notch's own timer wears the highlight color you picked.
    var color: Color { isOwn ? (Settings.shared.fixedAccent ?? .orange) : session?.isBreak == true ? .green : .orange }
    var symbol: String { isOwn ? "timer" : session?.isBreak == true ? "cup.and.saucer.fill" : "scope" }

    func open() {
        guard !isOwn, let url = appURL(Self.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
                         : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Live activities (builds, deploys, AI agents)
//
// Anything can appear in the notch by leaving a small JSON file in the activities folder, so
// scripts, CI watchers and agents need no SDK. The app's own binary doubles as the command-line
// tool (`NotchUser run -- make`), and `NotchUser agent-hook` connects Claude Code, Codex and Copilot.

struct Activity: Codable, Equatable, Identifiable {
    enum State: String, Codable { case running, waiting, done, failed }
    var id = ""              // the file name, not stored inside it
    var title: String
    var detail: String?
    var state: State
    var progress: Double?    // 0...1; nil while it's unknown
    var question: String?    // what a waiting activity asks
    /// Multiple choice, when the agent asks you to pick (instead of allow/deny).
    struct Option: Codable, Equatable, Hashable { var label: String; var description: String? }
    var options: [Option]?
    var multi: Bool?         // several options can be picked
    var header: String?      // a short tag for the question
    var step: String?        // "1/2" when the agent asks several questions in a row
    var summary: String?     // an agent's closing words: what it did
    var icon: String?        // SF Symbol
    var app: String?         // bundle ID brought forward on click
    var open: String?        // URL or path opened on click (wins over app)
    var pid: Int32?          // the activity goes away if this process dies
    var trust: Bool?         // a plain shell command, shown exactly as it runs: "always" may apply
    /// The agent's own to-do list, as it keeps it: what's done, what it's on, what's left.
    struct Step: Codable, Equatable, Hashable {
        var id: String?
        var text: String
        var doing: String?   // "Running the tests", while it's the current one
        var state: String    // pending, active or done
    }
    var steps: [Step]?
    var action: String?      // what the agent is doing right now: "Editing main.swift"
    var subagents: Int?      // helpers it started that are still working
    var started: Date?
    var updated: Date?

    private enum CodingKeys: String, CodingKey {
        case title, detail, state, progress, question, options, multi, header, step, summary, icon, app, open, pid, trust, steps, action, subagents, started, updated
    }

    /// Commands worth a second look before they're allowed. Never trusted automatically.
    static func isRisky(_ text: String) -> Bool {
        riskyPatterns.contains { text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }
    private static let riskyPatterns = [
        // The first rule, whole: the ones below only add to it.
        #"\brm\s+-[a-z]*[rf]|\bsudo\b|\b(curl|wget)\b.*\|\s*(sudo\s+)?(ba|z)?sh\b|git\s+push\b.*(--force|\s-f\b)|git\s+(reset\s+--hard|clean\s+-[a-z]*f)|chmod\s+(-R\s+)?777|\bmkfs\b|\bdd\s+if=|>\s*/dev/(sd|disk|rdisk)|drop\s+(table|database)|:\(\)\s*\{"#,
        #"(?<![\w-])rm\s[^|;&\n]*(?<=\s)(-[a-z]*[rf]|--(recursive|force))"#, #"\bfind\b.*\s-(delete\b|exec(dir)?\s+(\S*/)?rm\b)"#,
        #"\bsudo\b"#, #"\bmkfs\b"#, #"\bdd\s+if="#, #">\s*/dev/(sd|disk|rdisk)"#, #"\bdiskutil\s+\S*(erase|partition|delete)"#,
        // What was just downloaded, run without being read.
        // (Anything may come in between, a quoted ";" included: seeing too much is the safe side.)
        #"\b(curl|wget)\b[\s\S]*\|\s*(sudo\s+)?(env\s+)?(\S*/)?((ba|z|da|k)?sh|python[\d.]*|perl|ruby|node)\b"#,
        #"\b((ba|z)?sh|source|eval)\b[\s\S]*[<$]\(\s*(curl|wget)\b"#,
        // Work that isn't saved anywhere else, and history others have.
        #"\bgit\b[^|;&\n]*\spush\b[^|;&\n]*\s(--force|--mirror|--delete|-[a-z]*[fd]\b|[+:]\S)"#,
        #"\bgit\b[^|;&\n]*\s(reset\b[^|;&\n]*\s--hard|clean\b[^|;&\n]*\s(-[a-z]*f|--force)|checkout\b[^|;&\n]*\s(--\s|\.(\s|$)|-f\b|--force)|restore\s|stash\s+(drop|clear))"#,
        #"\bchmod\b[^|;&\n]*\s0?777\b"#, #"drop\s+(table|database)"#, #":\(\)\s*\{"#,
    ]
    var risky: Bool { state == .waiting && Activity.isRisky(question ?? "") }
    /// Exactly this command can be allowed from now on (not risky, and not cut short).
    var trustable: Bool { agent != nil && trust == true && !risky && !isChoice && question?.hasSuffix("…") == false }
    /// How long the buttons sleep after a request appears.
    var armDelay: TimeInterval { risky ? 1.5 : 0.6 }

    var hasPlan: Bool { !(steps ?? []).isEmpty }
    var planFraction: Double? { hasPlan ? Double(stepsDone) / Double(steps?.count ?? 1) : nil }
    var stepsDone: Int { (steps ?? []).filter { $0.state == "done" }.count }
    var currentStep: Step? { (steps ?? []).first { $0.state == "active" } }

    /// The coding agent this activity belongs to, if any.
    var agent: Agent? { Agent.allCases.first { id.hasPrefix($0.rawValue + "-") } }

    /// A question to answer by picking one of its options.
    var isChoice: Bool { state == .waiting && !(options ?? []).isEmpty }

    var finished: Bool { state == .done || state == .failed }

    func elapsed(at now: Date) -> TimeInterval {
        let end = finished ? (updated ?? now) : now
        return max(0, end.timeIntervalSince(started ?? updated ?? now))
    }

    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t)
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m" }
        return String(format: "%dh %02dm", s / 3600, s % 3600 / 60)
    }
}

/// The folder both sides share: tools write `<id>.json`, the notch answers in `<id>.reply`.
enum ActivityFiles {
    static let appID = "io.github.notchuser"
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NotchUser/Activities", isDirectory: true)
    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; return e }()

    static func safe(_ id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber || "-_.".contains($0) ? $0 : "-" }.prefix(80))
    }
    static func url(_ id: String, _ ext: String = "json") -> URL { dir.appendingPathComponent(safe(id) + "." + ext) }

    static func read(_ id: String) -> Activity? {
        guard let data = try? Data(contentsOf: url(id)), var a = try? decoder.decode(Activity.self, from: data) else { return nil }
        a.id = id
        return a
    }
    static func write(_ a: Activity) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var a = a
        a.updated = Date()
        try? encoder.encode(a).write(to: url(a.id), options: .atomic)
    }
    static func remove(_ id: String) {
        for ext in ["json", "reply", "lock"] { try? FileManager.default.removeItem(at: url(id, ext)) }
    }
}

func processAlive(_ pid: Int32) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

/// Commands you chose to always allow: exactly that text, in exactly that folder.
enum TrustedCommands {
    struct Rule: Codable, Hashable, Identifiable {
        var folder: String
        var command: String
        var id: String { folder + "\n" + command }
    }
    private static let url = ActivityFiles.dir.deletingLastPathComponent().appendingPathComponent("trusted.json")

    static func all() -> [Rule] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([Rule].self, from: $0) } ?? []
    }
    static func save(_ rules: [Rule]) {
        try? JSONEncoder().encode(rules).write(to: url, options: .atomic)
    }
    static func add(folder: String, command: String) {
        let rule = Rule(folder: folder, command: command)
        var rules = all()
        if !rules.contains(rule) { rules.append(rule); save(rules) }
    }
    static func allows(folder: String, command: String) -> Bool {
        !Activity.isRisky(command) && all().contains(Rule(folder: folder, command: command))
    }
}

/// Follows the activities folder. Idle costs nothing: the kernel wakes it when a file changes.
final class Activities: ObservableObject {
    static weak var current: Activities?
    @Published private(set) var items: [Activity] = []
    var onAttention: (() -> Void)?  // something started waiting for an answer
    var onFinish: (([Activity]) -> Void)?  // what just finished
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var liveness: Timer?
    private var expiry: [String: DispatchWorkItem] = [:]
    private var seen: Set<String> = []
    /// Finished activities stay until the notch has shown them, then leave shortly after.
    private let keepUnseen: TimeInterval = 600, keepSeen: TimeInterval = 9
    /// A task done well needs no keeping: long enough to see it finish, then the list is the work in progress.
    /// (Failures and updates keep the longer stay: they ask for something.)
    private let keepDone: TimeInterval = 90
    /// An update waits for its click, seen or not: an hour, unless it's put away.
    private let keepUpdate: TimeInterval = 3600
    private func stay(_ a: Activity) -> TimeInterval { a.state != .done ? keepUnseen : a.isUpdate ? keepUpdate : keepDone }

    private let devTasks = DevTasks()

    /// The folder is always followed (the kernel wakes us, so idle costs nothing): the notch
    /// command and notchuser:// work on their own. The add-on adds the agents and automatic detection.
    func update() {
        start()
        devTasks.update(Settings.shared.activitiesEnabled)
    }

    private func start() {
        guard source == nil else { return }
        try? FileManager.default.createDirectory(at: ActivityFiles.dir, withIntermediateDirectories: true)
        let fd = Darwin.open(ActivityFiles.dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        s.setEventHandler { [weak self] in self?.scheduleReload() }
        s.setCancelHandler { close(fd) }
        s.resume()
        source = s
        reload()
    }

    /// A tool often writes several times in a row; read once they settle.
    private func scheduleReload() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.reload() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: w)
    }

    func reload() {
        guard source != nil else { return }
        let files = (try? FileManager.default.contentsOfDirectory(at: ActivityFiles.dir, includingPropertiesForKeys: nil)) ?? []
        let now = Date()
        var new: [Activity] = []
        for f in files where f.pathExtension == "json" {
            let id = f.deletingPathExtension().lastPathComponent
            guard let a = ActivityFiles.read(id) else { continue }
            // Left behind by a process that died, or by a tool that never said it was finished.
            let dead = a.pid.map { !processAlive($0) } ?? false
            if !a.finished && (dead || now.timeIntervalSince(a.updated ?? now) > 6 * 3600) {
                ActivityFiles.remove(id)
                continue
            }
            new.append(a)
        }
        func rank(_ a: Activity) -> Int { [.waiting: 0, .running: 1, .failed: 2, .done: 3][a.state] ?? 4 }
        new.sort { (rank($0), $0.started ?? .distantPast) < (rank($1), $1.started ?? .distantPast) }

        let old = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // A new question counts too, also the next one of a series.
        let attention = new.contains { $0.state == .waiting && (old[$0.id]?.state != .waiting || old[$0.id]?.question != $0.question) }
        // Only fresh endings: a finished file found at launch isn't news.
        let finished = new.filter { $0.finished && old[$0.id]?.finished != true && now.timeIntervalSince($0.updated ?? .distantPast) < 30 }
        for a in new {
            if !a.finished { seen.remove(a.id); expiry.removeValue(forKey: a.id)?.cancel() }
            else if expiry[a.id] == nil {
                expire(a.id, after: stay(a) - now.timeIntervalSince(a.updated ?? now))
            }
        }
        if new != items { items = new }

        // Processes can die without saying so; check on them while anything is attached to one.
        let watch = items.contains { $0.pid != nil && !$0.finished }
        if watch, liveness == nil {
            liveness = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.reload() }
            liveness?.tolerance = 1
        } else if !watch {
            liveness?.invalidate()
            liveness = nil
        }
        if attention { onAttention?() } else if !finished.isEmpty { onFinish?(finished) }
    }

    private func expire(_ id: String, after seconds: TimeInterval) {
        expiry[id]?.cancel()
        let w = DispatchWorkItem { [weak self] in
            ActivityFiles.remove(id)
            self?.expiry[id] = nil
            self?.seen.remove(id)
        }
        expiry[id] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, seconds), execute: w)
    }

    /// The notch is open and showing them: finished ones can leave soon.
    func markSeen() {
        for a in items.prefix(NotchState.maxActivities) where a.finished && !seen.contains(a.id) && !(a.isUpdate && a.state == .done) {
            seen.insert(a.id)
            expire(a.id, after: keepSeen)
        }
    }

    var waiting: Bool { items.contains { $0.state == .waiting } }
    /// How many wait for an answer, the rows below the first three included.
    var pendingCount: Int { AgentsBadge.pending(items) }

    var onAnswered: (() -> Void)?

    /// "allow", "deny" or "ask" (answer in the terminal instead).
    func answer(_ a: Activity, _ reply: String) {
        // Already answered (a double click): the hook took its reply and removed the request.
        guard FileManager.default.fileExists(atPath: ActivityFiles.url(a.id).path) else { return }
        try? reply.write(to: ActivityFiles.url(a.id, "reply"), atomically: true, encoding: .utf8)
        onAnswered?()
    }

    /// The picked option labels of a multiple-choice question.
    func choose(_ a: Activity, _ labels: [String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: labels), let text = String(data: data, encoding: .utf8) else { return }
        answer(a, text)
    }

    var question: Activity? { items.first { $0.isChoice } }

    /// An agent just finished and said what it did: the newest one, shown as a card.
    var result: Activity? {
        items.filter { $0.finished && $0.agent != nil && $0.summary != nil }.max { ($0.updated ?? .distantPast) < ($1.updated ?? .distantPast) }
    }

    func dismiss(_ a: Activity) {
        ActivityFiles.remove(a.id)
        withAnimation(NotchMoves.change) { items.removeAll { $0.id == a.id } }
    }

    func activate(_ a: Activity) {
        if a.isUpdate {
            if a.state == .done { Updates.shared.install() }
            return
        }
        if let o = a.open, let url = o.hasPrefix("/") ? URL(fileURLWithPath: o) : URL(string: o) {
            NSWorkspace.shared.open(url)
        } else if let b = a.app {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: b).first {
                running.activate()
            } else if let url = appURL(b) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            }
        }
    }
}

/// Once a day, asks GitHub for the latest release. A newer one shows up in the notch,
/// as an activity that installs it, and stays in the notch's menu until then.
final class Updates: ObservableObject {
    static let shared = Updates()
    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    /// Shown as a button at the top of the open notch, on every page, for as long as there is one.
    @Published private(set) var available: (version: String, page: URL, asset: URL?, digest: String?)?
    private var timer: Timer?
    @Published private(set) var installing = false
    /// Clicked before this launch had looked for it: installed as soon as it's found.
    private var wanted = false
    private var firstCheck: DispatchWorkItem?
    /// The answer to a check from the menu: an update, none, or nil when GitHub couldn't be reached.
    var onChecked: ((Bool?) -> Void)?

    func start() {
        timer?.invalidate()
        timer = nil
        firstCheck?.cancel()
        guard Settings.shared.checkUpdates else { available = nil; return }
        // Not right at login, when everything else is starting too.
        let first = DispatchWorkItem { [weak self] in self?.check() }
        firstCheck = first
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: first)
        // Timers stand still while the Mac sleeps: a day-long one could take most of a week, and a check
        // without internet waited for the next. So the clock is looked at now and then instead.
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            if Self.due(last: UserDefaults.standard.object(forKey: "updateChecked") as? Date, now: Date()) { self?.check() }
        }
        timer?.tolerance = 300
    }

    /// A day after the last check that got an answer.
    static func due(last: Date?, now: Date) -> Bool { last.map { abs(now.timeIntervalSince($0)) >= 24 * 3600 } ?? true }
    /// Said once, and again after three days if it's still not installed: the first time may have
    /// come and gone with nobody at the Mac.
    static func announces(_ version: String, said: String?, at: Date?, now: Date) -> Bool {
        said != version || (at.map { abs(now.timeIntervalSince($0)) >= 3 * 24 * 3600 } ?? true)
    }

    /// `manual`: asked for from the menu, so it always answers (up to date, or couldn't check).
    func check(manual: Bool = false) {
        guard Settings.shared.checkUpdates,
              let url = URL(string: "https://api.github.com/repos/Magnumja/NotchUser/releases/latest") else { return }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let page = (json["html_url"] as? String).flatMap(URL.init(string:)),
                  page.scheme == "https", page.host == "github.com" else {
                if manual { DispatchQueue.main.async { self.wanted = false; self.onChecked?(nil) } }
                return
            }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let zip = (json["assets"] as? [[String: Any]])?.first { $0["name"] as? String == "NotchUser.zip" }
            let asset = (zip?["browser_download_url"] as? String).flatMap(URL.init(string:))
            let digest = zip?["digest"] as? String
            DispatchQueue.main.async {
                // Asked for: say it again even if this version was already announced.
                UserDefaults.standard.set(Date(), forKey: "updateChecked")
                if manual { UserDefaults.standard.removeObject(forKey: "updateAnnounced") }
                self.found(version, page, asset, digest)
                if manual { self.onChecked?(self.available != nil) }
            }
        }.resume()
    }

    /// "1.10.0" is newer than "1.9.2".
    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Installed with Homebrew: the cask is the way to update.
    private var viaHomebrew: Bool {
        ["/opt/homebrew", "/usr/local"].contains { FileManager.default.fileExists(atPath: $0 + "/Caskroom/notchuser") }
    }

    private func found(_ version: String, _ page: URL, _ asset: URL?, _ digest: String?) {
        guard Self.newer(version, than: Self.current) else { available = nil; wanted = false; return }
        available = (version, page, asset, digest)
        if wanted { wanted = false; install(); return }
        let d = UserDefaults.standard
        guard !installing, Self.announces(version, said: d.string(forKey: "updateAnnounced"), at: d.object(forKey: "updateAnnouncedAt") as? Date, now: Date()) else { return }
        d.set(version, forKey: "updateAnnounced")
        d.set(Date(), forKey: "updateAnnouncedAt")
        ActivityFiles.write(Activity(id: "update-" + version, title: L("updateAvailable", version),
                                     detail: L(viaHomebrew ? "updateBrew" : "updateHint"), state: .done,
                                     icon: "arrow.down.circle.fill", started: Date()))
    }

    private struct Refused: Error {}

    /// One click: download, check it's the published file and the right app, swap, reopen.
    /// With Homebrew (the cask owns the app), or if anything looks wrong, the release page opens instead.
    func install() {
        guard !installing else { return }
        guard let u = available else { wanted = true; check(manual: true); return }
        guard !viaHomebrew, let asset = u.asset, asset.scheme == "https", asset.host == "github.com", let digest = u.digest else {
            NSWorkspace.shared.open(u.page)
            return
        }
        installing = true
        let id = "update-" + u.version
        func say(_ state: Activity.State, _ detail: String) {
            ActivityFiles.write(Activity(id: id, title: L("updateAvailable", u.version), detail: detail, state: state,
                                         icon: "arrow.down.circle.fill", pid: state == .running ? getpid() : nil, started: Date()))
        }
        say(.running, L("updateDownloading"))
        URLSession.shared.downloadTask(with: asset) { file, response, _ in
            do {
                guard let file, (response as? HTTPURLResponse)?.statusCode == 200 else { throw Refused() }
                let sum = SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe))
                guard digest == "sha256:" + sum.map({ String(format: "%02x", $0) }).joined() else { throw Refused() }
                let fm = FileManager.default
                let dir = fm.temporaryDirectory.appendingPathComponent("notchuser-update-" + UUID().uuidString)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                defer { try? fm.removeItem(at: dir) }
                try Self.run("/usr/bin/ditto", ["-x", "-k", file.path, dir.path])
                let new = dir.appendingPathComponent("NotchUser.app")
                guard let info = Bundle(url: new)?.infoDictionary, info["CFBundleIdentifier"] as? String == ActivityFiles.appID,
                      info["CFBundleShortVersionString"] as? String == u.version else { throw Refused() }
                try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", new.path])
                let target = AppLocation.misplaced ? URL(fileURLWithPath: "/Applications/NotchUser.app") : Bundle.main.bundleURL
                var trashed: NSURL?
                if fm.fileExists(atPath: target.path) { try fm.trashItem(at: target, resultingItemURL: &trashed) }
                do {
                    try fm.moveItem(at: new, to: target)
                } catch {
                    if let old = trashed as URL? { try? fm.moveItem(at: old, to: target) }
                    throw error
                }
                ActivityFiles.remove(id)
                AppLocation.relaunch(target)
            } catch {
                DispatchQueue.main.async {
                    self.installing = false
                    say(.failed, L("updateFailed"))
                    NSWorkspace.shared.open(u.page)
                }
            }
        }.resume()
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Refused() }
    }
}

/// Opened from Downloads, macOS runs a temporary copy that disappears (and can't start at login):
/// offer to move the app where it belongs.
enum AppLocation {
    /// Opens `app` once this process is gone (opening it earlier would just bring this one forward), then quits.
    static func relaunch(_ app: URL) {
        let again = Process()
        again.executableURL = URL(fileURLWithPath: "/bin/sh")
        again.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", app.path, String(getpid())]
        try? again.run()
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    static var misplaced: Bool {
        let path = Bundle.main.bundlePath
        let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
        return path.contains("/AppTranslocation/") || path.hasPrefix(downloads + "/")
    }

    /// Where the temporary copy came from (nil when it isn't one).
    private static var original: URL? {
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        guard Bundle.main.bundlePath.contains("/AppTranslocation/"),
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "SecTranslocateCreateOriginalPathForURL") else { return nil }
        let call = unsafeBitCast(symbol, to: Original.self)
        return call(Bundle.main.bundleURL as CFURL, nil)?.takeRetainedValue() as URL?
    }

    static func offerMove() {
        guard misplaced else { return }
        NSApp.activate(ignoringOtherApps: true)
        let ask = NSAlert()
        ask.messageText = L("moveTitle")
        ask.informativeText = L("moveBody")
        ask.addButton(withTitle: L("moveConfirm"))
        ask.addButton(withTitle: L("moveLater"))
        guard ask.runModal() == .alertFirstButtonReturn else { return }
        do {
            let fm = FileManager.default
            let target = URL(fileURLWithPath: "/Applications/NotchUser.app")
            let source = original ?? Bundle.main.bundleURL
            // Copy next to it first: a copy that fails (disk full) leaves the old one where it was.
            let staged = URL(fileURLWithPath: "/Applications/.NotchUser-new.app")
            try? fm.removeItem(at: staged)
            try fm.copyItem(at: Bundle.main.bundleURL, to: staged)
            var trashed: NSURL?
            if fm.fileExists(atPath: target.path) { try fm.trashItem(at: target, resultingItemURL: &trashed) }
            do { try fm.moveItem(at: staged, to: target) } catch {
                if let old = trashed as URL? { try? fm.moveItem(at: old, to: target) }
                try? fm.removeItem(at: staged)
                throw error
            }
            // The first launch was already approved; without this macOS would make another temporary copy.
            let clear = Process()
            clear.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
            clear.arguments = ["-dr", "com.apple.quarantine", target.path]
            try clear.run()
            clear.waitUntilExit()
            if source != target { try? fm.trashItem(at: source, resultingItemURL: nil) }
            relaunch(target)
        } catch {
            let failed = NSAlert(error: error)
            failed.runModal()
        }
    }
}

/// `NotchUser <command>` from a terminal, a script or a hook. Runs without starting the app.
enum CLI {
    static let usage = """
    NotchUser live activities

      NotchUser run [--title T] [--] command args…   run a command and show it in the notch
      NotchUser set <id> --title T [--detail D] [--state running|waiting|done|failed]
                         [--progress 0-1] [--icon symbol] [--open url-or-path]
      NotchUser ask <id> --title T --question Q [--timeout seconds]
                         waits for Allow/Deny in the notch; prints allow, deny or nothing
                         (exit 0, 1 or 2)
      NotchUser clear <id>
      NotchUser connect | disconnect claude|codex|copilot
                                                     add or remove an agent's hooks
      NotchUser agent-hook claude|codex|copilot      for the agents' hooks (reads JSON on stdin)

    Turn on Live activities in NotchUser's add-ons first.

    """

    /// nil: not a command, so start the app.
    static func run(_ args: [String]) -> Int32? {
        guard let cmd = args.first else { return nil }
        let rest = Array(args.dropFirst())
        switch cmd {
        case "run": return runCommand(rest)
        case "set": return set(rest)
        case "ask": return ask(rest)
        case "clear":
            guard let id = rest.first else { return fail() }
            ActivityFiles.remove(id)
            return 0
        case "claude-hook": return agentHook(.claude, event: nil)
        case "agent-hook":
            guard let agent = rest.first.flatMap(Agent.init(rawValue:)) else { return fail() }
            return agentHook(agent, event: rest.dropFirst().first)
        case "connect", "disconnect", "claude-connect", "claude-disconnect":
            let on = cmd.hasSuffix("connect") && !cmd.hasSuffix("disconnect")
            guard let agent = cmd.hasPrefix("claude") ? .claude : rest.first.flatMap(Agent.init(rawValue:)) else { return fail() }
            do {
                try AgentHooks.set(agent, on)
                print(on ? "Connected \(agent.name): \(AgentHooks.configURL(agent).path)" : "Disconnected \(agent.name)")
                return 0
            } catch {
                FileHandle.standardError.write("Couldn't read \(AgentHooks.configURL(agent).path)\n".data(using: .utf8)!)
                return 1
            }
        case "help", "-h", "--help":
            print(usage, terminator: "")
            return 0
        default: return nil
        }
    }

    private static func fail() -> Int32 {
        FileHandle.standardError.write(usage.data(using: .utf8)!)
        return 64
    }

    /// `--key value` pairs and positional arguments. With `command`, everything from the first
    /// positional on belongs to the command (`run make --jobs 4`); `--` also ends the options.
    private static func parse(_ args: [String], command: Bool = false) -> (opts: [String: String], rest: [String]) {
        var opts: [String: String] = [:], rest: [String] = []
        var i = 0
        while i < args.count {
            let a = args[i]
            if a == "--" { rest += args[(i + 1)...]; break }
            if command && !rest.isEmpty { rest += args[i...]; break }
            if a.hasPrefix("--"), i + 1 < args.count {
                opts[String(a.dropFirst(2))] = args[i + 1]
                i += 2
            } else {
                rest.append(a)
                i += 1
            }
        }
        return (opts, rest)
    }

    /// The live-activities add-on is on and the app is there to show them.
    static var enabled: Bool {
        let id = ActivityFiles.appID as CFString
        CFPreferencesAppSynchronize(id)
        guard CFPreferencesCopyAppValue("activitiesEnabled" as CFString, id) as? Bool == true else { return false }
        return appRunning
    }

    private static var appRunning: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: ActivityFiles.appID)
            .contains { $0.processIdentifier != getpid() }
    }

    /// The app this was started from (Terminal, iTerm, VS Code…), to bring forward on click.
    private static var hostApp: String? {
        let id = ProcessInfo.processInfo.environment["__CFBundleIdentifier"]
        return id == ActivityFiles.appID ? nil : id
    }

    private static func folderName(_ path: String) -> String { URL(fileURLWithPath: path).lastPathComponent }

    private static var privateMode: Bool {
        CFPreferencesCopyAppValue("privateAgents" as CFString, ActivityFiles.appID as CFString) as? Bool == true
    }

    /// Clicking goes back to the very window, for the editors that can be asked for one.
    private static func windowLink(_ folder: String) -> String? {
        let schemes = ["com.microsoft.VSCode": "vscode", "com.todesktop.230313mzl4w4u92": "cursor"]
        guard !folder.isEmpty, let scheme = hostApp.flatMap({ schemes[$0] }),
              let path = folder.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return "\(scheme)://file\(path)"
    }

    private static func runCommand(_ args: [String]) -> Int32 {
        let (opts, cmd) = parse(args, command: true)
        guard !cmd.isEmpty else { return fail() }
        let on = enabled
        var a = Activity(id: opts["id"] ?? "run-\(getpid())", title: opts["title"] ?? cmd.joined(separator: " "),
                         detail: opts["detail"] ?? folderName(FileManager.default.currentDirectoryPath),
                         state: .running, icon: opts["icon"] ?? "terminal.fill", app: hostApp, open: opts["open"],
                         pid: getpid(), started: Date())
        if on { ActivityFiles.write(a) }

        // Same process group as us, so Ctrl-C reaches the command; we stay to report how it ended.
        var child: pid_t = 0
        var argv: [UnsafeMutablePointer<CChar>?] = cmd.map { strdup($0) } + [nil]
        var envp: [UnsafeMutablePointer<CChar>?] = ProcessInfo.processInfo.environment.map { strdup("\($0)=\($1)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        let rc = posix_spawnp(&child, cmd[0], nil, nil, &argv, &envp)
        guard rc == 0 else {
            FileHandle.standardError.write("NotchUser: \(cmd[0]): \(String(cString: strerror(rc)))\n".data(using: .utf8)!)
            if on { a.state = .failed; a.detail = String(cString: strerror(rc)); a.pid = nil; ActivityFiles.write(a) }
            return 127
        }
        signal(SIGINT, SIG_IGN)
        signal(SIGQUIT, SIG_IGN)
        var status: Int32 = 0
        while waitpid(child, &status, 0) == -1 && errno == EINTR {}
        let sig = status & 0x7f
        let code = sig == 0 ? (status >> 8) & 0xff : 128 + sig
        if on {
            a.state = code == 0 ? .done : .failed
            if code != 0 { a.detail = sig == 0 ? "exit \(code)" : String(cString: strsignal(sig)) }
            a.pid = nil
            ActivityFiles.write(a)
        }
        return code
    }

    private static func set(_ args: [String]) -> Int32 {
        let (opts, rest) = parse(args)
        guard let id = rest.first else { return fail() }
        var a = ActivityFiles.read(id) ?? Activity(id: id, title: opts["title"] ?? id, state: .running, app: hostApp, started: Date())
        a.id = id
        if let v = opts["title"] { a.title = v }
        if let v = opts["detail"] { a.detail = v }
        if let v = opts["state"] {
            guard let s = Activity.State(rawValue: v) else { return fail() }
            if a.finished && s == .running { a.started = Date() }
            a.state = s
        }
        if let v = opts["progress"] { a.progress = Double(v).map { min(1, max(0, $0)) } }
        if let v = opts["icon"] { a.icon = v }
        if let v = opts["open"] { a.open = v }
        ActivityFiles.write(a)
        return 0
    }

    private static func ask(_ args: [String]) -> Int32 {
        let (opts, rest) = parse(args)
        guard let id = rest.first, let question = opts["question"] else { return fail() }
        var a = ActivityFiles.read(id) ?? Activity(id: id, title: opts["title"] ?? id, state: .running, app: hostApp, started: Date())
        a.id = id
        if let v = opts["title"] { a.title = v }
        a.question = question
        a.icon = a.icon ?? "questionmark.bubble.fill"
        let answer = waitForAnswer(a, timeout: opts["timeout"].flatMap(Double.init) ?? 600)
        if let answer, answer != "ask" { print(answer) }
        return answer == "allow" ? 0 : answer == "deny" ? 1 : 2
    }

    /// What to leave behind if the wait is cancelled; nil takes the question's own file away.
    private static var restoreOnSignal: Activity?
    private static var signalSources: [DispatchSourceSignal] = []

    /// Shows the question and waits for the notch's answer. Gives up (nil) when the time runs
    /// out or the app quits, and puts the activity back to running either way.
    private static func waitForAnswer(_ a: Activity, timeout: TimeInterval, ownFile: Bool = false) -> String? {
        guard enabled else { return nil }
        let replyURL = ActivityFiles.url(a.id, "reply")
        try? FileManager.default.removeItem(at: replyURL)
        var waiting = a
        waiting.state = .waiting
        ActivityFiles.write(waiting)
        var after = a
        after.state = .running
        after.question = nil
        after.options = nil
        after.multi = nil
        after.header = nil
        after.step = nil
        // Cancelled (e.g. the question was answered elsewhere): don't leave it up in the notch.
        restoreOnSignal = ownFile ? nil : after
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: s, queue: .global())
            src.setEventHandler {
                if let r = restoreOnSignal { ActivityFiles.write(r) } else { ActivityFiles.remove(a.id) }
                exit(128 + s)
            }
            src.resume()
            signalSources.append(src)
        }
        let deadline = Date().addingTimeInterval(timeout)
        var lastCheck = Date()
        var answer: String?
        while Date() < deadline {
            if let r = try? String(contentsOf: replyURL, encoding: .utf8) {
                try? FileManager.default.removeItem(at: replyURL)
                answer = r.trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
            if Date().timeIntervalSince(lastCheck) > 5 {
                lastCheck = Date()
                if !appRunning || ActivityFiles.read(a.id) == nil { break }  // quit, or dismissed
            }
            usleep(200_000)
        }
        if ownFile { ActivityFiles.remove(a.id) } else { ActivityFiles.write(after) }
        return answer
    }

    /// One handler for every agent event we use; see AgentHooks for the wiring. Claude Code and
    /// Codex share a format; Copilot's is close, and names the event in the command.
    private static func agentHook(_ agent: Agent, event named: String?) -> Int32 {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard enabled, let j = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any],
              let event = (j["hook_event_name"] as? String) ?? named else {
            // Codex reads a hook's output as JSON.
            if agent == .codex { FileHandle.standardOutput.write(Data("{}".utf8)) }
            return 0
        }
        let session = (j["session_id"] as? String) ?? (j["sessionId"] as? String) ?? "session"
        let id = agent.rawValue + "-" + ActivityFiles.safe(String(session.prefix(12)))
        let folder = folderName(j["cwd"] as? String ?? "")
        let existing = ActivityFiles.read(id)
        var a = existing ?? Activity(id: id, title: "", state: .running, started: Date())
        a.id = id
        a.title = folder.isEmpty || folder == "/" ? agent.name : "\(agent.name) · \(folder)"
        a.icon = agent.icon
        a.app = a.app ?? hostApp ?? agent.app
        a.open = a.open ?? windowLink(j["cwd"] as? String ?? "")

        switch event {
        case "UserPromptSubmit", "userPromptSubmitted":
            a.state = .running
            a.question = nil
            a.summary = nil
            a.action = nil
            a.subagents = nil
            a.started = Date()
            // A list that was finished belongs to what was asked before.
            if a.hasPlan && a.stepsDone == a.steps?.count { a.steps = nil }
            let prompt = (j["prompt"] as? String ?? "").split(separator: "\n").first.map(String.init) ?? ""
            // Messages the app itself sends the agent (<task-notification>…) aren't what you asked.
            if privateMode { a.detail = nil } else if !prompt.hasPrefix("<") { a.detail = String(prompt.prefix(90)) }
            ActivityFiles.write(a)
        case "PermissionRequest", "permissionRequest":
            let tool = (j["tool_name"] as? String) ?? (j["toolName"] as? String) ?? ""
            var args = (j["tool_input"] as? [String: Any]) ?? (j["toolArgs"] as? [String: Any]) ?? [:]
            if args.isEmpty, let text = j["toolArgs"] as? String,
               let parsed = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] { args = parsed }
            // An agent can ask several things at once: each request has its own file and its own
            // answer, so an Allow can only ever release the command it was shown for.
            var request = a
            request.id = "\(id)-\(getpid())"
            request.pid = getpid()
            request.started = Date()
            let command = describe(tool: tool, input: args)
            let cwd = j["cwd"] as? String ?? ""
            request.question = command
            // Only a shell command can be trusted, and only when what's shown is exactly what runs:
            // file edits and other tools would let any content or argument through under one rule.
            let raw = args["command"] as? String
            let canTrust = raw != nil && !tool.hasPrefix("mcp") && command == "\(tool): \(raw!)"
            request.trust = canTrust
            var reply = "allow"
            if !(canTrust && TrustedCommands.allows(folder: cwd, command: command)) {
                // The agent waits up to the hook's timeout (600 s); answer a little before that.
                guard let answer = waitForAnswer(request, timeout: 590, ownFile: true), ["allow", "deny", "always"].contains(answer) else { return 0 }
                reply = answer == "deny" ? "deny" : "allow"
                if answer == "always", canTrust, !Activity.isRisky(command), !command.hasSuffix("…") { TrustedCommands.add(folder: cwd, command: command) }
            }
            var decision: [String: Any] = ["behavior": reply]
            if reply == "deny" { decision["message"] = "The user denied this from the notch (NotchUser)." }
            let out: [String: Any] = agent == .copilot
                ? decision
                : ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
            if let data = try? JSONSerialization.data(withJSONObject: out) { FileHandle.standardOutput.write(data) }
        case "PreToolUse" where (j["tool_name"] as? String) == "AskUserQuestion":
            return answerQuestions(a, input: j["tool_input"] as? [String: Any] ?? [:])
        case "PreToolUse", "preToolUse":
            // Says nothing back: the tool runs as it would have.
            guard existing != nil else { return 0 }
            let tool = (j["tool_name"] as? String) ?? ""
            let input = j["tool_input"] as? [String: Any] ?? [:]
            changeLocked(id) { now in
                if tool == "Task" || tool == "Agent" { now.subagents = (now.subagents ?? 0) + 1 }
                now.action = privateMode || !liveActions ? nil : actionText(tool: tool, input: input) ?? now.action
            }
        case "SubagentStop", "subagentStop":
            guard existing != nil else { return 0 }
            changeLocked(id) { now in now.subagents = max(0, (now.subagents ?? 0) - 1) == 0 ? nil : (now.subagents ?? 1) - 1 }
        case "PreCompact", "preCompact":
            guard existing != nil else { return 0 }
            changeLocked(id) { now in now.action = L("compacting") }
        case "Notification", "notification":
            // Permission prompts are already in the notch; this is the other kind: it's waiting for you.
            let kind = (j["notification_type"] as? String) ?? ""
            let message = (j["message"] as? String) ?? ""
            guard !kind.contains("permission"), !message.lowercased().contains("permission") else { return 0 }
            var q = URLComponents(string: "notchuser://notify")!
            q.queryItems = [URLQueryItem(name: "title", value: L("agentWaiting", agent.name)),
                            URLQueryItem(name: "detail", value: folder.isEmpty ? nil : folder),
                            URLQueryItem(name: "icon", value: "bubble.left.and.text.bubble.right.fill"),
                            URLQueryItem(name: "glow", value: "orange")]
            if let url = q.url {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                p.arguments = ["-g", url.absoluteString]
                try? p.run()
                p.waitUntilExit()
            }
        case "PostToolUse", "postToolUse":
            guard existing != nil else { return 0 }
            changeLocked(id) { now in
                // Private: the plan's text stays out of the notch, including what was there before.
                if privateMode { now.steps = nil } else {
                    updatePlan(&now, tool: (j["tool_name"] as? String) ?? "", input: j["tool_input"] as? [String: Any] ?? [:], response: j["tool_response"])
                }
            }
        case "Stop", "agentStop":
            // Codex reads a Stop hook's output as JSON, so say "nothing to add" in JSON.
            if agent == .codex { FileHandle.standardOutput.write(Data("{}".utf8)) }
            guard existing != nil else { return 0 }
            a.state = .done
            a.question = nil
            a.action = nil
            a.subagents = nil
            // Claude Code and Codex pass what they just said: the notch shows it as the result.
            a.summary = privateMode ? nil : (j["last_assistant_message"] as? String).flatMap(summarize)
            ActivityFiles.write(a)
        case "SessionEnd", "sessionEnd":
            ActivityFiles.remove(id)
        default:
            break
        }
        return 0
    }

    /// Several hooks can run at once (three tools in one go): one change at a time, each starting
    /// from what the one before it left, and written only if something changed.
    private static func changeLocked(_ id: String, _ change: (inout Activity) -> Void) {
        // These hooks run before every tool the agent uses: never make it wait. If the lock isn't
        // free within a moment (another hook stuck), skip this update rather than hold the agent.
        let lock = open(ActivityFiles.url(id, "lock").path, O_CREAT | O_RDWR, 0o600)
        guard lock >= 0 else { return }
        defer { close(lock) }
        let deadline = Date().addingTimeInterval(1.5)
        while flock(lock, LOCK_EX | LOCK_NB) != 0 {
            guard Date() < deadline else { return }
            usleep(20_000)
        }
        defer { flock(lock, LOCK_UN) }
        guard var now = ActivityFiles.read(id) else { return }
        now.id = id
        let before = now
        change(&now)
        if now != before { ActivityFiles.write(now) }
    }

    private static var liveActions: Bool {
        CFPreferencesCopyAppValue("agentActions" as CFString, ActivityFiles.appID as CFString) as? Bool ?? true
    }

    /// "Editing main.swift", "Running npm test"… nil for tools that don't say much (the plan tools).
    private static func actionText(tool: String, input: [String: Any]) -> String? {
        func file(_ k: String) -> String? { (input[k] as? String).map { ($0 as NSString).lastPathComponent } }
        func short(_ t: String) -> String {
            let line = t.split(separator: "\n").first.map(String.init) ?? t
            return line.count > 48 ? String(line.prefix(47)) + "…" : line
        }
        switch tool {
        case "Bash":
            if let d = input["description"] as? String, !d.isEmpty { return short(d) }
            return (input["command"] as? String).map { L("act.run", short($0)) }
        case "Edit", "MultiEdit", "NotebookEdit": return file("file_path").map { L("act.edit", $0) } ?? file("notebook_path").map { L("act.edit", $0) }
        case "Write": return file("file_path").map { L("act.write", $0) }
        case "Read": return file("file_path").map { L("act.read", $0) }
        case "Grep", "Glob": return (input["pattern"] as? String).map { L("act.search", short($0)) }
        case "WebFetch", "WebSearch": return L("act.web")
        case "Task", "Agent": return (input["description"] as? String).map { L("act.agent", short($0)) } ?? L("act.agentPlain")
        case _ where AgentHooks.planTools.split(separator: "|").contains(where: { $0 == tool }): return nil
        case _ where tool.hasPrefix("mcp__"):
            return L("act.tool", tool.split(separator: "_").last.map(String.init) ?? tool)
        default: return tool.isEmpty ? nil : L("act.tool", tool)
        }
    }

    /// Keeps the activity's steps in line with the agent's to-do list. A whole list replaces what
    /// was there (TodoWrite, update_plan); TaskCreate and TaskUpdate change one step at a time.
    private static func updatePlan(_ a: inout Activity, tool: String, input: [String: Any], response: Any?) {
        func clean(_ s: String?) -> String? {
            guard let line = s?.split(separator: "\n").first.map(String.init)?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return nil }
            return String(line.prefix(120))
        }
        func state(_ s: String?) -> String {
            switch s { case "completed", "done": return "done"; case "in_progress", "active": return "active"; default: return "pending" }
        }
        var steps = a.steps ?? []
        let list = (input["todos"] as? [[String: Any]]) ?? (input["items"] as? [[String: Any]]) ?? (input["plan"] as? [[String: Any]])
        if let list {
            steps = list.prefix(40).compactMap { t in
                clean((t["content"] as? String) ?? (t["step"] as? String) ?? (t["subject"] as? String)).map {
                    Activity.Step(id: nil, text: $0, doing: clean(t["activeForm"] as? String), state: state(t["status"] as? String))
                }
            }
        } else if tool == "TaskCreate" {
            guard let text = clean(input["subject"] as? String), steps.count < 40 else { return }
            // "Task #3 created…": the number TaskUpdate will use.
            let said = (response as? String) ?? (response.flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { String(data: $0, encoding: .utf8) }) ?? ""
            let found = said.range(of: #"(?<=#|"id":"|"id":|"taskId":")\d+"#, options: .regularExpression).map { String(said[$0]) }
            let next = (steps.compactMap { $0.id.flatMap(Int.init) }.max() ?? 0) + 1
            steps.append(.init(id: found ?? String(next), text: text, doing: clean(input["activeForm"] as? String), state: "pending"))
            // Created together, they can arrive in any order: keep the agent's own numbering.
            if steps.allSatisfy({ $0.id.flatMap(Int.init) != nil }) { steps.sort { Int($0.id!)! < Int($1.id!)! } }
        } else if tool == "TaskUpdate" {
            let wanted = (input["taskId"] as? String) ?? (input["taskId"] as? Int).map(String.init) ?? ""
            guard let i = steps.firstIndex(where: { $0.id == wanted }) else { return }
            if let status = input["status"] as? String {
                if status == "deleted" { steps.remove(at: i) } else { steps[i].state = state(status) }
            }
            if i < steps.count {
                if let text = clean(input["subject"] as? String) { steps[i].text = text }
                if let doing = clean(input["activeForm"] as? String) { steps[i].doing = doing }
            }
        } else {
            // update_plan's shortcuts: the next step, or steps by their number.
            if input["advance"] as? Bool == true {
                if let i = steps.firstIndex(where: { $0.state == "active" }) { steps[i].state = "done" }
                if let i = steps.firstIndex(where: { $0.state == "pending" }) { steps[i].state = "active" }
            }
            for n in (input["done"] as? [Int]) ?? [] where n >= 1 && n <= steps.count { steps[n - 1].state = "done" }
            if let n = input["start"] as? Int, n >= 1, n <= steps.count { steps[n - 1].state = "active" }
        }
        a.steps = steps.isEmpty ? nil : steps
    }

    /// Claude Code's multiple-choice questions, answered in the notch one after another. Any
    /// question left unanswered (time, "answer in the terminal") hands all of them back to the terminal.
    private static func answerQuestions(_ a: Activity, input: [String: Any]) -> Int32 {
        guard let questions = input["questions"] as? [[String: Any]], !questions.isEmpty else { return 0 }
        let deadline = Date().addingTimeInterval(590)  // the hook's timeout is 600 s
        var answers: [String: String] = [:]
        for (n, q) in questions.enumerated() {
            guard let text = q["question"] as? String else { return 0 }
            var ask = a
            ask.question = text
            ask.options = (q["options"] as? [[String: Any]] ?? []).compactMap { o in
                (o["label"] as? String).map { Activity.Option(label: $0, description: o["description"] as? String) }
            }
            ask.multi = q["multiSelect"] as? Bool
            ask.header = q["header"] as? String
            ask.step = questions.count > 1 ? "\(n + 1)/\(questions.count)" : nil
            guard ask.options?.isEmpty == false,
                  let reply = waitForAnswer(ask, timeout: deadline.timeIntervalSinceNow),
                  let labels = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String], !labels.isEmpty
            else { return 0 }
            answers[text] = labels.joined(separator: ", ")  // how Claude Code expects multi-select answers
        }
        var updated = input
        updated["answers"] = answers
        let out: [String: Any] = ["hookSpecificOutput": [
            "hookEventName": "PreToolUse", "permissionDecision": "allow", "updatedInput": updated,
        ]]
        if let data = try? JSONSerialization.data(withJSONObject: out) { FileHandle.standardOutput.write(data) }
        return 0
    }

    /// The start of a reply, as plain text: no Markdown marks, no code blocks, about three lines.
    private static func summarize(_ text: String) -> String? {
        var out: [String] = []
        var inCode = false
        for raw in text.split(separator: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") { inCode.toggle(); continue }
            if inCode || line.isEmpty || line.hasPrefix("|") || line.allSatisfy({ "-=*_".contains($0) }) { continue }
            while let f = line.first, "#>-*+".contains(f) { line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces) }
            for mark in ["**", "__", "`"] { line = line.replacingOccurrences(of: mark, with: "") }
            // [text](link) -> text
            line = line.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            if !line.isEmpty { out.append(line) }
            if out.joined(separator: " ").count > 240 { break }
        }
        let joined = out.joined(separator: " ")
        guard !joined.isEmpty else { return nil }
        return joined.count > 240 ? String(joined.prefix(237)).trimmingCharacters(in: .whitespaces) + "…" : joined
    }

    /// "Bash: npm test", "Edit: main.swift"…
    private static func describe(tool: String, input: [String: Any]) -> String {
        let subject: String? = (input["command"] as? String)
            ?? (input["file_path"] as? String).map { ($0 as NSString).abbreviatingWithTildeInPath }
            ?? (input["url"] as? String) ?? (input["pattern"] as? String) ?? (input["description"] as? String)
        let line = subject.map { "\(tool): \($0)" } ?? tool
        // This text is what gets approved: nothing in it may hide or reorder what follows.
        let shown = String(String.UnicodeScalarView(line.unicodeScalars.map { u -> Unicode.Scalar in
            u.properties.generalCategory == .control || u.properties.generalCategory == .format ? " " : u
        }))
        return shown.count > 400 ? String(shown.prefix(399)) + "…" : shown
    }
}

/// Builds, tests, installs and deploys started anywhere (a terminal, an editor, an agent) show up
/// on their own: every few seconds the process list is checked for well-known dev tools.
/// Nothing to set up, and nothing runs while the add-on is off.
final class DevTasks {
    private struct Task { var activity: Activity; var start: Int }
    private var timer: Timer?
    private var tracked: [pid_t: Task] = [:]
    private let queue = DispatchQueue(label: "notch.devtasks", qos: .utility)
    /// Processes already looked at that aren't a build: most of the list, scan after scan. Forgotten
    /// every so often, since a pid can be reused and a process can turn into another (`exec make`).
    private var ignored: Set<pid_t> = []
    private var scans = 0

    /// Commands that are worth watching, and which of their subcommands count (empty: all of them).
    private static let tools: [String: Set<String>] = [
        "xcodebuild": [], "swift-build": [], "swift-test": [], "make": [], "ninja": [], "fastlane": [],
        "cargo": ["build", "b", "test", "t", "check", "clippy", "install", "bench"],
        "go": ["build", "test", "install", "generate", "vet"],
        "cmake": ["--build"], "bazel": ["build", "test"], "bazelisk": ["build", "test"],
        "npm": ["install", "i", "ci", "test", "t", "run", "run-script", "publish", "update"],
        "pnpm": ["install", "i", "add", "test", "t", "run", "build", "publish", "update"],
        "yarn": ["install", "add", "test", "run", "build", "publish"],
        "bun": ["install", "i", "add", "test", "run", "build"],
        "pip": ["install"], "pip3": ["install"], "uv": ["sync", "pip"], "pytest": [], "poetry": ["install", "build"],
        "brew": ["install", "upgrade", "reinstall", "update"], "pod": ["install", "update"],
        "docker": ["build", "compose", "push", "pull"], "gradle": [], "gradlew": [], "mvn": [], "mvnw": [],
        "swift": ["build", "test"], "swiftc": [], "tsc": [], "vite": ["build"], "next": ["build"], "webpack": [], "rollup": [],
        "esbuild": [], "turbo": ["build", "test", "lint"], "nx": ["build", "test"], "jest": [], "vitest": ["run"],
        "playwright": ["test"], "cypress": ["run"], "dotnet": ["build", "test", "publish", "restore"],
        "flutter": ["build", "test", "pub"], "expo": ["export", "prebuild"], "composer": ["install", "update"],
        "bundle": ["install"], "rake": [],
        "vercel": [], "netlify": ["deploy", "build"], "firebase": ["deploy"], "fly": ["deploy"], "flyctl": ["deploy"],
        "eas": ["build", "submit", "update"], "terraform": ["apply", "plan", "init"], "gh": ["run"],
        "git": ["clone", "push", "pull", "fetch"], "rsync": [], "scp": [],
    ]
    /// Scripts run through these, so the tool is the script's name (`node …/npm-cli.js run build`).
    private static let interpreters: Set<String> = ["node", "python", "python3", "ruby", "bash", "sh", "zsh", "java"]
    /// `npm run dev` and friends serve forever; only one-shot scripts are activities.
    private static let scriptWords = ["build", "test", "lint", "check", "deploy", "release", "bundle", "compile", "e2e", "export"]

    func update(_ on: Bool) {
        guard on != (timer != nil) else { return }
        // Whatever an earlier run (or this one, now being turned off) left behind is stale.
        queue.async {
            self.tracked.removeAll()
            Self.removeLeftovers()
        }
        if on {
            queue.async { self.scan() }
            let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.queue.async { self?.scan() } }
            t.tolerance = 1
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private static func removeLeftovers() {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: ActivityFiles.dir.path)) ?? []
        for f in files where f.hasPrefix("auto-") && f.hasSuffix(".json") { ActivityFiles.remove(String(f.dropLast(5))) }
    }

    private func scan() {
        let now = Date()
        var found: [pid_t: (args: [String], start: Int, ppid: pid_t)] = [:]
        // Cheapest check first: one call for the name, the rest only for the few that could match.
        scans += 1
        if scans % 10 == 0 { ignored.removeAll(keepingCapacity: true) }
        for pid in Self.pids() where !ignored.contains(pid) {
            let name = Self.name(pid)
            // (Apple's make calls itself gnumake; the arguments say "make".)
            guard Self.tools[name] != nil || Self.interpreters.contains(name) || name == "gnumake",
                  let info = Self.bsdInfo(pid), let args = Self.arguments(pid), Self.match(args) != nil else {
                ignored.insert(pid)
                continue
            }
            found[pid] = (args, info.start, info.ppid)
        }
        // A tool started by another one (make → make, brew.sh → ruby brew.rb) is the same task,
        // and so is anything NotchUser itself runs (`NotchUser run …` reports on its own).
        for (pid, p) in found {
            let parent = p.ppid
            if found[parent] != nil || Self.name(parent) == "NotchUser" { found[pid] = nil }
        }
        for (pid, p) in found where tracked[pid]?.start != p.start {
            // Quick ones aren't worth a flash in the notch.
            guard now.timeIntervalSince1970 - Double(p.start) >= 3, let (title, icon) = Self.match(p.args) else { continue }
            let a = Activity(id: "auto-\(pid)", title: title, detail: Self.folder(pid), state: .running, icon: icon,
                             started: Date(timeIntervalSince1970: Double(p.start)))
            ActivityFiles.write(a)
            tracked[pid] = Task(activity: a, start: p.start)
        }
        for (pid, t) in tracked where found[pid]?.start != t.start {
            // Not our child, so how it ended is unknown: it's simply finished.
            var a = t.activity
            a.state = .done
            if ActivityFiles.read(a.id) != nil { ActivityFiles.write(a) }
            tracked[pid] = nil
        }
    }

    /// The task's title and icon, or nil when it isn't one we follow.
    private static func match(_ args: [String]) -> (String, String)? {
        // npm and others rename their process to the whole command ("npm run build").
        var args = args.filter { !$0.isEmpty }
        if let first = args.first, first.contains(" "), !first.hasPrefix("/") {
            args = first.split(separator: " ").map(String.init) + args.dropFirst()
        }
        guard var i = args.indices.first else { return nil }
        var tool = base(args[i])
        if interpreters.contains(tool) {
            let shell = ["bash", "sh", "zsh"].contains(tool)
            // The script: the first argument that isn't a flag.
            guard let s = args.indices.dropFirst().first(where: { !args[$0].hasPrefix("-") }) else { return nil }
            i = s
            tool = base(args[i])
            // Your own build.sh, deploy.sh… (`sh -c "…"` is a command line: what it starts is found by itself.)
            if shell, !args.contains("-c"), tools[tool] == nil, !args[i].contains(" "),
               scriptWords.contains(where: tool.lowercased().contains) {
                return (tool, tool.lowercased().contains("test") ? "testtube.2" : "hammer.fill")
            }
        }
        guard let sub = tools[tool], !staysOn(tool, Array(args[(i + 1)...])) else { return nil }
        var rest: [String] = []
        var j = i + 1
        while j < args.count {
            let a = args[j]
            if ["-C", "-c", "-f", "--file", "--prefix", "--project-directory"].contains(a)
                || (tool == "npm" && ["-w", "--workspace"].contains(a)) || (tool == "pnpm" && ["-F", "--filter"].contains(a)) { j += 2; continue }  // an option and its value
            if !a.hasPrefix("-") || a == "--build" { rest.append(a) }
            j += 1
        }
        if !sub.isEmpty {
            guard let first = rest.first, sub.contains(first) else { return nil }
            if tool != "gh", ["run", "run-script"].contains(first) {
                guard let script = rest.dropFirst().first, scriptWords.contains(where: script.lowercased().contains) else { return nil }
            }
            if tool == "docker", first == "compose", !rest.contains("build") { return nil }
            if tool == "gh", rest.dropFirst().first != "watch" { return nil }
        }
        let words = ([tool] + rest.prefix(2)).map { $0.count > 40 ? base($0) : $0 }
        let all = rest.joined(separator: " ")
        let icon: String
        if all.contains("test") || tool == "pytest" { icon = "testtube.2" }
        else if ["install", "i", "ci", "add", "update", "upgrade", "sync", "pull", "clone", "fetch"].contains(rest.first ?? "") { icon = "shippingbox.fill" }
        else if all.contains("deploy") || all.contains("push") || all.contains("publish") || ["vercel", "eas", "terraform"].contains(tool) { icon = "icloud.and.arrow.up.fill" }
        else { icon = "hammer.fill" }
        return (words.joined(separator: " "), icon)
    }

    /// Watchers and servers run until they're stopped: there's no end to wait for. (`vite dev` keeps
    /// an `esbuild --service` going, and `npm run test:watch` is a test only by name.)
    private static func staysOn(_ tool: String, _ args: [String]) -> Bool {
        let flags = ["--watch", "--watchAll", "--serve", "--servedir", "--service", "--ui"]
        if args.contains(where: { a in flags.contains { a == $0 || a.hasPrefix($0 + "=") } && !a.hasSuffix("=false") }) { return true }
        if ["tsc", "webpack", "rollup", "vite"].contains(tool), args.contains("-w") { return true }
        let words = args.filter { !$0.hasPrefix("-") }
        if ["npm", "pnpm", "yarn", "bun"].contains(tool) {
            return words.contains { $0.split(whereSeparator: { ":-_".contains($0) }).contains("watch") }
        }
        return ["make", "webpack", "vercel", "gradle", "gradlew", "mvn", "mvnw", "rake"].contains(tool)
            && words.contains { ["dev", "serve", "server", "start", "watch", "logs", "bootRun", "spring-boot:run"].contains($0) }
    }

    /// "…/npm-cli.js" → "npm", "brew.sh" → "brew".
    private static func base(_ path: String) -> String {
        var b = (path as NSString).lastPathComponent
        for suffix in ["-cli.js", ".cjs", ".mjs", ".js", ".sh", ".rb", ".py"] where b.hasSuffix(suffix) {
            b = String(b.dropLast(suffix.count))
            break
        }
        return b
    }

    // MARK: Process list (libproc; own processes need no permission)

    /// Only the user's own processes: system daemons never run builds.
    private static func pids() -> [pid_t] {
        let uid = UInt32(getuid())
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), uid, nil, 0)
        guard bytes > 0 else { return [] }
        var list = [pid_t](repeating: 0, count: Int(bytes) / MemoryLayout<pid_t>.size + 64)
        let got = proc_listpids(UInt32(PROC_UID_ONLY), uid, &list, Int32(list.count * MemoryLayout<pid_t>.size))
        return Array(list.prefix(Int(max(0, got)) / MemoryLayout<pid_t>.size)).filter { $0 > 0 }
    }

    private static func name(_ pid: pid_t) -> String {
        var buf = [CChar](repeating: 0, count: 256)
        return proc_name(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : ""
    }

    private static func bsdInfo(_ pid: pid_t) -> (ppid: pid_t, start: Int)? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return (pid_t(info.pbi_ppid), Int(info.pbi_start_tvsec))
    }

    private static func folder(_ pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        let name = (path as NSString).lastPathComponent
        return name.isEmpty || name == "/" ? nil : name
    }

    /// argv of a process: KERN_PROCARGS2 is argc, the executable path, then the arguments.
    private static func arguments(_ pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return nil }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        var i = 4
        while i < size, buf[i] != 0 { i += 1 }  // executable path
        while i < size, buf[i] == 0 { i += 1 }  // padding
        var args: [String] = []
        while args.count < argc, i < size {
            let start = i
            while i < size, buf[i] != 0 { i += 1 }
            args.append(String(decoding: buf[start..<i], as: UTF8.self))
            i += 1
        }
        return args
    }
}

/// The coding agents NotchUser plugs into, each through its own hooks.
enum Agent: String, CaseIterable, Identifiable {
    case claude, codex, copilot
    var id: String { rawValue }
    var name: String { [.claude: "Claude Code", .codex: "Codex", .copilot: "Copilot"][self]! }
    var settingsName: String { self == .copilot ? "VS Code · Copilot" : name }
    var icon: String { [.claude: "sparkle", .codex: "chevron.left.forwardslash.chevron.right", .copilot: "curlybraces"][self]! }
    var color: Color { [.claude: Color.orange, .codex: Color(white: 0.85), .copilot: Color(red: 0.25, green: 0.6, blue: 1)][self]! }
    /// Brought forward on click when the hook can't tell which app ran it.
    var app: String? {
        let candidates: [String]
        switch self {
        case .claude: candidates = ["com.anthropic.claudefordesktop"]
        case .codex: candidates = ["com.openai.codex", "com.openai.chat"]  // the Codex app, or ChatGPT
        case .copilot: candidates = ["com.microsoft.VSCode"]
        }
        return candidates.first { appURL($0) != nil } ?? candidates.first
    }
    /// The installed app's icon (Claude, ChatGPT, VS Code), when there is one.
    var iconImage: NSImage? { app.flatMap { appIcon($0) } }
}

/// Adds (or removes) NotchUser's hooks in each agent's settings, leaving everything else alone.
enum AgentHooks {
    private typealias Event = (name: String, timeout: Int?, matcher: String?)
    private static func events(_ agent: Agent) -> [Event] {
        var list: [Event] = [("UserPromptSubmit", nil, nil), ("PermissionRequest", 600, nil), ("Stop", nil, nil), ("SessionEnd", nil, nil)]
        // Claude Code lets a hook answer its multiple-choice questions.
        if agent == .claude {
            // Every tool, for "what it's doing now"; AskUserQuestion is answered from the notch (600 s).
            list.append(("PreToolUse", 600, nil))
            // "Waiting for your input", helpers finishing, and the conversation being compacted.
            list.append(("Notification", nil, nil))
            list.append(("SubagentStop", nil, nil))
            list.append(("PreCompact", nil, nil))
            // Its to-do list, each time it changes: the notch shows the plan and how far along it is.
            list.append(("PostToolUse", nil, planTools))
        }
        return list
    }
    static let planTools = "TodoWrite|TaskCreate|TaskUpdate|mcp__ccd_turn__update_plan"
    private static var binary: String { Bundle.main.executablePath ?? "/Applications/NotchUser.app/Contents/MacOS/NotchUser" }
    private static let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NotchUser", isDirectory: true)
    /// What the agents run. The app can move (Downloads, a temporary copy macOS made, Homebrew), so
    /// their settings point here, this follows the app, and with no app there it stays quiet
    /// instead of showing the agent a hook error on every prompt.
    private static var script: URL { support.appendingPathComponent("hook") }

    private static func writeScript() {
        let fm = FileManager.default
        try? fm.createDirectory(at: support, withIntermediateDirectories: true)
        try? binary.write(to: support.appendingPathComponent("app-path"), atomically: true, encoding: .utf8)
        let text = """
        #!/bin/sh
        app="$(cat "$HOME/Library/Application Support/NotchUser/app-path" 2>/dev/null)"
        [ -x "$app" ] && exec "$app" "$@"
        [ "$2" = codex ] && printf '{}'
        exit 0

        """
        try? text.write(to: script, atomically: true, encoding: .utf8)
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    }

    /// Each agent's own variable for moving its settings folder is followed.
    static func configURL(_ agent: Agent) -> URL {
        let env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        func dir(_ variable: String, _ fallback: String) -> URL {
            env[variable].map { URL(fileURLWithPath: $0) } ?? home.appendingPathComponent(fallback)
        }
        switch agent {
        case .claude: return dir("CLAUDE_CONFIG_DIR", ".claude").appendingPathComponent("settings.json")
        case .codex: return dir("CODEX_HOME", ".codex").appendingPathComponent("hooks.json")
        case .copilot: return dir("COPILOT_HOME", ".copilot").appendingPathComponent("hooks/notchuser.json")
        }
    }

    private static func command(_ agent: Agent, _ event: String) -> String {
        switch agent {
        case .claude: return "\"\(script.path)\" claude-hook"  // what earlier versions installed
        case .codex: return "\"\(script.path)\" agent-hook codex"
        case .copilot: return "\"\(script.path)\" agent-hook copilot \(event)"
        }
    }

    private static func isOurs(_ handler: Any) -> Bool {
        let h = handler as? [String: Any] ?? [:]
        let cmd = (h["command"] as? String) ?? (h["bash"] as? String) ?? ""
        return cmd.contains("NotchUser") && (cmd.hasSuffix("claude-hook") || cmd.contains(" agent-hook "))
    }

    struct Unreadable: Error {}

    private static func load(_ url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }  // no file yet
        guard let data = try? Data(contentsOf: url) else { throw Unreadable() }  // never overwrite what couldn't be read
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Unreadable() }
        return root
    }

    static func installed(_ agent: Agent) -> Bool {
        let url = configURL(agent)
        if agent == .copilot { return FileManager.default.fileExists(atPath: url.path) }
        guard let hooks = (try? load(url))?["hooks"] as? [String: Any] else { return false }
        return events(agent).allSatisfy { e in
            ((hooks[e.name] as? [[String: Any]]) ?? []).contains { (($0["hooks"] as? [Any]) ?? []).contains(where: isOurs) }
        }
    }

    /// At every launch: the script learns where the app is now, and an agent connected by an earlier
    /// version (fewer hooks, or a path to the app that may be gone) is brought up to date.
    private static let upgrading = NSLock()
    static func upgrade() {
        // Launch and Verify can both get here at once: one rewrite of the agents' files at a time.
        upgrading.lock(); defer { upgrading.unlock() }
        writeScript()
        for agent in Agent.allCases {
            let url = configURL(agent)
            if agent == .copilot {
                guard let text = try? String(contentsOf: url, encoding: .utf8), !text.contains(script.path) else { continue }
                try? set(agent, true)
                continue
            }
            guard let hooks = (try? load(url))?["hooks"] as? [String: Any] else { continue }
            let ours = hooks.values.flatMap { groups in
                ((groups as? [[String: Any]]) ?? []).flatMap { (($0["hooks"] as? [Any]) ?? []).filter(isOurs) }
            }
            let current = ours.allSatisfy { (($0 as? [String: Any])?["command"] as? String)?.contains(script.path) == true }
            if !ours.isEmpty && (!installed(agent) || !current) { try? set(agent, true) }
        }
    }

    static var anyInstalled: Bool { Agent.allCases.contains(where: installed) }

    static func set(_ agent: Agent, _ on: Bool) throws {
        let url = configURL(agent)
        let fm = FileManager.default
        if on { writeScript() }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if agent == .copilot {
            // Copilot reads every file in its hooks folder, so NotchUser simply has its own.
            guard on else { try? fm.removeItem(at: url); return }
            var hooks: [String: Any] = [:]
            for e in events(agent) {
                hooks[e.name] = [["type": "command", "bash": command(agent, e.name), "timeoutSec": e.timeout ?? 10]]
            }
            try write(["version": 1, "hooks": hooks], to: url)
            return
        }
        var root = try load(url)
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        for e in events(agent) {
            // Our old entries go first (an earlier install path, or turning it off).
            var groups: [[String: Any]] = ((hooks[e.name] as? [[String: Any]]) ?? []).compactMap { g in
                let handlers = (g["hooks"] as? [Any]) ?? []
                let kept = handlers.filter { !isOurs($0) }
                if kept.isEmpty && !handlers.isEmpty { return nil }
                var g = g
                g["hooks"] = kept
                return g
            }
            if on {
                var h: [String: Any] = ["type": "command", "command": command(agent, e.name)]
                if let t = e.timeout { h["timeout"] = t }
                var group: [String: Any] = ["hooks": [h]]
                if let m = e.matcher { group["matcher"] = m }
                groups.append(group)
            }
            hooks[e.name] = groups.isEmpty ? nil : groups
        }
        root["hooks"] = hooks.isEmpty ? nil : hooks
        let backup = url.appendingPathExtension("notchuser-backup")
        if fm.fileExists(atPath: url.path), !fm.fileExists(atPath: backup.path) {
            try? fm.copyItem(at: url, to: backup)
        }
        try write(root, to: url)
    }

    /// Runs the connected agent's hook as the agent would. nil: it isn't connected.
    static func works(_ agent: Agent) -> Bool? {
        upgrade()
        guard installed(agent) else { return nil }
        let p = Process()
        p.executableURL = script
        p.arguments = agent == .claude ? ["claude-hook"] : ["agent-hook", agent.rawValue]
        let input = Pipe()
        p.standardInput = input
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        // The script may exit without reading (no app at app-path): don't let EPIPE raise.
        try? input.fileHandleForWriting.write(contentsOf: Data("{}".utf8))
        try? input.fileHandleForWriting.close()
        p.waitUntilExit()
        return p.terminationStatus == 0 && FileManager.default.isExecutableFile(atPath: binary)
    }

    private static func write(_ root: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys])
        // Through a symlink (dotfiles kept in a repository), not over it.
        try data.write(to: url.resolvingSymlinksInPath(), options: .atomic)
    }
}

// MARK: - Shelf (files, links and text parked in the notch)

// MARK: - Shelf link labels
/// What a parked link is called, worked out on the Mac from the address alone (no network): an issue or
/// pull request on GitHub is "Repo #142", another page a readable part of its path, a site's home (or an
/// opaque path) its domain. Queries, fragments and tokens never make it into a label; the address itself
/// stays whole for opening, copying, sharing and dragging.
enum ShelfLink {
    /// The site, without "www.".
    static func domain(_ value: String) -> String {
        guard let host = URL(string: value)?.host?.lowercased(), !host.isEmpty else { return value }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// What the link points at, for its picture: an issue, a pull request, or any other page.
    enum Kind: Equatable { case issue, pull, page }

    /// On GitHub or GitLab: owner, repo, and the kind and number when it is an issue or a pull request.
    private static func repoRef(_ url: URL) -> (owner: String, repo: String, kind: Kind?, number: Int?)? {
        guard let host = url.host?.lowercased() else { return nil }
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard site == "github.com" || site == "gitlab.com", parts.count >= 2 else { return nil }
        // gitlab puts a "-" before the kind: group/repo/-/issues/7
        let rest = Array(parts.dropFirst(2).drop { $0 == "-" })
        let kinds: [String: Kind] = ["issues": .issue, "discussions": .issue, "pull": .pull, "pulls": .pull, "merge_requests": .pull]
        if rest.count >= 2, let k = kinds[rest[0]], let n = Int(rest[1]) { return (parts[0], parts[1], k, n) }
        return (parts[0], parts[1], rest.isEmpty ? .page : nil, nil)
    }

    static func kind(_ value: String) -> Kind {
        guard let url = URL(string: value), let ref = repoRef(url), let k = ref.kind, ref.number != nil else { return .page }
        return k
    }

    /// A name split so a trailing number ("NotchUser" + " #142") can stay whole while the rest is cut short.
    static func split(_ title: String) -> (head: String, number: String?) {
        guard let r = title.range(of: #"\s#\d+$"#, options: .regularExpression), r.lowerBound > title.startIndex else { return (title, nil) }
        return (String(title[..<r.lowerBound]), String(title[r]))
    }

    static func label(_ value: String) -> String {
        guard let url = URL(string: value), url.host != nil else { return value }
        let site = domain(value)
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let ref = repoRef(url) {
            if let n = ref.number { return "\(ref.repo) #\(n)" }
            if ref.kind == .page { return ref.owner + "/" + ref.repo }
        }
        // The last part of the path that reads like words.
        for part in parts.reversed() {
            if let words = readable(part) { return words }
        }
        return site
    }

    /// A path part as words ("how-to_install.html" -> "How to install"), or nil when it is an id, a hash
    /// or a token.
    static func readable(_ part: String) -> String? {
        var t = part
        for ext in [".html", ".htm", ".php", ".aspx", ".asp", ".jsp"] where t.lowercased().hasSuffix(ext) { t = String(t.dropLast(ext.count)) }
        t = t.replacingOccurrences(of: "[-_+.]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        // Words that say nothing about which page it is.
        let generic: Set<String> = ["view", "edit", "index", "home", "default", "main", "show", "page", "file", "files", "open", "share", "watch", "read"]
        if generic.contains(t.lowercased()) { return nil }
        let letters = t.filter(\.isLetter).count, digits = t.filter(\.isNumber).count
        guard letters >= 3, digits <= letters else { return nil }
        // One long run with no spaces and no vowels, or letters and digits mixed through: an id, not a name.
        let words = t.split(separator: " ")
        if words.contains(where: { $0.count > 24 }) { return nil }
        if !t.lowercased().contains(where: { "aeiouyáéíóúàâêôãõç".contains($0) }) { return nil }
        if words.count == 1, digits > 0, t.count >= 12 { return nil }
        let short = t.count > 60 ? String(t.prefix(59)) + "…" : t
        return short.prefix(1).uppercased() + short.dropFirst()
    }

    /// A dragged text that is nothing but addresses, one or several (a line each): those links. nil: it's a text.
    static func links(in text: String) -> [String]? {
        let parts = text.split(whereSeparator: \.isWhitespace)
        let found = parts.compactMap { part -> String? in
            guard let u = URL(string: String(part)), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host?.isEmpty == false else { return nil }
            return u.absoluteString
        }
        return !found.isEmpty && found.count == parts.count ? found : nil
    }

    /// A name that came with a dragged link (a browser's page title), if it is one worth showing.
    static func cleanTitle(_ raw: String?, for value: String) -> String? {
        guard let raw else { return nil }
        let one = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        guard !one.isEmpty, one != value, URL(string: one)?.scheme == nil || one.contains(" ") else { return nil }
        return one.count > 120 ? String(one.prefix(119)) + "…" : one
    }
}
// END Shelf link labels

struct ShelfEntry: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case file, link, text }
    var id = UUID()
    var kind: Kind
    var value: String  // file path, URL string, or the text itself
    /// A link's own name when the drag brought one (a page title). Entries saved before have none.
    var label: String? = nil

    var title: String {
        switch kind {
        case .file: return (value as NSString).lastPathComponent
        case .link: return label ?? ShelfLink.label(value)
        case .text:
            let firstLine = value.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).first
            return firstLine.flatMap { $0.isEmpty ? nil : $0 } ?? L("text")
        }
    }

    /// Under a link's name, its site; nothing when the name already is the site.
    var subtitle: String? {
        guard kind == .link else { return nil }
        let site = ShelfLink.domain(value)
        return site == title ? nil : site
    }

    /// What VoiceOver says.
    var spokenName: String {
        guard kind == .link else { return title }
        return subtitle.map { L("shelfLinkNamed", title, $0) } ?? L("shelfLinkSite", title)
    }

    /// What is handed over when the entry is dragged out or copied.
    var pasteboardWriter: NSPasteboardWriting {
        switch kind {
        case .file: return URL(fileURLWithPath: value) as NSURL
        case .link: return URL(string: value).map { $0 as NSURL } ?? value as NSString
        case .text: return value as NSString
        }
    }
}

/// The last texts and links copied: only in memory, only when turned on, gone when the app quits. What password
/// managers mark as secret (concealed, transient or generated) is never kept.
final class ClipboardHistory {
    static let shared = ClipboardHistory()
    static let limit = 10
    private(set) var items: [String] = []
    private var count = NSPasteboard.general.changeCount
    private var timer: Timer?
    private static let secret: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
                                              "com.agilebits.onepassword", "de.petermaurer.TransientPasteboardType"]

    func update() {
        if Settings.shared.clipboardHistory {
            guard timer == nil else { return }
            count = NSPasteboard.general.changeCount   // what was copied before it was turned on stays out
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.check() }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else {
            timer?.invalidate(); timer = nil
            items = []
        }
    }
    private func check() {
        let board = NSPasteboard.general
        guard board.changeCount != count else { return }
        count = board.changeCount
        let types = Set((board.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: Self.secret), let text = board.string(forType: .string) else { return }
        items = Self.adding(text, to: items)
    }
    /// The newest first, once each, blank and huge ones left out.
    static func adding(_ text: String, to list: [String]) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 20_000 else { return list }
        return Array(([text] + list.filter { $0 != text }).prefix(limit))
    }
    func copy(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
    }
    func clear() { items = [] }
    /// One line for the menu.
    static func line(_ text: String) -> String {
        let flat = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return flat.count > 44 ? String(flat.prefix(43)) + "…" : flat
    }
}

final class Shelf: ObservableObject {
    var shareEntries: [ShelfEntry] {
        selection.isEmpty ? items : items.filter { selection.contains($0.id) }
    }

    var shareTitle: String {
        L(selection.isEmpty ? "shareShelfAll" : "shareShelfSelected", shareEntries.count)
    }

    /// What the trash does: the selection, or the whole shelf.
    var trashTitle: String { Self.trashTitle(selected: selection.count) }
    static func trashTitle(selected: Int) -> String {
        selected > 0 ? L("removeSelected", selected) : L("clearShelf")
    }

    @Published private(set) var items: [ShelfEntry] = []
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    @Published var selection: Set<UUID> = []
    /// True while the user drags entries out of the shelf (reset when the mouse is released).
    static var draggingOut = false
    var onAdd: (() -> Void)?
    private let key = "shelfEntries"
    static weak var current: Shelf?

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ShelfEntry].self, from: data) {
            items = saved
        } else {
            // Earlier versions stored file paths only.
            items = (UserDefaults.standard.stringArray(forKey: "shelfItems") ?? []).map { ShelfEntry(kind: .file, value: $0) }
        }
        prune()
        items.forEach(loadThumbnail)
    }

    var isEmpty: Bool { items.isEmpty }

    func add(_ e: ShelfEntry) {
        guard !items.contains(where: { $0.kind == e.kind && $0.value == e.value }) else { return }
        items.append(e)
        save()
        loadThumbnail(e)
        onAdd?()
    }

    func remove(_ ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        ids.forEach { thumbnails[$0] = nil }
        selection.subtract(ids)
        save()
    }

    func clear() {
        items.removeAll()
        thumbnails.removeAll()
        selection.removeAll()
        save()
    }

    /// Parked files can be moved or deleted elsewhere; forget the ones that are gone.
    func prune() {
        let gone = items.filter { $0.kind == .file && !FileManager.default.fileExists(atPath: $0.value) }
        if !gone.isEmpty { remove(Set(gone.map(\.id))) }
    }

    func toggleSelection(_ e: ShelfEntry) {
        if selection.contains(e.id) { selection.remove(e.id) } else { selection.insert(e.id) }
    }

    /// Acting on a selected entry acts on the whole selection.
    func group(for e: ShelfEntry) -> [ShelfEntry] {
        selection.contains(e.id) ? items.filter { selection.contains($0.id) } : [e]
    }

    func open(_ e: ShelfEntry) {
        switch e.kind {
        case .file: NSWorkspace.shared.open(URL(fileURLWithPath: e.value))
        case .link: if let u = URL(string: e.value) { NSWorkspace.shared.open(u) }
        case .text: copy([e])
        }
    }

    func copy(_ entries: [ShelfEntry]) {
        NSPasteboard.general.clearContents()
        if entries.count > 1, entries.allSatisfy({ $0.kind == .text }) {
            NSPasteboard.general.setString(entries.map(\.value).joined(separator: "\n\n"), forType: .string)
        } else {
            NSPasteboard.general.writeObjects(entries.map(\.pasteboardWriter))
        }
    }

    func airDrop(_ entries: [ShelfEntry]) {
        let payload: [Any] = entries.map { e -> Any in
            switch e.kind {
            case .file: return URL(fileURLWithPath: e.value)
            case .link: return URL(string: e.value) ?? e.value
            case .text: return e.value
            }
        }
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: payload) else {
            NSSound.beep()
            return
        }
        NSApp.activate(ignoringOtherApps: true)  // the AirDrop sheet needs a frontmost app
        service.perform(withItems: payload)
    }

    func dragImage(for e: ShelfEntry) -> NSImage {
        let symbol = e.kind == .link ? "link" : "text.alignleft"
        return thumbnails[e.id] ?? NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func loadThumbnail(_ e: ShelfEntry) {
        guard e.kind == .file else { return }
        let url = URL(fileURLWithPath: e.value)
        thumbnails[e.id] = NSWorkspace.shared.icon(forFile: url.path)
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 120, height: 120), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            guard let img = rep?.nsImage else { return }
            DispatchQueue.main.async {
                if self?.items.contains(where: { $0.id == e.id }) == true { self?.thumbnails[e.id] = img }
            }
        }
    }

    static let dropTypes: [UTType] = [.fileURL, .url, .utf8PlainText, .plainText]
    static let urlNameType = "public.url-name"

    /// Files stay files; a dragged link or a text that is just a URL becomes a link; anything else is text.
    func accept(_ providers: [NSItemProvider]) -> Bool {
        let add: (ShelfEntry) -> Void = { e in DispatchQueue.main.async { self.add(e) } }
        var took = false
        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                took = true
                p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                    let url = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                    if let url { add(ShelfEntry(kind: .file, value: url.path)) }
                }
            } else if p.canLoadObject(ofClass: URL.self) {
                took = true
                // Browsers send the page's title along as public.url-name; when it is there, it names the link.
                let named = p.hasItemConformingToTypeIdentifier(Self.urlNameType)
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    if url.isFileURL { add(ShelfEntry(kind: .file, value: url.path)); return }
                    let value = url.absoluteString
                    guard named else { add(ShelfEntry(kind: .link, value: value)); return }
                    p.loadItem(forTypeIdentifier: Self.urlNameType) { item, _ in
                        let raw = (item as? String) ?? (item as? Data).flatMap { String(data: $0, encoding: .utf8) }
                        add(ShelfEntry(kind: .link, value: value, label: ShelfLink.cleanTitle(raw, for: value)))
                    }
                }
            } else if p.canLoadObject(ofClass: String.self) {
                took = true
                _ = p.loadObject(ofClass: String.self) { s, _ in
                    guard let s else { return }
                    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    if let links = ShelfLink.links(in: t) {
                        links.forEach { add(ShelfEntry(kind: .link, value: $0)) }
                    } else {
                        add(ShelfEntry(kind: .text, value: s))
                    }
                }
            }
        }
        return took
    }
}

// MARK: - Copy text from the screen (OCR)

/// Select part of the screen; the text in it goes to the clipboard. Uses the system's own
/// selection crosshair (screencapture -i) and on-device text recognition (Vision). The
/// captured image is deleted right after it's read.
final class ScreenText {
    static let shared = ScreenText()
    private let log = Logger(subsystem: "io.github.notchuser", category: "ocr")
    enum Result { case copied(String), nothing, needsPermission }
    var onResult: ((Result) -> Void)?
    private var busy = false

    func capture() {
        let preflight = CGPreflightScreenCaptureAccess()
        log.notice("capture requested (busy: \(self.busy, privacy: .public), preflight: \(preflight, privacy: .public))")
        guard !busy else { return }
        // The preflight check can say "no" even with access granted on recent macOS, so it
        // doesn't block the capture; it only explains an empty result (see recognize).
        // Ask whenever access is missing: macOS only shows its prompt (and adds the app to the
        // Screen Recording list) when the app isn't listed yet, e.g. after a permission reset.
        if !preflight { CGRequestScreenCaptureAccess() }
        busy = true
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("notchuser-ocr-\(UUID().uuidString).png")
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-i", "-x", url.path]  // interactive selection, no shutter sound
        p.terminationHandler = { [weak self] _ in self?.recognize(url) }
        do {
            try p.run()
            log.notice("selection started")
        } catch {
            log.error("screencapture failed to start: \(error.localizedDescription, privacy: .public)")
            busy = false
        }
    }

    // Runs on the process's background thread.
    private func recognize(_ url: URL) {
        defer { try? FileManager.default.removeItem(at: url) }
        // No file means the selection was cancelled (Esc): nothing to say.
        guard let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            log.notice("selection cancelled")
            DispatchQueue.main.async { self.busy = false }
            return
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["pt-BR", "en-US", "es-ES"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let text = Self.readingOrder(request.results ?? [])
        log.notice("recognized \(text.count, privacy: .public) characters from a \(image.width, privacy: .public)x\(image.height, privacy: .public) image")
        DispatchQueue.main.async {
            self.busy = false
            if text.isEmpty {
                // Without access the capture only shows the wallpaper, so no text at all.
                if !CGPreflightScreenCaptureAccess() {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                    self.onResult?(.needsPermission)
                } else {
                    self.onResult?(.nothing)
                }
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                self.onResult?(.copied(text))
            }
        }
    }

    /// Top to bottom, left to right; pieces on the same line are joined with a space.
    static func readingOrder(_ observations: [VNRecognizedTextObservation]) -> String {
        let items = observations.compactMap { o in o.topCandidates(1).first.map { (box: o.boundingBox, text: $0.string) } }
            .sorted { $0.box.midY > $1.box.midY }
        var lines: [[(box: CGRect, text: String)]] = []
        for item in items {
            if let last = lines.last?.first, abs(last.box.midY - item.box.midY) < min(last.box.height, item.box.height) / 2 {
                lines[lines.count - 1].append(item)
            } else {
                lines.append([item])
            }
        }
        return lines.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
            .joined(separator: "\n")
    }
}

/// A system-wide keyboard shortcut (Carbon hot keys need no Accessibility permission).
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void
    /// Each shortcut has its own ID: every handler sees every press and only answers its own.
    private static var nextID: UInt32 = 1
    private let id: UInt32

    init(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        id = Self.nextID
        Self.nextID += 1
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData, let event else { return noErr }
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            let me = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
            guard pressed.id == me.id else { return OSStatus(eventNotHandledErr) }
            me.action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), EventHotKeyID(signature: OSType(0x4E555352), id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        // Fails (e.g. eventHotKeyExistsErr) when another app already owns the same keys.
        // Only when it fails: ⌃1–4 come and go each time the notch opens.
        if status != noErr { Logger(subsystem: "io.github.notchuser", category: "ocr").notice("hot key not registered (status \(status, privacy: .public))") }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

// MARK: - Headphone quality

/// Bluetooth headphones drop to call quality (mono, muffled) whenever their own microphone is
/// in use. With the option on, whenever macOS picks a Bluetooth mic as input (it does so when
/// headphones connect), the built-in mic is put back.
final class AudioGuard {
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var listening = false
    private lazy var listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.enforce() }

    private func address(_ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    func update() {
        Settings.shared.keepHeadphonesHQ ? start() : stop()
    }

    private func start() {
        if !listening {
            for selector in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
                var a = address(selector)
                AudioObjectAddPropertyListenerBlock(system, &a, .main, listener)
            }
            listening = true
        }
        enforce()
    }

    private func stop() {
        guard listening else { return }
        for selector in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDevices] {
            var a = address(selector)
            AudioObjectRemovePropertyListenerBlock(system, &a, .main, listener)
        }
        listening = false
    }

    private func enforce() {
        guard Settings.shared.keepHeadphonesHQ else { return }
        var input = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = address(kAudioHardwarePropertyDefaultInputDevice)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &input) == noErr,
              isBluetooth(input), let builtIn = builtInMic(), builtIn != input else { return }
        var newInput = builtIn
        AudioObjectSetPropertyData(system, &a, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &newInput)
    }

    private func transport(_ device: AudioObjectID) -> UInt32 {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = address(kAudioDevicePropertyTransportType)
        AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value)
        return value
    }

    private func isBluetooth(_ device: AudioObjectID) -> Bool {
        [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(transport(device))
    }

    private func hasInput(_ device: AudioObjectID) -> Bool {
        var size: UInt32 = 0
        var a = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)
        return AudioObjectGetPropertyDataSize(device, &a, 0, nil, &size) == noErr && size > 0
    }

    private func builtInMic() -> AudioObjectID? {
        var size: UInt32 = 0
        var a = address(kAudioHardwarePropertyDevices)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr else { return nil }
        var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &devices) == noErr else { return nil }
        return devices.first { transport($0) == kAudioDeviceTransportTypeBuiltIn && hasInput($0) }
    }
}

// MARK: - Camera mirror

/// The built-in camera, shown mirrored in the notch to check yourself before a call.
/// It only runs while the mirror is open; closing the notch turns it (and its light) off.
final class CameraMirror: ObservableObject {
    enum State { case off, starting, running, denied, unavailable }
    @Published private(set) var state: State = .off
    /// The macOS permission prompt is up; the notch stays open meanwhile.
    @Published private(set) var asking = false
    /// Called when the user has just granted access (to show the mirror right away).
    var onGranted: (() -> Void)?
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "notch.camera")
    private var configured = false  // touched on `queue` only
    private let log = Logger(subsystem: "io.github.notchuser", category: "camera")
    lazy var previewView = CameraPreviewView(session: session)
    private var wanted = false

    func start() {
        log.notice("start (state \(String(describing: self.state), privacy: .public))")
        wanted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            run()
        case .notDetermined:
            state = .starting
            asking = true
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async {
                    self.asking = false
                    if !ok {
                        self.state = .denied
                    } else {
                        if self.wanted { self.run() } else { self.state = .off }
                        self.onGranted?()
                    }
                }
            }
        default:
            state = .denied
        }
    }

    private func run() {
        state = .starting
        queue.async { [self] in
            if !configured {
                guard let device = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: device),
                      session.canAddInput(input) else {
                    DispatchQueue.main.async { self.state = .unavailable }
                    return
                }
                session.beginConfiguration()
                if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
                session.addInput(input)
                session.commitConfiguration()
                configured = true
            }
            session.startRunning()
            log.notice("session running: \(self.session.isRunning, privacy: .public)")
            DispatchQueue.main.async {
                // Closed while the camera was warming up: turn it right back off.
                if self.wanted {
                    self.state = .running
                } else {
                    self.queue.async { self.session.stopRunning() }
                }
            }
        }
    }

    func stop() {
        log.notice("stop")
        wanted = false
        if state == .running || state == .starting { state = .off }
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    static func openPrivacySettings() {
        SettingsWindow.shared.expectReturn()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Live camera view. The preview layer *is* the view's layer, so it always has the view's
/// size (a sublayer stayed at zero size, since SwiftUI resizes views without a layout pass).
final class CameraPreviewView: NSView {
    private let preview: AVCaptureVideoPreviewLayer
    private var startObserver: NSObjectProtocol?

    init(session: AVCaptureSession) {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        preview.videoGravity = .resizeAspectFill
        preview.cornerRadius = 18
        preview.cornerCurve = .continuous
        preview.masksToBounds = true
        layer = preview
        wantsLayer = true
        applyMirror()
        // The video connection only exists once the camera is wired in, so mirror again then.
        startObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.didStartRunningNotification, object: session, queue: .main
        ) { [weak self] _ in self?.applyMirror() }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    deinit {
        if let startObserver { NotificationCenter.default.removeObserver(startObserver) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyMirror()
    }

    /// Flip it like a real mirror.
    private func applyMirror() {
        guard let c = preview.connection, c.isVideoMirroringSupported else { return }
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = true
    }
}

/// Hands SwiftUI the camera's single preview view. A fresh preview layer per opening could be
/// created while the previous one was still attached to the session, leaving it blank.
struct CameraPreview: NSViewRepresentable {
    let camera: CameraMirror
    func makeNSView(context: Context) -> CameraPreviewView { camera.previewView }
    func updateNSView(_ view: CameraPreviewView, context: Context) {}
}

// MARK: - Haptics

/// Pulses in the Force Touch trackpad. macOS only plays them while a finger rests on it,
/// which makes them a quiet way to say "done": no sound, no window.
enum Haptics {
    enum Pattern { case tap, success, failure }

    static func play(_ p: Pattern) {
        guard Settings.shared.hapticsEnabled else { return }
        let performer = NSHapticFeedbackManager.defaultPerformer
        let beats: [(delay: Double, pattern: NSHapticFeedbackManager.FeedbackPattern)]
        switch p {
        case .tap: beats = [(0, .generic)]
        case .success: beats = [(0, .levelChange), (0.14, .levelChange)]
        case .failure: beats = [(0, .generic), (0.11, .generic), (0.22, .generic)]
        }
        for b in beats {
            DispatchQueue.main.asyncAfter(deadline: .now() + b.delay) { performer.perform(b.pattern, performanceTime: .now) }
        }
    }
}

// MARK: - Edge glow

/// A soft light around the edges of the screen for a moment, e.g. when a command finishes.
/// One transparent window that ignores the mouse; Core Animation plays the flash.
final class EdgeGlow {
    static let shared = EdgeGlow()
    private var window: NSWindow?
    private let border = CAShapeLayer()

    func flash(_ color: NSColor, on screen: NSScreen? = nil) {
        guard Settings.shared.edgeGlowEnabled,
              let s = screen ?? NSScreen.screens.first(where: { $0.hasNotch }) ?? NSScreen.main else { return }
        let w = window ?? makeWindow()
        window = w
        w.setFrame(s.frame, display: false)
        let bounds = CGRect(origin: .zero, size: s.frame.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        border.frame = bounds
        border.path = CGPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), cornerWidth: 12, cornerHeight: 12, transform: nil)
        border.strokeColor = color.cgColor
        border.shadowColor = color.cgColor
        border.opacity = 0
        CATransaction.commit()
        w.orderFrontRegardless()
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [0.0, 1.0, 0.7, 1.0, 0.0]
        a.keyTimes = [0, 0.15, 0.4, 0.55, 1]
        a.duration = 1.8
        border.add(a, forKey: "flash")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) { [weak self] in
            // A newer flash may still be playing.
            if self?.border.animation(forKey: "flash") == nil { self?.window?.orderOut(nil) }
        }
    }

    private func makeWindow() -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        w.level = .screenSaver
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        w.isReleasedWhenClosed = false
        let v = NSView()
        v.wantsLayer = true
        border.fillColor = nil
        border.lineWidth = 5
        border.shadowRadius = 18
        border.shadowOpacity = 1
        border.shadowOffset = .zero
        border.opacity = 0
        v.layer?.addSublayer(border)
        w.contentView = v
        return w
    }
}

// MARK: - System volume

/// The volume of the current output (speakers, headphones), as the volume keys change it.
enum SystemVolume {
    private static func outputDevice() -> AudioObjectID? {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                           mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    /// The virtual main volume covers devices that only have a volume per channel.
    private static var volumeSelector: AudioObjectPropertySelector {
        AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    }

    static func get() -> Float? {
        guard let d = outputDevice() else { return nil }
        var a = address(volumeSelector)
        var v = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr else { return nil }
        return isMuted(d) ? 0 : v
    }

    /// Returns the volume that was set, nil when this output has no volume (e.g. HDMI).
    @discardableResult
    static func set(_ value: Float) -> Float? {
        guard let d = outputDevice() else { return nil }
        var a = address(volumeSelector)
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(d, &a, &settable) == noErr, settable.boolValue else { return nil }
        var v = Float32(min(max(value, 0), 1))
        guard AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr else { return nil }
        setMuted(d, v == 0)
        return v
    }

    private static func isMuted(_ d: AudioObjectID) -> Bool {
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(d, &a) else { return false }
        var m: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(d, &a, 0, nil, &size, &m)
        return m != 0
    }

    private static func setMuted(_ d: AudioObjectID, _ muted: Bool) {
        var a = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(d, &a), isMuted(d) != muted else { return }
        var m: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }

    static func icon(_ v: Float) -> String {
        v <= 0 ? "speaker.slash.fill" : v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

// MARK: - Microphone

/// Whether any app is using the microphone (shown as a dot, like the system's privacy light),
/// and a mute that works in every app at once.
final class MicMonitor: ObservableObject {
    @Published private(set) var inUse = false
    @Published private(set) var muted = false
    private var timer: Timer?
    /// For inputs without a mute switch: the volume to put back when unmuting, each its own.
    private var savedVolume: [AudioObjectID: Float32] = [:]

    var shown: Bool { Settings.shared.micEnabled && (inUse || muted) }

    func update() {
        timer?.invalidate()
        timer = nil
        stopListening()
        guard Settings.shared.micEnabled else {
            if inUse { inUse = false }
            return
        }
        // CoreAudio says when something changes: the input, its mute, who records from it. Asking every
        // second meant, with Nusy listening, a round trip to the audio server for every app, all day.
        startListening()
        refresh()
        // Only a safety net now, for anything that changed without saying so.
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.refresh() }
        t.tolerance = 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private var listeners: [(object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)] = []
    private var lookPending = false

    private func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) {
        var a = address(selector, scope)
        guard AudioObjectHasProperty(object, &a) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.changed() }
        if AudioObjectAddPropertyListenerBlock(object, &a, DispatchQueue.main, block) == noErr { listeners.append((object, a, block)) }
    }

    private func stopListening() {
        for l in listeners {
            var a = l.address
            AudioObjectRemovePropertyListenerBlock(l.object, &a, DispatchQueue.main, l.block)
        }
        listeners.removeAll()
    }

    private func startListening() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        listen(system, kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        if #available(macOS 14.2, *) {
            listen(system, kAudioHardwarePropertyProcessObjectList, kAudioObjectPropertyScopeGlobal)
            for p in processes() { listen(p, kAudioProcessPropertyIsRunningInput, kAudioObjectPropertyScopeGlobal) }
        }
        if let d = inputDevice() {
            listen(d, kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal)
            listen(d, kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
            if !hasSwitch(d) { listen(d, kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeInput) }
        }
    }

    /// A burst of changes (an app starting to record says several things at once) is one look.
    /// The input or the apps may be new: the listening is set up again for them.
    private func changed() {
        guard !lookPending else { return }
        lookPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.lookPending = false
            guard Settings.shared.micEnabled else { return }
            self.stopListening()
            self.startListening()
            self.refresh()
        }
    }

    private func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// Every process the audio server knows about (macOS 14.2 and later).
    @available(macOS 14.2, *)
    private func processes() -> [AudioObjectID] {
        var a = address(kAudioHardwarePropertyProcessObjectList, kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &list) == noErr else { return [] }
        return list
    }

    private func inputDevice() -> AudioObjectID? {
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var a = address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private func refresh() {
        guard let d = inputDevice() else { return }
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var a = address(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal)
        AudioObjectGetPropertyData(d, &a, 0, nil, &size, &running)
        // Nusy listening keeps the microphone on all the time: the light is for when someone else uses it.
        let use = running != 0 && othersUseInput()
        if use != inUse { inUse = use }
        let m = isMuted(d)
        if m != muted { muted = m }
    }

    /// Some other process is taking sound from a microphone. Without the per-process list (before macOS 14.2),
    /// any use counts, as before.
    private func othersUseInput() -> Bool {
        guard #available(macOS 14.2, *) else { return true }
        let list = processes()
        guard !list.isEmpty else { return true }
        let me = getpid()
        return list.contains { p in
            var pid: pid_t = 0, running: UInt32 = 0
            var s1 = UInt32(MemoryLayout<pid_t>.size), s2 = UInt32(MemoryLayout<UInt32>.size)
            var ap = address(kAudioProcessPropertyPID, kAudioObjectPropertyScopeGlobal), ar = address(kAudioProcessPropertyIsRunningInput, kAudioObjectPropertyScopeGlobal)
            guard AudioObjectGetPropertyData(p, &ap, 0, nil, &s1, &pid) == noErr, pid != me,
                  AudioObjectGetPropertyData(p, &ar, 0, nil, &s2, &running) == noErr else { return false }
            return running != 0
        }
    }

    private func settable(_ d: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
        var a = address(selector, kAudioObjectPropertyScopeInput)
        var yes: DarwinBoolean = false
        return AudioObjectHasProperty(d, &a) && AudioObjectIsPropertySettable(d, &a, &yes) == noErr && yes.boolValue
    }
    private func hasSwitch(_ d: AudioObjectID) -> Bool { settable(d, kAudioDevicePropertyMute) }

    private func volume(_ d: AudioObjectID) -> Float32? {
        var a = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeInput)
        var v = Float32(0), size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectHasProperty(d, &a) && AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? v : nil
    }

    /// Asked of the microphone itself, never remembered: changing to another one while muted must not
    /// keep saying "muted" over a live microphone.
    private func isMuted(_ d: AudioObjectID) -> Bool {
        var a = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
        var m: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectHasProperty(d, &a), AudioObjectGetPropertyData(d, &a, 0, nil, &size, &m) == noErr, m != 0 { return true }
        return !hasSwitch(d) && settable(d, kAudioDevicePropertyVolumeScalar) && volume(d) == 0
    }

    /// Mutes or unmutes the current input for every app. Returns the new state, nil if this input can't.
    func toggle() -> Bool? {
        guard let d = inputDevice() else { return nil }
        let target = !isMuted(d)
        if hasSwitch(d) {
            var a = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
            var v: UInt32 = target ? 1 : 0
            guard AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr else { return nil }
        } else {
            // No mute switch: the input volume goes all the way down, and back up afterwards.
            guard settable(d, kAudioDevicePropertyVolumeScalar) else { return nil }
            let before = volume(d)
            // Muted in an earlier run: where it was is gone, so a normal level.
            var v = target ? 0 : savedVolume[d] ?? 0.75
            var a = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeInput)
            guard AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr else { return nil }
            savedVolume[d] = target ? before : nil
        }
        muted = target
        return target
    }
}

// MARK: - Lid angle

/// The hinge sensor in recent MacBooks: an HID device Apple doesn't document, which reports
/// the lid angle in degrees. Read twice a second, only while something needs it.
// MARK: - Launcher: favorite sites, apps and Shortcuts, and quick buttons

struct LaunchItem: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case site, app, shortcut }
    var id = UUID()
    var kind: Kind
    var target: String   // https URL, app path, or the Shortcut's name
    var title: String
}

final class Launcher: ObservableObject {
    static let shared = Launcher()
    static let maxTiles = 8, maxShortcuts = 6

    @Published private(set) var items: [LaunchItem] = []
    @Published private(set) var icons: [String: NSImage] = [:]   // by target
    @Published private(set) var glows: [String: Color] = [:]
    /// Keeping the Mac awake until then (.distantFuture: until turned off).
    @Published private(set) var awakeUntil: Date?
    private var assertion: IOPMAssertionID = 0
    private var awakeEnd: Timer?

    var tiles: [LaunchItem] { items.filter { $0.kind != .shortcut } }
    var shortcuts: [LaunchItem] { items.filter { $0.kind == .shortcut } }

    private static let iconDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NotchUser/Icons", isDirectory: true)

    init() {
        if let data = UserDefaults.standard.data(forKey: "launcher"), let saved = try? JSONDecoder().decode([LaunchItem].self, from: data) {
            items = saved
        }
        items.forEach(loadIcon)
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: "launcher") }

    // MARK: Editing

    /// "github.com", "https://github.com/me": only web addresses; nil when it isn't one.
    static func siteURL(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.contains("://") { t = "https://" + t }
        guard let u = URL(string: t), ["https", "http"].contains(u.scheme?.lowercased() ?? ""),
              let host = u.host, host.contains(".") || host == "localhost" else { return nil }
        return u
    }

    @discardableResult
    func addSite(_ text: String) -> Bool {
        guard tiles.count < Self.maxTiles, let u = Self.siteURL(text), !items.contains(where: { $0.target == u.absoluteString }) else { return false }
        var name = u.host ?? u.absoluteString
        if name.hasPrefix("www.") { name.removeFirst(4) }
        // "github.com" → "Github": the label under the icon is short.
        let label = name.split(separator: ".").first.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? name
        add(LaunchItem(kind: .site, target: u.absoluteString, title: label))
        return true
    }

    /// Dropped on "make a shortcut": a web link becomes a site, an app becomes an app. Says what happened.
    func accept(_ providers: [NSItemProvider]) -> Bool {
        guard let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) || $0.canLoadObject(ofClass: URL.self) || $0.canLoadObject(ofClass: String.self) }) else { return false }
        let take: (URL?) -> Void = { url in
            DispatchQueue.main.async {
                guard let url else { return }
                let target = url.isFileURL ? url.path : Self.siteURL(url.absoluteString)?.absoluteString
                if let target, self.items.contains(where: { $0.target == target }) {
                    self.onEvent?(.init(icon: "checkmark.circle.fill", title: L("shortcutExists"), detail: nil, ok: true))
                    return
                }
                let before = self.tiles.count
                if url.isFileURL {
                    if url.pathExtension == "app" { self.addApp(url) }
                } else {
                    self.addSite(url.absoluteString)
                }
                let added = self.tiles.count > before
                let full = self.tiles.count >= Self.maxTiles && !added
                self.onEvent?(.init(icon: added ? "plus.app.fill" : "exclamationmark.triangle.fill",
                                    title: L(added ? "shortcutAdded" : full ? "shortcutsFull" : "shortcutRefused"),
                                    detail: added ? self.tiles.last?.title : nil, ok: added))
            }
        }
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
                take((item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL))
            }
        } else if p.canLoadObject(ofClass: URL.self) {
            _ = p.loadObject(ofClass: URL.self) { url, _ in take(url) }
        } else {
            _ = p.loadObject(ofClass: String.self) { text, _ in take(text.flatMap { Self.siteURL($0) }) }
        }
        return true
    }

    func addApp(_ url: URL) {
        guard tiles.count < Self.maxTiles, !items.contains(where: { $0.target == url.path }) else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        add(LaunchItem(kind: .app, target: url.path, title: name))
    }

    func addShortcut(_ name: String) {
        guard shortcuts.count < Self.maxShortcuts, !shortcuts.contains(where: { $0.target == name }) else { return }
        add(LaunchItem(kind: .shortcut, target: name, title: name))
    }

    private func add(_ item: LaunchItem) {
        items.append(item)
        save()
        loadIcon(item)
    }

    func remove(_ item: LaunchItem) {
        items.removeAll { $0.id == item.id }
        save()
        if item.kind == .site { try? FileManager.default.removeItem(at: Self.cacheURL(item.target)) }
        icons[item.target] = nil
        glows[item.target] = nil
    }

    func move(_ item: LaunchItem, by step: Int) {
        guard let i = items.firstIndex(of: item) else { return }
        let j = i + step
        guard items.indices.contains(j) else { return }
        items.swapAt(i, j)
        save()
    }

    // MARK: Opening

    func open(_ item: LaunchItem) {
        switch item.kind {
        case .site:
            if let u = URL(string: item.target) { NSWorkspace.shared.open(u) }
        case .app:
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: item.target), configuration: .init())
        case .shortcut:
            // `shortcuts run` with a name that's gone (renamed or deleted) never returns: check first.
            Self.availableShortcuts { [weak self] names in
                guard let self else { return }
                guard names.contains(item.target) else {
                    self.onEvent?(.init(icon: "exclamationmark.triangle.fill", title: L("shortcutMissing"), detail: item.title, ok: false))
                    return
                }
                self.run(item)
            }
        }
    }

    private func run(_ item: LaunchItem) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", item.target]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            // It runs on its own, maybe for a while: say it started, and say so if it failed
            // (renamed or deleted in the Shortcuts app).
            p.terminationHandler = { [weak self] done in
                guard done.terminationStatus != 0 else { return }
                DispatchQueue.main.async {
                    self?.onEvent?(.init(icon: "exclamationmark.triangle.fill", title: L("shortcutFailed"), detail: item.title, ok: false))
                }
            }
            do {
                try p.run()
                onEvent?(.init(icon: "square.stack.3d.up.fill", title: L("shortcutRunning"), detail: item.title, ok: true))
            } catch {
                onEvent?(.init(icon: "exclamationmark.triangle.fill", title: L("shortcutFailed"), detail: item.title, ok: false))
            }
    }

    /// What the notch says about a button (a Shortcut started, keeping awake).
    var onEvent: ((NotchState.Toast) -> Void)?

    /// The Shortcuts the user has, for picking which become buttons.
    static func availableShortcuts(_ done: @escaping ([String]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            var names: [String] = []
            if (try? p.run()) != nil {
                let data = out.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                names = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).filter { !$0.isEmpty }.sorted()
            }
            DispatchQueue.main.async { done(names) }
        }
    }

    // MARK: Icons

    private static func cacheURL(_ target: String) -> URL {
        let name = SHA256.hash(data: Data(target.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return iconDir.appendingPathComponent(name + ".png")
    }

    private func loadIcon(_ item: LaunchItem) {
        let target = item.target
        guard icons[target] == nil else { return }
        switch item.kind {
        case .shortcut:
            return
        case .app:
            // Safari in /Applications is a link to the system's copy: its icon would carry the alias arrow.
            set(NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: target).resolvingSymlinksInPath().path), for: target)
        case .site:
            if let cached = NSImage(contentsOf: Self.cacheURL(target)) { set(cached, for: target); return }
            guard let u = URL(string: target) else { return }
            DispatchQueue.global(qos: .utility).async {
                guard let img = Self.fetchSiteIcon(u) else { return }
                try? FileManager.default.createDirectory(at: Self.iconDir, withIntermediateDirectories: true)
                if let tiff = img.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: Self.cacheURL(target))
                }
                DispatchQueue.main.async { self.set(img, for: target) }
            }
        }
    }

    private func set(_ img: NSImage, for target: String) {
        icons[target] = img
        glows[target] = averageColor(img)
    }

    /// The big icon a site makes for iPhones (180 px), else the largest one its page names, else
    /// /favicon.ico. Runs off the main thread; only https, and only small images.
    private static func fetchSiteIcon(_ site: URL) -> NSImage? {
        guard let host = site.host, let root = URL(string: "https://\(host)") else { return nil }
        func image(_ u: URL) -> NSImage? {
            guard u.scheme == "https", let data = get(u), data.count < 2_000_000, let img = NSImage(data: data),
                  let rep = img.representations.max(by: { $0.pixelsWide < $1.pixelsWide }), rep.pixelsWide >= 48 else { return nil }
            return img
        }
        for path in ["/apple-touch-icon.png", "/apple-touch-icon-precomposed.png"] {
            if let img = image(root.appendingPathComponent(path)) { return img }
        }
        if let html = get(root).map({ String(decoding: $0.prefix(300_000), as: UTF8.self) }) {
            // <link rel="apple-touch-icon" href="…"> or <link rel="icon" sizes="192x192" href="…">: biggest first.
            let re = try? NSRegularExpression(pattern: #"<link[^>]+rel=["'][^"']*icon[^"']*["'][^>]*>"#, options: .caseInsensitive)
            let tags = re?.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { Range($0.range, in: html).map { String(html[$0]) } } ?? []
            func attr(_ tag: String, _ name: String) -> String? {
                guard let r = tag.range(of: name + #"=["']([^"']+)["']"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
                return String(tag[r].dropFirst(name.count + 2).dropLast())
            }
            let ranked = tags.sorted {
                let a = Int(attr($0, "sizes")?.split(separator: "x").first ?? "") ?? ($0.contains("apple") ? 180 : 0)
                let b = Int(attr($1, "sizes")?.split(separator: "x").first ?? "") ?? ($1.contains("apple") ? 180 : 0)
                return a > b
            }
            for tag in ranked {
                if let href = attr(tag, "href"), !href.hasSuffix(".svg"), let u = URL(string: href, relativeTo: root)?.absoluteURL,
                   let img = image(u) { return img }
            }
        }
        if let img = image(root.appendingPathComponent("/favicon.ico")) { return img }
        // Some sites turn away anything that isn't a browser (LinkedIn, Crunchyroll…). Only then is
        // an icon service asked, with nothing but the site's name.
        let name = host.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) ?? host
        if let u = URL(string: "https://www.google.com/s2/favicons?domain=\(name)&sz=128"), let img = image(u) { return img }
        // Small, but better than a letter.
        for u in [root.appendingPathComponent("/favicon.ico"), URL(string: "https://icons.duckduckgo.com/ip3/\(name).ico")].compactMap({ $0 }) {
            if let data = get(u), data.count < 2_000_000, let img = NSImage(data: data) { return img }
        }
        return nil
    }

    private static func get(_ u: URL) -> Data? {
        var req = URLRequest(url: u, timeoutInterval: 8)
        req.setValue("Mozilla/5.0 (Macintosh) NotchUser", forHTTPHeaderField: "User-Agent")
        let done = DispatchSemaphore(value: 0)
        var result: Data?
        URLSession.shared.dataTask(with: req) { data, response, _ in
            if (response as? HTTPURLResponse)?.statusCode == 200 { result = data }
            done.signal()
        }.resume()
        _ = done.wait(timeout: .now() + 10)
        return result
    }

    // MARK: Quick buttons

    /// nil: until turned off. Keeps the screen on (and so the Mac), like the caffeinate command.
    func keepAwake(for seconds: TimeInterval?) {
        stopAwake()
        guard IOPMAssertionCreateWithName("PreventUserIdleDisplaySleep" as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "NotchUser: keep awake" as CFString, &assertion) == kIOReturnSuccess else { return }
        awakeUntil = seconds.map { Date().addingTimeInterval($0) } ?? .distantFuture
        onEvent?(.init(icon: "cup.and.heat.waves.fill", title: L("keepAwakeOn"), detail: seconds.map { FocoTimer.spoken($0) } ?? L("untilOff"), ok: true))
        if let seconds {
            let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.stopAwake() }
            RunLoop.main.add(t, forMode: .common)
            awakeEnd = t
        }
    }

    func stopAwake() {
        awakeEnd?.invalidate()
        awakeEnd = nil
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        if awakeUntil != nil { awakeUntil = nil }
    }

    static func lockScreen() {
        // The same as ⌃⌘Q.
        guard let h = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY),
              let f = dlsym(h, "SACLockScreenImmediate") else { return }
        typealias Lock = @convention(c) () -> Int32
        _ = unsafeBitCast(f, to: Lock.self)()
    }
}

/// The charger going in or out, a low battery and a full one, each as a short note in the notch.
/// Nothing is polled: macOS calls back when the power source changes.
final class Battery {
    var onEvent: ((NotchState.Toast) -> Void)?
    private var source: CFRunLoopSource?
    private var plugged: Bool?
    private var warnedAt = 101   // the lowest warning already given since the charger came out
    private var saidFull = false

    func update() {
        if Settings.shared.batteryEnabled, source == nil {
            let me = Unmanaged.passUnretained(self).toOpaque()
            guard let s = IOPSNotificationCreateRunLoopSource({ ctx in
                guard let ctx else { return }
                Unmanaged<Battery>.fromOpaque(ctx).takeUnretainedValue().changed()
            }, me)?.takeRetainedValue() else { return }
            CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
            source = s
            let now = read()
            plugged = now?.plugged
            saidFull = now.map { $0.plugged && $0.full } ?? false   // full since before: no news
        } else if !Settings.shared.batteryEnabled, let s = source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .defaultMode)
            source = nil
            plugged = nil
        }
    }

    /// The battery now, for "how much battery" (nil on a Mac without one).
    static func level() -> (plugged: Bool, percent: Int)? {
        Battery().read().map { ($0.plugged, $0.percent) }
    }

    /// nil on a Mac without a battery.
    private func read() -> (plugged: Bool, percent: Int, full: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for item in list {
            guard let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let top = d[kIOPSMaxCapacityKey] as? Int, top > 0 else { continue }
            let percent = Int((Double(now) / Double(top) * 100).rounded())
            return (d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, percent, d[kIOPSIsChargedKey] as? Bool == true)
        }
        return nil
    }

    private static func symbol(_ percent: Int) -> String {
        percent > 87 ? "battery.100" : percent > 62 ? "battery.75" : percent > 37 ? "battery.50" : percent > 12 ? "battery.25" : "battery.0"
    }

    private func changed() {
        guard let now = read() else { return }
        let level = "\(now.percent)%", bar = Double(now.percent) / 100
        if let was = plugged, was != now.plugged {
            if now.plugged {
                warnedAt = 101
                onEvent?(.init(icon: "bolt.fill", title: L("batteryCharging"), detail: level, ok: true, level: bar))
            } else {
                saidFull = false
                onEvent?(.init(icon: Self.symbol(now.percent), title: L("batteryUnplugged"), detail: level, ok: true, level: bar))
            }
        } else if !now.plugged, let limit = [10, 20].first(where: { now.percent <= $0 }), limit < warnedAt {
            warnedAt = limit
            onEvent?(.init(icon: "battery.25", title: L("batteryLow"), detail: level, ok: false, level: bar))
        } else if now.plugged, now.full, !saidFull, plugged != nil {
            saidFull = true
            onEvent?(.init(icon: "battery.100.bolt", title: L("batteryFull"), detail: nil, ok: true))
        }
        plugged = now.plugged
    }
}

/// NSScreen.screens builds new objects on every call; the hover loop asks 30 times a second.
enum ScreenList {
    private static var cached: [NSScreen]?
    private static let observer: NSObjectProtocol = NotificationCenter.default.addObserver(
        forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in cached = nil }
    static func reset() { cached = nil }
    static var all: [NSScreen] {
        _ = observer
        if let cached { return cached }
        let list = NSScreen.screens
        cached = list
        return list
    }
}

final class LidSensor: ObservableObject {
    @Published private(set) var angle: Double?
    @Published private(set) var available = true
    var onLowered: (() -> Void)?
    var onRaised: (() -> Void)?
    /// Settings shows the live angle while its pane is open.
    var watching = false { didSet { if watching != oldValue { timer?.invalidate(); timer = nil }; update() } }
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private var missing = false
    private var timer: Timer?
    private var lowered = false

    func update() {
        let wanted = (Settings.shared.lidPauseEnabled || watching) && !missing
        if wanted && timer == nil {
            tick()
            guard !missing else { return }
            // Twice a second only while Settings shows the live angle; a lid takes longer than 1 s to close.
            let t = Timer(timeInterval: watching ? 0.5 : 1, repeats: true) { [weak self] _ in self?.tick() }
            t.tolerance = watching ? 0.15 : 0.3
            RunLoop.main.add(t, forMode: .common)
            timer = t
        } else if !wanted, let t = timer {
            t.invalidate()
            timer = nil
            lowered = false
        }
    }

    private func open() -> IOHIDDevice? {
        if let device { return device }
        guard !missing else { return nil }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [kIOHIDVendorIDKey: 0x05AC, kIOHIDProductIDKey: 0x8104,
                                    kIOHIDPrimaryUsagePageKey: 0x0020, kIOHIDPrimaryUsageKey: 0x008A]
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)
        IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        guard let devices = IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>, let d = devices.first,
              IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            // Not on this Mac: stop looking.
            missing = true
            available = false
            return nil
        }
        manager = m
        device = d
        return d
    }

    private func read() -> Double? {
        guard let d = open() else { return nil }
        var report = [UInt8](repeating: 0, count: 8)
        var length = CFIndex(report.count)
        guard IOHIDDeviceGetReport(d, kIOHIDReportTypeFeature, 1, &report, &length) == kIOReturnSuccess, length >= 3 else { return nil }
        return Double(UInt16(report[2]) << 8 | UInt16(report[1]))
    }

    private func tick() {
        let a = read()
        if a != angle { angle = a }
        if missing, let t = timer { t.invalidate(); timer = nil }
        guard let a, Settings.shared.lidPauseEnabled else { return }
        let limit = Settings.shared.lidThreshold
        // A few degrees of slack, so holding the lid near the line doesn't flip it back and forth.
        if !lowered && a < limit {
            lowered = true
            onLowered?()
        } else if lowered && a > limit + 8 {
            lowered = false
            onRaised?()
        }
    }
}

// MARK: - Shelf quick actions

/// Small jobs on a parked file. The result is saved next to the original (or in Downloads)
/// and parked on the shelf too, ready to be dragged out.
enum QuickAction {
    case jpeg, png, half, imageText, compressVideo

    var title: String {
        switch self {
        case .jpeg: return L("toJPEG")
        case .png: return L("toPNG")
        case .half: return L("halfSize")
        case .imageText: return L("imageText")
        case .compressVideo: return L("compressVideo")
        }
    }

    var symbol: String {
        switch self {
        case .jpeg, .png: return "arrow.triangle.2.circlepath"
        case .half: return "arrow.down.right.and.arrow.up.left"
        case .imageText: return "text.viewfinder"
        case .compressVideo: return "film"
        }
    }

    static func available(for e: ShelfEntry) -> [QuickAction] {
        guard e.kind == .file, let type = UTType(filenameExtension: (e.value as NSString).pathExtension) else { return [] }
        if type.conforms(to: .image) {
            var list: [QuickAction] = []
            if !type.conforms(to: .jpeg) { list.append(.jpeg) }
            if !type.conforms(to: .png) { list.append(.png) }
            return list + [.half, .imageText]
        }
        if type.conforms(to: .movie) { return [.compressVideo] }
        return []
    }
}

enum QuickActions {
    /// How a job ended, shown in the notch.
    static var onResult: ((NotchState.Toast) -> Void)?
    private static let queue = DispatchQueue(label: "notch.quickactions", qos: .userInitiated)

    private enum Outcome { case file(URL), text(String), failed(String?) }

    static func run(_ action: QuickAction, on entry: ShelfEntry, shelf: Shelf) {
        let src = URL(fileURLWithPath: entry.value)
        let finish = completion(shelf)
        // Localized here, on the main thread.
        let converted = L("suffix.converted"), halfName = L("suffix.half")
        let compressed = L("suffix.compressed"), noText = L("noTextFound")
        if action == .compressVideo {
            onResult?(.init(icon: "film", title: L("working"), detail: src.lastPathComponent, ok: true))
            compressVideo(src, suffix: compressed, finish)
            return
        }
        queue.async {
            switch action {
            case .jpeg: finish(convert(src, to: .jpeg, suffix: converted))
            case .png: finish(convert(src, to: .png, suffix: converted))
            case .half: finish(half(src, suffix: halfName))
            case .imageText: finish(imageText(src, none: noText))
            case .compressVideo: break
            }
        }
    }

    /// One ZIP with every file given, next to the first one.
    static func zip(_ entries: [ShelfEntry], shelf: Shelf) {
        let urls = entries.filter { $0.kind == .file }.map { URL(fileURLWithPath: $0.value) }
        guard let first = urls.first else { return }
        let finish = completion(shelf)
        let name = urls.count == 1 ? first.deletingPathExtension().lastPathComponent : L("archive")
        let out = output(base: name, in: first.deletingLastPathComponent(), ext: "zip")
        queue.async {
            do { finish(try archive(urls, to: out) ? .file(out) : .failed(nil)) } catch { finish(.failed(error.localizedDescription)) }
        }
    }

    /// Files of one folder keep their names. From different folders, two may share a name: a temporary folder of links gives
    /// each its own ("foto 2.jpg"), and folders go in whole. `zip` follows the links; the originals aren't touched.
    static func archive(_ urls: [URL], to out: URL) throws -> Bool {
        let fm = FileManager.default
        let p = Process()
        guard let first = urls.first else { return false }
        var links: URL?
        defer { if let links { try? fm.removeItem(at: links) } }
        if urls.count == 1 {
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, out.path]
        } else {
            var folder = first.deletingLastPathComponent()
            var names = urls.map(\.lastPathComponent)
            if !urls.allSatisfy({ $0.deletingLastPathComponent().path == folder.path }) {
                folder = fm.temporaryDirectory.appendingPathComponent("notchuser-zip-" + UUID().uuidString)
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                links = folder
                var used = Set<String>()
                names = []
                for u in urls {
                    let base = u.deletingPathExtension().lastPathComponent, ext = u.pathExtension.isEmpty ? "" : "." + u.pathExtension
                    var name = u.lastPathComponent, n = 2
                    // The Mac's disk doesn't tell "Foto" from "foto".
                    while !used.insert(name.lowercased()).inserted { name = "\(base) \(n)\(ext)"; n += 1 }
                    try fm.createSymbolicLink(at: folder.appendingPathComponent(name), withDestinationURL: u)
                    names.append(name)
                }
            }
            p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            p.currentDirectoryURL = folder
            p.arguments = ["-q", "-r", out.path] + names.map { "./" + $0 }
        }
        try p.run()
        p.waitUntilExit()
        return p.terminationStatus == 0
    }

    private static func completion(_ shelf: Shelf) -> (Outcome) -> Void {
        { outcome in
            DispatchQueue.main.async {
                switch outcome {
                case .file(let url):
                    shelf.add(ShelfEntry(kind: .file, value: url.path))
                    onResult?(.init(icon: "checkmark.circle.fill", title: L("actionDone"),
                                    detail: L("actionDoneHint", url.lastPathComponent), ok: true))
                case .text(let text):
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    onResult?(.init(icon: "doc.on.clipboard.fill", title: L("textCopied"),
                                    detail: String(text.replacingOccurrences(of: "\n", with: " ").prefix(90)), ok: true))
                case .failed(let why):
                    onResult?(.init(icon: "exclamationmark.triangle.fill", title: L("actionFailed"), detail: why, ok: false))
                }
            }
        }
    }

    /// "photo (half).jpg" next to the original, or in Downloads when that folder can't be written to.
    private static func output(base: String, in folder: URL, ext: String) -> URL {
        let fm = FileManager.default
        var dir = folder
        if !fm.isWritableFile(atPath: dir.path) {
            dir = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        }
        var url = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(base) \(n)").appendingPathExtension(ext)
            n += 1
        }
        return url
    }

    private static func output(for src: URL, suffix: String, ext: String) -> URL {
        output(base: src.deletingPathExtension().lastPathComponent + " (\(suffix))", in: src.deletingLastPathComponent(), ext: ext)
    }

    /// The full-size image, turned upright (photos store their rotation separately).
    private static func upright(_ src: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(src as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: max(w, h)]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
    }

    private static func write(_ image: CGImage, to out: URL, type: UTType, properties: [CFString: Any] = [:]) -> Outcome {
        guard let dest = CGImageDestinationCreateWithURL(out as CFURL, type.identifier as CFString, 1, nil) else { return .failed(nil) }
        CGImageDestinationAddImage(dest, image, properties as CFDictionary)
        return CGImageDestinationFinalize(dest) ? .file(out) : .failed(nil)
    }

    private static func convert(_ src: URL, to type: UTType, suffix: String) -> Outcome {
        guard var image = upright(src) else { return .failed(nil) }
        // JPEG has no transparency: put see-through images on white instead of black.
        if type == .jpeg, hasAlpha(image), let flat = flatten(image) { image = flat }
        return write(image, to: output(for: src, suffix: suffix, ext: type.preferredFilenameExtension ?? "img"), type: type,
                     properties: [kCGImageDestinationLossyCompressionQuality: 0.88])
    }

    private static func half(_ src: URL, suffix: String) -> Outcome {
        guard let source = CGImageSourceCreateWithURL(src as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return .failed(nil) }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceThumbnailMaxPixelSize: max(1, max(w, h) / 2)]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return .failed(nil) }
        // Same format when macOS can write it (not WebP, for one), PNG otherwise.
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        let sourceType = CGImageSourceGetType(source).map { $0 as String }
        let keep = sourceType.map { writable.contains($0) } ?? false
        let type = keep ? (sourceType.flatMap { UTType($0) } ?? .png) : .png
        let ext = keep && !src.pathExtension.isEmpty ? src.pathExtension : (type.preferredFilenameExtension ?? "png")
        return write(image, to: output(for: src, suffix: suffix, ext: ext), type: type,
                     properties: [kCGImageDestinationLossyCompressionQuality: 0.88])
    }

    private static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    private static func flatten(_ image: CGImage) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let r = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(r)
        ctx.draw(image, in: r)
        return ctx.makeImage()
    }

    private static func imageText(_ src: URL, none: String) -> Outcome {
        guard let image = upright(src) else { return .failed(nil) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["pt-BR", "en-US", "es-ES"]
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let text = ScreenText.readingOrder(request.results ?? [])
        return text.isEmpty ? .failed(none) : .text(text)
    }

    private static func compressVideo(_ src: URL, suffix: String, _ finish: @escaping (Outcome) -> Void) {
        guard let export = AVAssetExportSession(asset: AVURLAsset(url: src), presetName: AVAssetExportPreset1920x1080) else {
            finish(.failed(nil))
            return
        }
        let out = output(for: src, suffix: suffix, ext: "mp4")
        export.outputURL = out
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        export.exportAsynchronously {
            finish(export.status == .completed ? .file(out) : .failed(export.error?.localizedDescription))
        }
    }
}

// MARK: - Synced lyrics

/// Lyrics timed to the song, from LRCLIB (a free, open lyrics database). Each line is shown when
/// it's sung: one timer set for the next line, not a clock ticking all the time.
final class Lyrics: ObservableObject {
    static let shared = Lyrics()
    struct Line: Codable, Equatable { var time: Double; var text: String }

    /// `plain`: lyrics without times, spread over the song so they still scroll along.
    enum Status { case idle, loading, missing, ready, plain }
    /// What's being sung right now; nil between verses, in instrumentals, or without lyrics.
    @Published private(set) var line: String?
    @Published private(set) var index: Int?
    @Published private(set) var lines: [Line] = []
    @Published private(set) var status = Status.idle
    /// Something is showing lyrics (the player's lyrics view): only then are they fetched.
    var viewing = false { didSet { if viewing != oldValue { sync() } } }
    var onChange: (() -> Void)?
    private weak var np: NowPlaying?
    private var key = ""
    /// The song's length when its lyrics were asked for; 0 when the player hadn't said it yet.
    private var length: Double = 0
    private var watch: AnyCancellable?
    private var timer: Timer?
    private var fetching: Task<Void, Never>?
    /// What LRCLIB had for a song: timed lines, or plain ones (`synced` false); none at all is [].
    struct Found: Codable { var synced: Bool; var lines: [Line] }
    /// Songs already asked about this session.
    private var memory: [String: Found] = [:]
    private static let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("NotchUser/lyrics", isDirectory: true)

    func attach(_ np: NowPlaying) {
        self.np = np
        // Every play, pause, seek or song change shows up as a change in NowPlaying.
        watch = np.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.sync() }
        NotificationCenter.default.addObserver(forName: Settings.lyricsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.sync()
        }
        sync()
    }

    func sync() {
        let wanted = Settings.shared.lyricsEnabled && (viewing || Settings.shared.lyricsClosed)
        guard wanted, let np, np.hasMedia, !np.title.isEmpty else {
            timer?.invalidate()
            timer = nil
            set(nil, at: nil)
            return
        }
        let k = np.title + "\n" + np.artist
        if Self.needsLoad(k, had: key, duration: np.duration, used: length) {
            key = k
            length = np.duration
            lines = []
            set(nil, at: nil)
            load(title: np.title, artist: np.artist, duration: np.duration, key: k)
        }
        schedule()
    }

    /// Another song, or the same one once its length is known: before that, any version of it could be picked.
    static func needsLoad(_ key: String, had: String, duration: Double, used: Double) -> Bool {
        key != had || (used <= 0 && duration > 0)
    }

    /// Shows the line for the current position and sets a timer for the next one.
    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard let np, !lines.isEmpty else { set(nil, at: nil); return }
        let pos = np.currentPosition(at: Date()) + 0.12  // a hair early reads as on time
        let i = lines.lastIndex { $0.time <= pos }
        set(i.map { lines[$0].text }.flatMap { $0.isEmpty ? nil : $0 }, at: i)
        guard np.isPlaying else { return }
        let next = i.map { $0 + 1 } ?? 0
        guard next < lines.count else { return }
        let t = Timer(timeInterval: max(0.05, lines[next].time - pos), repeats: false) { [weak self] _ in self?.schedule() }
        t.tolerance = 0.02
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func set(_ s: String?, at i: Int?) {
        if index != i { index = i }
        guard line != s else { return }
        line = s
        onChange?()
    }

    // MARK: Fetching

    private func load(title: String, artist: String, duration: Double, key k: String) {
        fetching?.cancel()
        if let known = memory[k] ?? Self.readCache(k) {
            memory[k] = known
            use(known, duration: duration)
            return
        }
        status = .loading
        let (t, a) = Self.clean(title: title, artist: artist)
        fetching = Task {
            let (found, failed) = await Self.fetch(title: t, artist: a, duration: duration)
            guard !Task.isCancelled else { return }
            DispatchQueue.main.async {
                if failed { Lyrics.shared.retry(k) } else { Lyrics.shared.store(found, for: k) }
            }
        }
    }

    private var retries: [String: Int] = [:]

    /// The server was busy or the Mac offline: try again in a while (a few times), for the same song only.
    private func retry(_ k: String) {
        guard key == k else { return }
        let n = retries[k, default: 0] + 1
        retries[k] = n
        guard n <= 3 else { status = .missing; return }
        status = .loading
        DispatchQueue.main.asyncAfter(deadline: .now() + 20 * Double(n)) { [weak self] in
            guard let self, self.key == k, self.lines.isEmpty, let np = self.np else { return }
            self.load(title: np.title, artist: np.artist, duration: np.duration, key: k)
        }
    }

    private func store(_ found: Found?, for k: String) {
        let f = found ?? Found(synced: true, lines: [])
        // Kept only when picked by the song's length.
        if key == k, length > 0 { memory[k] = f; if found != nil { Self.writeCache(k, f) } }
        guard key == k else { return }
        use(f, duration: np?.duration ?? 0)
        schedule()
    }

    /// Plain lyrics get times spread over the song (after a short intro), so they scroll along
    /// with it; the view says they aren't synced.
    private func use(_ f: Found, duration: Double) {
        if f.synced || f.lines.isEmpty || duration <= 0 {
            lines = f.synced ? f.lines : []
            status = lines.isEmpty ? .missing : .ready
            return
        }
        let start = min(12, duration * 0.08), span = max(1, duration * 0.92 - start)
        lines = f.lines.enumerated().map { i, l in
            Line(time: start + span * Double(i) / Double(f.lines.count), text: l.text)
        }
        status = .plain
    }

    /// The JSON answer; `failed` when the server couldn't answer (as opposed to "not found").
    private static func request(_ path: String, _ items: [URLQueryItem]) async -> (json: Any?, failed: Bool) {
        var c = URLComponents(string: "https://lrclib.net/api/" + path)!
        c.queryItems = items
        guard let url = c.url else { return (nil, false) }
        var r = URLRequest(url: url, timeoutInterval: 8)
        // LRCLIB asks apps to say who they are.
        r.setValue("NotchUser (https://github.com/Magnumja/NotchUser)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: r) else { return (nil, true) }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { return (nil, code >= 500 || code == 429) }
        return (try? JSONSerialization.jsonObject(with: data), false)
    }

    /// The exact match first; then a search, taking the closest length.
    private static func fetch(title: String, artist: String, duration: Double) async -> (Found?, Bool) {
        var items = [URLQueryItem(name: "track_name", value: title)]
        if !artist.isEmpty { items.append(URLQueryItem(name: "artist_name", value: artist)) }
        if duration > 0 {
            let exact = items + [URLQueryItem(name: "duration", value: String(Int(duration.rounded())))]
            let exactAnswer = await request("get", exact)
            if exactAnswer.failed { return (nil, true) }
            if let j = exactAnswer.json as? [String: Any], let found = found(in: j) { return (found, false) }
        }
        let searched = await request("search", items)
        guard let results = searched.json as? [[String: Any]] else { return (nil, searched.failed) }
        func distance(_ r: [String: Any]) -> Double { duration <= 0 ? 0 : abs(((r["duration"] as? Double) ?? 0) - duration) }
        let close = results.filter { duration <= 0 || distance($0) <= 5 }.sorted { distance($0) < distance($1) }
        // Timed lyrics from any close match win over plain ones.
        let synced = close.lazy.compactMap { r -> Found? in
            guard let lrc = r["syncedLyrics"] as? String, !lrc.isEmpty else { return nil }
            return found(in: r)
        }.first
        return (synced ?? close.lazy.compactMap { found(in: $0) }.first, false)
    }

    private static func found(in r: [String: Any]) -> Found? {
        if let lrc = r["syncedLyrics"] as? String {
            let timed = parse(lrc)
            if !timed.isEmpty { return Found(synced: true, lines: timed) }
        }
        guard let plain = r["plainLyrics"] as? String else { return nil }
        let lines = plain.split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return lines.isEmpty ? nil : Found(synced: false, lines: lines.map { Line(time: 0, text: $0) })
    }

    /// "[01:23.45] words" (a line can carry several times).
    static func parse(_ lrc: String) -> [Line] {
        let stamp = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var out: [Line] = []
        for raw in lrc.split(separator: "\n", omittingEmptySubsequences: true) {
            let s = String(raw)
            let ns = s as NSString
            let matches = stamp.matches(in: s, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length).trimmingCharacters(in: .whitespaces)
            for m in matches {
                let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2))) ?? 0
                out.append(Line(time: min * 60 + sec, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    /// Videos and streams dress titles up: "Artist - Song (Official Video)", "Artist - Topic".
    static func clean(title: String, artist: String) -> (String, String) {
        var t = title, a = artist
        if a.hasSuffix(" - Topic") { a = String(a.dropLast(8)) }
        let noise = try! NSRegularExpression(
            pattern: #"\s*[\(\[][^\)\]]*(official|video|lyric|letra|audio|visualizer|clipe|hd|4k|remaster)[^\)\]]*[\)\]]"#,
            options: .caseInsensitive)
        t = noise.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: (t as NSString).length), withTemplate: "")
        if let dash = t.range(of: " - ") {
            let left = String(t[..<dash.lowerBound]), right = String(t[dash.upperBound...])
            let channel = a.lowercased().replacingOccurrences(of: "vevo", with: "").trimmingCharacters(in: .whitespaces)
            if a.isEmpty || left.lowercased().contains(channel) || channel.contains(left.lowercased()) {
                // A browser tab: "Artist - Song", with the channel as the artist.
                a = left
                t = right
            } else if right.range(of: #"remaster|live|version|edit|mix|mono|stereo"#, options: [.regularExpression, .caseInsensitive]) != nil {
                // Spotify's "Song - Remastered 2011": the song is the part before.
                t = left
            }
        }
        return (t.trimmingCharacters(in: .whitespaces), a.trimmingCharacters(in: .whitespaces))
    }

    // MARK: Disk cache (so a song is only asked about once)

    private static func file(_ key: String) -> URL {
        var h: UInt64 = 1469598103934665603  // FNV-1a: a stable name for the song
        for b in key.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return cache.appendingPathComponent(String(h, radix: 16) + ".json")
    }

    private static func readCache(_ key: String) -> Found? {
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        if let f = try? JSONDecoder().decode(Found.self, from: data) { return f }
        // Saved by the first version: timed lines only.
        return (try? JSONDecoder().decode([Line].self, from: data)).map { Found(synced: true, lines: $0) }
    }

    private static func writeCache(_ key: String, _ found: Found) {
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try? JSONEncoder().encode(found).write(to: file(key), options: .atomic)
    }

    /// Width the line needs in the closed notch.
    static func width(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)]).width)
    }
}

// MARK: - Approval keys
/// ⌃⌥↩ and ⌃⌥⌫ answer the request a notch presents with its buttons, never one behind it: what is
/// first on screen, once it has been first for a moment. Screens that disagree answer nothing.
enum ApprovalTarget {
    static func key(_ a: Activity) -> String { a.id + "\u{1}" + (a.question ?? "") }

    /// Held (the pointer is in the open notch): only what was listed when it came in, in the same places.
    static func listed(held: [String]?, items: [Activity]) -> [Activity] {
        held.map { ids in ids.compactMap { id in items.first { $0.id == id } } } ?? items
    }

    /// Requests asked since the pointer came in, for the cards below; a row on screen answers in place.
    static func incoming(held: [String]?, heldAsked: Set<String>, items: [Activity], inPlace: Set<String>) -> [Activity] {
        guard held != nil else { return [] }
        return Array(items.filter { $0.state == .waiting && !heldAsked.contains(key($0)) && !inPlace.contains($0.id) }.prefix(2))
    }

    /// The allow/deny requests one notch shows right now, top to bottom (as `key`s). Open: the rows in
    /// view, then the cards below. Closed: the badge it shows, if that's a request. Under the mirror,
    /// a notice or a reply, none.
    static func presented(expanded: Bool, hidden: Bool, rowsOnScreen: Bool, rows: [Activity], incoming: [Activity], closedTop: Activity?) -> [String] {
        guard !hidden else { return [] }
        let shown = expanded ? (rowsOnScreen ? rows : []) + incoming : closedTop.map { [$0] } ?? []
        return shown.filter { $0.state == .waiting && !$0.isChoice }.map(key)
    }

    /// One notch's first request and since when it has been first.
    struct Panel: Equatable {
        var expanded = false
        var first: String?
        var since = Date.distantPast
    }

    static func track(_ panel: inout Panel, expanded: Bool, order: [String], now: Date) {
        panel.expanded = expanded
        if panel.first != order.first { panel.first = order.first; panel.since = now }
    }

    static func target(_ panels: [Panel], items: [Activity], now: Date) -> Activity? {
        // An open notch is where the eyes are; closed ones count only when none is open.
        let open = panels.filter(\.expanded)
        let looking = open.isEmpty ? panels : open
        let firsts = Set(looking.compactMap(\.first))
        guard firsts.count == 1, let first = firsts.first,
              let a = items.first(where: { key($0) == first }), a.state == .waiting, !a.isChoice else { return nil }
        // Armed like its buttons: first on every screen that shows it, for long enough.
        let armed = looking.allSatisfy { $0.first != first || now.timeIntervalSince($0.since) >= a.armDelay }
        return armed ? a : nil
    }
}

/// More activities than rows, with a request among them: "+N" pages through the rest while every
/// request keeps its slot (and its buttons). Page 0 is the usual composition. With requests in every
/// row the pages go through all of them instead, and Back brings the requests back.
enum ActivityBrowse {
    private static func split<T>(_ all: [T], rows: Int, pinned: (T) -> Bool) -> (head: [T], keep: Set<Int>, rest: [T], free: Int) {
        let head = Array(all.prefix(rows))
        var keep = Set(head.indices.filter { pinned(head[$0]) })
        if keep.count >= rows { keep = [] }
        let rest = head.indices.filter { !keep.contains($0) }.map { head[$0] } + Array(all.dropFirst(rows))
        return (head, keep, rest, max(1, rows - keep.count))
    }

    static func pageCount<T>(_ all: [T], rows: Int, pinned: (T) -> Bool) -> Int {
        guard rows > 0, all.count > rows else { return 1 }
        let s = split(all, rows: rows, pinned: pinned)
        return (s.rest.count + s.free - 1) / s.free
    }

    /// Slot by slot; an empty slot (the last page) stays empty so nothing below it moves up.
    static func rows<T>(_ all: [T], rows: Int, page: Int, pinned: (T) -> Bool) -> [T?] {
        guard rows > 0 else { return [] }
        let s = split(all, rows: rows, pinned: pinned)
        let p = page % pageCount(all, rows: rows, pinned: pinned)
        var next = s.rest.dropFirst(p * s.free).prefix(s.free).makeIterator()
        return (0..<min(rows, all.count)).map { s.keep.contains($0) ? Optional(s.head[$0]) : next.next() }
    }

    /// What is still after this page.
    static func remaining<T>(_ all: [T], rows: Int, page: Int, pinned: (T) -> Bool) -> Int {
        guard rows > 0, all.count > rows else { return 0 }
        let s = split(all, rows: rows, pinned: pinned)
        return max(0, s.rest.count - (page % pageCount(all, rows: rows, pinned: pinned) + 1) * s.free)
    }
}
// END Approval keys

// MARK: - Notch geometry

final class NotchState: ObservableObject {
    @Published var expanded = false
    @Published var nusyReply: String?
    @Published var nusySources: [NusySource] = []
    @Published var nusyActions: [NusyAction] = []
    @Published var nusyHearing = false
    var replyAvailableWidth: CGFloat = 560
    var replyLayout: NusyReplyLayout.Measurement {
        NusyReplyLayout.measure(nusyReply ?? "", notch: CGSize(width: notchW, height: notchH), availableWidth: replyAvailableWidth, buttons: !nusyActions.isEmpty)
    }
    // Set by AppDelegate every tick; they decide what the expanded notch contains.
    @Published var showMedia = false
    /// The Settings preview of a player layout, with nothing playing: an example song in the player.
    @Published var demoPlayer = false
    @Published var showShelf = false
    @Published var showLauncher = false
    @Published var launcherTiles = false
    static let launcherTileRow: CGFloat = 44, launcherButtonRow: CGFloat = 28
    /// On a page of their own the icons have room to be bigger.
    static let launcherBigTileRow: CGFloat = 60
    var launcherHeight: CGFloat { launcherHeight(big: false) }
    func launcherHeight(big: Bool) -> CGFloat {
        (launcherTiles ? (big ? Self.launcherBigTileRow : Self.launcherTileRow) + 6 : 0) + Self.launcherButtonRow
    }
    @Published var showFocus = false
    @Published var activityRows = 0      // live activities listed at the top
    /// While the pointer is in the open notch nothing moves under it: the activities listed when it
    /// came in keep their places (in that order), no page or card takes over, and a request that
    /// arrives meanwhile waits in `incoming`, below everything. Let go when the notch closes.
    @Published var held: [String]?
    @Published var incoming: [Activity] = []
    /// The requests already up when the pointer came in (or opened from a card since): those may show in place.
    var heldAsked: Set<String> = []
    static func askKey(_ a: Activity) -> String { ApprovalTarget.key(a) }
    /// The first allow/deny request this notch presents, and since when (see ApprovalTarget).
    var approval = ApprovalTarget.Panel()
    /// Paging through more activities than rows while a request keeps its place (nil: the usual rows).
    @Published var browse: Int?
    static let incomingHeader: CGFloat = 22
    static let incomingCard: CGFloat = activityHeight + 10
    /// The cards below the rest, header included; they grow the notch downward only.
    var incomingExtra: CGFloat { incoming.isEmpty ? 0 : Self.incomingHeader + Self.incomingCard * CGFloat(incoming.count) }
    @Published var question: Activity?   // an agent's multiple-choice question takes over the notch
    @Published var result: Activity?     // an agent finished: what it did, shown on its own
    @Published var plan: Activity?       // a running agent's to-do list, opened with a click on its row
    var planID: String?
    /// The player shows the lyrics beside a smaller player (stays chosen until turned off).
    @Published var lyricsMode = false
    /// The lyric line under the closed notch, and the width it needs.
    @Published var lyric: String?
    /// Minimized, or something fills this display in full screen: closed, the notch is just the hardware's black.
    @Published var quiet = false
    var onMinimize: (() -> Void)?
    /// The closed notch was clicked.
    var onOpen: (() -> Void)?
    var lyricWidth: CGFloat = 0
    static let lyricHeight: CGFloat = 22
    @Published var dragging = false      // a file is being dragged somewhere on screen
    @Published var dropTargeted = false  // ...and it is over the notch
    @Published var launcherDropTargeted = false  // ...over "make a shortcut"
    var shortcutZone: CGRect = .null             // where that target is, in the notch's coordinates
    @Published var bump = false          // brief squash-and-stretch when something new arrives
    @Published var hovering = false      // the mouse is on the closed notch (it lifts, in the richer styles)
    @Published var mirrorOn = false      // the camera mirror replaces the usual sections
    @Published var proximity: CGFloat = 0  // 0 far ... 1 on the closed notch (magnetism)
    @Published var pulse = 0             // each increment sends a ripple out of the notch
    @Published var sweep = 0             // each increment runs a light around the notch
    var sweepColor: Color = .green
    var pulseColor: Color = .white
    /// Volume (or a skipped song) shown next to the camera while it changes.
    struct Level: Equatable {
        var icon: String
        var value: Double?
    }
    @Published var level: Level?
    /// Size of the open notch (from Settings); the closed one always matches the hardware.
    var scale: CGFloat = 1
    static let maxScale: CGFloat = 1.25
    /// A short message (e.g. "Text copied") shown on its own for a moment.
    struct Toast: Equatable {
        var icon: String
        var title: String
        var detail: String?
        var ok: Bool
        /// 0...1, drawn as a small bar on the right (the battery).
        var level: Double? = nil
        /// A notice that isn't a success or a problem (a calendar event) takes its own color instead.
        var tint: Color? = nil
        /// A calendar event's video call: the notice offers Join.
        var link: URL? = nil
    }
    @Published var toast: Toast?
    /// The button in the open notch that opens the right-click menu.
    var onMenu: (() -> Void)?
    var onShare: (([ShelfEntry]) -> Void)?
    /// ✦ in the open notch: close, then the command bar.
    var onAsk: (() -> Void)?

    var notchW: CGFloat = 185
    var notchH: CGFloat = 32
    @Published var beside = ClosedSide.Content.picture
    /// Width of each piece sticking out of the collapsed notch; the Foco countdown needs more room.
    var side: CGFloat { ClosedSide.width(notchH: notchH, beside, scale: CGFloat(Settings.shared.sideScale)) }
    // Expanded layout: sections stacked (Foco, music, shelf), split by hairlines.
    static let width: CGFloat = 480
    /// A short notice doesn't need the open notch's whole width: as wide as its words, never narrower than the camera's band.
    static func toastWidth(_ t: Toast, notch: CGFloat) -> CGFloat {
        func w(_ s: String, _ f: NSFont) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: f]).width) }
        let text = max(w(t.title, .systemFont(ofSize: 13.5, weight: .semibold)), w(t.detail ?? "", .systemFont(ofSize: 11.5)))
        let content = hPad * 2 + 34 + 12 + text + (t.level != nil ? 76 : 0) + (t.link != nil ? joinWidth : 0) + 10
        return min(width, max(notch + 150, ceil(content)))
    }
    /// Twelve of these are the curve at the top; the rest is air around what's inside.
    static let hPad: CGFloat = 32
    /// Room for the Join button of a notice about a call.
    static let joinWidth: CGFloat = 84
    static let topPad: CGFloat = 6, bottomPad: CGFloat = 14
    static let focusHeight: CGFloat = 44
    static let activityHeight: CGFloat = 46
    static let optionHeight: CGFloat = 42
    static let miniPlayerHeight: CGFloat = 44
    /// Header, what was asked, up to four lines of what was done, and the buttons.
    static func resultHeight(_ r: Activity) -> CGFloat {
        let lines = min(4, max(1, ceil(CGFloat((r.summary ?? "").count) / 62)))
        let asked: CGFloat = (r.detail ?? "").isEmpty ? 0 : 22
        return 30 + asked + 8 + lines * 18 + 14 + 26
    }

    /// Header, what was asked, the steps (the list scrolls past eight) and the buttons.
    static let planRows = 8
    static func planHeight(_ p: Activity) -> CGFloat {
        let asked: CGFloat = (p.detail ?? "").isEmpty ? 0 : 22
        return 30 + 6 + asked + 6 + CGFloat(min(planRows, p.steps?.count ?? 0)) * 22 + 12 + 26
    }

    /// Laid out to fit the question: its text, one card per option, and the music still playing.
    static func questionHeight(_ q: Activity, media: Bool) -> CGFloat {
        let lines: CGFloat = (q.question ?? "").count > 52 ? 2 : 1
        let n = CGFloat(min(q.options?.count ?? 0, 4))
        return 18 + 8 + lines * 19 + 12 + n * optionHeight + max(0, n - 1) * 6 + 10 + 22 + (media ? miniPlayerHeight : 0)
    }
    static let maxActivities = 3
    /// "Make a shortcut" while something is carried in: room for "Drop to make a shortcut".
    static let shortcutTargetWidth: CGFloat = 150
    /// The music section: each player layout has its own height (PlayerLayout.mediaHeight).
    static var mediaHeight: CGFloat { Settings.shared.playerLayout.mediaHeight }
    static let shelfHeight: CGFloat = 78
    /// On a page of its own there's room to see what each file is.
    static let shelfPageHeight: CGFloat = 112
    static let emptyHeight: CGFloat = 84
    /// With the buttons below it, the note is one quiet line.
    static let emptyNoteHeight: CGFloat = 34
    static let mirrorHeight: CGFloat = 236
    static let toastHeight: CGFloat = 52
    static let separator: CGFloat = 13  // hairline plus the space around it
    static let itemW: CGFloat = 64
    static let itemGap: CGFloat = 4
    private let chrome = NotchState.topPad + NotchState.bottomPad     // space below the notch plus bottom padding

    var isEmpty: Bool { activityRows == 0 && !showFocus && !showMedia && !showShelf }

    /// Whether the closed notch grows side pieces: something to show beside the camera.
    static func isExtended(np: NowPlaying, shelf: Shelf, foco: FocoTimer, activities: Activities, mic: MicMonitor) -> Bool {
        np.hasMedia || !shelf.isEmpty || foco.session != nil || !activities.items.isEmpty || mic.shown || Settings.shared.nusyFaceInNotch
            || UpcomingEvent.shared.current(at: Date()) != nil
    }

    /// From the top of the open notch to where the launcher starts (it's always last).
    var launcherTop: CGFloat {
        if paged { return currentPage == .launcher ? notchH + Self.topPad : .greatestFiniteMagnitude }
        let above = stackedSections.dropLast()
        return notchH + Self.topPad + above.reduce(0, +) + Self.separator * CGFloat(above.count)
    }

    /// From the top of the open notch to where the shelf starts (sideways swipes there scroll the shelf).
    var shelfTop: CGFloat {
        var y = notchH + Self.topPad
        if paged { return currentPage == .shelf ? y : .greatestFiniteMagnitude }
        if activityRows > 0 { y += Self.activityHeight * CGFloat(activityRows) + Self.separator }
        if showFocus { y += Self.focusHeight + Self.separator }
        if showMedia { y += Self.mediaHeight + Self.separator }
        return y
    }

    // Pages: music (with Foco), shelf, activities, one at a time, when stacking them gets too tall.
    enum Page: String, CaseIterable {
        case main, shelf, activities, launcher
        static let defaultOrder = allCases.map(\.rawValue)
        /// Where it goes among the tabs: as chosen in Settings, a page missing from that list after the rest.
        var rank: Int { Settings.shared.pageOrder.firstIndex(of: rawValue) ?? 100 + (Self.allCases.firstIndex(of: self) ?? 0) }
    }
    @Published var page = Page(rawValue: UserDefaults.standard.string(forKey: "notchPage") ?? "") ?? .main
    /// The page someone chose is where it opens next time; one that came up by itself isn't a choice.
    func choose(_ p: Page) {
        go(to: p)
        UserDefaults.standard.set(p.rawValue, forKey: "notchPage")
    }
    /// Resting the pointer on a tab shows that page, but isn't a choice: closing goes back to the chosen one.
    func peek(_ p: Page) {
        guard expanded else { return }
        go(to: p)
    }
    func backToChosen() {
        let chosen = Page(rawValue: UserDefaults.standard.string(forKey: "notchPage") ?? "") ?? .main
        if page != chosen { page = chosen }
    }
    /// Which way the last page change went, so the new page slides in from that side.
    var pageForward = true
    static let tabsHeight: CGFloat = 44   // the bar and the space above it
    static let pageLimit: CGFloat = 260

    var pages: [Page] {
        var p: [Page] = []
        if showFocus || showMedia { p.append(.main) }
        if showShelf { p.append(.shelf) }
        if activityRows > 0 { p.append(.activities) }
        if showLauncher { p.append(.launcher) }
        return p.sorted { $0.rank < $1.rank }
    }
    var paged: Bool {
        guard Settings.shared.pagesEnabled, !dragging, pages.count > 1 else { return false }
        return stackedHeight > Self.pageLimit
    }
    var currentPage: Page { pages.contains(page) ? page : (pages.first ?? .main) }

    func pageHeight(_ p: Page) -> CGFloat {
        switch p {
        case .main:
            return (showFocus ? Self.focusHeight : 0) + (showMedia ? Self.mediaHeight : 0) + (showFocus && showMedia ? Self.separator : 0)
        case .shelf: return Self.shelfPageHeight
        case .activities: return Self.activityHeight * CGFloat(activityRows)
        case .launcher: return launcherHeight(big: true)
        }
    }

    /// Pages share the tallest one's height: switching never moves the tabs out from under the mouse.
    var pagedHeight: CGFloat { pages.map(pageHeight).max() ?? 0 }

    func go(to p: Page) {
        guard p != currentPage, let from = pages.firstIndex(of: currentPage), let to = pages.firstIndex(of: p) else { return }
        pageForward = to > from
        page = p
    }

    private var stackedHeight: CGFloat {
        let s = stackedSections
        return s.reduce(0, +) + Self.separator * CGFloat(max(0, s.count - 1))
    }
    var stackedSections: [CGFloat] {
        var sections: [CGFloat] = []
        if activityRows > 0 { sections.append(Self.activityHeight * CGFloat(activityRows)) }
        if showFocus { sections.append(Self.focusHeight) }
        if showMedia { sections.append(Self.mediaHeight) }
        if showShelf { sections.append(Self.shelfHeight) }
        // With nothing else, the "nothing playing" note sits above the buttons.
        if sections.isEmpty && showLauncher { sections.append(Self.emptyNoteHeight) }
        if showLauncher { sections.append(launcherHeight) }
        return sections
    }

    var expandedSize: CGSize {
        if mirrorOn { return CGSize(width: Self.width, height: notchH + chrome + Self.mirrorHeight) }
        if let toast { return CGSize(width: Self.toastWidth(toast, notch: notchW), height: notchH + chrome + Self.toastHeight) }
        let below = incomingExtra
        if let q = question { return CGSize(width: Self.width, height: notchH + chrome + Self.questionHeight(q, media: showMedia) + below) }
        if let r = result { return CGSize(width: Self.width, height: notchH + chrome + Self.resultHeight(r) + below) }
        if let p = plan { return CGSize(width: Self.width, height: notchH + chrome + Self.planHeight(p) + below) }
        if paged { return CGSize(width: Self.width, height: notchH + chrome + pagedHeight + Self.tabsHeight + below) }
        var sections = stackedSections
        if sections.isEmpty { sections.append(Self.emptyHeight) }
        let h = notchH + chrome + sections.reduce(0, +) + Self.separator * CGFloat(sections.count - 1)
        return CGSize(width: Self.width, height: h + below)
    }
    var maxExpandedHeight: CGFloat {
        notchH + chrome + max(Self.mirrorHeight, Self.activityHeight * CGFloat(Self.maxActivities)
            + Self.focusHeight + (PlayerLayout.allCases.map(\.mediaHeight).max() ?? Self.mediaHeight) + Self.shelfHeight + Self.launcherBigTileRow + 6 + Self.launcherButtonRow + Self.separator * 4)
            + Self.incomingHeader + Self.incomingCard * 2
    }
    static let maxExpandedWidth: CGFloat = 560

    /// `extended`: the collapsed notch grows side pieces (music playing or files on the shelf).
    func size(extended: Bool) -> CGSize {
        if nusyReply != nil { return replyLayout.size }
        if expanded { return expandedSize }
        return closedSize(extended: extended)
    }

    func closedSize(extended: Bool) -> CGSize {
        let base = notchW + (extended ? side * 2 : 0)
        // Singing: a chin under the camera holds the line, as wide as the line needs.
        guard lyric != nil else { return CGSize(width: base, height: notchH) }
        return CGSize(width: min(max(base, lyricWidth + 44), Self.width), height: notchH + Self.lyricHeight)
    }
}

/// The notch's everyday movements, from the same Motion setting as opening and closing: "Minimal" (and
/// Reduce Motion) makes them short fades, "Calm" settles them, "Lively" gives them more bounce, and the
/// speed setting scales them all. Four kinds, so everything in the notch moves to one rhythm.
enum NotchMoves {
    private static func spring(_ response: Double, _ damping: Double) -> Animation {
        let settings = Settings.shared
        let s = min(max(settings.motionSpeed, 0.5), 2)
        switch settings.effectiveMotion {
        case .minimal: return .easeOut(duration: 0.16)
        case .calm: return .spring(response: response / s, dampingFraction: min(0.95, damping + 0.08))
        case .fluid: return .spring(response: response / s, dampingFraction: damping)
        case .lively: return .spring(response: response / s, dampingFraction: max(0.5, damping - 0.1))
        }
    }
    /// A reply to the hand: hover, press, a drop target lighting up.
    static var touch: Animation { spring(0.26, 0.75) }
    /// Something small changing: a state, a badge, a row coming or going.
    static var change: Animation { spring(0.34, 0.82) }
    /// A bigger rearrangement: a page, a section, the lyrics.
    static var settle: Animation { spring(0.46, 0.86) }
    /// Something arriving with a little life: tiles, a playful pop.
    static var pop: Animation { spring(0.4, 0.66) }
}

/// How the notch moves, per Motion setting. Springs get quicker with the speed setting.
struct MotionProfile {
    var open: Animation       // opening and closing
    var resize: Animation     // growing side pieces, sections coming and going
    var ooze: CGFloat         // how far the width leads the height (0: both together)
    var bump: CGSize          // squash-and-stretch when something arrives
    var bumpDamping: Double
    var ripple: Bool          // a ring spreading out of the notch when something arrives
    var stagger: Double       // delay between sections as they appear
    var contentDelay: Double  // the panel's content comes in just after the shape
}

extension Settings.Motion {
    func profile(speed: Double) -> MotionProfile {
        let s = min(max(speed, 0.5), 2)
        switch self {
        case .minimal:
            return MotionProfile(open: .easeOut(duration: 0.18), resize: .easeOut(duration: 0.18), ooze: 0,
                                 bump: CGSize(width: 1, height: 1), bumpDamping: 1, ripple: false, stagger: 0, contentDelay: 0)
        case .calm:
            return MotionProfile(open: .spring(response: 0.42 / s, dampingFraction: 0.86), resize: .spring(response: 0.4 / s, dampingFraction: 0.85),
                                 ooze: 0, bump: CGSize(width: 1.04, height: 1.08), bumpDamping: 0.45, ripple: false,
                                 stagger: 0, contentDelay: 0.05 / s)
        case .fluid:
            return MotionProfile(open: .spring(response: 0.5 / s, dampingFraction: 0.74), resize: .spring(response: 0.4 / s, dampingFraction: 0.8),
                                 ooze: 0.55, bump: CGSize(width: 1.07, height: 1.16), bumpDamping: 0.32, ripple: true,
                                 stagger: 0.05 / s, contentDelay: 0.08 / s)
        case .lively:
            return MotionProfile(open: .spring(response: 0.56 / s, dampingFraction: 0.62), resize: .spring(response: 0.42 / s, dampingFraction: 0.7),
                                 ooze: 0.85, bump: CGSize(width: 1.11, height: 1.26), bumpDamping: 0.26, ripple: true,
                                 stagger: 0.07 / s, contentDelay: 0.1 / s)
        }
    }
}

/// The notch's outline, frame and rim, driven by one opening progress (0 closed, 1 open).
/// The width runs ahead and the height behind, so it seems to spread out of the bezel and then
/// drop; closing, it pulls up first and slips back in last, as if it went back inside the Mac.
/// The spring's overshoot (past 1) stretches both, like a jelly settling.
struct NotchFrame: ViewModifier, Animatable {
    var progress: CGFloat
    var closed: CGSize
    var open: CGSize
    var ooze: CGFloat
    var scale: CGFloat
    var glass: Bool
    var roundness: CGFloat = 1
    var waiting = false
    var sweep = 0
    var sweepColor: Color = .white
    var effects = false

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>>> {
        get { .init(progress, .init(.init(closed.width, closed.height), .init(open.width, open.height))) }
        set {
            progress = newValue.first
            closed = CGSize(width: newValue.second.first.first, height: newValue.second.first.second)
            open = CGSize(width: newValue.second.second.first, height: newValue.second.second.second)
        }
    }

    func body(content: Content) -> some View {
        let p = max(progress, -0.06)
        let inside = p > 0 && p < 1
        let lead = inside ? ooze * p * (1 - p) : 0
        let wp = p + lead, hp = p - lead
        let w = max(closed.width + (open.width - closed.width) * wp, 1)
        let h = max(closed.height + (open.height - closed.height) * hp, 1)
        let t = min(max(p, 0), 1)
        let top = min(6 + 6 * min(max(wp, 0), 1.2), w / 4)
        let bottom = min(10 + 22 * roundness * min(max(hp, 0), 1.2), max(h / 2, 2))
        let shape = NotchShape(topR: top, botR: bottom)
        content
            .frame(width: w, height: h, alignment: .top)
            .clipShape(shape)
            // Glass rim: a soft inner glow plus a hairline that brightens toward the bottom
            // (the top stays black so it still merges with the physical notch).
            .overlay(
                shape.stroke(Color.white.opacity(glass ? 0.16 : 0.10), lineWidth: 8)
                    .blur(radius: 6 * t)
                    .clipShape(shape)
                    .opacity(t))
            .overlay(
                shape.stroke(LinearGradient(stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white.opacity(glass ? 0.16 : 0.10), location: 0.35),
                    .init(color: .white.opacity(glass ? 0.45 : 0.28), location: 1),
                ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .opacity(t))
            .overlay {
                if effects {
                    WaitingGlow(shape: shape, on: waiting)
                    EventSweep(shape: shape, trigger: sweep, color: sweepColor)
                }
            }
            .scaleEffect(1 + (scale - 1) * t, anchor: .top)
    }
}

/// A ring that spreads out of the closed notch and fades, like a drop landing in it.
struct Ripple: View {
    var trigger: Int
    var color: Color
    var size: CGSize

    var body: some View {
        KeyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { phase in
            NotchShape(topR: 6, botR: 10)
                .stroke(color, lineWidth: 1.5)
                .frame(width: size.width, height: size.height)
                .scaleEffect(x: 1 + 0.35 * phase, y: 1 + 1.4 * phase, anchor: .top)
                .opacity(Double(1 - phase) * 0.8)
                .blur(radius: 1 + 3 * phase)
        } keyframes: { _ in
            MoveKeyframe(0)
            CubicKeyframe(1, duration: 0.75)
        }
        .allowsHitTesting(false)
    }
}

/// A light running once around the notch: green or red when something finishes.
struct EventSweep: View {
    var shape: NotchShape
    var trigger: Int
    var color: Color

    var body: some View {
        KeyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { phase in
            let head = phase * 1.3
            ZStack {
                shape.trim(from: max(0, head - 0.3), to: min(1, head)).stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round)).blur(radius: 5)
                shape.trim(from: max(0, head - 0.3), to: min(1, head)).stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .opacity(phase < 1 ? 1 : 0)
        } keyframes: { _ in
            MoveKeyframe(0)
            CubicKeyframe(1, duration: 1.1)
        }
        .allowsHitTesting(false)
    }
}

/// An amber breath around the notch while something waits for an answer. It stays in place and
/// only fades, so it moves with the notch at the notch's own speed, closing included (a view that
/// is removed or wrapped in its own animation keeps its old outline while it goes).
struct WaitingGlow: View {
    var shape: NotchShape
    var on: Bool

    var body: some View {
        ZStack {
            shape.stroke(Color.orange, lineWidth: 5).blur(radius: 4)
            shape.stroke(Color.orange, lineWidth: 1.5)
        }
        // Only the opacity breathes; the outline follows the notch.
        .animation(on ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .easeOut(duration: 0.15)) {
            $0.opacity(on ? 1 : 0)
        }
        .allowsHitTesting(false)
    }
}

/// Slow patches of light in the accent's family of colors, played by Core Animation.
final class AuroraLayerView: AnimatedLayerView {
    var color: NSColor = .white { didSet { if color != oldValue { paint() } } }
    private var blobs: [CAGradientLayer] = []

    private func paint() {
        let c = color.usingColorSpace(.deviceRGB) ?? color
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        for (i, blob) in blobs.enumerated() {
            let hue = (h + [0, 0.07, -0.07][i] + 1).truncatingRemainder(dividingBy: 1)
            let tint = NSColor(hue: hue, saturation: max(sat, 0.45), brightness: max(b, 0.75), alpha: 0.75)
            blob.colors = [tint.cgColor, tint.withAlphaComponent(0).cgColor]
        }
    }

    override func rebuild() {
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        blobs = (0..<3).map { i in
            let g = CAGradientLayer()
            g.type = .radial
            g.startPoint = CGPoint(x: 0.5, y: 0.5)
            g.endPoint = CGPoint(x: 1, y: 1)
            let size = bounds.width * 0.8
            g.frame = CGRect(x: 0, y: 0, width: size, height: size)
            let from = CGPoint(x: bounds.width * [0.15, 0.85, 0.5][i], y: bounds.height * [0.2, 0.3, 0.1][i])
            let to = CGPoint(x: bounds.width * [0.6, 0.35, 0.9][i], y: bounds.height * [0.5, 0.05, 0.45][i])
            g.position = from
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = from
            move.toValue = to
            move.duration = [11, 15, 19][i]
            move.autoreverses = true
            move.repeatCount = .infinity
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            move.isRemovedOnCompletion = false
            g.add(move, forKey: "drift")
            root.addSublayer(g)
            return g
        }
        paint()
    }
}

struct Aurora: NSViewRepresentable {
    var color: Color
    func makeNSView(context: Context) -> AuroraLayerView { AuroraLayerView() }
    func updateNSView(_ v: AuroraLayerView, context: Context) { v.color = NSColor(color) }
}

/// Sections of the open notch come in one after the other, sliding down from the camera.
struct Rise: ViewModifier {
    var delay: Double
    var enabled: Bool
    @StateObject private var shown = Box<Bool>(false)

    func body(content: Content) -> some View {
        let on = shown.value || !enabled
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : -10)
            .scaleEffect(on ? 1 : 0.96, anchor: .top)
            .onAppear {
                guard enabled else { return }
                withAnimation(NotchMoves.change.delay(delay)) { shown.value = true }
            }
    }
}


struct NotchShape: Shape {
    var topR: CGFloat
    var botR: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topR, botR) }
        set { topR = newValue.first; botR = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x: topR, y: topR), control: CGPoint(x: topR, y: 0))
        p.addLine(to: CGPoint(x: topR, y: h - botR))
        p.addQuadCurve(to: CGPoint(x: topR + botR, y: h), control: CGPoint(x: topR, y: h))
        p.addLine(to: CGPoint(x: w - topR - botR, y: h))
        p.addQuadCurve(to: CGPoint(x: w - topR, y: h - botR), control: CGPoint(x: w - topR, y: h))
        p.addLine(to: CGPoint(x: w - topR, y: topR))
        p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - topR, y: 0))
        p.closeSubpath()
        return p
    }
}

// MARK: - Views

/// macOS frosted glass (the same material HUDs and Control Center use).
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

// MARK: Music animations
//
// The bars and waves run in Core Animation: the app hands the motion to macOS once, and the
// window server plays it. Drawn in SwiftUI they made the whole notch redraw 30 times a second.

/// A layer-hosting view for the animations below.
class AnimatedLayerView: NSView {
    let root = CALayer()
    private var laidOut = CGSize.zero

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = root
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        setScale(root, window?.backingScaleFactor ?? 2)
    }
    private func setScale(_ l: CALayer, _ scale: CGFloat) {
        l.contentsScale = scale
        l.sublayers?.forEach { setScale($0, scale) }
        if let m = l.mask { setScale(m, scale) }
    }

    override func layout() {
        super.layout()
        guard bounds.size != laidOut, bounds.width > 0, bounds.height > 0 else { return }
        laidOut = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rebuild()
        CATransaction.commit()
        setScale(root, window?.backingScaleFactor ?? 2)
    }

    /// Lays out the layers and starts the animations for the current size.
    func rebuild() {}

    /// Freezes every animation where it is, or lets it continue from there.
    func setRunning(_ on: Bool) {
        if on, root.speed == 0 {
            let pausedAt = root.timeOffset
            root.speed = 1
            root.timeOffset = 0
            root.beginTime = 0
            root.beginTime = root.convertTime(CACurrentMediaTime(), from: nil) - pausedAt
        } else if !on, root.speed != 0 {
            root.timeOffset = root.convertTime(CACurrentMediaTime(), from: nil)
            root.speed = 0
        }
    }

    /// Samples `f` over one loop, so the animation repeats without a seam.
    static func loop(_ keyPath: String, duration: Double, steps: Int, _ f: (Double) -> Any) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.values = (0...steps).map { f(Double($0) / Double(steps) * duration) }
        a.duration = duration
        a.repeatCount = .infinity
        a.calculationMode = .linear
        return a
    }
}

/// Four bars dancing to the music.
final class BarsLayerView: AnimatedLayerView {
    private let bars = (0..<4).map { _ in CALayer() }
    var playing = false { didSet { if playing != oldValue { animate() } } }
    var color = NSColor.white.cgColor {
        didSet { bars.forEach { $0.backgroundColor = color; $0.shadowColor = color } }
    }
    var glow = false { didSet { bars.forEach { $0.shadowOpacity = glow ? 0.7 : 0 } } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for b in bars {
            b.cornerRadius = 1.25
            b.backgroundColor = color
            b.shadowRadius = 3
            b.shadowOffset = .zero
            root.addSublayer(b)
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func rebuild() {
        let w: CGFloat = 2.5, gap: CGFloat = 2
        let x0 = (bounds.width - (w * 4 + gap * 3)) / 2
        for (i, b) in bars.enumerated() {
            b.frame = CGRect(x: x0 + CGFloat(i) * (w + gap), y: (bounds.height - 16) / 2, width: w, height: 16)
        }
        animate()
    }

    private func animate() {
        for (i, b) in bars.enumerated() {
            if playing {
                // |sin| at a different speed per bar, over whole cycles so it loops seamlessly.
                let speed = 3.1 + Double(i) * 1.7
                let cycles = max(1, (1.6 * speed / .pi).rounded())
                let duration = cycles * .pi / speed
                b.add(Self.loop("transform.scale.y", duration: duration, steps: Int(cycles) * 10) { t in
                    0.35 + 0.65 * abs(sin(t * speed + Double(i)))
                }, forKey: "dance")
                b.transform = CATransform3DIdentity
            } else {
                b.removeAnimation(forKey: "dance")
                b.transform = CATransform3DMakeScale(1, 0.2, 1)  // settles with the implicit fade
            }
        }
    }
}

/// For the Glass style: a small wave flowing through the pill, Siri-like.
final class WaveLayerView: AnimatedLayerView {
    private let lines = [CAShapeLayer(), CAShapeLayer()]
    var playing = false { didSet { if playing != oldValue { animate() } } }
    var color = NSColor.white.cgColor {
        didSet {
            lines[0].strokeColor = color
            lines[1].strokeColor = color.copy(alpha: 0.45)
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for (i, l) in lines.enumerated() {
            l.fillColor = nil
            l.lineCap = .round
            l.lineWidth = i == 0 ? 1.8 : 1.2
            root.addSublayer(l)
        }
        color = NSColor.white.cgColor
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private func path(phase: Double, frequency: Double) -> CGPath {
        let p = CGMutablePath()
        let w = bounds.width, mid = bounds.height / 2
        for x in stride(from: CGFloat(0), through: w, by: 1) {
            let u = Double(x / w)
            let y = mid + CGFloat(sin(u * 2 * .pi * frequency - phase) * sin(.pi * u)) * mid * 0.85  // ends meet in the middle
            x == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
        }
        return p
    }

    override func rebuild() {
        lines.forEach { $0.frame = bounds }
        animate()
    }

    private func animate() {
        guard bounds.width > 0 else { return }
        for (i, l) in lines.enumerated() {
            let k = Double(i), frequency = 1.6 + k * 0.5
            if playing {
                let speed = 5 + k * 2
                l.add(Self.loop("path", duration: 2 * .pi / speed, steps: 16) { t in self.path(phase: t * speed, frequency: frequency) },
                      forKey: "flow")
                // Louder and quieter moments, so it feels alive rather than a loop.
                let pulse = 1.3 + k * 0.7
                l.add(Self.loop("transform.scale.y", duration: .pi / pulse, steps: 12) { t in 0.55 + 0.45 * abs(sin(t * pulse + k)) },
                      forKey: "energy")
            } else {
                l.removeAllAnimations()
                l.path = path(phase: 0, frequency: frequency)
                l.transform = CATransform3DMakeScale(1, 0.14, 1)
            }
        }
    }
}

/// For the Glass style: soft waves in the album's color drifting along the bottom of the panel.
final class FlowLayerView: AnimatedLayerView {
    private let fills = (0..<3).map { _ in CAGradientLayer() }
    private let shapes = (0..<3).map { _ in CAShapeLayer() }
    var playing = true {
        didSet {
            setRunning(playing)
            root.opacity = playing ? 1 : 0.4
        }
    }
    var color = NSColor.white.cgColor {
        didSet {
            for (i, f) in fills.enumerated() {
                f.colors = [color.copy(alpha: 0.32 - 0.07 * CGFloat(i))!, color.copy(alpha: 0)!]
            }
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for (f, m) in zip(fills, shapes) {
            m.fillColor = NSColor.black.cgColor
            f.mask = m
            root.addSublayer(f)
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func rebuild() {
        let w = bounds.width, h = bounds.height
        for (i, (f, m)) in zip(fills, shapes).enumerated() {
            let k = CGFloat(i)
            let amp = h * (0.13 + 0.05 * k)
            let crest = h * (0.42 + 0.14 * k)  // from the top
            let base = h - crest                // layers count from the bottom
            let length = w / (1 + 0.4 * k)
            f.frame = bounds
            f.startPoint = CGPoint(x: 0.5, y: min(1, (base + amp) / h))
            f.endPoint = CGPoint(x: 0.5, y: 0)

            // One wave a wavelength wider than the view, slid by exactly one wavelength: a seamless loop.
            let p = CGMutablePath()
            let width = w + length
            p.move(to: CGPoint(x: 0, y: -h * 3))
            for x in stride(from: CGFloat(0), through: width, by: 4) {
                p.addLine(to: CGPoint(x: x, y: amp * CGFloat(sin(Double(x / length) * 2 * .pi))))
            }
            p.addLine(to: CGPoint(x: width, y: -h * 3))
            p.closeSubpath()
            m.path = p
            m.bounds = CGRect(x: 0, y: -h * 3, width: width, height: h * 3)
            m.anchorPoint = CGPoint(x: 0.5, y: 1)  // the wave's middle line, so breathing keeps it in place
            let direction: CGFloat = i % 2 == 0 ? 1 : -1
            let from = width / 2 - (direction > 0 ? 0 : length)
            m.position = CGPoint(x: from, y: base)

            let speed = 0.9 + 0.45 * Double(i)
            let slide = CABasicAnimation(keyPath: "position.x")
            slide.fromValue = from
            slide.toValue = from - direction * length
            slide.duration = 2 * .pi / speed
            slide.repeatCount = .infinity
            m.add(slide, forKey: "slide")

            let breathe = CABasicAnimation(keyPath: "transform.scale.y")
            breathe.fromValue = 0.4
            breathe.toValue = 1.0
            breathe.duration = .pi / (0.8 + 0.3 * Double(i))
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            m.add(breathe, forKey: "breathe")
        }
    }
}

struct Waveform: View {
    var playing: Bool
    var color: Color
    var glow = false
    var body: some View { BarsRep(playing: playing, color: color, glow: glow).frame(width: 18, height: 16) }

    private struct BarsRep: NSViewRepresentable {
        var playing: Bool, color: Color, glow: Bool
        func makeNSView(context: Context) -> BarsLayerView { BarsLayerView(frame: .zero) }
        func updateNSView(_ v: BarsLayerView, context: Context) {
            v.color = NSColor(color).cgColor
            v.glow = glow
            v.playing = playing
        }
    }
}

/// The open notch's top band. The panel is drawn smaller or bigger with the size setting, but the camera is
/// hardware: the room kept for it is its real width, whatever the size.
struct OpenBand {
    var width: CGFloat, notchW: CGFloat, scale: CGFloat
    var camera: CGFloat { notchW / scale + 12 }
    /// What's left on each side, less the buttons at the far ends.
    var ear: CGFloat { max(0, (width - camera) / 2 - 32 - 56) }
}

/// The pieces beside the camera: what is drawn there has to end before the camera starts, where it can't be
/// seen. Small sides hug their edge, and never get too narrow for a clock to be read.
enum ClosedSide {
    /// A cover, a wave or a ring; a clock; a clock with a symbol before it ("10 min" to a meeting).
    enum Content { case picture, clock, symbolAndClock }
    static func width(notchH: CGFloat, _ content: Content, scale: CGFloat) -> CGFloat {
        switch content {
        case .picture: return (notchH + 12) * scale
        case .clock: return (notchH + 30) * max(1, scale)
        case .symbolAndClock: return (notchH + 44) * max(1, scale)
        }
    }
    static func padding(side: CGFloat, notchH: CGFloat) -> CGFloat { min(13, 13 * side / (notchH + 12)) }
    static func room(side: CGFloat, notchH: CGFloat) -> CGFloat { side - padding(side: side, notchH: notchH) }
    static func wave(side: CGFloat, notchH: CGFloat) -> CGFloat { min(26, (room(side: side, notchH: notchH) - 2).rounded(.down)) }
}

struct MiniWave: View {
    var playing: Bool
    var color: Color
    var width: CGFloat = 26
    var body: some View { WaveRep(playing: playing, color: color).frame(width: width, height: 16) }

    private struct WaveRep: NSViewRepresentable {
        var playing: Bool, color: Color
        func makeNSView(context: Context) -> WaveLayerView { WaveLayerView(frame: .zero) }
        func updateNSView(_ v: WaveLayerView, context: Context) {
            v.color = NSColor(color).cgColor
            v.playing = playing
        }
    }
}

struct FlowingWaves: View {
    var playing: Bool
    var color: Color
    var body: some View { FlowRep(playing: playing, color: color).allowsHitTesting(false) }

    private struct FlowRep: NSViewRepresentable {
        var playing: Bool, color: Color
        func makeNSView(context: Context) -> FlowLayerView { FlowLayerView(frame: .zero) }
        func updateNSView(_ v: FlowLayerView, context: Context) {
            v.color = NSColor(color).cgColor
            v.playing = playing
        }
    }
}


/// A surface inside the panel (the shelf, the playback controls): a piece of Liquid Glass in the
/// Glass style, a soft lit pod when Elevated, the plain look otherwise (`fallback` = fill opacity).
// MARK: Live activity views

/// A turning arc, played by Core Animation like the music bars.
final class SpinnerLayerView: AnimatedLayerView {
    private let arc = CAShapeLayer()
    var color = NSColor.white.cgColor { didSet { arc.strokeColor = color } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        arc.fillColor = nil
        arc.lineWidth = 2.2
        arc.lineCap = .round
        arc.strokeEnd = 0.68
        arc.strokeColor = color
        root.addSublayer(arc)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func rebuild() {
        arc.frame = bounds
        arc.path = CGPath(ellipseIn: bounds.insetBy(dx: 1.2, dy: 1.2), transform: nil)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi
        spin.duration = 0.95
        spin.repeatCount = .infinity
        arc.add(spin, forKey: "spin")
    }
}

struct Spinner: NSViewRepresentable {
    var color: Color
    func makeNSView(context: Context) -> SpinnerLayerView { SpinnerLayerView(frame: .zero) }
    func updateNSView(_ v: SpinnerLayerView, context: Context) { v.color = NSColor(color).cgColor }
}

extension Activity {
    /// The app's own "a new version is out" notice: its icon and text, not a finished task's.
    var isUpdate: Bool { id.hasPrefix("update-") }

    var color: Color {
        if isUpdate { return Color(red: 0.54, green: 0.36, blue: 0.96) }
        if risky { return Color(red: 1, green: 0.3, blue: 0.3) }
        switch state {
        case .running: return Color(red: 0.38, green: 0.64, blue: 1)
        case .waiting: return .orange
        case .done: return .green
        case .failed: return Color(red: 1, green: 0.36, blue: 0.36)
        }
    }

    func subtitle(at now: Date) -> String {
        if isUpdate, let detail { return detail }
        let time = Activity.duration(elapsed(at: now))
        switch state {
        case .waiting: return question ?? L("activityWaiting")
        case .running:
            // How far along its plan, what it's doing this second, and its helpers.
            let plan = hasPlan ? "\(stepsDone)/\(steps?.count ?? 0)" : nil
            let what = action ?? currentStep.map { $0.doing ?? $0.text } ?? detail
            let helpers = (subagents ?? 0) > 0 ? L("subagents", subagents ?? 0) : nil
            return [plan, what, helpers, time].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        case .done: return L("activityDone") + " · " + time
        case .failed: return [L("activityFailed"), detail, time].compactMap { $0 }.joined(separator: " · ")
        }
    }
}

// MARK: - Nusy: the little one who lives in the notch

/// Keeps the faces in step. Rest follows user inactivity across the Mac, not background work.
/// A lightweight elapsed-input-time check needs no keyboard contents or event tap; existing
/// mouse monitors wake it immediately on movement, clicks and scrolling.
final class NusyBrain {
    static let shared = NusyBrain()
    private let views = NSHashTable<NusyLayerView>.weakObjects()
    private(set) var sleepy = false
    var idleSeconds: () -> TimeInterval = {
        // UInt32.max is Quartz's kCGAnyInputEventType (not exposed as a Swift constant).
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: UInt32.max)!)
    }
    /// Its answer is on screen: it doesn't fall asleep over it (someone may be talking without touching the Mac).
    var conversing: () -> Bool = { false }
    private var sleepCheck: Timer?
    private var lastLook: CGPoint?
    private(set) var expression: NusyExpression = .idle
    private var expressionReset: DispatchWorkItem?
    private var expressionID = UUID()
    static let sleepAfter: TimeInterval = 2 * 60

    /// The closed notch's frame on screen, for the bubble that appears beside it.
    var notchFrame: NSRect?

    func register(_ v: NusyLayerView) {
        views.add(v)
        v.setExpression(expression)
        checkSleep()
        v.setSleepy(sleepy)
        if sleepCheck == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.checkSleep() }
            t.tolerance = 0.2
            RunLoop.main.add(t, forMode: .common)
            sleepCheck = t
        }
    }

    /// Visual activity is not user input: music, timers and agents cannot postpone rest.
    func poke() { checkSleep() }

    func inputDidResume() { setResting(false) }

    private func setResting(_ on: Bool) {
        guard on != sleepy else { return }
        sleepy = on
        views.allObjects.forEach { $0.setSleepy(on) }
    }

    private func checkSleep() {
        if views.allObjects.isEmpty { sleepCheck?.invalidate(); sleepCheck = nil }
        let elapsed = idleSeconds()
        setResting(elapsed.isFinite && elapsed >= Self.sleepAfter && expression == .idle && !conversing())
    }

    /// The cursor in screen coordinates while it's near the notch; nil once it's gone.
    func cursor(_ p: CGPoint?) {
        guard p != lastLook else { return }
        lastLook = p
        if p != nil { poke() }
        views.allObjects.forEach { $0.look(at: p) }
    }

    /// A short, friendly reaction (something finished).
    func happy() {
        guard !sleepy, expression != .listening && expression != .thinking else { return }
        express(.happy)
    }

    func express(_ next: NusyExpression) {
        expressionReset?.cancel()
        expressionID = UUID()
        let id = expressionID
        expression = next
        views.allObjects.forEach { $0.setExpression(next) }
        checkSleep()
        if let hold = next.hold {
            let reset = DispatchWorkItem { [weak self] in
                guard let self, id == self.expressionID else { return }
                self.express(.idle)
            }
            expressionReset = reset
            DispatchQueue.main.asyncAfter(deadline: .now() + hold, execute: reset)
        }
    }

    /// How loud the voice is while it listens (0 to 1).
    func voice(_ level: Double) {
        guard expression == .listening else { return }
        views.allObjects.forEach { $0.voice(level) }
    }

    func soundTap(_ cue: NusyCue, index: Int) {
        views.allObjects.forEach { $0.reactToSoundTap(cue, index: index) }
    }

    func endListening() {
        if expression == .listening || expression == .thinking { express(.idle) }
    }

    /// Whether the mouse is on Nusy's side of a notch (screen coordinates): around it, the whole height, and
    /// from it to the notch's end, so coming to it from any way is coming to it, not to the notch.
    func notchHit(_ p: CGPoint, notch: CGRect) -> Bool {
        views.allObjects.contains { v in
            guard v.inNotch, let w = v.window, !v.isHiddenOrHasHiddenAncestor else { return false }
            return Self.zone(of: w.convertToScreen(v.convert(v.bounds, to: nil)), in: notch)?.contains(p) ?? false
        }
    }
    static func zone(of nusy: CGRect, in notch: CGRect) -> CGRect? {
        guard notch.intersects(nusy) else { return nil }
        var left = nusy.minX - 10, right = nusy.maxX + 10
        if nusy.midX > notch.midX { right = notch.maxX + 8 } else { left = notch.minX - 8 }
        return CGRect(x: left, y: notch.minY - 4, width: right - left, height: notch.height + 8)
    }

    /// A hello: the mouse came to rest on the notch.
    func hello() {
        poke()
        views.allObjects.forEach { $0.blink() }
    }
}

/// Nusy in SwiftUI: sized for the notch (or bigger in Settings), drawn by Core Animation.
struct NusyView: NSViewRepresentable {
    var theme: Settings.NusyTheme
    var motion: Settings.NusyMotion
    var follow: Bool
    var height: CGFloat
    var width: CGFloat { (height * 1.85).rounded() }

    /// A click opens the command bar (the notch and the floating pill; not the previews in Settings).
    var clickable = false

    func makeNSView(context: Context) -> NusyLayerView { NusyLayerView(frame: NSRect(x: 0, y: 0, width: width, height: height)) }
    func updateNSView(_ v: NusyLayerView, context: Context) {
        v.inNotch = clickable
        v.onClick = clickable && Settings.shared.nusyClick ? { CommandBar.shared.show() } : nil
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Reduce Motion stills it; the app's own "minimal" motion keeps blinks, no glances or following.
        let calm = reduce || Settings.shared.motion == .minimal
        v.configure(theme: theme, motion: reduce ? .off : (calm && motion == .normal ? .soft : motion), follow: follow && !calm)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NusyLayerView, context: Context) -> CGSize? {
        CGSize(width: width, height: height)
    }
}

/// A rounded pill and two oval eyes. Between its small gestures nothing moves at all, so the
/// window server has nothing to redraw: every motion is a one-shot animation, spaced out at
/// slightly random intervals so it never feels like a loop.
final class NusyLayerView: NSView {
    /// `rig` holds the pose (state, hover, press), `act` the gesture going on: each one can change
    /// without cutting the other short.
    private let rig = CALayer(), act = CALayer()
    private let body = CAShapeLayer()
    private let eyes = CALayer()
    private var hovered = false, pressed = false
    private var pose = NusyPose()
    private var nextSleepBreath: DispatchWorkItem?
    private let left = CAShapeLayer(), right = CAShapeLayer()
    private var theme: Settings.NusyTheme = .dark
    private var motion: Settings.NusyMotion = .soft
    private var follow = true
    private var asleep = false
    private var wakingUntil = Date.distantPast
    private var expression: NusyExpression = .idle
    private var cheerful: Bool { expression == .happy }
    private var canAnimate: Bool {
        motion != .off && Settings.shared.motion != .minimal
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    private var nextBlink: DispatchWorkItem?
    private var nextGlance: DispatchWorkItem?
    private var lookingAtCursor = false
    private var eyeOffset = CGPoint.zero
    private var observers: [NSObjectProtocol] = []
    private var visibilityObserver: NSObjectProtocol?
    /// It lives in the notch (the floating pill and the Settings previews don't follow the cursor there).
    var inNotch = false
    /// Floating: it can be dragged anywhere; a click (not a drag) calls this.
    var draggable = false
    /// Room around the pill (floating): it can stretch like a drop without being cut off.
    var pad: CGFloat = 0
    private var lastMouse: NSPoint?
    var onClick: (() -> Void)? {
        didSet {
            setAccessibilityElement(onClick != nil)
            setAccessibilityRole(onClick == nil ? .image : .button)
            setAccessibilityLabel("Nusy")
            setAccessibilityHelp(onClick == nil ? nil : L("nusyClickHelp"))
        }
    }
    override func accessibilityPerformPress() -> Bool {
        guard let onClick else { return false }
        blink()
        onClick()
        return true
    }
    private var dragFrom: (mouse: NSPoint, origin: NSPoint)?
    private var dragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        guard onClick != nil else { return }
        addTrackingArea(NSTrackingArea(rect: pill.insetBy(dx: -4, dy: -4), options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) {
        hovered = true
        settlePose(.wobbly)
        if expression == .idle, !asleep { blink() }
    }
    override func mouseMoved(with event: NSEvent) {
        guard !inNotch, let w = window else { return }
        look(at: w.convertPoint(toScreen: event.locationInWindow))
    }
    override func mouseExited(with event: NSEvent) {
        hovered = false
        settlePose(.gentle)
        if !inNotch { look(at: nil) }
    }

    override func mouseDown(with event: NSEvent) {
        pressed = onClick != nil
        settlePose(.stiff)
        dragged = false
        dragFrom = window.map { (NSEvent.mouseLocation, $0.frame.origin) }
        lastMouse = NSEvent.mouseLocation
    }

    override func mouseDragged(with event: NSEvent) {
        guard draggable, let w = window, let from = dragFrom else { return }
        let m = NSEvent.mouseLocation
        let dx = m.x - from.mouse.x, dy = m.y - from.mouse.y
        if !dragged && hypot(dx, dy) < 3 { return }
        if !dragged {
            // Picked up: it swells a little, like a drop lifted off the glass.
            dragged = true
            pressed = false
            settlePose(.gentle)
            shape(CATransform3DMakeScale(1.08, 1.08, 1), duration: 0.18)
        }
        // It follows a beat behind the mouse, smoothly…
        follow(to: NSPoint(x: from.origin.x + dx, y: from.origin.y + dy), in: w)
        // …and stretches in the way it's going, the faster the more.
        let last = lastMouse ?? m
        lastMouse = m
        let vx = m.x - last.x, vy = m.y - last.y
        let speed = min(hypot(vx, vy) / 38, 1) * 0.2
        let a = atan2(vy, vx)
        let along = 1.08 + speed, across = 1.08 - speed * 0.55
        var t = CATransform3DMakeRotation(-a, 0, 0, 1)
        t = CATransform3DScale(t, along, across, 1)
        t = CATransform3DRotate(t, a, 0, 0, 1)
        shape(t, duration: 0.12)
    }

    override func mouseUp(with event: NSEvent) {
        defer { dragFrom = nil; lastMouse = nil }
        pressed = false
        settlePose(.bouncy)
        if dragged {
            // Set down: it settles with a soft wobble, then rests.
            let spring = CASpringAnimation(keyPath: "transform")
            spring.fromValue = NSValue(caTransform3D: body.presentation()?.transform ?? body.transform)
            spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            spring.mass = 0.6
            spring.stiffness = 240
            spring.damping = 7
            spring.duration = spring.settlingDuration
            for l in [body, eyes] {
                l.transform = CATransform3DIdentity
                l.add(spring, forKey: "settle")
            }
            return
        }
        guard let onClick else { return }
        blink()
        onClick()
    }

    private var target: NSPoint?
    private var glide: Timer?

    /// Eases the window toward where the mouse took it, ~60 times a second, only until it gets there.
    private func follow(to point: NSPoint, in w: NSWindow) {
        target = point
        guard glide == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self, weak w] timer in
            guard let self, let w, let goal = self.target else { timer.invalidate(); self?.glide = nil; return }
            let o = w.frame.origin
            let dx = goal.x - o.x, dy = goal.y - o.y
            // Windows sit on whole pixels: the last steps would round to nothing and go on forever.
            if abs(dx) < 2 && abs(dy) < 2 {
                w.setFrameOrigin(goal)
                timer.invalidate(); self.glide = nil; self.target = nil   // the next move starts it again
                return
            }
            w.setFrameOrigin(NSPoint(x: o.x + dx * 0.32, y: o.y + dy * 0.32))
        }
        RunLoop.main.add(t, forMode: .common)
        glide = t
    }

    /// The pill and its eyes change shape together.
    private func shape(_ t: CATransform3D, duration: Double) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        body.transform = t
        eyes.transform = CATransform3DConcat(CATransform3DMakeTranslation(eyeOffset.x, eyeOffset.y, 0), t)
        CATransaction.commit()
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(rig)
        rig.addSublayer(act)
        act.addSublayer(body)
        act.addSublayer(eyes)
        eyes.addSublayer(left)
        eyes.addSublayer(right)
        let ws = NSWorkspace.shared.notificationCenter
        // Nothing to animate for a sleeping screen.
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.stop() })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.start() })
        observers.append(ws.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stop(); self?.paint(); self?.start()
        })
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        if let visibilityObserver { NotificationCenter.default.removeObserver(visibilityObserver) }
    }

    override var isFlipped: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let visibilityObserver { NotificationCenter.default.removeObserver(visibilityObserver) }
        visibilityObserver = nil
        if let window {
            visibilityObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                guard let self else { return }
                if self.visible { self.start() } else { self.stop() }
            }
            NusyBrain.shared.register(self)
            asleep = NusyBrain.shared.sleepy
            needsLayout = true
            start()
            // Pops in, unless it's resting.
            if canAnimate, visible, !asleep, expression == .idle { NusyGesture.pop(pad > 0 ? 1 : 0.5).play(on: act) }
        } else {
            stop()
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        [rig, act, body, eyes, left, right].forEach { $0.contentsScale = scale }
    }

    func configure(theme: Settings.NusyTheme, motion: Settings.NusyMotion, follow: Bool) {
        let changed = theme != self.theme || motion != self.motion || follow != self.follow
        self.theme = theme
        self.motion = motion
        self.follow = follow
        guard changed else { return }
        if !follow { look(at: nil) }
        paint()
        stop()
        start()
    }

    // MARK: Drawing

    /// Where the pill is drawn: the whole view, less the room left for stretching.
    private var pill: CGRect { bounds.insetBy(dx: pad, dy: pad) }
    private var eyeSize: CGSize { CGSize(width: pill.height * 0.24, height: pill.height * 0.40) }

    override func layout() {
        super.layout()
        let b = pill
        guard b.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // It stands on its lower edge: squashing and stretching happen from there.
        for l in [rig, act] {
            l.anchorPoint = CGPoint(x: 0.5, y: 1)
            l.bounds = CGRect(origin: b.origin, size: b.size)
            l.position = CGPoint(x: b.midX, y: b.maxY)
        }
        // Body and eyes are the pill's size, centered, so they stretch about the middle.
        body.frame = b
        body.path = CGPath(roundedRect: CGRect(origin: .zero, size: b.size).insetBy(dx: 0.5, dy: 0.5),
                           cornerWidth: b.height / 2 - 0.5, cornerHeight: b.height / 2 - 0.5, transform: nil)
        eyes.frame = b
        let e = eyeSize, gap = b.height * 0.36, mid = CGPoint(x: b.width / 2, y: b.height / 2)
        for (eye, x) in [(left, mid.x - gap), (right, mid.x + gap)] {
            eye.bounds = CGRect(origin: .zero, size: e)
            eye.position = CGPoint(x: x, y: mid.y)
        }
        CATransaction.commit()
        paint()
        settlePose(nil)
        updateTrackingAreas()
    }

    // MARK: Springs

    /// How far it may move: what fits in the notch, all it likes when it's loose.
    private var amount: Double {
        let taste = motion == .soft || Settings.shared.motion == .calm ? 0.75 : Settings.shared.motion == .lively ? 1.15 : 1
        // In the notch there are about eight points above and below it: the most it may use without being cut.
        return pad > 0 ? taste : inNotch ? min(1, 1.2 * taste) : 0.8 * taste
    }

    /// A jump is what would reach the notch's edge first (more so with the mouse on it).
    private var jump: Double { inNotch && pad == 0 ? min(amount, hovered ? 0.6 : 0.75) : amount }
    /// How far the eyes wander: a little more in the notch, where they're small.
    private var wander: Double { Double(pill.height) / 18 * (inNotch && pad == 0 ? 1.35 : 1) }

    /// To how it should stand now, from wherever it is.
    private func settlePose(_ spring: NusySpring?) {
        pose = .of(expression, asleep: asleep, hover: hovered, pressed: pressed, height: pill.height, amount: canAnimate ? amount : 0)
        let from = rig.presentation()?.transform ?? rig.transform, to = pose.transform
        guard !CATransform3DEqualToTransform(rig.transform, to) else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rig.transform = to
        CATransaction.commit()
        guard let spring, canAnimate, visible else { rig.removeAnimation(forKey: "pose"); return }
        rig.add(spring.animation("transform", from: NSValue(caTransform3D: from), to: NSValue(caTransform3D: to)), forKey: "pose")
    }

    /// Ends the gesture going on without a jump: it springs back from where it was.
    private func release() {
        // Also from where the voice left it, with nothing running.
        let from = act.presentation()?.transform ?? act.transform
        act.removeAllAnimations()
        guard canAnimate, visible, !CATransform3DIsIdentity(from) else { return }
        act.add(NusySpring.gentle.animation("transform", from: NSValue(caTransform3D: from), to: NSValue(caTransform3D: CATransform3DIdentity)), forKey: "release")
    }

    private func play(_ g: NusyGesture) {
        guard canAnimate, visible else { return }
        act.removeAnimation(forKey: "release")
        g.play(on: act)
    }

    /// While it listens, the voice itself moves it (only then: nothing runs otherwise).
    func voice(_ level: Double) {
        guard expression == .listening, canAnimate, visible else { return }
        let l = min(1, max(0, level)) * amount
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.14)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        act.transform = CATransform3DMakeScale(1 + 0.05 * l, 1 + 0.09 * l, 1)
        for eye in [left, right] { eye.transform = CATransform3DMakeScale(1 + 0.05 * l, 1.18 + 0.16 * l, 1) }
        CATransaction.commit()
    }

    private func paint() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let dark = theme == .dark
        body.fillColor = (dark ? NSColor.black : NSColor.white).cgColor
        // Dark melts into the notch with just a hairline; light keeps a soft edge.
        body.strokeColor = (dark ? NSColor(white: 1, alpha: 0.13) : NSColor(white: 0, alpha: 0.14)).cgColor
        body.lineWidth = 0.8
        // Floating over windows: a soft shadow under it, drawn from its outline (cheap).
        body.shadowOpacity = pad > 0 ? 0.35 : 0
        body.shadowRadius = 6
        body.shadowOffset = CGSize(width: 0, height: 3)
        body.shadowColor = NSColor.black.cgColor
        body.shadowPath = body.path
        let ink = (dark ? NSColor.white : NSColor.black).cgColor
        for eye in [left, right] {
            if cheerful {
                // Happy: the eyes curve into soft arches.
                let e = eyeSize
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: e.height * 0.62))
                p.addQuadCurve(to: CGPoint(x: e.width, y: e.height * 0.62), control: CGPoint(x: e.width / 2, y: e.height * 0.05))
                eye.path = p
                eye.fillColor = nil
                eye.strokeColor = ink
                eye.lineWidth = max(1.2, e.width * 0.42)
                eye.lineCap = .round
            } else {
                eye.path = CGPath(ellipseIn: CGRect(origin: .zero, size: eyeSize), transform: nil)
                eye.fillColor = ink
                eye.strokeColor = nil
                eye.lineWidth = 0
            }
        }
        CATransaction.commit()
        settleLids(animated: false)
    }

    /// Coming back from a rest: the eyes open slowly, not with a bounce.
    private var restingLids = false
    /// Fully closed while resting; return gently when input resumes.
    private func settleLids(animated: Bool) {
        let previous = [left, right].map { $0.presentation()?.transform ?? $0.transform }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scales: (CGFloat, CGFloat)
        switch expression {
        case .idle: scales = asleep ? (0, 0) : (1, 1)
        case .listening: scales = (1.18, 1.18)
        case .thinking: scales = (0.82, 0.95)
        case .answering: scales = (1.06, 1.06)
        case .happy: scales = (1, 1)
        case .confused: scales = (1.1, 0.58)
        }
        left.transform = CATransform3DMakeScale(1, scales.0, 1)
        right.transform = CATransform3DMakeScale(1, scales.1, 1)
        CATransaction.commit()
        for (index, eye) in [left, right].enumerated() {
            eye.removeAnimation(forKey: "restLids")
            if animated {
                let opening: CABasicAnimation
                if asleep || restingLids {
                    opening = CABasicAnimation(keyPath: "transform")
                    opening.duration = asleep ? 0.75 : 1.25
                    opening.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                } else { opening = NusySpring.wobbly.animation("transform", from: nil, to: nil) }
                opening.fromValue = NSValue(caTransform3D: previous[index])
                opening.toValue = NSValue(caTransform3D: eye.transform)
                // The second eye a moment after the first.
                if index == 1, !asleep, !restingLids { opening.beginTime = eye.convertTime(CACurrentMediaTime(), from: nil) + 0.04; opening.fillMode = .backwards }
                eye.add(opening, forKey: "restLids")
            }
        }
    }

    // MARK: Behaviour

    private func start() {
        stop()
        guard window != nil, canAnimate, visible else { return }
        if expression == .idle { scheduleBlink(); scheduleGlance(); scheduleSleepBreath() }
        else { animateExpression() }
    }

    private func stop() {
        nextBlink?.cancel(); nextBlink = nil
        nextGlance?.cancel(); nextGlance = nil
        nextSleepBreath?.cancel(); nextSleepBreath = nil
        release()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        act.transform = CATransform3DIdentity
        CATransaction.commit()
        for key in ["conversationBreath", "orbitX", "orbitY", "act.transform.translation.x", "act.transform.translation.y"] { eyes.removeAnimation(forKey: key) }
        left.removeAnimation(forKey: "blink"); right.removeAnimation(forKey: "blink")
        body.removeAnimation(forKey: "soundTap")
        eyes.removeAnimation(forKey: "soundTapTilt")
        eyes.removeAnimation(forKey: "soundTapNod")
        left.removeAnimation(forKey: "soundTapLids"); right.removeAnimation(forKey: "soundTapLids")
    }

    private var visible: Bool {
        guard !isHiddenOrHasHiddenAncestor, let w = window, w.isVisible else { return false }
        return w.occlusionState.contains(.visible)
    }

    @discardableResult
    private func later(_ seconds: TimeInterval, _ work: @escaping () -> Void) -> DispatchWorkItem {
        let item = DispatchWorkItem(block: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        return item
    }

    private func scheduleBlink() {
        guard canAnimate, expression == .idle, !asleep else { return }
        let range: ClosedRange<Double> = asleep ? 14...26 : motion == .normal ? 3...7 : 4.5...9
        nextBlink = later(.random(in: range)) { [weak self] in
            guard let self else { return }
            if self.visible && !self.cheerful {
                self.blink()
                // Now and then, a double blink.
                if !self.asleep, Double.random(in: 0...1) < 0.15 { self.later(0.32) { [weak self] in self?.blink() } }
            }
            self.scheduleBlink()
        }
    }

    private func scheduleGlance() {
        guard canAnimate, expression == .idle, !asleep else { return }
        let range: ClosedRange<Double> = motion == .normal ? 8...18 : 16...38
        nextGlance = later(.random(in: range)) { [weak self] in
            guard let self else { return }
            if self.visible && !self.lookingAtCursor && !self.cheerful { self.live() }
            self.scheduleGlance()
        }
    }

    /// A tiny physical response to an actual audio beat, without changing conversation ownership.
    func reactToSoundTap(_ cue: NusyCue, index: Int) {
        guard canAnimate, visible, !asleep else { return }
        let gentle = motion == .soft || Settings.shared.motion == .calm
        let strength = gentle ? 0.014 : Settings.shared.motion == .lively ? 0.028 : 0.022
        body.add(makeSoundSqueeze(strength: strength), forKey: "soundTap")
        let nod = CAKeyframeAnimation(keyPath: "transform.translation.y")
        nod.values = [0, Double(pill.height) * (gentle ? 0.014 : 0.022), 0]
        nod.keyTimes = [0, 0.3, 1]
        nod.duration = 0.16
        nod.isAdditive = true
        nod.timingFunctions = [.init(name: .easeOut), .init(name: .easeInEaseOut)]
        eyes.add(nod, forKey: "soundTapNod")
        if (cue == .call && index == 1) || (cue == .complete && index == 2) {
            left.removeAnimation(forKey: "blink"); right.removeAnimation(forKey: "blink")
            for eye in [left, right] {
                let open = Double(eye.transform.m22)
                let lids = CAKeyframeAnimation(keyPath: "transform.scale.y")
                lids.values = [open, open * (cue == .complete ? 0.65 : 0.4), open]
                lids.keyTimes = [0, 0.35, 1]
                lids.duration = 0.15
                lids.timingFunctions = [.init(name: .easeOut), .init(name: .easeInEaseOut)]
                eye.add(lids, forKey: "soundTapLids")
            }
        } else if cue == .clarify && index == 1 {
            let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            tilt.values = [0, gentle ? 0.025 : 0.04, 0]
            tilt.keyTimes = [0, 0.4, 1]
            tilt.duration = 0.18
            tilt.isAdditive = true
            tilt.timingFunctions = [.init(name: .easeInEaseOut), .init(name: .easeInEaseOut)]
            eyes.add(tilt, forKey: "soundTapTilt")
        }
    }

    private func makeSoundSqueeze(strength: Double) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
        animation.values = [1, 1 - min(0.03, max(0, strength)), 1]
        animation.keyTimes = [0, 0.3, 1]
        animation.duration = 0.16
        animation.timingFunctions = [.init(name: .easeOut), .init(name: .easeInEaseOut)]
        return animation
    }

    /// A gentle squeeze of both eyes.
    func blink() {
        guard canAnimate, expression == .idle, !asleep, Date() >= wakingUntil else { return }
        for (n, eye) in [left, right].enumerated() {
            for p in NusyGesture.blink(open: Double(eye.transform.m22)).parts {
                let a = CAKeyframeAnimation(keyPath: p.keyPath)
                a.values = p.values
                a.duration = p.duration
                if n == 1 { a.beginTime = eye.convertTime(CACurrentMediaTime(), from: nil) + 0.012 }
                eye.add(a, forKey: "blink")
            }
        }
    }

    /// Small signs of life, never the same twice: it looks, leans, stretches, breathes or hops.
    private func live() {
        let h = Double(pill.height), k = amount, s = wander
        switch Double.random(in: 0...1) {
        case ..<0.45: glance()
        case ..<0.62: NusyGesture.around(1.5 * s).play(on: eyes)
        case ..<0.78: play(.breath(k))
        case ..<0.9:
            play(.stretch(h, k))
            later(0.25) { [weak self] in self?.blink() }
        default: if motion == .normal { play(.hop(h, jump * 0.6)) } else { glance() }
        }
    }

    /// A look to one side, a pause, and back; the body leans a little behind the eyes.
    private func glance() {
        let h = Double(pill.height), s = wander, side: Double = Bool.random() ? 1 : -1
        let hold = Double.random(in: 0.7...1.6)
        NusyGesture.look(side * .random(in: 1.0...1.7) * s, .random(in: -0.4...0.4) * s, hold: hold).play(on: eyes)
        later(0.09) { [weak self] in
            guard let self, self.expression == .idle, !self.asleep else { return }
            self.play(.lean(side, h, self.amount, hold: hold))
        }
    }

    /// Asleep, a breath now and then.
    private func scheduleSleepBreath() {
        guard canAnimate, expression == .idle, asleep else { return }
        nextSleepBreath = later(.random(in: 9...14)) { [weak self] in
            guard let self else { return }
            if self.visible { self.play(.breath(self.amount * 0.8)) }
            self.scheduleSleepBreath()
        }
    }

    /// The eyes lean, just a little, toward the cursor; back to center when it's gone.
    func look(at screenPoint: CGPoint?) {
        guard expression == .idle else { return }
        // Loose, it looks at the mouse that is on it, whatever the setting for the notch.
        guard follow || !inNotch, inNotch || hovered, canAnimate, !asleep, let w = window, let p = screenPoint else {
            if lookingAtCursor { lookingAtCursor = false; moveEyes(.zero, duration: 0.6) }
            return
        }
        let me = w.convertToScreen(convert(bounds, to: nil))
        let dx = p.x - me.midX, dy = p.y - me.midY
        let reach = pill.height / 18 * 1.6
        let d = max(1, hypot(dx, dy))
        // Quarter-point steps: small moves of the mouse don't restart the animation.
        let step: (CGFloat) -> CGFloat = { ($0 * 4).rounded() / 4 }
        let pull = min(1, d / 80)
        let target = CGPoint(x: step(dx / d * reach * pull), y: step(-dy / d * reach * 0.6 * pull))
        lookingAtCursor = true
        for key in ["act.transform.translation.x", "act.transform.translation.y"] { eyes.removeAnimation(forKey: key) }
        moveEyes(target, duration: 0.28)
    }

    private func moveEyes(_ to: CGPoint, duration: Double) {
        guard to != eyeOffset else { return }
        eyeOffset = to
        let from = eyes.presentation()?.transform ?? eyes.transform, next = CATransform3DMakeTranslation(to.x, to.y, 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        eyes.transform = next
        CATransaction.commit()
        guard canAnimate, visible else { return }
        // Stiffer for a quick look, softer to let go.
        let spring = duration < 0.4 ? NusySpring(stiffness: 240, damping: 20) : .gentle
        eyes.add(spring.animation("transform", from: NSValue(caTransform3D: from), to: NSValue(caTransform3D: next)), forKey: "gaze")
    }

    func setSleepy(_ on: Bool) {
        guard expression == .idle, on != asleep else { return }
        asleep = on
        wakingUntil = !on && canAnimate ? Date().addingTimeInterval(1.25) : .distantPast
        if on { look(at: nil) }
        restingLids = true
        settleLids(animated: canAnimate)
        restingLids = false
        stop()
        start()
        settlePose(.slow)
        // Waking up, a good stretch.
        if !on { play(.stretch(Double(pill.height), amount)) }
    }

    func setExpression(_ next: NusyExpression) {
        guard next != expression else { return }
        stop()
        left.removeAnimation(forKey: "restLids"); right.removeAnimation(forKey: "restLids")
        expression = next
        if next != .idle { asleep = false }
        lookingAtCursor = false
        let lids = [left, right].map { $0.presentation()?.transform ?? $0.transform }
        paint()
        if canAnimate, visible {
            // The lids spring from how they were.
            for (n, eye) in [left, right].enumerated() where !cheerful {
                let a = NusySpring.wobbly.animation("transform", from: NSValue(caTransform3D: lids[n]), to: NSValue(caTransform3D: eye.transform))
                if n == 1 { a.beginTime = eye.convertTime(CACurrentMediaTime(), from: nil) + 0.04; a.fillMode = .backwards }
                eye.add(a, forKey: "restLids")
            }
        }
        settlePose(next == .idle ? .gentle : .wobbly)
        let h = pill.height
        let gaze: CGPoint
        switch next {
        case .thinking: gaze = CGPoint(x: h * 0.08, y: -h * 0.06)
        case .confused: gaze = CGPoint(x: -h * 0.035, y: 0)
        default: gaze = .zero
        }
        moveEyes(gaze, duration: 0.24)
        setAccessibilityElement(true)
        setAccessibilityLabel(L("nusyExpression." + next.rawValue))
        start()
    }

    /// Core Animation owns these few layers; no per-frame timer or audio sampling.
    private func animateExpression() {
        guard canAnimate, visible else { return }
        let h = Double(pill.height), k = amount
        switch expression {
        case .listening:
            play(.perk(h, k))
            let breath = CAKeyframeAnimation(keyPath: "transform.scale")
            breath.values = [1, 1.035, 1]
            breath.keyTimes = [0, 0.5, 1]
            breath.duration = 1.8
            breath.repeatCount = .infinity
            breath.timingFunctions = [.init(name: .easeInEaseOut), .init(name: .easeInEaseOut)]
            eyes.add(breath, forKey: "conversationBreath")
        case .thinking:
            // The eyes go round, looking for it, and the body sways a beat behind.
            let n = 24, orbit = (0...n).map { Double($0) / Double(n) * 2 * .pi }
            loop(eyes, "orbitX", "transform.translation.x", orbit.map { sin($0) * 0.075 * h }, 1.9)
            loop(eyes, "orbitY", "transform.translation.y", orbit.map { -cos($0) * 0.045 * h }, 1.9)
            loop(act, "sway", "transform.rotation.z", orbit.map { sin($0 - 0.6) * 0.045 * k }, 1.9)
            loop(act, "swayY", "transform.scale.y", orbit.map { 1 + sin($0 * 2) * 0.018 * k }, 1.9, additive: false)
        case .confused: play(.shake(h, k))
        case .happy: play(.hop(h, jump, times: 2))
        case .answering: play(.tell(h, k))
        case .idle: break
        }
    }

    private func loop(_ layer: CALayer, _ key: String, _ path: String, _ values: [Double], _ seconds: Double, additive: Bool = true) {
        let a = CAKeyframeAnimation(keyPath: path)
        a.values = values
        a.duration = seconds
        a.repeatCount = .infinity
        a.isAdditive = additive
        layer.add(a, forKey: key)
    }
}

/// "Ensinar meu jeito de falar": you say its name a few times, it writes down how the recognizer
/// heard *your* voice each time, and the listener accepts exactly those forms from then on.
final class NusyTrainer: ObservableObject {
    static let shared = NusyTrainer()
    static let rounds = 5
    /// Taught everyday words only count at the beginning of a phrase.
    static let everyday: Set<String> = ["nao", "no", "use", "uso", "usa", "sim", "e", "o", "a", "um", "uma", "de", "do", "da", "que",
                                        "isso", "esse", "essa", "luzes", "musica", "doze", "12", "nossa", "nos", "oi", "ola", "nunca", "not"]

    enum Step: Equatable { case idle, authorizing, listening, heard(String), missed, failed(String), done }
    @Published private(set) var step: Step = .idle
    @Published private(set) var round = 0
    @Published private(set) var live = ""
    @Published private(set) var learnedNow: [String] = []

    static var learned: [String] {
        get { UserDefaults.standard.stringArray(forKey: "nusyLearned") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "nusyLearned") }
    }

    /// Preserve the whole name, including split spellings; never teach a truncated sentence.
    static func form(_ text: String) -> String? {
        var words = CommandReader.fold(text).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        if let first = words.first, ["ei", "hey"].contains(first) { words.removeFirst() }
        guard (1...2).contains(words.count) else { return nil }
        return words.joined(separator: " ")
    }

    var active: Bool {
        switch step {
        case .authorizing, .listening, .heard, .missed: return true
        default: return false
        }
    }

    private var engine: AVAudioEngine { NusyAudioCapture.shared.engine }
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var quiet: DispatchWorkItem?
    private var giveUp: DispatchWorkItem?
    private var advance: DispatchWorkItem?
    private var forms: [String] = []
    private var sessionID = UUID()
    private var listenID = UUID()
    private var tapped = false
    private var interruptions: [NSObjectProtocol] = []

    private func watchInterruptions() {
        guard interruptions.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            interruptions.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                if self?.active == true { self?.fail(L("teachInterrupted")) }
            })
        }
        interruptions.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            if self?.step == .listening { self?.fail(L("teachInterrupted")) }
        })
    }

    func begin() {
        guard Settings.shared.nusyEnabled, Settings.shared.nusyWake, !active, !VoiceInput.shared.listening, !NusyVoiceLearning.shared.active else { return }
        sessionID = UUID()
        let id = sessionID
        learnedNow = []
        forms = []
        round = 0
        live = ""
        step = .authorizing
        watchInterruptions()
        NusyWake.shared.pause(true)
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard id == self.sessionID else { return }
                guard status == .authorized else { self.fail(L("voiceNoSpeech")); return }
                AVCaptureDevice.requestAccess(for: .audio) { ok in
                    DispatchQueue.main.async {
                        guard id == self.sessionID else { return }
                        if ok { self.next() } else { self.fail(L("voiceNoMic")) }
                    }
                }
            }
        }
    }

    func cancel() {
        sessionID = UUID()
        advance?.cancel(); advance = nil
        stopListening()
        step = .idle
        NusyBrain.shared.endListening()
        forms = []
        NusyWake.shared.pause(false)
    }

    func forget() {
        Self.learned = []
        learnedNow = []
        objectWillChange.send()
    }

    func remove(_ form: String) {
        Self.learned.removeAll { $0 == form }
        learnedNow.removeAll { $0 == form }
        objectWillChange.send()
    }

    func retry() {
        guard step == .missed else { return }
        listen()
    }

    private func fail(_ message: String) {
        sessionID = UUID()
        advance?.cancel(); advance = nil
        stopListening()
        step = .failed(message)
        NusyBrain.shared.express(.confused)
        NusyWake.shared.pause(false)
    }

    private func next() {
        guard round < Self.rounds else { finish(); return }
        round += 1
        listen()
    }

    private func listen() {
        stopListening()
        live = ""
        guard let r = SFSpeechRecognizer(locale: NusyWake.shared.recognitionLocale), r.isAvailable else { fail(L("voiceUnavailable")); return }
        guard r.supportsOnDeviceRecognition else { fail(L("wakeNoDevice")); return }
        recognizer = r
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        req.contextualStrings = NusyWake.recognitionHints
        request = req
        do {
            try NusyAudioCapture.shared.subscribe("text-training", priority: 20) { buffer, _, _ in req.append(buffer) }
            tapped = true
        } catch { fail(L("voiceNoMic")); return }
        step = .listening
        NusyBrain.shared.express(.listening)
        let id = listenID
        task = r.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, id == self.listenID, self.step == .listening else { return }
                if let result {
                    self.live = result.bestTranscription.formattedString
                    self.quiet?.cancel()
                    let text = self.live
                    if result.isFinal { self.take(text); return }
                    let q = DispatchWorkItem { [weak self] in
                        guard let self, id == self.listenID else { return }
                        self.take(text)
                    }
                    self.quiet = q
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: q)
                }
                if error != nil {
                    if self.live.isEmpty { self.fail(L("voiceUnavailable")) } else { self.take(self.live) }
                }
            }
        }
        let g = DispatchWorkItem { [weak self] in
            guard let self, id == self.listenID, self.step == .listening else { return }
            if self.live.isEmpty {
                self.stopListening()
                self.step = .missed
                NusyBrain.shared.express(.confused)
            } else { self.take(self.live) }
        }
        giveUp = g
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: g)
    }

    private func take(_ text: String) {
        guard step == .listening else { return }
        stopListening()
        guard let form = Self.form(text) else { step = .missed; NusyBrain.shared.express(.confused); return }
        if !forms.contains(form) { forms.append(form) }
        step = .heard(text)
        NusyBrain.shared.express(.happy)
        let id = sessionID
        let n = DispatchWorkItem { [weak self] in
            guard let self, id == self.sessionID, case .heard = self.step else { return }
            self.next()
        }
        advance = n
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: n)
    }

    private func finish() {
        // New forms take priority when teaching again; duplicates don't use a slot.
        Self.learned = Array((forms + Self.learned.filter { !forms.contains($0) }).prefix(24))
        learnedNow = forms
        step = .done
        NusyBrain.shared.express(.happy)
        NusyWake.shared.pause(false)
    }

    private func stopListening() {
        listenID = UUID()
        quiet?.cancel(); quiet = nil
        giveUp?.cancel(); giveUp = nil
        NusyAudioCapture.shared.unsubscribe("text-training")
        task?.cancel(); task = nil
        request?.endAudio(); request = nil
        tapped = false
        recognizer = nil
    }
}

/// The teaching flow, inside Settings → Appearance → Nusy.
struct NusyTeachView: View {
    @ObservedObject var trainer = NusyTrainer.shared
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch trainer.step {
            case .idle:
                HStack {
                    Button { trainer.begin() } label: { Label(L("teachStart"), systemImage: "waveform.badge.mic") }
                        .controlSize(.small)
                        .disabled(!settings.nusyEnabled || !settings.nusyWake)
                    if !NusyTrainer.learned.isEmpty {
                        Text(L("teachKnown", NusyTrainer.learned.count)).font(.system(size: 10.5)).foregroundColor(.secondary)
                    }
                }
            case .authorizing:
                HStack {
                    ProgressView().controlSize(.small)
                    Text(L("teachAuthorizing")).font(.system(size: 11))
                    Spacer()
                    Button(L("cancel")) { trainer.cancel() }.controlSize(.small)
                }
            case .failed(let message):
                VStack(alignment: .leading, spacing: 6) {
                    Label(message, systemImage: "exclamationmark.triangle").font(.system(size: 11)).foregroundColor(.orange)
                    HStack {
                        Button(L("teachStart")) { trainer.begin() }.controlSize(.small)
                            .disabled(!settings.nusyEnabled || !settings.nusyWake)
                        Button(L("cancel")) { trainer.cancel() }.controlSize(.small)
                    }
                }
            case .listening, .heard, .missed:
                HStack(spacing: 10) {
                    Image(systemName: trainer.step == .listening ? "waveform" : trainer.step == .missed ? "ear.trianglebadge.exclamationmark" : "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(trainer.step == .missed ? .orange : trainer.step == .listening ? SettingsInk.accent : .green)
                        .symbolEffect(.variableColor.iterative, isActive: trainer.step == .listening)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trainer.step == .missed ? L("teachMissed") : L("teachSay", trainer.round, NusyTrainer.rounds))
                            .font(.system(size: 13, weight: .semibold))
                        Text(trainer.step == .missed || trainer.live.isEmpty ? L("teachHint") : "“\(trainer.live)”")
                            .font(.system(size: 11)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if trainer.step == .missed {
                        Button(L("teachRetry")) { trainer.retry() }.controlSize(.small)
                    }
                    Button(L("cancel")) { trainer.cancel() }.controlSize(.small)
                }
            case .done:
                VStack(alignment: .leading, spacing: 6) {
                    Label(L("teachDone"), systemImage: "checkmark.seal.fill").font(.system(size: 13, weight: .semibold)).foregroundColor(.green)
                    Text(L("teachLearned") + " " + trainer.learnedNow.prefix(8).map { "“\($0)”" }.joined(separator: ", "))
                        .font(.system(size: 11)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button(L("teachAgain")) { trainer.begin() }.controlSize(.small)
                            .disabled(!settings.nusyEnabled || !settings.nusyWake)
                        Button(L("ok")) { trainer.cancel() }.controlSize(.small)
                    }
                }
            }
            if !trainer.active && !NusyTrainer.learned.isEmpty {
                DisclosureGroup(L("teachManage")) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(Set(NusyTrainer.learned)).sorted(), id: \.self) { form in
                            HStack {
                                Text("“\(form)”").font(.system(size: 12))
                                Spacer()
                                Button { trainer.remove(form) } label: { Image(systemName: "trash") }
                                    .buttonStyle(.borderless)
                                    .help(L("teachDelete", form))
                                    .accessibilityLabel(L("teachDelete", form))
                            }
                        }
                        Button(L("teachForget")) { trainer.forget() }.controlSize(.small)
                        Text(L("teachAmbiguous")).font(.system(size: 10.5)).foregroundColor(.secondary)
                    }.padding(.top, 6)
                }
            }
        }
        .padding(.leading, 2)
        .onChange(of: settings.nusyWake) { _, on in if !on && trainer.active { trainer.cancel() } }
        .onChange(of: settings.nusyEnabled) { _, on in if !on && trainer.active { trainer.cancel() } }
        .onDisappear { if trainer.active { trainer.cancel() } }
    }
}

/// Speech grows from the notch; the floating mascot keeps its separate reply bubble.
enum NusySounds {
    static func play(_ cue: NusyCue) {
        let settings = Settings.shared
        NusySound.shared.play(cue, enabled: settings.nusyEnabled && settings.nusySounds, volume: Float(settings.nusySoundVolume)) { index in
            NusyBrain.shared.soundTap(cue, index: index)
        }
    }
}

final class NusyBubble {
    static let shared = NusyBubble()
    private static var preferredAt = Date.distantPast
    private static weak var preferredNow: NSScreen?
    /// For the notch's tick: every display asks several times a second, and it rarely changes.
    static var recentPreferredScreen: NSScreen? {
        if preferredNow == nil || Date().timeIntervalSince(preferredAt) > 0.5 { preferredNow = preferredScreen; preferredAt = Date() }
        return preferredNow
    }
    static var preferredScreen: NSScreen? {
        let screens = NSScreen.screens
        let id = NusyReplyLayout.preferredDisplay(screens.map { .init(id: $0.displayID, hasNotch: $0.hasNotch) },
            main: NSScreen.main?.displayID, showOnAllScreens: Settings.shared.showOnAllScreens)
        return screens.first(where: { $0.displayID == id }) ?? NSScreen.main
    }
    private var panel: NSPanel?
    private var thoughtPanel: NSPanel?
    private var thoughtView: NusyThoughtBubbleView?
    private var face: NusyLayerView?
    private let label = NSTextField(wrappingLabelWithString: "")
    private var hide: DispatchWorkItem?
    private var presentationID = UUID()
    private var active = false
    private var shownAt = Date.distantPast
    private var mouseAtShow = NSPoint.zero
    private let presentationLog = Logger(subsystem: "io.github.notchuser", category: "conversation")
    private var text = ""
    private var sources: [NusySource] = []
    /// What can be done about the answer, as buttons under it.
    private(set) var actions: [NusyAction] = []
    private weak var host: NotchState?
    private weak var hostWindow: NSWindow?
    private var display: CGDirectDisplayID?
    private var docked = false
    var isPresented: Bool { active }
    private(set) var isProcessing = false
    var presentationToken: UUID { presentationID }
    var displayedText: String { text }
    /// A finished answer, as shown (for "Mostrar última resposta"): its words, its sites and its presentation.
    static var concluded: ((String, [NusySource], UUID) -> Void)?
    /// Buttons offered under the presentation now showing.
    static var offered: (([NusyAction], UUID) -> Void)?

    /// How long an answer stays: enough to read it, never long. Resting the mouse on it holds it.
    static func reading(_ text: String) -> TimeInterval { min(9, max(3, 1.6 + Double(text.count) / 30)) }

    /// Where the reply is on screen now.
    private var surface: NSRect? {
        if let p = [thoughtPanel, panel].compactMap({ $0 }).first(where: \.isVisible) { return p.frame }
        guard let host, host.nusyReply != nil, let s = hostWindow?.screen else { return nil }
        let size = host.replyLayout.size
        return NSRect(x: s.frame.midX - size.width / 2, y: s.frame.maxY - size.height, width: size.width, height: size.height)
    }
    private func scheduleHide(_ seconds: TimeInterval) {
        hide?.cancel()
        let h = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Being read: held while the mouse (moved there on purpose) is on it, for half a minute at most.
            let mouse = NSEvent.mouseLocation
            if mouse != self.mouseAtShow, self.surface?.contains(mouse) == true, Date().timeIntervalSince(self.shownAt) < 30 {
                self.scheduleHide(0.8)
            } else { self.dismiss("time") }
        }
        hide = h
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: h)
    }

    /// A click on the reply puts it away, whatever it was doing.
    func closeByClick() {
        guard active else { return }
        NusySimpleWake.shared.forgetCall()
        dismiss("click")
    }

    /// Register the actual notch surface. The docked conversation creates no extra window.
    func updateAnchor(state: NotchState, window: NSWindow, screen: NSScreen) {
        let nextDocked = Settings.shared.nusyInNotch && window.isVisible
        let changed = host !== state || hostWindow !== window || display != screen.displayID || docked != nextDocked
        if host !== state { host?.nusyReply = nil }
        host = state; hostWindow = window; display = screen.displayID
        docked = nextDocked
        if changed && active, !presentInNotch() { presentFloating() }
    }

    private func presentInNotch() -> Bool {
        guard Settings.shared.nusyInNotch, hostWindow?.isVisible == true, let host else {
            self.host?.nusyReply = nil
            return false
        }
        if host.nusySources != sources { host.nusySources = sources }
        if host.nusyActions != actions { host.nusyActions = actions }
        if host.nusyReply != text { host.nusyReply = text }
        panel?.orderOut(nil)
        thoughtPanel?.orderOut(nil)
        return true
    }

    func refreshFloatingAnchor() {
        guard active, !presentInNotch() else { return }
        presentFloating()
    }

    private func presentFloating(expression: NusyExpression? = nil) {
        if let mascot = NusyFloat.shared.bodyFrame,
           let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: mascot.midX, y: mascot.midY)) }) ?? NSScreen.main {
            presentThought(near: mascot, screen: screen, listening: expression == .listening)
            return
        }
        thoughtPanel?.orderOut(nil)
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) ?? NSScreen.main else { return }
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 42), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let box = NusyClickView(frame: p.contentView!.bounds)
            box.onClick = { [weak self] in self?.closeByClick() }
            box.wantsLayer = true
            box.layer?.backgroundColor = NSColor.black.cgColor
            box.layer?.cornerRadius = 17
            box.layer?.borderColor = NSColor(white: 1, alpha: 0.14).cgColor
            box.layer?.borderWidth = 0.8
            let f = NusyLayerView(frame: NSRect(x: 8, y: 7, width: 37, height: 20))
            box.addSubview(f)
            label.font = NusyBubbleLayout.font; label.textColor = .white
            label.lineBreakMode = .byWordWrapping; label.maximumNumberOfLines = 0
            box.addSubview(label)
            p.contentView = box; panel = p; face = f
        }
        guard let p = panel else { return }
        let measured = NusyBubbleLayout.measure(text, availableWidth: screen.visibleFrame.width)
        let anchor = NusyBrain.shared.notchFrame
        let x = max(screen.visibleFrame.minX + 8, min((anchor?.maxX ?? screen.frame.midX) + 8, screen.visibleFrame.maxX - measured.size.width - 8))
        let y = max(screen.visibleFrame.minY + 8, screen.frame.maxY - measured.size.height)
        p.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: measured.size), display: true)
        p.contentView?.frame = NSRect(origin: .zero, size: measured.size)
        label.attributedStringValue = NusyBubbleLayout.attributed(text)
        label.toolTip = text; label.frame = measured.textFrame
        face?.configure(theme: .dark, motion: Settings.shared.nusyMotion == .off ? .off : .soft, follow: false)
        face?.setFrameOrigin(NSPoint(x: 8, y: measured.size.height - 30))
        if !p.isVisible { p.alphaValue = expression == .listening ? 1 : 0 }
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = expression == .listening ? 0 : 0.2; p.animator().alphaValue = 1 }
    }

    private func presentThought(near mascot: CGRect, screen: NSScreen, listening: Bool) {
        if thoughtPanel == nil {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.title = "Nusy"
            p.isOpaque = false; p.backgroundColor = .clear; p.level = .statusBar
            p.hasShadow = false; p.isReleasedWhenClosed = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let view = NusyThoughtBubbleView(frame: .zero)
            view.onClick = { [weak self] in self?.closeByClick() }
            p.contentView = view; thoughtPanel = p; thoughtView = view
        }
        guard let p = thoughtPanel else { return }
        let placement = NusyThoughtLayout.place(text, mascot: mascot, visible: screen.visibleFrame, actions: actions)
        let appearing = !p.isVisible
        p.setFrame(placement.frame, display: true)
        thoughtView?.update(text, placement: placement, sources: sources, actions: actions)
        // A click closes it; long replies can still be scrolled, and their text selected.
        p.ignoresMouseEvents = false
        panel?.orderOut(nil)
        if appearing { p.alphaValue = 0 }
        p.orderFrontRegardless()
        if appearing {
            let still = listening || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Settings.shared.nusyMotion == .off
            NSAnimationContext.runAnimationGroup { $0.duration = still ? 0 : 0.12; p.animator().alphaValue = 1 }
        }
    }

    func show(_ answer: String, linger: TimeInterval? = nil, expression: NusyExpression? = nil, sources: [NusySource] = []) {
        self.sources = sources
        actions = []
        // The sites an answer came from, each one a link.
        let text = sources.isEmpty ? answer : answer + "\n" + L(sources.count == 1 ? "source" : "sources") + " " + sources.map(\.host).joined(separator: " · ")
        if let expression { NusyBrain.shared.express(expression) }
        let wasActive = active
        presentationID = UUID(); active = true; self.text = text
        isProcessing = expression == .thinking
        hide?.cancel()
        let embedded = presentInNotch()
        if !wasActive || expression != nil {
            presentationLog.notice("reply: show embedded=\(embedded, privacy: .public) screen=\(self.display ?? 0, privacy: .public) host=\(self.host != nil, privacy: .public)")
        }
        if !embedded { presentFloating(expression: expression) }
        shownAt = Date(); mouseAtShow = NSEvent.mouseLocation
        if let linger { scheduleHide(linger) }
    }

    /// `remember`: kept to be read again later. Errors and clarifications never are.
    func done(_ text: String, linger: TimeInterval = 1.4, expression: NusyExpression = .happy, sound: Bool = true, sources: [NusySource] = [], remember: Bool = true) {
        show(text, linger: linger, expression: expression, sources: sources)
        if remember && expression != .confused { Self.concluded?(text, sources, presentationID) }
        if sound { NusySounds.play(expression == .confused ? .clarify : .complete) }
        NusySimpleWake.shared.answered()
    }

    /// It's listening on, without the name: shown by a small light, and the answer stays meanwhile.
    func hearing(_ on: Bool, for seconds: TimeInterval = 0) {
        host?.nusyHearing = on && active
        if on, active, actions.isEmpty { scheduleHide(max(seconds + 0.6, 3)) }
    }

    /// Buttons for the answer being shown now; it waits longer for a click. `wait` nil: until closed.
    func offer(_ list: [NusyAction], wait: TimeInterval? = 18) {
        guard active, !isProcessing, !list.isEmpty else { return }
        actions = list
        Self.offered?(list, presentationID)
        if !presentInNotch() { presentFloating() }
        shownAt = Date()
        if let wait { scheduleHide(wait) } else { hide?.cancel() }
    }

    /// An answer as it's being written: the same presentation, only more of it. Nothing is said until it's done.
    func progress(_ partial: String, ticket: UUID) {
        guard active, ticket == presentationID, isProcessing, !partial.isEmpty, partial != text else { return }
        text = partial; sources = []; actions = []
        if !presentInNotch() { presentFloating() }
    }

    func dismiss(_ origin: String = #function) {
        if active { presentationLog.notice("reply: dismiss from \(origin, privacy: .public)") }
        NusyAI.shared.cancel()
        hide?.cancel()
        active = false
        isProcessing = false
        presentationID = UUID()
        host?.nusyReply = nil
        host?.nusyHearing = false
        NusyBrain.shared.endListening()
        let id = presentationID
        for p in [panel, thoughtPanel].compactMap({ $0 }) where p.isVisible {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.18; p.animator().alphaValue = 0 }, completionHandler: {
                if id == self.presentationID { p.orderOut(nil) }
            })
        }
    }
}

/// "Nusy, open Spotify": listens for its name all the time (on the Mac only, never sent anywhere),
/// then takes what follows as a command. Off unless turned on: the microphone stays in use.
final class NusyWake {
    static let shared = NusyWake()
    /// Called when the name is heard (the AI stops whatever it was doing).
    var onWake: (() -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var paused = false
    private var suspensions: Set<Notification.Name> = []
    private var suspended: Bool { !suspensions.isEmpty }
    private var command = ""
    private let log = Logger(subsystem: "io.github.notchuser", category: "voice")
    // The hearing itself is NusySimpleWake's. What stays here: the name and how it's written, starting and
    // stopping with the settings, sleep and the command bar's microphone, and doing what was asked.

    /// "Nusy" is said "nuzi": the recognizer writes it many ways ("Nuzi", "Nusi", "Nu zi", "Noosy"…).
    /// Returns where the command starts (after the name), or nil if the name isn't there.
    static func afterName(_ text: String) -> String? { nameMatch(text)?.rest }

    /// Called again in the middle of what's being written: what follows the last call. `alone`: while it's
    /// answering, a clear name is enough, without the "Ei" (said anywhere else it would be just a word).
    static func recall(_ text: String, alone: Bool) -> String? {
        let ranges = tokenizer.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
        let words = ranges.map { CommandReader.fold(String(text[$0])) }
        let learned = Set(NusyTrainer.learned.compactMap(NusyTrainer.form))
        func size(at i: Int, greeted: Bool) -> Int {
            if i + 1 < words.count, words[i] == "nu", ["zi", "si"].contains(words[i + 1]) { return 2 }
            if singleNames.contains(words[i]) || learned.contains(words[i]) || ["muse", "muzi", "musi", "uzi", "luzi", "iuzi"].contains(words[i]) { return 1 }
            return (greeted || i == 0) && afterEi.contains(words[i]) ? 1 : 0
        }
        for i in words.indices.reversed() {
            let greeted = i > 0 && greetings.contains(words[i - 1])
            guard greeted || alone else { continue }
            let n = size(at: i, greeted: greeted)
            guard n > 0 else { continue }
            let skip = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
            return String(text[ranges[i + n - 1].upperBound...].drop { $0.unicodeScalars.allSatisfy(skip.contains) }).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static let singleNames = ["nusy", "nuzi", "nusi", "nuzy", "nuzzi", "noosy", "noozy", "nozi", "nuse", "nuze"]
    private static let defaultNames = singleNames + ["nu zi", "nu si"]
    /// Every hint must be accepted by the matcher. Common words require explicit teaching.
    static var recognitionHints: [String] {
        var seen = Set<String>()
        return Array((defaultNames + NusyTrainer.learned.compactMap(NusyTrainer.form))
            .filter { seen.insert($0).inserted }.prefix(98)).map { "Ei, " + $0 } + ["Nusy", "Nuzi"]
    }

    private static let tokenizer = try! NSRegularExpression(pattern: "[\\p{L}\\p{M}\\p{N}]+")
    /// Consume consecutive calls at the start of the addressed phrase, never names in its query.
    /// "Ei" as the recognizer writes it.
    static let greetings: Set<String> = ["ei", "hey", "hei", "ey", "hi", "hay", "ay"]
    private static let afterEi: Set<String> = ["siri", "duzzi", "duzi", "dusi", "duzy", "duse", "nuce", "nutsi"]

    private static func nameMatch(_ text: String) -> (rest: String, calls: Int, endUTF16: Int)? {
        let matches = tokenizer.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
        let ranges = matches
        let words = ranges.map { CommandReader.fold(String(text[$0])) }
        let forms = Set(defaultNames + NusyTrainer.learned.compactMap(NusyTrainer.form))
            .map { $0.split(separator: " ").map(String.init) }.sorted { $0.count > $1.count }
        // The name as one word, in the many ways it's said and written (accents already gone):
        // nusy, nuzi, muse, muzi, uzi, luzi, iuse… but not everyday words.
        let pattern = try! NSRegularExpression(pattern: "^[nlmy]?[iy]?[uoeiw]{1,3}[szxc]{1,2}h?[iyeua]{1,2}s?$")
        let everydayWords: Set<String> = ["nosso", "nossa", "nossos", "nossas", "nisso", "nesse", "nessa", "isso", "esse", "essa", "esses",
            "essas", "osso", "ossos", "uso", "usa", "usar", "usei", "usou", "use", "ousei", "lixo", "luxo", "luzes", "mesa", "mesmo", "missa",
            "mexe", "mexi", "musica", "mosca", "assim", "acesse", "oxe", "oxi", "ouca", "wise", "lousa", "luza", "lusa", "isca", "nesses"]
        let strongNames: Set<String> = ["muse", "muze", "muzi", "musi", "muzy", "uzi", "uzzi", "luzi", "lusi", "iuse", "iuzi", "yuzi", "yuse"]
        func strong(_ w: String) -> Bool {
            strongNames.contains(w) || (pattern.firstMatch(in: w, range: NSRange(w.startIndex..., in: w)) != nil && !everydayWords.contains(w))
        }
        func parts(at index: Int) -> [String]? {
            if let form = forms.first(where: { !($0.isEmpty) && index + $0.count <= words.count && Array(words[index..<(index + $0.count)]) == $0 }) {
                return form
            }
            guard index < words.count else { return nil }
            // What the recognizer makes of the made-up name; too close to real words to count on their own.
            if index > 0, greetings.contains(words[index - 1]), afterEi.contains(words[index]) { return [words[index]] }
            return strong(words[index]) ? [words[index]] : nil
        }
        // The short everyday greetings only before a clear name.
        let weakGreetings: Set<String> = ["e", "eh", "oi", "ai", "ae", "eu", "a"]
        func greeting(at i: Int) -> Bool {
            guard i < words.count else { return false }
            if greetings.contains(words[i]) { return true }
            return weakGreetings.contains(words[i]) && i + 1 < words.count && strong(words[i + 1])
        }
        // The recognizer swallowed the "Ei": a clear name opening the sentence is a call too.
        if let firstWord = words.first, strong(firstWord), !(words.count > 1 && greetings.contains(firstWord)) {
            var end = 1, calls = 1
            while end + 1 < words.count, greeting(at: end), let name = parts(at: end + 1) { end += 1 + name.count; calls += 1 }
            let tail = text[ranges[end - 1].upperBound...]
            let delimiters = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
            let rest = String(tail.drop(while: { $0.unicodeScalars.allSatisfy { delimiters.contains($0) } })).trimmingCharacters(in: .whitespacesAndNewlines)
            return (rest, calls, NSRange(text.startIndex..<ranges[end - 1].upperBound, in: text).length)
        }
        for start in words.indices {
            guard greeting(at: start), let first = parts(at: start + 1) else { continue }
            let ambiguous = first.contains { NusyTrainer.everyday.contains($0) }
            if start > 0 && ambiguous { continue }
            var end = start, calls = 0, negated = false
            while end < words.count, greeting(at: end), let name = parts(at: end + 1) {
                negated = negated || name.contains { ["nao", "no", "nunca", "not"].contains($0) }
                end += 1 + name.count
                calls += 1
            }
            let tail = text[ranges[end - 1].upperBound...]
            let delimiters = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
            let rest = String(tail.drop(while: { $0.unicodeScalars.allSatisfy { delimiters.contains($0) } }))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if negated && !rest.isEmpty { continue }
            if ambiguous && !rest.isEmpty && CommandReader.understand(rest.trimmingCharacters(in: delimiters)) == nil { continue }
            return (rest, calls, NSRange(text.startIndex..<ranges[end - 1].upperBound, in: text).length)
        }
        return nil
    }

    /// The command bar's microphone takes over while it listens.
    func pause(_ on: Bool) {
        paused = on
        // The command bar's microphone (or teaching) takes over: the listener steps aside.
        if on { NusySimpleWake.shared.stop(); stop(keepBubble: true) } else { update() }
    }

    var recognitionLocale: Locale { locale }
    private var locale: Locale {
        switch Settings.shared.resolved {
        case "pt": return Locale(identifier: "pt-BR")
        case "es": return Locale(identifier: "es-ES")
        default: return Locale(identifier: "en-US")
        }
    }

    func update() {
        let want = Settings.shared.nusyWake && Settings.shared.nusyEnabled && !paused && !suspended && NusyPower.shared.allowsListening
            && !NusyTrainer.shared.active && !VoiceInput.shared.listening && !NusyVoiceLearning.shared.active
        if observers.isEmpty {
            let ws = NSWorkspace.shared.notificationCenter
            // Asleep or locked: nothing to listen for.
            for (off, on) in [(NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
                              (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification),
                              (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)] {
                observers.append(ws.addObserver(forName: off, object: nil, queue: .main) { [weak self] _ in self?.suspensions.insert(off); self?.stop(); self?.update() })
                observers.append(ws.addObserver(forName: on, object: nil, queue: .main) { [weak self] _ in self?.suspensions.remove(off); self?.update() })
            }
        }
        if want { NusySimpleWake.shared.start() } else { NusySimpleWake.shared.stop() }
        if !want { NusyHearing.shared.state = Settings.shared.nusyWake && Settings.shared.nusyEnabled ? .paused : .off }
    }

    /// "Reiniciar escuta".
    func retryListening() { NusySimpleWake.shared.restartListening() }

    /// What was said after the name: the same commands, answers and AI as the command bar.
    func perform(_ said: String) {
        command = said
        onWake?()
        act()
    }

    private func act() {
        // The apps and Shortcuts it can open, as the command bar knows them.
        let began = Date()
        CommandReader.refreshIfStale()
        defer { log.notice("wake: answered in \(Int(Date().timeIntervalSince(began) * 1000), privacy: .public) ms") }
        let said = command.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        log.notice("wake: command \(said.isEmpty ? "(none)" : "said", privacy: .public)")
        let direct = CommandReader.understand(said)
        // Read again from memory: nothing cancelled, nothing said, no sound.
        if let c = direct, c.presentsItself { _ = c.run(); return }
        if let c = direct ?? NusyAI.shared.fallbackCommand(for: said) {
            if direct != nil { NusyAI.shared.cancel(); NusyAI.shared.rememberDirect(said) }
            NusyBrain.shared.express(.thinking)
            let toast = c.run()
            // A question gets its answer in the bubble ("18:42"); anything else, "OK, on it".
            if let toast, c.answers {
                let answer = toast.detail.map { toast.title + "\n" + $0 } ?? toast.title
                if c.completionIsDeferred && toast.ok {
                    NusyBubble.shared.show(answer, expression: .thinking)
                } else {
                    NusyBubble.shared.done(answer, linger: NusyBubble.reading(answer), expression: toast.ok ? .answering : .confused)
                }
            } else {
                NusyBubble.shared.done(L("wakeOK"), expression: toast?.ok == false ? .confused : .happy, remember: false)
                if let toast { CommandBar.shared.onResult?(toast) }
            }
        } else if said.isEmpty {
            NusyBubble.shared.dismiss()
        } else {
            NusySounds.play(.clarify)
            NusyBubble.shared.show(L("wakeUnknown"), linger: 5, expression: .confused)
        }
    }

    private func stop(keepBubble: Bool = false) {
        NusyHearing.shared.receivesAudio = false
        NusyHearing.shared.level = 0
        if !keepBubble || !NusyBubble.shared.isProcessing { NusyBrain.shared.endListening() }
        if !keepBubble { NusyBubble.shared.dismiss() }
    }
}

/// Nusy on its own: a small pill that floats above everything, wherever you put it.
final class NusyFloat {
    static let shared = NusyFloat()
    private var panel: NSPanel?
    private var view: NusyLayerView?
    private var watch: AnyCancellable?
    private var positionWatch: [NSObjectProtocol] = []
    var bodyFrame: CGRect? {
        guard Settings.shared.nusyEnabled, Settings.shared.nusyPlace == .floating, let panel, panel.isVisible else { return nil }
        return panel.frame.insetBy(dx: 12, dy: 12)
    }
    /// The pill is 60×30; the window leaves room around it for the drop to stretch.
    private static let size = NSSize(width: 84, height: 54)

    func start() {
        // Any setting change: show, hide or restyle it on the next turn of the run loop.
        watch = Settings.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.update() }
        }
        update()
    }

    func update() {
        let st = Settings.shared
        guard st.nusyEnabled && st.nusyPlace == .floating else {
            panel?.orderOut(nil)
            return
        }
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.canHide = false
            let v = NusyLayerView(frame: NSRect(origin: .zero, size: Self.size))
            v.draggable = true
            v.pad = 12
            p.hasShadow = false  // the stretch room is transparent: no square shadow around it
            v.toolTip = L("nusyFloatHelp")
            p.contentView = v
            // Where it was left; the first time, under the menu bar on the right.
            if !p.setFrameUsingName("NusyFloat"), let s = NSScreen.screens.first(where: { $0.hasNotch }) ?? NSScreen.main {
                p.setFrameOrigin(NSPoint(x: s.visibleFrame.maxX - Self.size.width - 24, y: s.visibleFrame.maxY - Self.size.height - 24))
            }
            p.setFrameAutosaveName("NusyFloat")
            panel = p
            view = v
            for name in [NSWindow.didMoveNotification, NSWindow.didChangeScreenNotification] {
                positionWatch.append(NotificationCenter.default.addObserver(forName: name, object: p, queue: .main) { _ in
                    NusyBubble.shared.refreshFloatingAnchor()
                })
            }
        }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        view?.configure(theme: st.nusyTheme, motion: reduce ? .off : st.nusyMotion, follow: false)
        view?.onClick = st.nusyClick ? { CommandBar.shared.show(from: NusyFloat.shared.bodyFrame) } : nil
        // Kept on a visible screen if the displays changed.
        if let p = panel, !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(p.frame) }),
           let s = NSScreen.screens.first(where: { $0.hasNotch }) ?? NSScreen.main {
            p.setFrameOrigin(NSPoint(x: s.visibleFrame.maxX - Self.size.width - 24, y: s.visibleFrame.maxY - Self.size.height - 24))
        }
        panel?.orderFrontRegardless()
        NusyBubble.shared.refreshFloatingAnchor()
    }
}

/// A short, explicit diagnosis uses the existing audio stream; never stores speech.
struct NusyHearingView: View {
    @ObservedObject var hearing = NusyHearing.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("hearState_" + hearing.state.rawValue), systemImage: hearing.receivesAudio ? "mic.fill" : "mic.slash")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Button(L("hearRestart")) { NusyWake.shared.retryListening() }.controlSize(.small)
            }
            if let problem = hearing.problem {
                Text(problem).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Button(hearing.isTesting ? L("hearStopTest") : L("hearTest")) {
                if hearing.isTesting { hearing.endTest() } else { hearing.beginTest() }
            }.controlSize(.small)
            // The acoustic calibration fed the old listener only; the one hearing now doesn't use it. What was
            // recorded for it can still be erased.
            OldCalibrationData()
            if hearing.isTesting {
                ProgressView(value: Double(hearing.level), total: 1)
                    .accessibilityLabel(L("hearLevel"))
                if !hearing.receivesAudio {
                    Text(L("hearNoAudio")).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                }
                Text(hearing.transcript.isEmpty ? L("hearTestHint") : L("hearUnderstood") + " “" + hearing.transcript + "”")
                    .font(.system(size: 12)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
        .onDisappear { hearing.diagnosticsVisible = false; hearing.endTest() }
    }
}

/// Recordings from the acoustic calibration, which the current listener doesn't use: only a way to erase them.
private struct OldCalibrationData: View {
    @ObservedObject private var learning = NusyVoiceLearning.shared
    var body: some View {
        if learning.hasStoredData {
            HStack {
                Text(SettingsCopy.text("Há gravações da calibração antiga neste Mac. A escuta atual não usa.", "There are recordings from the old calibration on this Mac. Listening no longer uses them.", "Hay grabaciones de la calibración antigua en este Mac. La escucha actual no las usa."))
                    .font(.system(size: 11.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(SettingsCopy.text("Apagar", "Delete", "Borrar"), role: .destructive) { learning.reset() }.controlSize(.small)
            }
        }
    }
}

/// The state at a glance: a spinner (or progress ring) while running, a hand while waiting.
struct ActivityBadge: View {
    var item: Activity
    var size: CGFloat
    var body: some View {
        let c = item.color
        ZStack {
            Circle().fill(c.opacity(0.16))
            switch item.state {
            case .running:
                // Its own progress, or how far along its plan is (a sliver at the start, so it reads as a ring).
                if let p = item.progress ?? item.planFraction.map({ max($0, 0.04) }) {
                    Circle().stroke(c.opacity(0.25), lineWidth: 2.2).padding(1.2)
                    Circle().trim(from: 0, to: p)
                        .stroke(c, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(1.2)
                        .animation(.easeOut(duration: 0.4), value: p)
                } else {
                    Spinner(color: c)
                }
                if let img = item.agent?.iconImage {
                    Image(nsImage: img).resizable().frame(width: size * 0.56, height: size * 0.56)
                } else {
                    Image(systemName: item.icon ?? "terminal.fill")
                        .font(.system(size: size * 0.36, weight: .bold)).foregroundColor(c)
                }
            case .waiting:
                Image(systemName: "hand.raised.fill").font(.system(size: size * 0.42, weight: .bold)).foregroundColor(c)
            case .done where item.isUpdate:
                Image(systemName: item.icon ?? "arrow.down").font(.system(size: size * 0.5, weight: .bold)).foregroundColor(c)
            case .done:
                Image(systemName: "checkmark").font(.system(size: size * 0.42, weight: .heavy)).foregroundColor(c)
            case .failed:
                Image(systemName: "xmark").font(.system(size: size * 0.4, weight: .heavy)).foregroundColor(c)
            }
        }
        .frame(width: size, height: size)
        .animation(NotchMoves.change, value: item.state)
    }
}

/// Ticks every second for the first minute, then once a minute: a long build doesn't need
/// the notch redrawn every second to show "12m".
struct MinuteSchedule: TimelineSchedule {
    var start: Date
    func entries(from date: Date, mode: TimelineScheduleMode) -> UnfoldFirstSequence<Date> {
        sequence(first: date) { d in
            let e = d.timeIntervalSince(start)
            return e < 59 ? d.addingTimeInterval(1) : start.addingTimeInterval((floor(e / 60) + 1) * 60)
        }
    }
}

struct ActivityClock: View {
    var item: Activity
    var body: some View {
        if item.state == .running {
            TimelineView(MinuteSchedule(start: item.started ?? Date())) { ctx in Text(Self.short(item.elapsed(at: ctx.date))) }
        } else {
            Text(Self.short(item.elapsed(at: Date())))
        }
    }
    static func short(_ t: TimeInterval) -> String {
        let s = Int(t)
        return s < 60 ? "\(s)s" : s < 3600 ? "\(s / 60)m" : String(format: "%dh%02d", s / 3600, s % 3600 / 60)
    }
}

/// Content swapping in and out of the open notch: a soft blur and a breath of scale, so the
/// question and the player hand over to each other instead of cutting.
struct SoftSwap: ViewModifier {
    var amount: CGFloat
    func body(content: Content) -> some View {
        // No blur: a blurred page is redrawn on every frame of the swap, over the glass and the waves,
        // and that is what made switching tabs stutter. Fade, a hair of scale and a small drift read as soft.
        content
            .opacity(1 - amount)
            .scaleEffect(1 - amount * 0.04, anchor: .top)
            .offset(y: amount * -6)
    }
}

struct QuestionView: View {
    var item: Activity
    var activities: Activities
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: NotchState
    @StateObject private var picked = Box<Set<String>>([])
    @StateObject private var sent = Box(false)
    @StateObject private var armed = Box(false)  // see ActivityRow

    var body: some View {
        let options = Array((item.options ?? []).prefix(4))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: item.icon ?? "sparkle").font(.system(size: 11, weight: .bold)).foregroundColor(.orange)
                Text(item.title).font(.system(size: 11.5, weight: .semibold)).foregroundColor(.white.opacity(0.55)).lineLimit(1)
                if let h = item.header, !h.isEmpty {
                    Text(h).font(.system(size: 10, weight: .semibold)).foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                        .fixedSize()
                }
                Spacer(minLength: 6)
                if let step = item.step {
                    Text(step).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundColor(.white.opacity(0.56))
                }
            }
            .frame(height: 18)
            Text(item.question ?? "")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.bottom, 12)
            VStack(spacing: 6) {
                ForEach(Array(options.enumerated()), id: \.element) { i, option in
                    OptionCard(option: option, picked: picked.value.contains(option.label), multi: item.multi == true,
                               sent: sent.value) { pick(option) }
                        // A short cascade, like the rest of the notch opening.
                        .transition(.opacity.combined(with: .offset(y: 6)).animation(NotchMoves.change.delay(0.04 * Double(i))))
                }
            }
            HStack {
                Button(L("inTerminal")) { activities.answer(item, "ask") }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.56))
                Spacer()
                if item.multi == true {
                    Button(L("send")) { send(Array(picked.value)) }
                        .buttonStyle(ActivityButtonStyle(primary: true))
                        .disabled(picked.value.isEmpty || sent.value)
                        .opacity(picked.value.isEmpty ? 0.4 : 1)
                }
            }
            .frame(height: 22)
            .padding(.top, 10)
            if ui.showMedia { miniPlayer.padding(.top, 10) }
        }
        .task(id: item.question) {
            armed.value = false
            try? await Task.sleep(nanoseconds: 600_000_000)
            armed.value = true
        }
    }

    /// The song keeps playing while you answer, so it stays in view, small.
    private var miniPlayer: some View {
        HStack(spacing: 10) {
            Artwork(image: np.artwork, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(np.title).font(.system(size: 11.5, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                Text(np.artist).font(.system(size: 10.5)).foregroundColor(.white.opacity(0.5))
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            if Settings.shared.style == .glass { MiniWave(playing: np.isPlaying, color: np.accent) }
            else { Waveform(playing: np.isPlaying, color: np.accent) }
            ControlButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 13, box: 28) { np.playPause() }
                .disabled(!np.canControl)
        }
        .padding(.horizontal, 8)
        .frame(height: NotchState.miniPlayerHeight - 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private func pick(_ option: Activity.Option) {
        guard !sent.value, armed.value else { return }
        if item.multi == true {
            withAnimation(NotchMoves.change) {
                if picked.value.contains(option.label) { picked.value.remove(option.label) } else { picked.value.insert(option.label) }
            }
        } else {
            withAnimation(NotchMoves.change) { picked.value = [option.label] }
            send([option.label])
        }
    }

    /// The choice lights up for a moment before the notch goes back to what it was showing.
    private func send(_ labels: [String]) {
        guard !labels.isEmpty, !sent.value else { return }
        sent.value = true
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        // Keep the order the agent listed them in.
        let ordered = (item.options ?? []).map(\.label).filter(labels.contains)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { activities.choose(item, ordered) }
    }
}

struct OptionCard: View {
    var option: Activity.Option
    var picked: Bool
    var multi: Bool
    var sent: Bool
    var action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if multi {
                    Image(systemName: picked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 14)).foregroundColor(.white.opacity(picked ? 0.95 : 0.4))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.label).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                    if let d = option.description, !d.isEmpty {
                        Text(d).font(.system(size: 10.5)).foregroundColor(.white.opacity(0.5))
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 6)
                if picked && !multi {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundColor(.green)
                        .transition(.scale.combined(with: .opacity))
                } else if hover.value && !sent {
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold)).foregroundColor(.white.opacity(0.5))
                        .transition(.opacity.combined(with: .offset(x: -4)))
                }
            }
            .padding(.horizontal, 12)
            .frame(height: NotchState.optionHeight)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(picked ? 0.18 : hover.value ? 0.11 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(picked ? 0.35 : 0.08), lineWidth: picked ? 1 : 0.6))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .scaleEffect(picked && sent ? 1.015 : 1)
            // Once sent, the others step back.
            .opacity(sent && !picked ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover.value = h } }
        .animation(NotchMoves.change, value: picked)
        .animation(.easeOut(duration: 0.2), value: sent)
    }
}

/// The words beside the small player: the line being sung bright, its neighbours faded,
/// everything gliding up as the song goes on.
struct LyricsColumn: View {
    @ObservedObject var lyrics: Lyrics
    var accent: Color

    var body: some View {
        Group {
            switch lyrics.status {
            case .ready, .plain:
                let i = lyrics.index ?? -1
                let plain = lyrics.status == .plain
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(max(0, i - 1)...max(0, min(lyrics.lines.count - 1, i + 2)), id: \.self) { n in
                        let text = lyrics.lines[n].text
                        // Without times the "current" line is only roughly right, so it isn't spotlit.
                        let now = n == i && !plain
                        Text(text.isEmpty ? "♪" : text)
                            .font(.system(size: now ? 14.5 : 13, weight: now ? .bold : .semibold))
                            .foregroundColor(.white.opacity(now ? 1 : plain ? (n < i ? 0.4 : 0.7) : n < i ? 0.3 : 0.45))
                            .lineLimit(now ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: true)
                            .shadow(color: now ? accent.opacity(0.6) : .clear, radius: 8)
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 14)),
                                                    removal: .opacity.combined(with: .offset(y: -14))))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .animation(.spring(response: plain ? 0.9 : 0.5, dampingFraction: 0.9), value: i)
                .overlay(alignment: .bottomTrailing) {
                    if plain {
                        Text(L("lyricsPlain")).font(.system(size: 9.5, weight: .medium)).foregroundColor(.white.opacity(0.56))
                    }
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                             .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            case .loading, .idle:
                Label(L("lyricsLoading"), systemImage: "quote.bubble")
                    .font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .missing:
                Label(L("lyricsMissing"), systemImage: "quote.bubble")
                    .font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.58))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// A speaker in the player's corner; under the mouse it opens into a slider for the Mac's volume.
struct VolumeControl: View {
    @ObservedObject var open: Box<Bool>
    /// Studio and Cinematic have less room beside the controls than the classic player.
    var sliderWidth: CGFloat = 74
    @StateObject private var level = Box<Float?>(nil)
    @StateObject private var available = Box(true)

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: SystemVolume.icon(level.value ?? 0.5))
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(open.value ? 0.95 : 0.6))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 22, height: 30)
            if open.value, let v = level.value {
                ProgressBar(fraction: Double(v), live: true) { f in
                    if let set = SystemVolume.set(Float(f)) { level.value = set }
                }
                .frame(width: sliderWidth)
                .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: .leading)))
            }
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .opacity(available.value ? 1 : 0)
        .allowsHitTesting(available.value)
        .help(L("volume"))
        .onAppear { refresh() }
        .onDisappear { open.value = false }
        .onHover { h in
            if h { refresh() }
            withAnimation(NotchMoves.change) { open.value = h && level.value != nil }
        }
    }

    /// Read when shown or hovered (no polling); outputs without a volume (HDMI) hide it.
    private func refresh() {
        level.value = SystemVolume.get()
        available.value = level.value != nil
    }
}

/// Dots under the open notch, one per page; pointing at one is enough to switch.
/// The open notch's own tones: near black and candlelight, never a cold gray.
enum NotchInk {
    static let ember = Color(red: 0.082, green: 0.070, blue: 0.064)
    static let candle = Color(red: 1, green: 0.85, blue: 0.70)
    /// The open pane's tint with no cover to borrow from: a warm gray, clean where the candle went brown.
    static let graphite = Color(red: 0.82, green: 0.80, blue: 0.77)
    static let text = Color(red: 1, green: 0.985, blue: 0.965)

    /// A color that still reads on the black notch: a very dark one is lifted toward white, others stay.
    static func legible(_ c: Color) -> Color {
        guard let n = NSColor(c).usingColorSpace(.sRGB) else { return c }
        func lin(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(n.redComponent) + 0.7152 * lin(n.greenComponent) + 0.0722 * lin(n.blueComponent)
        guard l < 0.2 else { return c }
        return Color(nsColor: n.blended(withFraction: 0.25 + (0.2 - l) * 2.5, of: .white) ?? n)
    }
}

// MARK: - Agents badge
/// The agents tab's number: how many requests wait for you, in amber beside a hand, when any do (all of
/// them, also those below the rows in view); otherwise how many activities there are, plain.
enum AgentsBadge {
    static func pending(_ items: [Activity]) -> Int { items.filter { $0.state == .waiting }.count }

    static func shown(total: Int, pending: Int) -> (count: Int, urgent: Bool) {
        pending > 0 ? (pending, true) : (total, false)
    }

    /// "Agents, 5 activities, 1 waiting for you".
    static func spoken(title: String, total: Int, pending: Int) -> String {
        var parts = [title]
        if total > 0 { parts.append(L(total == 1 ? "agentsTotalOne" : "agentsTotalMany", total)) }
        if pending > 0 { parts.append(L(pending == 1 ? "agentsPendingOne" : "agentsPendingMany", pending)) }
        return parts.joined(separator: ", ")
    }
}
// END Agents badge

/// Three small lights, breathing one after the other.
struct HearingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { n in
                    Circle().fill(NotchInk.candle.opacity(0.35 + 0.6 * max(0, sin(t * 4 - Double(n) * 0.8)))).frame(width: 3.5, height: 3.5)
                }
            }
        }
    }
}

/// Small and quiet until the mouse is on it.
/// Under a corner button: a drop of live glass in the Glass style, a soft circle otherwise.
struct CornerDrop: ViewModifier {
    var lit: Bool
    func body(content: Content) -> some View {
        if lit, Settings.shared.style == .glass, #available(macOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Circle())
        } else {
            content.background(Circle().fill(Color.white.opacity(lit ? 0.13 : 0)))
        }
    }
}

struct CornerButton: View {
    var symbol: String
    var help: String
    var tint: Color?
    var action: () -> Void
    @StateObject private var hover = Box(false)
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: tint == nil ? 11 : 14, weight: .semibold))
                .foregroundColor(tint?.opacity(hover.value ? 1 : 0.9) ?? .white.opacity(hover.value ? 0.95 : 0.62))
                .frame(width: 24, height: 24)
                .modifier(CornerDrop(lit: hover.value))
                .frame(width: 28, height: 30).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(hover: false))
        .onHover { hover.value = $0 }
        .animation(.easeOut(duration: 0.15), value: hover.value)
        .help(help).accessibilityLabel(help)
    }
}

/// What each page is, by name: one bar, the current one filled, with how much is in it.
/// The small "+N" and Back capsules over the activity rows: small to look at, easy to hit.
struct ActivityChip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundColor(.white.opacity(0.85))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(Color.white.opacity(0.14)))
            .padding(.vertical, 6).padding(.horizontal, 3)
            .contentShape(Rectangle())
    }
}

/// A row of the activity list, or the empty place of one (the short last page of "+N").
struct ActivitySlot: Identifiable {
    let id: String
    let item: Activity?
}

/// Resting on a tab for a moment peeks at its page; leaving the tab, or the tabs going away with the
/// closing notch, calls that off.
final class TabRest: ObservableObject {
    private(set) var pending: DispatchWorkItem?
    static let delay: TimeInterval = 0.35
    func enter(after delay: TimeInterval = TabRest.delay, _ peek: @escaping () -> Void) {
        cancel()
        let w = DispatchWorkItem(block: peek)
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }
    func cancel() {
        pending?.cancel()
        pending = nil
    }
}

struct NotchTabs: View {
    @StateObject private var rest = TabRest()
    @StateObject private var over = Box<NotchState.Page?>(nil)
    @Namespace private var pill
    var pages: [NotchState.Page]
    var current: NotchState.Page
    /// Music wears the song's color; the main page showing only Foco, Foco's.
    var musicTint: Color
    var focusTint: Color
    var mainIsFocus: Bool
    var shelf: Int
    var activities: Int
    /// Requests waiting for an answer (amber is theirs alone on this bar).
    var pending: Int
    /// Resting on a tab: shows the page without making it the one the notch opens on.
    var peek: (NotchState.Page) -> Void
    /// A click, ⌃n or VoiceOver: the page chosen, also next time.
    var select: (NotchState.Page) -> Void

    private func symbol(_ p: NotchState.Page) -> String {
        switch p {
        case .main: return mainIsFocus ? "timer" : "music.note"
        case .shelf: return "tray.full.fill"
        case .activities: return "bolt.fill"
        case .launcher: return "square.grid.2x2.fill"
        }
    }
    /// Live glass for the chosen tab: the Glass style on a system that has it.
    private var liveGlass: Bool {
        if #available(macOS 26.0, *) { return Settings.shared.style == .glass }
        return false
    }
    private func title(_ p: NotchState.Page) -> String { p == .main && mainIsFocus ? L("page.focus") : L("page." + p.rawValue) }

    /// The chosen tab's color. Files, Agents and Shortcuts: the color picked in Appearance, else the warm
    /// candle; never the song's, so changing tracks doesn't repaint them.
    private func tint(_ p: NotchState.Page) -> Color {
        switch p {
        case .main: return NotchInk.legible(mainIsFocus ? focusTint : musicTint)
        default: return Settings.shared.fixedAccent.map(NotchInk.legible) ?? NotchInk.candle
        }
    }

    private func spoken(_ p: NotchState.Page) -> String {
        switch p {
        case .activities: return AgentsBadge.spoken(title: title(p), total: activities, pending: pending)
        case .shelf where shelf > 0: return title(p) + ", \(shelf)"
        default: return title(p)
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(pages, id: \.self) { p in
                let on = p == current
                let badge = p == .activities ? AgentsBadge.shown(total: activities, pending: pending) : (count: p == .shelf ? shelf : 0, urgent: false)
                let count = badge.count
                HStack(spacing: 5) {
                    Image(systemName: symbol(p)).font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(on ? tint(p) : .white.opacity(over.value == p ? 0.75 : 0.5))
                    Text(title(p)).font(.system(size: 11.5, weight: on ? .semibold : .medium))
                        .foregroundColor(.white.opacity(on ? 0.95 : over.value == p ? 0.8 : 0.55))
                        .lineLimit(1).minimumScaleFactor(0.85)
                    if count > 0 {
                        // Requests waiting are worth noticing from any page: amber, and a hand for when color isn't seen.
                        // Room for two digits either way, so going from 9 to 10 moves nothing.
                        let urgent = badge.urgent
                        HStack(spacing: 2) {
                            if urgent { Image(systemName: "hand.raised.fill").font(.system(size: 8, weight: .bold)) }
                            Text("\(count)").font(.system(size: 9.5, weight: .bold).monospacedDigit())
                        }
                        .foregroundColor(urgent ? .black : .white.opacity(on ? 0.9 : 0.6))
                        .padding(.horizontal, urgent ? 5 : 4).frame(minWidth: urgent ? 33 : 19, minHeight: urgent ? 15 : 14)
                        .background(Capsule().fill(urgent ? Color.orange : Color.white.opacity(on ? 0.12 : 0.08)))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                // One pill that slides to the chosen tab, instead of one fading out while another fades in.
                .background {
                    if on && !liveGlass {
                        Capsule(style: .continuous).fill(Color.white.opacity(0.15)).matchedGeometryEffect(id: "pill", in: pill)
                    } else if !on {
                        Capsule(style: .continuous).fill(Color.white.opacity(over.value == p ? 0.06 : 0))
                    }
                }
                .modifier(TabLens(on: on && liveGlass, ns: pill))
                .contentShape(Rectangle())
                // A click chooses at once; resting on one for a moment only peeks, passing over it does nothing.
                .onHover { inside in
                    rest.cancel()
                    over.value = inside ? p : (over.value == p ? nil : over.value)
                    guard inside else { return }
                    rest.enter { peek(p) }
                }
                .onTapGesture { rest.cancel(); select(p) }
                .help("⌃\((pages.firstIndex(of: p) ?? 0) + 1)")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(p))
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { rest.cancel(); select(p) }
            }
        }
        .onDisappear { rest.cancel() }
        .padding(3)
        // Set into the glass, raised from the black.
        .background(Capsule(style: .continuous).fill(Settings.shared.style == .glass ? Color.black.opacity(0.22) : Color.white.opacity(0.045)))
        .overlay(Capsule(style: .continuous).strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6))
        .frame(height: NotchState.tabsHeight, alignment: .bottom)
        .animation(NotchMoves.change, value: current)
        .animation(.easeOut(duration: 0.15), value: over.value)
    }
}

/// An agent finished its turn: its app, the folder, what you asked and what it says it did.
/// The agent's icon and the activity's title, heading its cards (the result, the plan).
struct AgentTitle: View {
    var item: Activity
    var body: some View {
        Group {
            if let img = item.agent?.iconImage {
                Image(nsImage: img).resizable()
            } else {
                Image(systemName: item.icon ?? "sparkle").font(.system(size: 13, weight: .bold)).foregroundColor(.orange)
            }
        }
        .frame(width: 22, height: 22)
        Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white).lineLimit(1)
    }
}

/// What you asked the agent, on one line under the title.
struct AskedLine: View {
    var item: Activity
    var body: some View {
        if let asked = item.detail, !asked.isEmpty {
            Label(asked, systemImage: "text.bubble")
                .font(.system(size: 11.5))
                .foregroundColor(.white.opacity(0.58))
                .lineLimit(1)
                .frame(height: 22, alignment: .leading)
        }
    }
}

struct ResultView: View {
    var item: Activity
    var activities: Activities

    var body: some View {
        let ok = item.state == .done
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                AgentTitle(item: item)
                Spacer(minLength: 8)
                Label(L(ok ? "activityDone" : "activityFailed") + " · " + Activity.duration(item.elapsed(at: Date())),
                      systemImage: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(ok ? .green : .red)
                    .fixedSize()
            }
            .frame(height: 30)
            AskedLine(item: item)
            Text(item.summary ?? "")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.9))
                .lineLimit(4)
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Spacer(minLength: 10)
            HStack(spacing: 8) {
                Spacer()
                Button(L("ok")) { activities.dismiss(item) }.buttonStyle(ActivityButtonStyle(primary: false))
                Button(L("openApp", item.agent?.name ?? "")) { activities.activate(item) }.buttonStyle(ActivityButtonStyle(primary: true))
            }
            .frame(height: 26)
        }
    }
}

/// A running agent's to-do list: done, the one it's on, and what's left.
struct PlanView: View {
    var item: Activity
    var activities: Activities
    var close: () -> Void

    var body: some View {
        let steps = item.steps ?? []
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                AgentTitle(item: item)
                Spacer(minLength: 8)
                TimelineView(MinuteSchedule(start: item.started ?? Date())) { ctx in
                    Text(L("planProgress", item.stepsDone, steps.count) + " · " + Activity.duration(item.elapsed(at: ctx.date)))
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .foregroundColor(item.color)
                        .fixedSize()
                }
            }
            .frame(height: 30)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(item.color).frame(width: max(3, g.size.width * CGFloat(item.planFraction ?? 0)))
                }
            }
            .frame(height: 3)
            .padding(.bottom, 3)
            AskedLine(item: item)
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { n, step in
                            row(step).id(n)
                        }
                    }
                }
                .frame(height: CGFloat(min(NotchState.planRows, steps.count)) * 22)
                // A long list opens on the step in progress.
                .onAppear { if let n = steps.firstIndex(where: { $0.state == "active" }) { proxy.scrollTo(n, anchor: .center) } }
                .onChange(of: item.currentStep) { _ in
                    if let n = steps.firstIndex(where: { $0.state == "active" }) { withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(n, anchor: .center) } }
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                Spacer()
                Button(L("back")) { close() }.buttonStyle(ActivityButtonStyle(primary: false))
                Button(L("openApp", item.agent?.name ?? "")) { activities.activate(item) }.buttonStyle(ActivityButtonStyle(primary: true))
            }
            .frame(height: 26)
        }
        .animation(NotchMoves.change, value: item.steps)
    }

    private func row(_ step: Activity.Step) -> some View {
        let done = step.state == "done", active = step.state == "active"
        return HStack(spacing: 8) {
            Group {
                if active {
                    Spinner(color: item.color).frame(width: 11, height: 11)
                } else {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(done ? .green.opacity(0.85) : .white.opacity(0.48))
                }
            }
            .frame(width: 14, height: 14)
            Text(active ? (step.doing ?? step.text) : step.text)
                .font(.system(size: 12, weight: active ? .semibold : .regular))
                .foregroundColor(.white.opacity(active ? 0.95 : done ? 0.45 : 0.7))
                .strikethrough(done, color: .white.opacity(0.3))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .frame(height: 22)
        .help(step.text)
    }
}

/// Allow / Deny: small capsules, the main one filled.
struct ActivityButtonStyle: ButtonStyle {
    var primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(primary ? .black : .white.opacity(0.85))
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Capsule().fill(primary ? Color.white.opacity(configuration.isPressed ? 0.7 : 0.92)
                                               : Color.white.opacity(configuration.isPressed ? 0.22 : 0.12)))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(NotchMoves.touch, value: configuration.isPressed)
    }
}

struct ActivityRow: View {
    var item: Activity
    var activities: Activities
    /// The notch can open right under a click meant for something else, and a new request can take
    /// the place of the one just answered: the buttons wake up only after a moment.
    @StateObject private var armed = Box(false)
    @StateObject private var hovering = Box(false)
    /// Opens the agent's plan (a running agent that keeps one).
    var onPlan: ((Activity) -> Void)?
    /// Opens a question to pick from in full (a row can't hold its options).
    var onChoice: ((Activity) -> Void)? = nil
    private var showsPlan: Bool { onPlan != nil && item.state == .running && item.hasPlan }
    var body: some View {
        HStack(spacing: 12) {
            ActivityBadge(item: item, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                // Only a running one has a clock to keep up to date.
                Group {
                    if item.state == .running {
                        TimelineView(MinuteSchedule(start: item.started ?? Date())) { ctx in Text(item.subtitle(at: ctx.date)) }
                    } else if item.state == .waiting, hovering.value, (item.question?.count ?? 0) > 60,
                              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        // A long command: under the mouse it rolls by, so all of it can be read. With Reduce
                        // Motion it stays on two lines, all of it in the row's tooltip.
                        Marquee(text: item.question ?? "", font: .system(size: 11.5, design: .monospaced), color: .white.opacity(0.9),
                                height: 28, rolling: true)
                    } else {
                        Text(item.subtitle(at: Date()))
                    }
                }
                .font(.system(size: 11.5, design: item.state == .waiting ? .monospaced : .default))
                .foregroundColor(item.state == .waiting ? .white.opacity(0.8) : .white.opacity(0.55))
                .truncationMode(.middle)
                .lineLimit(item.state == .waiting ? 2 : 1)
            }
            .lineLimit(1)
            .onHover { hovering.value = $0 }
            Spacer(minLength: 8)
            if item.state == .waiting {
                HStack(spacing: 6) {
                    if item.isChoice, let onChoice {
                        Button(L("answerIt")) { onChoice(item) }.buttonStyle(ActivityButtonStyle(primary: true))
                    } else {
                    if item.trustable {
                        ControlButton(symbol: "checkmark.seal", size: 12, color: .white.opacity(0.6), box: 24) { activities.answer(item, "always") }
                            .help(L("alwaysAllow"))
                    }
                    Button(L("deny")) { activities.answer(item, "deny") }.buttonStyle(ActivityButtonStyle(primary: false))
                    Button(L("allow")) { activities.answer(item, "allow") }.buttonStyle(ActivityButtonStyle(primary: true))
                    }
                }
                .help(item.isChoice && onChoice != nil ? item.question ?? "" : L("approveKeys"))
                .disabled(!armed.value)
                .opacity(armed.value ? 1 : 0.45)
                .task(id: item.question) {
                    armed.value = false
                    try? await Task.sleep(nanoseconds: UInt64(item.armDelay * 1_000_000_000))
                    withAnimation(.easeOut(duration: 0.15)) { armed.value = true }
                }
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else if showsPlan {
                // The whole row opens the plan: the usual sign for "more inside", not a button of its own.
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(hovering.value ? 0.85 : 0.4))
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            } else if item.finished {
                if item.state == .failed, let detail = item.detail {
                    // Why it failed, ready to paste somewhere.
                    ControlButton(symbol: "doc.on.doc", size: 11, color: .white.opacity(0.55), box: 24) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(detail, forType: .string)
                    }
                    .help(L("copyError"))
                }
                // Done ones leave by themselves; a failure (or an update) stays until it's put away.
                if item.state == .failed || item.isUpdate {
                    ControlButton(symbol: "xmark", size: 10, color: .white.opacity(0.58), box: 24) { activities.dismiss(item) }
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(item.color.opacity(0.85))
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: NotchState.activityHeight)
        .contentShape(Rectangle())
        .onTapGesture { if showsPlan { onPlan?(item) } else { activities.activate(item) } }
        .help(showsPlan ? L("seePlan") : item.question ?? item.detail ?? "")
        .animation(NotchMoves.change, value: item.state)
    }
}

struct Surface<S: Shape>: ViewModifier {
    var style: Settings.Style
    var shape: S
    var interactive = false
    var fallback: Double
    var elevated: Double

    func body(content: Content) -> some View {
        switch style {
        case .glass:
            if #available(macOS 26.0, *) {
                content.glassEffect(Glass.clear.interactive(interactive), in: shape)
            } else {
                content.background(shape.fill(Color.white.opacity(0.08)))
            }
        case .elevated:
            content
                .background(shape.fill(LinearGradient(colors: [.white.opacity(elevated * 1.6), .white.opacity(elevated * 0.6)],
                                                      startPoint: .top, endPoint: .bottom)))
                .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.03)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        case .basic:
            content.background(shape.fill(Color.white.opacity(fallback)))
        }
    }
}

/// Under the agents' rows, when there is room: the working agent's plan around the step it is on.
struct PlanPeek: View {
    static let minHeight: CGFloat = 44
    static let line: CGFloat = 19
    var item: Activity
    var height: CGFloat
    var open: () -> Void

    var body: some View {
        let steps = item.steps ?? []
        let fit = max(1, Int((height - 22) / Self.line))
        let at = steps.firstIndex(where: { $0.state != "done" }) ?? max(0, steps.count - 1)
        // One done step for context, then the current one and what follows.
        let start = min(max(0, at - 1), max(0, steps.count - fit))
        let shown = Array(steps.enumerated()).dropFirst(start).prefix(fit)
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(L("planNext")).font(.system(size: 10, weight: .semibold)).textCase(.uppercase).kerning(0.6)
                    // The plan's progress, one segment per step.
                    HStack(spacing: 2) {
                        ForEach(steps.indices, id: \.self) { i in
                            Capsule().fill(steps[i].state == "done" ? item.color : i == at ? item.color.opacity(0.45) : Color.white.opacity(0.12))
                        }
                    }
                    .frame(height: 3)
                    Text(L("planProgress", item.stepsDone, steps.count)).font(.system(size: 10, weight: .medium).monospacedDigit())
                }
                .foregroundColor(.white.opacity(0.45))
                .frame(height: 20)
                ForEach(Array(shown), id: \.offset) { i, step in
                    HStack(spacing: 7) {
                        Image(systemName: step.state == "done" ? "checkmark.circle.fill" : i == at ? "circle.dotted.circle" : "circle")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(step.state == "done" ? item.color.opacity(0.8) : i == at ? item.color : .white.opacity(0.3))
                            .symbolEffect(.pulse, isActive: i == at && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                        Text(i == at ? (step.doing ?? step.text) : step.text)
                            .font(.system(size: 11.5, weight: i == at ? .medium : .regular))
                            .foregroundColor(.white.opacity(step.state == "done" ? 0.4 : i == at ? 0.9 : 0.6))
                            .strikethrough(step.state == "done", color: .white.opacity(0.25))
                            .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                    .frame(height: Self.line)
                }
            }
            .padding(.leading, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        .frame(height: height, alignment: .top)
        .help(L("seePlan"))
        .accessibilityLabel(L("seePlan") + ", " + L("planProgress", item.stepsDone, steps.count))
        .animation(NotchMoves.change, value: item.steps)
    }
}

/// The chosen tab in the Glass style: a lens of live glass under its label, flowing from tab to tab.
struct TabLens: ViewModifier {
    var on: Bool
    var ns: Namespace.ID
    func body(content: Content) -> some View {
        if on, #available(macOS 26.0, *) {
            content
                .glassEffect(.regular.tint(Color.white.opacity(0.08)).interactive(), in: Capsule(style: .continuous))
                .glassEffectID("pill", in: ns)
        } else {
            content
        }
    }
}

/// The playback controls' pill: barely there at rest, the style's full surface under the pointer.
struct ControlsPod: ViewModifier {
    var style: Settings.Style
    var lit: Bool
    func body(content: Content) -> some View {
        if lit || style == .basic {
            content.modifier(Surface(style: style, shape: Capsule(), interactive: true, fallback: 0, elevated: 0.05))
        } else {
            content.background(Capsule().fill(Color.white.opacity(0.05)))
        }
    }
}

/// One line of text that slides sideways while hovered when it doesn't fit, instead of staying cut.
struct Marquee: View {
    var text: String
    var font: Font
    var color: Color
    var height: CGFloat
    var rolling = false  // rolls on its own, not only under the mouse
    @StateObject private var hover = Box<Bool>(false)
    @StateObject private var textWidth = Box<CGFloat>(0)

    var body: some View {
        // Reduce Motion: it never slides; cut, with all of it in the tooltip, read standing still.
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        GeometryReader { g in
            let overflow = max(0, textWidth.value - g.size.width)
            let rolling = !reduce && (hover.value || self.rolling) && overflow > 0
            ZStack(alignment: .leading) {
                // Measures the full text once; never shown.
                Text(text).font(font).fixedSize().hidden()
                    .background(GeometryReader { t in Color.clear.preference(key: WidthKey.self, value: t.size.width) })
                if rolling {
                    Text(text).font(font).foregroundColor(color).fixedSize()
                        .modifier(Roll(distance: overflow))
                } else {
                    Text(text).font(font).foregroundColor(color).lineLimit(1).truncationMode(.tail)
                        .frame(width: g.size.width, alignment: .leading)
                }
            }
            .frame(width: g.size.width, height: height, alignment: .leading)
            .clipped()
            .onPreferenceChange(WidthKey.self) { textWidth.value = $0 }
            .modifier(FullTextHelp(text: text, on: reduce && overflow > 0))
        }
        .frame(height: height)
        .contentShape(Rectangle())
        .onHover { hover.value = $0 }
    }

    private struct FullTextHelp: ViewModifier {
        var text: String
        var on: Bool
        @ViewBuilder func body(content: Content) -> some View {
            if on { content.help(text) } else { content }
        }
    }

    private struct WidthKey: PreferenceKey {
        static var defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    /// Slides to the end and back at a calm reading speed, a few times, resting at each end. Then it
    /// stays put: a title rolling forever keeps the whole notch redrawing every frame. Hovering it
    /// (a new view) rolls it again.
    private struct Roll: ViewModifier {
        var distance: CGFloat
        @StateObject private var moved = Box<Bool>(false)
        func body(content: Content) -> some View {
            content
                .offset(x: moved.value ? -distance : 0)
                .task(id: distance) {
                    let slide = Double(distance) / 28 + 0.6
                    for _ in 0..<3 {
                        try? await Task.sleep(nanoseconds: 1_200_000_000)
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeInOut(duration: slide)) { moved.value = true }
                        try? await Task.sleep(nanoseconds: UInt64((slide + 1.5) * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeInOut(duration: slide)) { moved.value = false }
                        try? await Task.sleep(nanoseconds: UInt64(slide * 1_000_000_000))
                    }
                }
        }
    }
}

/// The panel's backdrop: Apple's Liquid Glass in the Glass style (macOS 26+), frosted otherwise.
struct PanelMaterial: View {
    var glass: Bool
    var tint: Color
    var corner: CGFloat = 32
    var body: some View {
        if glass { liquid } else { VisualEffect() }
    }
    @ViewBuilder private var liquid: some View {
        if #available(macOS 26.0, *) {
            // Regular, not clear: frosted enough that the window behind doesn't read through the titles and buttons.
            Color.clear.glassEffect(.regular.tint(tint.opacity(0.22)), in: NotchShape(topR: 12, botR: corner))
        } else {
            VisualEffect()
        }
    }
}

/// The cover leans toward the mouse, with a glint that follows it (Elevated and Glass).
struct Tilt: ViewModifier {
    var enabled: Bool
    var size: CGFloat
    @StateObject private var at = Box<CGPoint?>(nil)  // -1...1 from the center

    func body(content: Content) -> some View {
        let v = enabled ? at.value : nil
        content
            .overlay {
                if let v {
                    RadialGradient(colors: [.white.opacity(0.32), .clear],
                                   center: UnitPoint(x: 0.5 + v.x / 2, y: 0.5 + v.y / 2), startRadius: 0, endRadius: size * 0.75)
                        .blendMode(.plusLighter)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                        .allowsHitTesting(false)
                }
            }
            .rotation3DEffect(.degrees(Double(v?.y ?? 0) * -16), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(Double(v?.x ?? 0) * 16), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(v == nil ? 1 : 1.07)
            .animation(NotchMoves.change, value: v)
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): at.value = CGPoint(x: min(max(p.x / size * 2 - 1, -1), 1), y: min(max(p.y / size * 2 - 1, -1), 1))
                case .ended: at.value = nil
                }
            }
    }
}

/// The open panel "materializes": out of a blur, slightly smaller and higher.
struct Materialize: ViewModifier {
    var amount: CGFloat
    func body(content: Content) -> some View {
        content
            .blur(radius: 10 * amount)
            .scaleEffect(1 - 0.08 * amount, anchor: .top)
            .offset(y: -8 * amount)
            .opacity(1 - amount)
    }
}

/// Three small notch previews to choose the style from.
struct StylePicker: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ForEach(Settings.Style.allCases) { style in
                    let on = settings.style == style
                    Button {
                        withAnimation(NotchMoves.change) { settings.style = style }
                    } label: {
                        VStack(spacing: 7) {
                            StylePreview(style: style).frame(height: 56)
                            Text(style.title).font(.system(size: 11.5, weight: on ? .semibold : .medium))
                                .foregroundColor(.white.opacity(on ? 1 : 0.7))
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(on ? 0.12 : 0.03)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(SettingsInk.accent.opacity(on ? 0.95 : 0), lineWidth: 1.5))
                        .scaleEffect(on ? 1 : 0.97)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            // Only what is chosen, so nobody has to match names to sentences.
            Text(L("styleHint." + settings.style.rawValue))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct StylePreview: View {
    var style: Settings.Style
    var body: some View {
        let shape = NotchShape(topR: 4, botR: 13)
        ZStack(alignment: .top) {
            // A colorful "wallpaper", so the glass has something to show through.
            LinearGradient(colors: [Color(red: 0.32, green: 0.24, blue: 0.62), Color(red: 0.93, green: 0.45, blue: 0.42)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(red: 0.98, green: 0.78, blue: 0.35)).frame(width: 34).offset(x: 24, y: 22).blur(radius: 2)
            ZStack(alignment: .bottom) {
                switch style {
                case .basic:
                    shape.fill(Color.black.opacity(0.94))
                case .elevated:
                    shape.fill(Color.black.opacity(0.9))
                        .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 0.6))
                        .shadow(color: .black.opacity(0.55), radius: 5, y: 4)
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 8)
                case .glass:
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.fill(LinearGradient(colors: [.black.opacity(0.65), .black.opacity(0.1)], startPoint: .top, endPoint: .bottom)))
                        .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.05), .white.opacity(0.5)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7))
                    MiniWave(playing: true, color: .white).scaleEffect(0.8).padding(.bottom, 4)
                }
            }
            .frame(width: 74, height: 34)
            .environment(\.colorScheme, .dark)
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct Artwork: View {
    var image: NSImage?
    var size: CGFloat
    var body: some View {
        ZStack {
            Color.white.opacity(0.1).overlay(Image(systemName: "music.note").foregroundColor(.white.opacity(0.5)))
            CoverFade(image: image)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
        .animation(.easeInOut(duration: 0.3), value: image.map(ObjectIdentifier.init))
    }
}

struct PressStyle: ButtonStyle {
    var hover: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Circle().fill(Color.white.opacity(configuration.isPressed ? 0.2 : hover ? 0.1 : 0)))
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(NotchMoves.touch, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hover)
    }
}

struct ControlButton: View {
    /// What it's called by VoiceOver: a symbol's own name ("backward.fill") says nothing.
    private static let names = ["play.fill": "cmd.play", "pause.fill": "cmd.pause", "backward.fill": "cmd.previous", "forward.fill": "cmd.next", "shuffle": "shuffleOn",
        "repeat": "repeatOn", "repeat.1": "repeatOn", "heart": "likeSong", "heart.fill": "unlikeSong", "quote.bubble": "addonLyrics", "quote.bubble.fill": "addonLyrics",
        "square.and.arrow.up": "shareShelf", "trash": "clearShelf", "doc.on.doc": "copy", "xmark": "axClose", "camera": "axMirror", "checkmark.seal": "alwaysAllow"]
    var symbol: String
    var size: CGFloat = 20
    var color: Color = .white
    var box: CGFloat = 42
    /// What VoiceOver calls it when the symbol's usual name isn't what it does right now.
    var label: String? = nil
    var action: () -> Void
    // @State is a macro that needs Xcode; a StateObject box works with just the Command Line Tools.
    @StateObject private var hover = Box<Bool>(false)
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(color)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: box, height: box)
                // Small buttons look small but are still easy to hit.
                .padding(max(0, (36 - box) / 2))
                .contentShape(Circle())
                .padding(-max(0, (36 - box) / 2))
        }
        .buttonStyle(PressStyle(hover: hover.value))
        .onHover { hover.value = $0 }
        .accessibilityLabel(label ?? Self.names[symbol].map { L($0) } ?? symbol)
    }
}

final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ v: T) { value = v }
}

struct ProgressBar: View {
    var fraction: Double
    /// Report every move while dragging (volume), not just where it was let go (seeking).
    var live = false
    var tint: Color = .white
    var onSeek: (Double) -> Void
    @StateObject private var box = Box<Double?>(nil)
    @StateObject private var hover = Box<Bool>(false)
    var body: some View {
        GeometryReader { g in
            let drag = box.value
            let f = drag ?? fraction
            let thick = drag != nil || hover.value
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(tint).overlay(Capsule().fill(Color.white.opacity(thick ? 0.5 : 0.32)))
                    .frame(width: max(0, g.size.width * f))
            }
            .frame(height: thick ? 7 : 4)
            .frame(maxHeight: .infinity)
            .animation(NotchMoves.touch, value: thick)
            .contentShape(Rectangle())
            .onHover { hover.value = $0 }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged {
                    let f = min(max($0.location.x / g.size.width, 0), 1)
                    box.value = f
                    if live { onSeek(f) }
                }
                .onEnded { _ in if let d = box.value { onSeek(d) }; box.value = nil })
        }
        .frame(height: 14)
    }
}

func fmt(_ s: Double) -> String {
    let t = Int(s.rounded(.down))
    return "\(t / 60):" + String(format: "%02d", t % 60)
}

/// NSMenuItem that runs a closure, for menus built in code.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, _ handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError("not used") }
    @objc private func run() { handler() }
}

/// Tells the notch when its menu opens and closes.
final class MenuWatcher: NSObject, NSMenuDelegate {
    var onChange: (Bool) -> Void = { _ in }
    func menuWillOpen(_ menu: NSMenu) { onChange(true) }
    func menuDidClose(_ menu: NSMenu) { onChange(false) }
}

/// The notch's right-click menu: native, with icons and sections, built when it opens.
enum NotchMenu {
    static func build(for c: NotchController, shelf: Shelf) -> NSMenu {
        let settings = Settings.shared
        let m = NSMenu()
        m.autoenablesItems = false
        c.menuWatcher.onChange = { [weak c] open in
            c?.menuOpen = open
            if !open { c?.leaveDelayFromNow() }
        }
        m.delegate = c.menuWatcher

        if let update = Updates.shared.available {
            m.addItem(item(L("updateTo", update.version), "arrow.down.circle") { Updates.shared.install() })
            m.addItem(item(L("whatsNew"), "sparkles") { NSWorkspace.shared.open(update.page) })
            m.addItem(.separator())
        }
        m.addItem(item(L("minimize"), "minus", on: settings.minimized) { [weak c] in c?.toggleMinimized() })
        m.addItem(item(L("openOnClick"), "cursorarrow.click", on: settings.openOnClick) { settings.openOnClick.toggle() })
        m.addItem(.separator())
        // Four groups, each with its name: what to do now, what's in the notch, Nusy, and how all of it is.
        m.addItem(.sectionHeader(title: L("menuNow")))
        if settings.commandBarEnabled {
            m.addItem(item(L("cmd.menu"), "sparkle", key: "k", modifiers: [.control, .option]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { CommandBar.shared.show() }
            })
        }
        if let call = UpcomingEvent.shared.callNow(at: Date()) {
            m.addItem(item(L("joinNextCall", String(call.title.prefix(40))), "video") { UpcomingEvent.shared.join() })
        }
        if let foco = FocoTimer.current {
            if foco.own != nil {
                m.addItem(item(L("timerCancel") + " (" + FocoTimer.clock(foco.remaining(at: Date())) + ")", "timer") { foco.stopOwn() })
            } else {
                let timer = item(L("timer"), "timer") {}
                let times = NSMenu()
                times.autoenablesItems = false
                let last = UserDefaults.standard.double(forKey: "lastTimer")
                if last > 0, !FocoTimer.presets.contains(where: { Double($0) * 60 == last }) {
                    times.addItem(item(L("timerAgain", FocoTimer.spoken(last)), "arrow.counterclockwise") { foco.startOwn(seconds: last) })
                    times.addItem(.separator())
                }
                for minutes in FocoTimer.presets {
                    times.addItem(item(L("timerMinutes", minutes), nil) { foco.startOwn(seconds: Double(minutes) * 60) })
                }
                times.addItem(.separator())
                times.addItem(item(L("timerOther"), "pencil") {
                    // After the menu is gone, so the question isn't under it.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { foco.askLength() }
                })
                timer.submenu = times
                m.addItem(timer)
            }
        }
        let launcher = Launcher.shared
        if launcher.awakeUntil != nil {
            m.addItem(item(L("keepAwakeStop"), "cup.and.heat.waves.fill") { launcher.stopAwake() })
        } else {
            m.addItem(submenu(L("keepAwake"), "cup.and.heat.waves") { sub in
                for hours in [1, 2, 4] {
                    sub.addItem(item(L("forHours", hours), nil) { launcher.keepAwake(for: Double(hours) * 3600) })
                }
                sub.addItem(item(L("untilOff"), nil) { launcher.keepAwake(for: nil) })
            })
        }
        if settings.ocrEnabled {
            m.addItem(item(L("copyTextFromScreen"), "text.viewfinder", key: "2", modifiers: [.command, .shift]) {
                // Let the menu close before the selection crosshair appears.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { ScreenText.shared.capture() }
            })
        }
        if settings.mirrorEnabled {
            m.addItem(item(L("cameraMirror"), "camera") { [weak c] in
                c?.mirrorHoldUntil = Date().addingTimeInterval(2)
                c?.ui.mirrorOn = true
            })
        }
        if settings.micEnabled {
            let muted = c.mic.muted
            m.addItem(item(muted ? L("unmuteMic") : L("muteMic"), muted ? "mic" : "mic.slash", key: "m", modifiers: [.control, .option]) {
                NotificationCenter.default.post(name: AppDelegate.micToggleRequested, object: nil)
            })
        }

        // Only what's there: the song playing, the files, an agent's plan.
        let np = CommandReader.np
        let playing = np?.hasMedia == true, hasPlan = Activities.current?.items.contains(where: { $0.hasPlan && $0.state == .running }) == true
        let copied = ClipboardHistory.shared.items
        if playing || !shelf.isEmpty || hasPlan || !copied.isEmpty {
            m.addItem(.separator())
            m.addItem(.sectionHeader(title: L("menuInside")))
        }
        if let np, playing {
            let song = submenu(String(np.title.prefix(40)), "music.note", note: np.artist.isEmpty ? nil : String(np.artist.prefix(40))) { sub in
                sub.addItem(item(L(np.isPlaying ? "cmd.pause" : "cmd.play"), np.isPlaying ? "pause.fill" : "play.fill") { np.playPause() })
                sub.addItem(item(L("cmd.next"), "forward.fill") { np.next() })
                sub.addItem(item(L("cmd.previous"), "backward.fill") { np.previous() })
                sub.addItem(.separator())
                if np.canLike { sub.addItem(item(L("likeSong"), np.liked ? "heart.fill" : "heart", on: np.liked) { np.setLiked() }) }
                if let shuffle = np.current?.shuffle, np.current?.modesAllowed != false { sub.addItem(item(L("menuShuffle"), "shuffle", on: shuffle) { np.setShuffle() }) }
                if let mode = np.current?.repeating, np.current?.modesAllowed != false { sub.addItem(item(L("repeatOn"), "repeat", on: mode != .off) { np.setRepeat() }) }
                if settings.lyricsEnabled { sub.addItem(item(L("lyrics"), "quote.bubble", on: c.ui.lyricsMode) { c.ui.lyricsMode.toggle() }) }
                sub.addItem(.separator())
                sub.addItem(item(L("openApp", appName(np.bundleID ?? "")), "arrow.up.forward.app") { np.openPlayer() })
            }
            m.addItem(song)
        }
        if !shelf.isEmpty {
            m.addItem(submenu(L("menuShelf", shelf.items.count), "tray.full") { sub in
                for entry in shelf.items.prefix(8) { sub.addItem(item(String(entry.title.prefix(44)), "doc") { shelf.open(entry) }) }
                if shelf.items.count > 8 { sub.addItem(item(L("menuMore", shelf.items.count - 8), nil, enabled: false) {}) }
                sub.addItem(.separator())
                let entries = shelf.shareEntries
                sub.addItem(item(shelf.shareTitle, "square.and.arrow.up") { DispatchQueue.main.async { c.ui.onShare?(entries) } })
                sub.addItem(item(L("clearShelf"), "trash") { withAnimation(NotchMoves.change) { shelf.clear() } })
            })
        }
        if !copied.isEmpty {
            m.addItem(submenu(L("menuCopied"), "doc.on.clipboard") { sub in
                for text in copied { sub.addItem(item(ClipboardHistory.line(text), "doc.on.doc") { ClipboardHistory.shared.copy(text) }) }
                sub.addItem(.separator())
                sub.addItem(item(L("menuCopiedClear"), "trash") { ClipboardHistory.shared.clear() })
            })
        }
        if let running = Activities.current?.items.first(where: { $0.hasPlan && $0.state == .running }) {
            let plan = item(L("seePlan"), "list.bullet") {
                if let url = URL(string: "notchuser://plan") { NSWorkspace.shared.open(url) }
            }
            // Whose plan and how far along, like the other rows that carry a second line.
            if #available(macOS 14.4, *) { plan.subtitle = running.title + " · \(running.stepsDone)/\(running.steps?.count ?? 0)" }
            m.addItem(plan)
        }
        m.addItem(.separator())

        m.addItem(.sectionHeader(title: "Nusy"))
        // A few things to ask right now, in the bar: nothing is sent until the person sends it.
        if settings.commandBarEnabled {
            m.addItem(item(L("discoveryMenu"), "questionmark.bubble") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { CommandBar.shared.show(ideas: true) }
            })
        }
        m.addItem(submenu(L("menuNusyPlace"), "eyes", note: settings.nusyEnabled ? settings.nusyPlace.title : L("menuNusyHidden")) { n in
            for place in Settings.NusyPlace.allCases {
                n.addItem(item(place.title, place == .notch ? "rectangle.topthird.inset.filled" : "macwindow.on.rectangle",
                               on: settings.nusyEnabled && settings.nusyPlace == place) { settings.nusyPlace = place; settings.nusyEnabled = true })
            }
            n.addItem(item(L("menuNusyHidden"), "eye.slash", on: !settings.nusyEnabled) { settings.nusyEnabled = false })
            n.addItem(.sectionHeader(title: L("menuNusyColor")))
            for t in Settings.NusyTheme.allCases {
                n.addItem(item(t.title, nil, on: settings.nusyTheme == t) { settings.nusyTheme = t })
            }
        })
        if settings.nusyEnabled {
            if let again = NusyLastReply.shared.menuItem({ title, symbol, enabled, action in item(title, symbol, enabled: enabled, action) }) { m.addItem(again) }
            m.addItem(item(L("nusyWake"), "waveform", on: settings.nusyWake) { settings.nusyWake.toggle() })
            m.addItem(item(L("nusyClick"), "cursorarrow.click", on: settings.nusyClick) { settings.nusyClick.toggle() })
        }
        m.addItem(item(SettingsCopy.text("Ajustes da Nusy…", "Nusy Settings…", "Ajustes de Nusy…"), "slider.horizontal.3") { SettingsWindow.shared.show(welcome: false, pane: .nusy) })
        m.addItem(.separator())

        m.addItem(.sectionHeader(title: L("menuPersonal")))
        m.addItem(submenu(L("appearance"), "paintbrush", note: settings.style.title + " · " + settings.backdrop.title) { look in
            look.addItem(.sectionHeader(title: L("styleTitle")))
            let icons: [Settings.Style: String] = [.basic: "capsule.fill", .elevated: "square.stack.3d.up.fill", .glass: "drop.fill"]
            for style in Settings.Style.allCases {
                look.addItem(item(style.title, icons[style], on: settings.style == style) { settings.style = style })
            }
            look.addItem(.sectionHeader(title: L("backdropTitle")))
            let backs: [Settings.Backdrop: String] = [.album: "photo", .black: "circle.fill", .aurora: "sparkles"]
            for back in Settings.Backdrop.allCases {
                look.addItem(item(back.title, backs[back], on: settings.backdrop == back) { settings.backdrop = back })
            }
            look.addItem(.sectionHeader(title: L("accentColor")))
            look.addItem(item(L("accentAlbum"), "music.note", on: settings.accentHex == nil) { settings.accentHex = nil })
            let fixed = submenu(L("accentFixed"), "paintpalette") { colors in
                // Each color by name, with its swatch: an item with no title draws as an empty row.
                let names = ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "white"]
                for (hex, name) in zip(ThemeSettings.swatches, names) {
                    let i = item(L("color." + name), nil, on: settings.accentHex == hex) { settings.accentHex = hex }
                    // The swatch is part of the text: menus here don't draw item images.
                    let title = NSMutableAttributedString(string: "●  ", attributes: [
                        .foregroundColor: NSColor(Color(hex: hex) ?? .white), .font: NSFont.menuFont(ofSize: 0)])
                    title.append(NSAttributedString(string: L("color." + name), attributes: [.font: NSFont.menuFont(ofSize: 0)]))
                    i.attributedTitle = title
                    colors.addItem(i)
                }
            }
            fixed.state = settings.accentHex != nil ? .on : .off
            look.addItem(fixed)
            look.addItem(.separator())
            look.addItem(submenu(L("motion"), "wand.and.stars") { motions in
                for mo in Settings.Motion.allCases {
                    motions.addItem(item(mo.title, nil, on: settings.motion == mo) { settings.motion = mo })
                }
            })
        })
        m.addItem(submenu(L("behavior"), "slider.horizontal.3", note: L("menuBehaviorNote")) { sub in
            sub.addItem(item(L("peekOnTrack"), "music.note", on: settings.peekOnTrackChange) { settings.peekOnTrackChange.toggle() })
            sub.addItem(item(L("pages"), "rectangle.split.3x1", on: settings.pagesEnabled) { settings.pagesEnabled.toggle() })
            sub.addItem(item(L("otherScreens"), "display.2", on: settings.showOnAllScreens) { settings.showOnAllScreens.toggle() })
            sub.addItem(item(L("launchAtLogin"), "sunrise", on: settings.launchAtLogin) { settings.launchAtLogin.toggle() })
        })
        let addOns = [settings.ocrEnabled, settings.mirrorEnabled, settings.edgeGlowEnabled, settings.activitiesEnabled, settings.lyricsEnabled, settings.keepHeadphonesHQ, settings.micEnabled, settings.launcherEnabled, settings.gesturesEnabled, settings.openKeyEnabled, settings.commandBarEnabled, settings.batteryEnabled, settings.lidPauseEnabled, settings.hapticsEnabled]
        m.addItem(submenu(L("addons"), "puzzlepiece.extension", note: L("menuAddonsNote", addOns.filter { $0 }.count, addOns.count)) { sub in
            sub.addItem(.sectionHeader(title: L("groupScreen")))
            sub.addItem(item(L("addonOCR"), "text.viewfinder", on: settings.ocrEnabled) { settings.ocrEnabled.toggle() })
            sub.addItem(item(L("addonMirror"), "camera", on: settings.mirrorEnabled) { settings.mirrorEnabled.toggle() })
            sub.addItem(item(L("addonGlow"), "rectangle.dashed", on: settings.edgeGlowEnabled) { settings.edgeGlowEnabled.toggle() })
            sub.addItem(.sectionHeader(title: L("groupWork")))
            sub.addItem(item(L("addonActivities"), "bolt.horizontal.circle", on: settings.activitiesEnabled) {
                settings.activitiesEnabled.toggle()
                // Connecting the agents lives in Settings; show it the first time.
                if settings.activitiesEnabled && !AgentHooks.anyInstalled { SettingsWindow.shared.show(welcome: false, pane: .agents) }
            })
            sub.addItem(.sectionHeader(title: L("groupSound")))
            sub.addItem(item(L("addonLyrics"), "quote.bubble", on: settings.lyricsEnabled) { settings.lyricsEnabled.toggle() })
            sub.addItem(item(L("headphonesHQ"), "headphones", on: settings.keepHeadphonesHQ) { settings.keepHeadphonesHQ.toggle() })
            sub.addItem(item(L("addonMic"), "mic", on: settings.micEnabled) { settings.micEnabled.toggle() })
            sub.addItem(item(L("addonLauncher"), "square.grid.2x2", on: settings.launcherEnabled) { settings.launcherEnabled.toggle() })
            sub.addItem(.sectionHeader(title: L("groupSystem")))
            sub.addItem(item(L("addonGestures"), "hand.draw", on: settings.gesturesEnabled) { settings.gesturesEnabled.toggle() })
            sub.addItem(item(L("addonOpenKey"), "keyboard", on: settings.openKeyEnabled) { settings.openKeyEnabled.toggle() })
            sub.addItem(item(L("addonCommand"), "sparkle", on: settings.commandBarEnabled) { settings.commandBarEnabled.toggle() })
            sub.addItem(item(L("addonBattery"), "battery.75", on: settings.batteryEnabled) { settings.batteryEnabled.toggle() })
            sub.addItem(item(L("addonLid"), "laptopcomputer", on: settings.lidPauseEnabled) { settings.lidPauseEnabled.toggle() })
            sub.addItem(item(L("addonHaptics"), "hand.tap", on: settings.hapticsEnabled) { settings.hapticsEnabled.toggle() })
        })
        m.addItem(.separator())

        if Updates.shared.available == nil, settings.checkUpdates {
            m.addItem(item(L("checkNow"), "arrow.triangle.2.circlepath") { Updates.shared.check(manual: true) })
        }
        m.addItem(item(L("settings"), "gearshape", key: ",") { SettingsWindow.shared.show(welcome: false) })
        m.addItem(item(L("quit"), "power", key: "q") { NSApp.terminate(nil) })
        return m
    }

    /// `note`: how it is now, in small under the name.
    private static func submenu(_ title: String, _ symbol: String, note: String? = nil, _ fill: (NSMenu) -> Void) -> NSMenuItem {
        let parent = item(title, symbol) {}
        if let note, #available(macOS 14.4, *) { parent.subtitle = note }
        let sub = NSMenu()
        sub.autoenablesItems = false
        fill(sub)
        parent.submenu = sub
        return parent
    }

    private static func item(_ title: String, _ symbol: String?, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
                             on: Bool? = nil, enabled: Bool = true, _ action: @escaping () -> Void) -> NSMenuItem {
        let i = ClosureMenuItem(title, action)
        i.isEnabled = enabled
        if let symbol { i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        if let on { i.state = on ? .on : .off }
        i.keyEquivalent = key
        if !key.isEmpty { i.keyEquivalentModifierMask = modifiers }
        return i
    }
}

/// Favorite sites and apps as glossy tiles, and a row of quick buttons below them.
struct LauncherView: View {
    @ObservedObject var launcher: Launcher
    var accent: Color
    /// On its own page (bigger icons) rather than under everything else.
    var big = false
    /// Studio: icons straight on the graphite and the buttons as words split by fine lines, no surfaces.
    var flat = false

    var body: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            if !launcher.tiles.isEmpty {
                // However many there are, they fit the width.
                HStack(spacing: launcher.tiles.count > 6 ? 0 : 6) {
                    ForEach(Array(launcher.tiles.enumerated()), id: \.element.id) { n, item in
                        LaunchTile(item: item, icon: launcher.icons[item.target], glow: launcher.glows[item.target] ?? accent, index: n,
                                   size: big ? (launcher.tiles.count > 6 ? 42 : 46) : 34, remove: {
                            withAnimation(NotchMoves.change) { launcher.remove(item) }
                            launcher.onEvent?(.init(icon: "trash.fill", title: L("shortcutRemoved"), detail: item.title, ok: true))
                        }) {
                            launcher.open(item)
                        }
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: big ? NotchState.launcherBigTileRow : NotchState.launcherTileRow)
                .background(RoundedRectangle(cornerRadius: big ? 14 : 10, style: .continuous)
                    .fill(Color.white.opacity(flat ? 0 : big ? 0.065 : 0.04)))
            }
            // Centered under the notch; a long row (many Shortcuts) scrolls instead.
            GeometryReader { g in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: flat ? 2 : 6) {
                    awakeButton
                    divider
                    // Named, not only drawn: a lock or a pencil alone left people guessing.
                    QuickChip(symbol: "lock.fill", title: L("chip.lock"), help: L("lockScreen"), flat: flat) { Launcher.lockScreen() }
                    divider
                    QuickChip(symbol: "pencil", title: L("chip.note"), help: L("quickNote"), flat: flat) { QuickNote.shared.show() }
                    ForEach(launcher.shortcuts) { item in
                        divider
                        QuickChip(symbol: "square.stack.3d.up.fill", title: item.title, help: L("runShortcut", item.title), flat: flat) { launcher.open(item) }
                    }
                    divider
                    QuickChip(symbol: "plus", title: launcher.items.isEmpty ? L("launcherAdd") : nil, help: L("launcherAdd"), flat: flat) {
                        SettingsWindow.shared.show(welcome: false, pane: .addons)
                    }
                }
                .frame(minWidth: g.size.width)
            }
            }
            .frame(height: NotchState.launcherButtonRow)
            Spacer(minLength: 0)
        }
    }

    /// Studio's fine line between buttons; nothing in the other layouts (their chips have their own shape).
    @ViewBuilder private var divider: some View {
        if flat {
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 14).accessibilityHidden(true)
        }
    }

    private var awakeButton: some View {
        let until = launcher.awakeUntil
        return TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let left = until.map { $0 == .distantFuture ? "∞" : FocoTimer.spoken(max(60, ($0.timeIntervalSince(ctx.date) / 60).rounded(.down) * 60)) }
            QuickChip(symbol: "cup.and.heat.waves.fill", title: left ?? L("chip.awake"), help: L(until == nil ? "keepAwake" : "keepAwakeStop"),
                      on: until != nil, tint: accent, flat: flat) {
                until == nil ? launcher.keepAwake(for: nil) : launcher.stopAwake()
            }
        }
    }
}

/// A site or app: its icon raised off the notch, tilting toward the mouse, with a glow in its own color.
struct LaunchTile: View {
    var item: LaunchItem
    var icon: NSImage?
    var glow: Color
    /// Its place in the row: the icons come in one after another.
    var index = 0
    var size: CGFloat = 34
    /// Held, then pulled away from its place: it goes, like an icon pulled off the Dock.
    var remove: () -> Void = {}
    var open: () -> Void
    @StateObject private var hover = Box(false)
    @StateObject private var shown = Box(false)
    @StateObject private var pulled = Box<CGSize?>(nil)   // nil: not held; otherwise how far it was dragged
    @StateObject private var pressedAt = Box<Date?>(nil)
    @StateObject private var liftLater = Box<DispatchWorkItem?>(nil)
    private static let pullAway: CGFloat = 85, holdTime = 0.35
    private var pullFraction: CGFloat { pulled.value.map { min(1, hypot($0.width, $0.height) / Self.pullAway) } ?? 0 }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                // The color it casts on the notch.
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(glow)
                    .frame(width: size * 0.9, height: size * 0.9)
                    .blur(radius: hover.value ? 13 : 8)
                    .opacity(hover.value ? 0.9 : 0.32)
                    .scaleEffect(hover.value ? 1.25 : 1)
                    .offset(y: hover.value ? 6 : 4)
                face
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                    // Light from above: a sheen on the top half and a thin bright rim.
                    .overlay(
                        LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.04), .clear], startPoint: .top, endPoint: .center)
                            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                            .allowsHitTesting(false)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                                          lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(hover.value ? 0.6 : 0.5), radius: hover.value ? 8 : 5, y: hover.value ? 7 : 4)
                    .modifier(Tilt(enabled: true, size: size))
                    // Held: a remove badge on its corner, moving and shrinking with it.
                    .overlay(alignment: .topTrailing) {
                        if pulled.value != nil {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white, Color.red)
                                .offset(x: 5, y: -5)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    // Under the mouse it rises off the notch.
                    .offset(y: hover.value ? -3 : 0)
            }
            .frame(width: size + 14, height: size + 8)
        }
        // Held: it lifts, follows the mouse and fades as it nears the point where it goes.
        .scaleEffect(pulled.value == nil ? 1 : 1.15 - 0.35 * pullFraction)
        .opacity(1 - 0.6 * pullFraction)
        .offset(pulled.value ?? .zero)
        .zIndex(pulled.value == nil ? 0 : 1)
        .scaleEffect(shown.value ? 1 : 0.4)
        .opacity(shown.value ? 1 : 0)
        .offset(y: shown.value ? 0 : 8)
        // One gesture for both: a quick click opens; held a moment it lifts, and pulled away it goes.
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if pressedAt.value == nil {
                        pressedAt.value = Date()
                        let lift = DispatchWorkItem {
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                            withAnimation(NotchMoves.touch) { pulled.value = .zero }
                        }
                        liftLater.value = lift
                        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdTime, execute: lift)
                    }
                    let t = value.translation
                    // Moved before the hold: not a click, not a pull.
                    if pulled.value == nil {
                        if hypot(t.width, t.height) > 6 { liftLater.value?.cancel() }
                        return
                    }
                    pulled.value = t
                    // Pulled far enough: gone right away, before the mouse leaves the notch and it closes.
                    if hypot(t.width, t.height) >= Self.pullAway {
                        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
                        pulled.value = nil
                        remove()
                    }
                }
                .onEnded { value in
                    liftLater.value?.cancel()
                    let quick = Date().timeIntervalSince(pressedAt.value ?? Date()) < Self.holdTime
                    let still = hypot(value.translation.width, value.translation.height) <= 6
                    pressedAt.value = nil
                    if pulled.value != nil {
                        withAnimation(NotchMoves.pop) { pulled.value = nil }
                    } else if quick && still {
                        open()
                    }
                }
        )
        .onAppear {
            withAnimation(NotchMoves.pop.delay(0.05 + Double(index) * 0.045)) { shown.value = true }
        }
        .onDisappear { shown.value = false }
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.2)) { hover.value = h } }
        // No label under it: the name shows on hover.
        .help(item.title)
        .animation(NotchMoves.change, value: hover.value)
    }

    @ViewBuilder private var face: some View {
        if let icon, item.kind == .app {
            // App icons bring their own shape and shadow.
            Image(nsImage: icon).resizable().interpolation(.high).scaleEffect(1.18)
        } else if let icon {
            ZStack {
                Color.white
                Image(nsImage: icon).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
            }
        } else {
            // No icon yet (or the site has none): its first letter.
            ZStack {
                LinearGradient(colors: [glow, glow.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                Text(item.title.prefix(1).uppercased()).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundColor(.white)
            }
        }
    }
}

/// A small capsule button for the quick row.
struct QuickChip: View {
    var symbol: String
    var title: String?
    var help: String
    var on = false
    var tint: Color = .white
    /// Studio: no capsule at rest, only a soft one under the pointer (or the accent when on).
    var flat = false
    var action: () -> Void
    @StateObject private var hover = Box(false)

    /// The ink goes by how light the fill is (WCAG relative luminance): black on light accents, white on dark ones.
    private var darkTint: Bool {
        guard let c = NSColor(tint).usingColorSpace(.sRGB) else { return false }
        func lin(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.redComponent) + 0.7152 * lin(c.greenComponent) + 0.0722 * lin(c.blueComponent) < 0.179
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                if let title { Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1) }
            }
            .foregroundColor(on ? (darkTint ? .white : .black) : .white.opacity(hover.value ? 0.95 : 0.75))
            .padding(.horizontal, title == nil ? 0 : 10)
            .frame(minWidth: 30, minHeight: 26)
            .background(Capsule().fill(on ? AnyShapeStyle(tint) : AnyShapeStyle(Color.white.opacity(hover.value ? (flat ? 0.1 : 0.16) : (flat ? 0 : 0.09)))))
            // A dark accent (black, navy) vanishes into the panel: an outline keeps "on" visible.
            .overlay(Capsule().strokeBorder(Color.white.opacity(on && darkTint ? 0.7 : 0), lineWidth: 1.2))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(hover: hover.value))
        .onHover { hover.value = $0 }
        .help(help)
    }
}

/// Mouse handling for a shelf entry in AppKit: SwiftUI's onDrag can only carry one item,
/// this starts a real dragging session with every selected entry.
final class DragSourceView: NSView, NSDraggingSource {
    var onClick: () -> Void = {}
    var onDoubleClick: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }
    var dragItems: () -> [(NSPasteboardWriting, NSImage)] = { [] }
    var menuProvider: () -> NSMenu? = { nil }
    private var down: NSEvent?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with e: NSEvent) { onHover(true) }
    override func mouseExited(with e: NSEvent) { onHover(false) }

    override func mouseDown(with e: NSEvent) {
        if e.clickCount == 2 { down = nil; onDoubleClick() } else { down = e }
    }
    override func mouseUp(with e: NSEvent) {
        if down != nil { onClick() }
        down = nil
    }
    override func mouseDragged(with e: NSEvent) {
        guard let d = down,
              hypot(e.locationInWindow.x - d.locationInWindow.x, e.locationInWindow.y - d.locationInWindow.y) > 4 else { return }
        down = nil
        let start = convert(d.locationInWindow, from: nil)
        let items = dragItems().enumerated().map { i, pair -> NSDraggingItem in
            let item = NSDraggingItem(pasteboardWriter: pair.0)
            let o = CGFloat(i) * 5  // fan the stack out a little
            item.setDraggingFrame(NSRect(x: start.x - 20 + o, y: start.y - 20 - o, width: 40, height: 40), contents: pair.1)
            return item
        }
        guard !items.isEmpty else { return }
        Shelf.draggingOut = true
        beginDraggingSession(with: items, event: e, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        // Copy out to other apps; dropping back on the notch does nothing.
        context == .outsideApplication ? [.copy, .link, .generic] : []
    }

    override func menu(for event: NSEvent) -> NSMenu? { menuProvider() }
}

struct DragSource: NSViewRepresentable {
    var onClick: () -> Void
    var onDoubleClick: () -> Void
    var onHover: (Bool) -> Void
    var dragItems: () -> [(NSPasteboardWriting, NSImage)]
    var menu: () -> NSMenu?

    func makeNSView(context: Context) -> DragSourceView { DragSourceView() }
    func updateNSView(_ v: DragSourceView, context: Context) {
        v.onClick = onClick
        v.onDoubleClick = onDoubleClick
        v.onHover = onHover
        v.dragItems = dragItems
        v.menuProvider = menu
    }
}

/// One parked entry. Click selects (drag a selected one to carry them all), double-click opens.
struct ShelfItem: View {
    let entry: ShelfEntry
    @ObservedObject var shelf: Shelf
    var big = false
    @StateObject private var hover = Box<Bool>(false)

    private var selected: Bool { shelf.selection.contains(entry.id) }
    /// The notch's own highlight (the color chosen in Appearance, else the warm candle), not the system blue.
    /// Lifted like the tabs' color, so a very dark pick still shows the selection on the black notch.
    private var mark: Color { Settings.shared.fixedAccent.map(NotchInk.legible) ?? NotchInk.candle }

    var body: some View {
        VStack(spacing: 3) {
            // A file's picture is laid out at its real size, so it stays sharp on the bigger tabbed shelf;
            // the drawn ones (link, text) only grow.
            let side: CGFloat = big ? 60 : 40
            preview
                .frame(width: entry.kind == .file ? side : 40, height: entry.kind == .file ? side : 40)
                .scaleEffect(big && entry.kind != .file ? 1.5 : 1)
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(hover.value ? 0.4 : 0.3), radius: hover.value ? 5 : 3, y: hover.value ? 2 : 1)
                .scaleEffect(hover.value && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1.04 : 1)
            // Big, a link gets one line for what it is and one for its site; small, only what it is.
            let site = big ? entry.subtitle : nil
            let font = Font.system(size: big ? 11 : 10, weight: .medium)
            // "NotchUser #142": the number is what tells two issues apart, so the name gives way, never it.
            let parts = entry.kind == .link ? ShelfLink.split(entry.title) : (head: entry.title, number: nil)
            Group {
                if let number = parts.number {
                    HStack(spacing: 0) {
                        Text(parts.head).lineLimit(1).truncationMode(.tail)
                        Text(number).lineLimit(1).fixedSize()
                    }
                } else {
                    Text(entry.title)
                        .lineLimit(big && site == nil ? 2 : 1)
                        .multilineTextAlignment(.center)
                        .truncationMode(entry.kind == .link ? .tail : .middle)
                }
            }
            .font(font)
            .foregroundColor(.white.opacity(0.82))
            .padding(.horizontal, 2)
            if let site {
                Text(site)
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 2)
                    .padding(.top, -2)
            }
        }
        .frame(width: big ? 80 : NotchState.itemW, height: big ? 96 : 66)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.white.opacity(selected ? 0.18 : hover.value ? 0.1 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(mark.opacity(selected ? 0.9 : 0), lineWidth: 1.5))
        .overlay(DragSource(
            onClick: { withAnimation(NotchMoves.touch) { shelf.toggleSelection(entry) } },
            onDoubleClick: { shelf.open(entry) },
            onHover: { hover.value = $0 },
            dragItems: { shelf.group(for: entry).map { ($0.pasteboardWriter, shelf.dragImage(for: $0)) } },
            menu: menu))
        .overlay(alignment: .topLeading) {
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.black, Color.white)
                    .offset(x: -2, y: -2)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hover.value {
                Button { withAnimation(NotchMoves.change) { shelf.remove([entry.id]) } } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, Color.black.opacity(0.65))
                }
                .buttonStyle(.plain)
                .offset(x: 2, y: -2)
                .help(L("removeFromShelf"))
                .transition(.opacity.combined(with: .scale(scale: 0.7)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: hover.value)
        .help(entry.kind == .text ? entry.value : [entry.title, entry.subtitle].compactMap { $0 }.joined(separator: " — "))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spokenName)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { shelf.open(entry) }
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }

    @ViewBuilder private var preview: some View {
        switch entry.kind {
        case .file:
            if let img = shelf.thumbnails[entry.id] { Image(nsImage: img).resizable().aspectRatio(contentMode: .fit) }
        case .link:
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.55, blue: 1), Color(red: 0.15, green: 0.35, blue: 0.9)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Image(systemName: ShelfItem.linkSymbol(ShelfLink.kind(entry.value))).font(.system(size: 16, weight: .bold)).foregroundColor(.white))
                .frame(width: 34, height: 34)
        case .text:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.white.opacity(0.92))
                .overlay(alignment: .topLeading) {
                    Text(entry.value).font(.system(size: 5.5)).foregroundColor(.black.opacity(0.75)).padding(4)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .frame(width: 32, height: 38)
        }
    }

    /// An issue, a pull request or any other page, told apart before the name is read.
    static func linkSymbol(_ kind: ShelfLink.Kind) -> String {
        switch kind {
        case .issue: return "smallcircle.filled.circle"
        case .pull: return "arrow.triangle.pull"
        case .page: return "link"
        }
    }

    private func menu() -> NSMenu {
        let group = shelf.group(for: entry)
        let many = group.count > 1
        let m = NSMenu()
        let openable = group.filter { $0.kind != .text }
        if !openable.isEmpty {
            m.addItem(ClosureMenuItem(many ? L("openN", openable.count) : L("open")) { openable.forEach(shelf.open) })
        }
        if entry.kind == .file && !many {
            let url = URL(fileURLWithPath: entry.value)
            m.addItem(ClosureMenuItem(L("showInFinder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) })
        }
        m.addItem(ClosureMenuItem(many ? L("copyN", group.count) : L(entry.kind == .text ? "copyText" : "copy")) { shelf.copy(group) })
        m.addItem(ClosureMenuItem(L("airdrop")) { shelf.airDrop(group) })
        // Convert, shrink, cut out, read, compress: the result lands on the shelf too.
        let actions = many ? [] : QuickAction.available(for: entry)
        let files = group.filter { $0.kind == .file }
        if !actions.isEmpty || !files.isEmpty {
            let quick = NSMenuItem(title: L("quickActions"), action: nil, keyEquivalent: "")
            quick.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: nil)
            let sub = NSMenu()
            for a in actions {
                let i = ClosureMenuItem(a.title) { QuickActions.run(a, on: entry, shelf: shelf) }
                i.image = NSImage(systemSymbolName: a.symbol, accessibilityDescription: nil)
                sub.addItem(i)
            }
            if !files.isEmpty {
                if !actions.isEmpty { sub.addItem(.separator()) }
                let z = ClosureMenuItem(files.count > 1 ? L("zipN", files.count) : L("zip")) { QuickActions.zip(files, shelf: shelf) }
                z.image = NSImage(systemSymbolName: "doc.zipper", accessibilityDescription: nil)
                sub.addItem(z)
            }
            quick.submenu = sub
            m.addItem(quick)
        }
        m.addItem(.separator())
        if shelf.selection.count < shelf.items.count {
            m.addItem(ClosureMenuItem(L("selectAll")) { shelf.selection = Set(shelf.items.map(\.id)) })
        }
        if !shelf.selection.isEmpty {
            m.addItem(ClosureMenuItem(L("deselect")) { shelf.selection.removeAll() })
        }
        m.addItem(.separator())
        m.addItem(ClosureMenuItem(many ? L("removeN", group.count) : L("removeFromShelf")) {
            withAnimation(NotchMoves.change) { shelf.remove(Set(group.map(\.id))) }
        })
        return m
    }
}

struct NotchView: View {
    @ObservedObject var np: NowPlaying
    @ObservedObject var ui: NotchState
    @ObservedObject var shelf: Shelf
    @ObservedObject var foco: FocoTimer
    @ObservedObject var camera: CameraMirror
    @ObservedObject var activities: Activities
    @ObservedObject var mic: MicMonitor
    @ObservedObject var lyrics = Lyrics.shared
    @ObservedObject private var updates = Updates.shared
    @ObservedObject var settings = Settings.shared
    @ObservedObject var upcoming = UpcomingEvent.shared
    /// The volume slider is out (the app icons beside it step aside).
    @StateObject private var volumeOpen = Box(false)
    @StateObject private var activityPage = Box(0)
    @StateObject private var controlsHover = Box(false)
    @StateObject private var bubbleHover = Box(false)

    private var profile: MotionProfile { settings.effectiveMotion.profile(speed: settings.motionSpeed) }

    var body: some View {
        // Minimized or in full screen, closed, it is only the hardware's black: nothing beside the camera until hovered.
        let extended = !ui.quiet && NotchState.isExtended(np: np, shelf: shelf, foco: foco, activities: activities, mic: mic)
        let closed = ui.closedSize(extended: extended)
        let conversing = ui.nusyReply != nil
        let isOpen = ui.expanded || conversing
        let open = conversing ? ui.replyLayout.size : ui.expandedSize
        let total = open.height
        let style = settings.style
        let glass = style == .glass && !conversing
        let lifted = style != .basic && !conversing
        let motion = profile
        let magnetic = !conversing && settings.magnetism && settings.effectiveMotion != .minimal
        // Magnetism: the closed notch stretches toward the cursor as it gets close. Without it, the
        // richer styles still rise a little under the mouse before opening.
        let pull = magnetic && !ui.expanded ? ui.proximity : 0
        let lift = !magnetic && lifted && ui.hovering && !ui.expanded

        ZStack(alignment: .top) {
            // Expanded: frosted glass tinted by the album art, fading into solid black
            // at the top so it still blends with the physical notch.
            if ui.expanded && !conversing {
            ZStack(alignment: .top) {
                // A notice is plain black: a cover's color behind one line only clouds it.
                let plain = ui.toast != nil
                if (settings.backdrop == .black && !glass) || plain {
                    // Black where it meets the hardware, the warmth of a dim room below it.
                    LinearGradient(colors: [.black, NotchInk.ember], startPoint: .top, endPoint: .bottom)
                } else {
                    // With no cover to take a color from, candlelight instead of gray.
                    // The cover tints the whole pane only when the music has it alone; sharing it (or out of view),
                    // candlelight, steady through track changes, and the cover's light stays behind the player.
                    PanelMaterial(glass: glass, tint: coverLight.map { $0.top == 0 && $0.bottom >= total } == true ? np.accent : NotchInk.graphite, corner: 10 + 22 * CGFloat(settings.roundness))
                    // Enough shade that gray text still reads with a white window behind.
                    Color.black.opacity(glass ? 0.5 : 0.3)
                    LinearGradient(colors: [.clear, NotchInk.graphite.opacity(ui.showMedia ? 0.03 : 0.05)], startPoint: .center, endPoint: .bottom)
                }
                if settings.backdrop == .aurora, !plain {
                    Aurora(color: np.accent).opacity(0.6).transition(.opacity)
                }
                if settings.backdrop == .album, !plain, let light = coverLight, let art = np.artwork {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: open.width, height: total)
                        .blur(radius: 50)
                        .saturation(glass ? 1.5 : 1)
                        // A bright cover shows fainter: the text over it stays legible.
                        .opacity(CoverShade.opacity(base: glass ? 0.55 : 0.4, luminance: CoverShade.luminance(art)))
                        // Sharing the panel, the light stays behind the player: gone before the agents' rows,
                        // the shelf or the shortcuts.
                        .mask(coverMask(light, total: total))
                        .transition(.opacity)
                }
                // The lyrics' glow goes with the lyrics: only where the player (that shows them) is in view.
                if ui.lyricsMode && settings.lyricsEnabled, let light = coverLight {
                    LinearGradient(colors: [.clear, np.accent.opacity(0.5)], startPoint: .top, endPoint: .bottom)
                        .frame(height: light.bottom - light.top)
                        .padding(.top, light.top)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .mask(coverMask(light, total: total))
                        .transition(.opacity)
                }
                if style == .elevated {
                    // Light falling on a raised surface: a little brighter at the top.
                    LinearGradient(colors: [.white.opacity(0.06), .clear], startPoint: .top, endPoint: .center)
                }
                if glass, !plain {
                    // A sheen from above, like light on a pane of glass.
                    LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.03), .clear], startPoint: .top, endPoint: .bottom)
                    // Not under a question, a message or the lyrics: they sit where the waves flow.
                    // With tabs, only under the music and ending above the bar: not behind the files or the tabs.
                    let paged = ui.paged && ui.result == nil && ui.plan == nil
                    if ui.showMedia && !ui.mirrorOn && ui.question == nil && ui.toast == nil && !(ui.lyricsMode && settings.lyricsEnabled)
                        && !(paged && ui.currentPage != .main) {
                        FlowingWaves(playing: np.isPlaying, color: np.accent)
                            .frame(height: 100)
                            .padding(.bottom, paged ? NotchState.tabsHeight + NotchState.bottomPad - 8 : 0)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .transition(.opacity)
                    }
                }
                LinearGradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: ui.notchH / total),
                    // A short fade: enough to meet the hardware, without a dark cap over the content.
                    .init(color: .black.opacity(0), location: (ui.notchH + 16) / total),
                ], startPoint: .top, endPoint: .bottom)
            }
            .frame(width: open.width, height: total)
            .transition(.opacity)
            }

            // Collapsed: pure black, it has to look like part of the hardware.
            Color.black.opacity(conversing || !ui.expanded ? 1 : 0)
            if conversing {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: ui.notchH / max(1, total)), .init(color: NotchInk.ember, location: 1)],
                               startPoint: .top, endPoint: .bottom).transition(.opacity)
            }

            if let text = ui.nusyReply {
                conversation(text).transition(.opacity)
            } else if ui.expanded {
                glassGroup(glass) { expanded }.transition(.asymmetric(insertion: contentInsertion(lifted: lifted),
                                                removal: .opacity.animation(.easeOut(duration: 0.12))))
            } else if extended {
                collapsed.transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .modifier(NotchFrame(progress: isOpen ? 1 : 0, closed: closed, open: open, ooze: motion.ooze,
                             scale: conversing ? 1 : CGFloat(min(max(settings.notchScale, 0.85), Double(NotchState.maxScale))), glass: glass,
                             roundness: CGFloat(settings.roundness), waiting: activities.waiting, sweep: ui.sweep, sweepColor: ui.sweepColor,
                             effects: !conversing && !(ui.quiet && !isOpen) && settings.eventEffects && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
        .simultaneousGesture(TapGesture().onEnded { ui.onOpen?() }, including: settings.openOnClick && !isOpen ? .all : .subviews)
        .accessibilityAction(named: Text(L("openNotch"))) { ui.onOpen?() }
        // A ring spreads out of the notch when something arrives (Fluid and Lively).
        .background(alignment: .top) {
            if motion.ripple && !ui.expanded && !conversing && !ui.quiet {
                Ripple(trigger: ui.pulse, color: ui.pulseColor, size: closed)
            }
        }
        // Elevated and Glass: while playing, a soft light in the album's color under the closed notch.
        .background(alignment: .bottom) {
            Capsule()
                .fill(np.accent)
                .frame(width: closed.width * 0.42, height: 2)
                .blur(radius: 3)
                .offset(y: 2)
                // A hint of light, not a smear over the window below.
                .opacity(lifted && np.isPlaying && !ui.expanded && !conversing && !ui.quiet ? 0.35 : 0)
                .animation(.easeInOut(duration: 0.4), value: np.isPlaying)
                .allowsHitTesting(false)
        }

        // One drop target for the whole notch: where the item is let go decides shelf or shortcut.
        .coordinateSpace(name: "notchDrop")
        .onDrop(of: Shelf.dropTypes, delegate: NotchDrop(ui: ui, shelf: shelf))
        .scaleEffect(x: ui.bump && !conversing ? motion.bump.width : 1, y: ui.bump && !conversing ? motion.bump.height : 1, anchor: .top)
        .animation(.spring(response: 0.22, dampingFraction: motion.bumpDamping), value: ui.bump)
        .scaleEffect(x: lift ? 1.04 : 1 + 0.045 * pull, y: lift ? 1.12 : 1 + 0.18 * pull, anchor: .top)
        .animation(NotchMoves.pop, value: lift)
        .animation(NotchMoves.touch, value: pull)
        // Halo in the album's color, then the drop shadow (two layers when elevated: close and ambient).
        .shadow(color: (ui.showMedia ? np.accent : .white).opacity(ui.expanded ? (glass ? 0.3 : lifted ? 0.22 : 0.18) : 0),
                radius: ui.expanded ? (lifted ? 32 : 24) : 0)
        .shadow(color: .black.opacity(ui.expanded || lift || pull > 0.3 ? 0.45 : 0),
                radius: ui.expanded ? (lifted ? 10 : 18) : lift || pull > 0.3 ? 6 : 0,
                y: ui.expanded ? (lifted ? 5 : 8) : lift || pull > 0.3 ? 3 : 0)
        .shadow(color: .black.opacity(lifted && ui.expanded ? 0.35 : 0), radius: lifted && ui.expanded ? 36 : 0,
                y: lifted && ui.expanded ? 20 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .animation(motion.open, value: ui.expanded)
        .animation(.easeOut(duration: 0.12), value: conversing)
        .animation(conversing ? .easeOut(duration: 0.12) : motion.resize, value: ui.nusyReply)
        .animation(motion.resize, value: extended)
        .animation(motion.resize, value: ui.expandedSize.height)
        .animation(motion.resize, value: settings.sideScale)
        // Each new line: the chin stretches or shrinks to it, the words cross-fade.
        .animation(motion.resize, value: ui.lyric)
        .animation(.easeInOut(duration: 0.5), value: np.accent)
    }

    /// The sites at the end of an answer, as links.
    private static func linked(_ text: String, _ sources: [NusySource]) -> AttributedString {
        var a = AttributedString()
        let lines = NusyReplyLayout.roles(text)
        for (n, l) in lines.enumerated() {
            if l.role == .only, let r = NusyReplyLayout.result(l.line) {
                var head = AttributedString(r.head + " = ")
                head.font = Font(NusyReplyLayout.font(.only))
                head.foregroundColor = NotchInk.text.opacity(0.7)
                var value = AttributedString(r.value + (n < lines.count - 1 ? "\n" : ""))
                value.font = Font(NusyReplyLayout.resultFont)
                value.foregroundColor = NotchInk.text
                a += head; a += value
                continue
            }
            var piece = AttributedString(l.line + (l.role == .lead ? " " : n < lines.count - 1 ? "\n" : ""))
            piece.font = Font(NusyReplyLayout.font(l.role))
            piece.foregroundColor = NotchInk.text.opacity(l.role == .body ? 0.78 : l.role == .caption ? 0.55 : 1)
            a += piece
        }
        for s in sources {
            guard let r = a.range(of: s.host, options: .backwards) else { continue }
            a[r].link = s.url
            a[r].underlineStyle = .single
        }
        return a
    }

    /// One content row inside the same NotchFrame, below the hardware camera area.
    private func conversation(_ text: String) -> some View {
        let layout = ui.replyLayout
        return HStack(alignment: .top, spacing: 12) {
            // As it is everywhere else: the one talking is the one you know.
            NusyView(theme: settings.nusyTheme, motion: settings.nusyMotion, follow: false, height: 19, clickable: true)
                .frame(width: 36, height: 24)
                // Still listening: go on without calling.
                .overlay(alignment: .bottom) {
                    if ui.nusyHearing { HearingDots().offset(y: 10).transition(.opacity).help(L("stillListening")) }
                }
            ScrollView(.vertical) {
                Text(Self.linked(text, ui.nusySources))
                    .tint(NotchInk.text.opacity(0.75))
                    .environment(\.openURL, OpenURLAction { NSWorkspace.shared.open($0); NusyBubble.shared.closeByClick(); return .handled })
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .frame(width: layout.textWidth, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .scrollIndicators(.hidden)
            .frame(width: layout.textWidth, height: layout.viewportHeight)
            .overlay(alignment: .bottomLeading) {
                if !ui.nusyActions.isEmpty {
                    NusyActionRow(actions: ui.nusyActions).fixedSize().offset(y: NusyReplyLayout.buttonsHeight).transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, layout.textTop)
        .padding(.bottom, 20)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { NusyBubble.shared.closeByClick() }
        // Under the pointer, a visible way out (the whole bubble also closes on a click).
        .overlay(alignment: .topTrailing) {
            if bubbleHover.value {
                Button { NusyBubble.shared.closeByClick() } label: {
                    Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 14).padding(.top, layout.textTop - 2)
                .accessibilityHidden(true)   // the bubble's own close action already speaks for it
                .transition(.opacity)
            }
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { bubbleHover.value = h } }
        .help(L("bubbleClose"))
        .accessibilityAction(named: Text(L("bubbleClose"))) { NusyBubble.shared.closeByClick() }
    }

    /// The open panel's content: out of a blur in the richer styles and motions, a plain fade in Minimal.
    private func contentInsertion(lifted: Bool) -> AnyTransition {
        let motion = settings.effectiveMotion
        if motion == .minimal { return AnyTransition.opacity.animation(.easeOut(duration: 0.15)) }
        let delay = profile.contentDelay
        if lifted || motion != .calm {
            return AnyTransition.modifier(active: Materialize(amount: 1), identity: Materialize(amount: 0))
                .animation(NotchMoves.settle.delay(delay))
        }
        return AnyTransition.opacity.combined(with: .scale(scale: 0.9, anchor: .top))
            .animation(NotchMoves.change.delay(delay))
    }

    /// Glass pieces close to each other are drawn as one sheet, and blend as they come and go.
    @ViewBuilder private func glassGroup<Content: View>(_ glass: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        if glass, #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 14) { content() }
        } else {
            content()
        }
    }

    /// One side of the closed notch while music plays.
    @ViewBuilder private func closedSlot(_ slot: Settings.ClosedSlot) -> some View {
        switch slot {
        case .cover:
            // Paused, the cover rests dimmer: playing or not reads at a glance from the closed notch.
            Artwork(image: np.artwork, size: ui.notchH - 12)
                .opacity(np.isPlaying ? 1 : 0.55)
                .saturation(np.isPlaying ? 1 : 0.35)
                .animation(.easeInOut(duration: 0.35), value: np.isPlaying)
        case .wave: musicIndicator(width: ClosedSide.wave(side: ui.side, notchH: ui.notchH))
        case .clock:
            TimelineView(.everyMinute) { ctx in
                Text(ctx.date, format: .dateTime.hour().minute())
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white.opacity(0.9))
                    .fixedSize()
            }
        case .none: EmptyView()
        }
    }

    private var micShown: Bool { mic.shown }

    enum NusySpot { case left, right, none }

    /// Where Nusy sits now. It gives way to what matters (a timer, an agent waiting or at work, the
    /// shelf, the mic) and comes back when its side is free.
    private var nusySpot: NusySpot {
        guard settings.nusyFaceInNotch else { return .none }
        let activity = activities.items.first
        let leftBusy = !np.hasMedia && (foco.session != nil || activity != nil || !shelf.isEmpty || micShown)
        let rightBusy = foco.session != nil || upcoming.soon != nil || activity?.state == .waiting || (np.hasMedia && activity?.state == .running)
            || (!np.hasMedia && (activity != nil || !shelf.isEmpty))
        switch settings.nusySide {
        case .left: return leftBusy ? .none : .left
        case .right: return rightBusy ? .none : .right
        case .auto:
            // With music it never covers the album: only a side showing the waves, the clock or nothing.
            let leftFree = !leftBusy && !(np.hasMedia && settings.closedLeft == .cover)
            let rightFree = !rightBusy && !(np.hasMedia && settings.closedRight == .cover)
            return rightFree ? .right : (leftFree ? .left : .none)
        }
    }

    private var nusy: some View {
        NusyView(theme: settings.nusyTheme, motion: settings.nusyMotion, follow: settings.nusyFollow, height: (ui.notchH * 0.5).rounded(), clickable: true)
            .help(settings.nusyClick ? L("nusyClickHelp") : "")
            .transition(.opacity)
    }

    /// Left: what's running, else what's playing, else the Foco phase, else the shelf, else the mic.
    /// Right: the activity's progress, the Foco countdown, the waveform, then the shelf count.
    private var collapsed: some View {
        // Left: what's playing, else the Foco phase, else a live activity, else the shelf, else the mic.
        // Right: the Foco countdown, then a question waiting for you, the waveform, the activity's
        // clock, and last the shelf count.
        let activity = activities.items.first
        let spot = nusySpot
        return HStack {
            if spot == .left {
                nusy
            } else if np.hasMedia {
                closedSlot(settings.closedLeft)
                    // Something finished: a dot in its color (what's running is on the right).
                    .overlay(alignment: .bottomTrailing) {
                        if let activity, activity.finished {
                            Circle().fill(activity.color).frame(width: 7, height: 7)
                                .overlay(Circle().stroke(Color.black, lineWidth: 1.5))
                                .offset(x: 2, y: 2)
                                .transition(.scale)
                        }
                    }
            } else if let s = foco.session {
                Image(systemName: foco.symbol)
                    .font(.system(size: 12, weight: .bold)).foregroundColor(foco.color)
                    .id(s.isBreak)
            } else if let activity {
                ActivityBadge(item: activity, size: ui.notchH - 12)
            } else if !shelf.isEmpty {
                Image(systemName: "tray.full.fill").font(.system(size: 12, weight: .semibold))
            } else if micShown {
                Image(systemName: mic.muted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(mic.muted ? .red : .orange)
            }
            Spacer()
            if spot == .right {
                nusy
            } else if foco.session != nil {
                HStack(spacing: 3) {
                    // With music the cover is on the left: say here that these numbers are a timer.
                    if np.hasMedia {
                        Image(systemName: foco.symbol).font(.system(size: 9.5, weight: .bold)).foregroundColor(foco.color.opacity(0.85))
                    }
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(FocoTimer.clock(foco.remaining(at: ctx.date)))
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundColor(foco.color)
                            .fixedSize()
                    }
                }
            } else if let activity, activity.state == .waiting {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 12, weight: .bold)).foregroundColor(activity.color)
                    .symbolEffect(.bounce, value: activity.question)
            } else if upcoming.soon != nil {
                // A calendar event starts in ten minutes or less: how long, in its calendar's color.
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    if let soon = upcoming.current(at: ctx.date), let min = MeetingLink.minutesLeft(until: soon.start, now: ctx.date) {
                        HStack(spacing: 3) {
                            Image(systemName: soon.link != nil ? "video.fill" : "calendar")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(L("eventMinutes", min))
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        }
                        .foregroundColor(soon.color ?? .white.opacity(0.9))
                        .fixedSize()
                        .help(soon.title)
                        .accessibilityLabel(L("nextEventIn", min, soon.title))
                    }
                }
            } else if np.hasMedia, let activity, activity.state == .running {
                ActivityBadge(item: activity, size: ui.notchH - 14)
                    .transition(.scale.combined(with: .opacity))
            } else if np.hasMedia {
                closedSlot(settings.closedRight)
            } else if let activity {
                ActivityClock(item: activity)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundColor(activity.color)
                .fixedSize()
            } else if !shelf.isEmpty {
                Text("\(shelf.items.count)").font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
        }
        .foregroundColor(.white.opacity(0.8))
        .animation(.easeInOut(duration: 0.35), value: nusySpot)
        .padding(.horizontal, ClosedSide.padding(side: ui.side, notchH: ui.notchH))
        .frame(width: ui.notchW + ui.side * 2, height: ui.notchH)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .top) {
            if let line = ui.lyric {
                lyricLine(line).offset(y: ui.notchH - 3)
            }
        }
        // Singing: the album's color glows up from the bottom of the pill.
        .background(alignment: .bottom) {
            if ui.lyric != nil {
                LinearGradient(colors: [.clear, np.accent.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                    .frame(height: ui.notchH + NotchState.lyricHeight)
                    .offset(y: NotchState.lyricHeight)
                    .transition(.opacity)
            }
        }
    }

    /// The line being sung, in the album's light: each new one rises in from below.
    private func lyricLine(_ line: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "music.note").font(.system(size: 11, weight: .bold)).foregroundColor(.white.opacity(0.85))
            Text(line)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .id(line)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)),
                                        removal: .opacity.combined(with: .offset(y: -8))))
        }
        .padding(.horizontal, 18)
        .frame(height: NotchState.lyricHeight)
    }

    /// Bars that dance with the music, or a flowing wave in the Glass style.
    @ViewBuilder private func musicIndicator(width: CGFloat = 26) -> some View {
        // A pale cover gives a pale accent: kept bright enough to see on the dark panel.
        if settings.style == .glass {
            MiniWave(playing: np.isPlaying, color: NotchInk.legible(np.accent), width: width)
        } else {
            Waveform(playing: np.isPlaying, color: NotchInk.legible(np.accent), glow: settings.style == .elevated)
        }
    }

    /// App icons of every source; tap one to show it, tap the shown one to open the app.
    private var sourceSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(np.switchable, id: \.bundleID) { s in
                let selected = s.bundleID == np.bundleID
                Button {
                    selected ? np.openPlayer() : np.select(s.bundleID)
                } label: {
                    Group {
                        if let icon = appIcon(s.bundleID) { Image(nsImage: icon).resizable() }
                        else { Image(systemName: "music.note") }
                    }
                    .frame(width: 18, height: 18)
                    // The other sources step back, but still read as apps, not as broken icons.
                    .opacity(selected ? 1 : 0.62)
                    .grayscale(selected ? 0 : 0.5)
                    .overlay(alignment: .bottomTrailing) {
                        if s.playing && !selected {
                            Circle().fill(Color.green).frame(width: 5, height: 5).offset(x: 1, y: 1)
                        }
                    }
                    .frame(width: 24, height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle(hover: false))
                .help(selected ? L("openApp", appName(s.bundleID)) : L("showApp", appName(s.bundleID)))
            }
        }
        .animation(NotchMoves.change, value: np.bundleID)
    }

    // MARK: Sections

    private var hairline: some View {
        Rectangle()
            .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.14), .white.opacity(0)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(height: 1)
            .padding(.vertical, (NotchState.separator - 1) / 2)
    }

    private var focusSection: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            if let s = foco.session {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.15), lineWidth: 3.5)
                        Circle().trim(from: 0, to: foco.progress(at: ctx.date))
                            .stroke(foco.color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .shadow(color: foco.color.opacity(0.5), radius: 3)
                        Image(systemName: foco.symbol)
                            .font(.system(size: 11, weight: .bold)).foregroundColor(foco.color)
                    }
                    .frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(foco.isOwn ? L("timer") : s.isBreak ? L("break") : L("focusCycle", s.cycle, s.totalCycles))
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                        if !s.intention.isEmpty {
                            Text(s.intention).font(.system(size: 11.5)).foregroundColor(.white.opacity(0.55))
                        }
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(FocoTimer.clock(foco.remaining(at: ctx.date)))
                        .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(.white)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.easeOut(duration: 0.3), value: Int(foco.remaining(at: ctx.date)))
                    if foco.isOwn {
                        ControlButton(symbol: "xmark", size: 10, color: .white.opacity(0.58), box: 24) {
                            withAnimation(NotchMoves.change) { foco.stopOwn() }
                        }
                        .help(L("timerCancel"))
                    }
                }
            }
        }
        .frame(height: NotchState.focusHeight)
        .contentShape(Rectangle())
        .onTapGesture { foco.open() }
        .help(foco.isOwn ? "" : L("openFoco"))
    }

    private var mediaSection: some View {
        ZStack {
            if ui.lyricsMode && settings.lyricsEnabled && !ui.demoPlayer {
                lyricsPlayer.transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            } else {
                // Leaving the lyrics goes back to the layout chosen in Settings.
                Group {
                    switch settings.playerLayout {
                    case .studio: studioPlayer
                    case .cinematic: cinematicPlayer
                    case .classic: fullPlayer
                    }
                }
                .id(settings.playerLayout)
                .transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            }
        }
        .animation(NotchMoves.settle, value: ui.lyricsMode)
        // Changing layout: a short cross-fade in place, the music playing on as it was.
        .animation(.easeInOut(duration: 0.3), value: settings.playerLayout)
        .frame(height: NotchState.mediaHeight)
    }

    private var lyricsButton: some View {
        ControlButton(symbol: ui.lyricsMode ? "quote.bubble.fill" : "quote.bubble", size: 15,
                      color: ui.lyricsMode ? np.accent : .white.opacity(0.7), box: 34) { ui.lyricsMode.toggle() }
            .help(L("lyrics"))
    }

    /// Lyrics view: a small player on the left, the words scrolling on the right.
    private var lyricsPlayer: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Artwork(image: np.artwork, size: 44)
                        .shadow(color: np.accent.opacity(0.45), radius: 10, y: 3)
                        .onTapGesture { np.openPlayer() }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(np.title).font(.system(size: 13.5, weight: .semibold)).foregroundColor(.white)
                        Text(np.artist).font(.system(size: 11.5, weight: .medium)).foregroundColor(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                }
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !np.isPlaying)) { ctx in
                    let pos = np.currentPosition(at: ctx.date)
                    HStack(spacing: 7) {
                        Text(fmt(pos))
                        ProgressBar(fraction: np.duration > 0 ? pos / np.duration : 0, tint: np.accent) { np.seek(to: $0 * np.duration) }
                        Text("-" + fmt(max(np.duration - pos, 0)))
                    }
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundColor(.white.opacity(0.5))
                }
                HStack(spacing: 0) {
                    lyricsButton
                    Spacer(minLength: 0)
                    ControlButton(symbol: "backward.fill", size: 14, box: 32) { np.previous() }
                    ControlButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 19, box: 36) { np.playPause() }
                    ControlButton(symbol: "forward.fill", size: 14, box: 32) { np.next() }
                    Spacer(minLength: 0)
                }
                .disabled(!np.canControl)
            }
            .frame(width: 188)
            LyricsColumn(lyrics: lyrics, accent: np.accent)
        }
    }

    /// The song in view, or the Settings preview's example when nothing plays.
    private var track: PlayerTrack {
        if ui.demoPlayer && !np.hasMedia { return .demo(accent: settings.fixedAccent) }
        return PlayerTrack(title: np.title, artist: np.artist, artwork: np.artwork, accent: np.accent,
                           duration: np.duration, playing: np.isPlaying)
    }
    private func position(_ t: PlayerTrack, at date: Date) -> Double {
        t.demo ? DemoTrack.position : np.currentPosition(at: date)
    }

    // Shared by Studio and Cinematic: what each source can do decides what is there; what it can't is
    // a dimmed glyph in the same place, so nothing shifts.
    @ViewBuilder private func likeButton(size: CGFloat, box: CGFloat, demo: Bool) -> some View {
        if np.canLike && !demo {
            ControlButton(symbol: np.liked ? "heart.fill" : "heart", size: size,
                          color: np.liked ? .pink : .white.opacity(0.78), box: box) { np.setLiked() }
                .help(L(np.liked ? "unlikeSong" : "likeSong"))
                .accessibilityLabel(L(np.liked ? "unlikeSong" : "likeSong"))
        } else if demo {
            ControlButton(symbol: "heart", size: size, color: .white.opacity(0.78), box: box) {}.disabled(true)
        }
    }
    @ViewBuilder private func shuffleButton(size: CGFloat, box: CGFloat, accent: Color, demo: Bool) -> some View {
        if let on = demo ? false : np.current?.shuffle {
            let blocked = np.current?.modesAllowed == false
            ControlButton(symbol: "shuffle", size: size, color: on ? accent : .white.opacity(0.62), box: box) { np.setShuffle() }
                .modifier(ActiveDot(on: on, color: accent))
                .disabled(blocked || demo)
                .opacity(blocked ? 0.4 : 1)
                .help(L(blocked ? "spotifyBlocked" : on ? "shuffleOff" : "shuffleOn"))
                .accessibilityLabel(L(on ? "shuffleOff" : "shuffleOn"))
        } else {
            Image(systemName: "shuffle").font(.system(size: size, weight: .semibold)).foregroundColor(.white.opacity(0.2))
                .frame(width: box, height: box).accessibilityHidden(true)
        }
    }
    @ViewBuilder private func repeatButton(size: CGFloat, box: CGFloat, accent: Color, demo: Bool) -> some View {
        if let mode = demo ? .off : np.current?.repeating {
            let blocked = np.current?.modesAllowed == false
            ControlButton(symbol: mode == .one ? "repeat.1" : "repeat", size: size, color: mode == .off ? .white.opacity(0.62) : accent, box: box) { np.setRepeat() }
                .modifier(ActiveDot(on: mode != .off, color: accent))
                .disabled(blocked || demo)
                .opacity(blocked ? 0.4 : 1)
                .help(L(blocked ? "spotifyBlocked" : mode == .off ? "repeatOn" : mode == .all && np.repeatsOne ? "repeatOne" : "repeatOff"))
                .accessibilityLabel(L(mode == .off ? "repeatOn" : mode == .all && np.repeatsOne ? "repeatOne" : "repeatOff"))
        } else {
            Image(systemName: "repeat").font(.system(size: size, weight: .semibold)).foregroundColor(.white.opacity(0.2))
                .frame(width: box, height: box).accessibilityHidden(true)
        }
    }

    /// Studio: the cover big on the left; title, a wave for progress and the controls beside it.
    private var studioPlayer: some View {
        let t = track
        let accent = NotchInk.legible(t.accent)
        let cover = PlayerLayout.studioCover
        return HStack(alignment: .center, spacing: 16) {
            StudioCover(image: t.artwork, size: cover, accent: t.accent, playing: t.playing, lifted: settings.style != .basic)
                .onTapGesture { if !t.demo { np.openPlayer() } }
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(L("openApp", appName(np.bundleID ?? "")))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 2) {
                    VStack(alignment: .leading, spacing: 1) {
                        Marquee(text: t.title, font: .system(size: 17, weight: .bold), color: NotchInk.text, height: 21, rolling: true)
                        Marquee(text: t.artist, font: .system(size: 13, weight: .medium), color: .white.opacity(0.62), height: 17)
                    }
                    .shadow(color: .black.opacity(settings.style == .glass ? 0.45 : 0), radius: 2, y: 1)
                    .id(t.key)
                    .transition(.opacity)
                    Spacer(minLength: 6)
                    if settings.lyricsEnabled && !t.demo { lyricsButton.frame(height: 30).padding(.top, -4) }
                    likeButton(size: 16, box: 30, demo: t.demo).padding(.top, -4)
                    if !t.demo { sourceSwitcher.padding(.top, -4).padding(.trailing, -3) }
                }
                .frame(height: 40, alignment: .top)
                .animation(.easeInOut(duration: 0.3), value: t.key)
                Spacer(minLength: 0)
                // 20 updates a second while playing, so the played part glides.
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !t.playing || t.demo)) { ctx in
                    let pos = position(t, at: ctx.date)
                    StudioWave(track: t.key, fraction: PlayerClock.fraction(position: pos, duration: t.duration), position: pos,
                               duration: t.duration, accent: accent, enabled: !t.demo && t.duration > 0 && np.canControl) { np.seek(to: $0 * t.duration) }
                }
                .frame(height: 34)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    shuffleButton(size: 13, box: 28, accent: accent, demo: t.demo)
                    Spacer(minLength: 2)
                    ControlButton(symbol: "backward.fill", size: 17, box: 32) { np.previous() }
                    Spacer(minLength: 2)
                    ControlButton(symbol: t.playing ? "pause.fill" : "play.fill", size: 25, box: 36) { np.playPause() }
                    Spacer(minLength: 2)
                    ControlButton(symbol: "forward.fill", size: 17, box: 32) { np.next() }
                    Spacer(minLength: 2)
                    repeatButton(size: 13, box: 28, accent: accent, demo: t.demo)
                    Spacer(minLength: 2)
                    VolumeControl(open: volumeOpen, sliderWidth: 58)
                        .padding(.trailing, -4)
                }
                .frame(height: 30)
                .onAppear { np.refreshModes() }
                .disabled(!np.canControl || t.demo)
                .opacity(np.canControl || t.demo ? 1 : 0.35)
                .help(np.canControl || t.demo ? "" : L("openToControl", appName(np.bundleID ?? "")))
                .animation(NotchMoves.change, value: volumeOpen.value)
            }
            .frame(height: cover)
        }
        .frame(maxHeight: .infinity)
    }

    /// Cinematic: a wide picture made from the cover, a big title over the dark side, the play button on a disc.
    private var cinematicPlayer: some View {
        let t = track
        let accent = NotchInk.legible(t.accent)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Marquee(text: t.title, font: .system(size: 21, weight: .bold), color: NotchInk.text, height: 26, rolling: true)
                    HStack(spacing: 6) {
                        Text(t.artist)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .help(t.artist)
                        if !t.demo { sourceSwitcher.scaleEffect(0.92, anchor: .leading) }
                    }
                }
                .frame(maxWidth: 250, alignment: .leading)
                .shadow(color: .black.opacity(0.55), radius: 6, y: 1)
                .id(t.key)
                .transition(.opacity.combined(with: .offset(y: 4)))
                Spacer(minLength: 0)
            }
            .frame(height: 70)
            .animation(.easeInOut(duration: 0.35), value: t.key)
            // The picture runs to the panel's right edge and up to the camera's band.
            .background(alignment: .topTrailing) {
                CinematicArt(image: t.artwork, accent: t.accent, key: t.key, lead: ui.notchH)
                    .frame(width: 300, height: 104 + ui.notchH)
                    .offset(x: NotchState.hPad, y: -NotchState.topPad - ui.notchH)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !t.playing || t.demo)) { ctx in
                let pos = position(t, at: ctx.date)
                CineProgress(fraction: PlayerClock.fraction(position: pos, duration: t.duration), position: pos, duration: t.duration,
                             enabled: !t.demo && t.duration > 0 && np.canControl) { np.seek(to: $0 * t.duration) }
            }
            .frame(height: 20)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    likeButton(size: 17, box: 32, demo: t.demo)
                    if settings.lyricsEnabled && !t.demo { lyricsButton }
                }
                .padding(.leading, -8)
                .frame(width: 84, alignment: .leading)
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    shuffleButton(size: 14, box: 30, accent: accent, demo: t.demo)
                    ControlButton(symbol: "backward.fill", size: 18, box: 34) { np.previous() }
                    PlayDisc(playing: t.playing, size: 40) { np.playPause() }
                    ControlButton(symbol: "forward.fill", size: 18, box: 34) { np.next() }
                    repeatButton(size: 14, box: 30, accent: accent, demo: t.demo)
                }
                .onAppear { np.refreshModes() }
                .disabled(!np.canControl || t.demo)
                .opacity(np.canControl || t.demo ? 1 : 0.35)
                .help(np.canControl || t.demo ? "" : L("openToControl", appName(np.bundleID ?? "")))
                Spacer(minLength: 0)
                VolumeControl(open: volumeOpen, sliderWidth: 52)
                    .padding(.trailing, -4)
                    .frame(width: 84, alignment: .trailing)
                    .disabled(t.demo)
            }
            .frame(height: 42)
            .animation(NotchMoves.change, value: volumeOpen.value)
        }
    }

    private var fullPlayer: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                Artwork(image: np.artwork, size: 56)
                    // Richer styles: the cover sits back a little while paused, like Apple Music.
                    .scaleEffect(settings.style != .basic && !np.isPlaying ? 0.9 : 1)
                    .shadow(color: np.accent.opacity(settings.style != .basic && np.isPlaying ? 0.5 : 0.35),
                            radius: settings.style != .basic && np.isPlaying ? 14 : 10, y: 3)
                    .animation(NotchMoves.pop, value: np.isPlaying)
                    .modifier(Tilt(enabled: settings.style != .basic, size: 56))
                    .onTapGesture { np.openPlayer() }
                VStack(alignment: .leading, spacing: 2) {
                    // A long title reads itself once when it comes in (a few passes, then it rests; hover rolls it again).
                    Marquee(text: np.title, font: .system(size: 15, weight: .semibold), color: .white, height: 19, rolling: true)
                    Marquee(text: np.artist, font: .system(size: 13, weight: .medium), color: .white.opacity(0.65), height: 17)
                }
                // Glass lets the background through, so the text gets a soft shadow to stay readable.
                .shadow(color: .black.opacity(settings.style == .glass ? 0.45 : 0), radius: 2, y: 1)
                .id(np.title + np.artist)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                Spacer(minLength: 8)
                musicIndicator()
            }
            .animation(.easeInOut(duration: 0.3), value: np.title + np.artist)
            // 20 updates a second while playing, so the bar glides instead of stepping.
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !np.isPlaying)) { ctx in
                let pos = np.currentPosition(at: ctx.date)
                HStack(spacing: 10) {
                    Text(fmt(pos)).frame(width: 34, alignment: .leading)
                    ProgressBar(fraction: np.duration > 0 ? pos / np.duration : 0, tint: np.accent) { np.seek(to: $0 * np.duration) }
                    Text("-" + fmt(max(np.duration - pos, 0))).frame(width: 38, alignment: .trailing)
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundColor(.white.opacity(0.6))
            }
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    if np.canLike {
                        ControlButton(symbol: np.liked ? "heart.fill" : "heart", size: 16,
                                      color: np.liked ? .pink : .white.opacity(0.7), box: 34) { np.setLiked() }
                            .help(L(np.liked ? "unlikeSong" : "likeSong"))
                            .accessibilityLabel(L(np.liked ? "unlikeSong" : "likeSong"))
                    }
                    if settings.lyricsEnabled { lyricsButton }
                }
                // The glyphs line up with the cover and the time above them, not their invisible boxes.
                .padding(.leading, -9)
                .frame(width: 106, alignment: .leading)
                Spacer()
                HStack(spacing: 0) {
                    if let on = np.current?.shuffle {
                        ControlButton(symbol: "shuffle", size: 13, color: on ? np.accent : .white.opacity(0.5), box: 32) { np.setShuffle() }
                            .disabled(np.current?.modesAllowed == false)
                            .opacity(np.current?.modesAllowed == false ? 0.4 : 1)
                            .help(L(np.current?.modesAllowed == false ? "spotifyBlocked" : on ? "shuffleOff" : "shuffleOn"))
                            .accessibilityLabel(L(on ? "shuffleOff" : "shuffleOn"))
                    }
                    ControlButton(symbol: "backward.fill", size: 18, box: 36) { np.previous() }
                    ControlButton(symbol: np.isPlaying ? "pause.fill" : "play.fill", size: 26) { np.playPause() }
                        .padding(.horizontal, 3)
                    ControlButton(symbol: "forward.fill", size: 18, box: 36) { np.next() }
                    if let mode = np.current?.repeating {
                        ControlButton(symbol: mode == .one ? "repeat.1" : "repeat", size: 13, color: mode == .off ? .white.opacity(0.5) : np.accent, box: 32) { np.setRepeat() }
                            .disabled(np.current?.modesAllowed == false)
                            .opacity(np.current?.modesAllowed == false ? 0.4 : 1)
                            .help(L(np.current?.modesAllowed == false ? "spotifyBlocked" : mode == .off ? "repeatOn" : mode == .all && np.repeatsOne ? "repeatOne" : "repeatOff"))
                            .accessibilityLabel(L(mode == .off ? "repeatOn" : mode == .all && np.repeatsOne ? "repeatOne" : "repeatOff"))
                    }
                }
                .onAppear { np.refreshModes() }
                .padding(.horizontal, settings.style == .basic ? 0 : 6)
                // Light at rest, so it doesn't outweigh the title; the full surface comes up under the pointer.
                .modifier(ControlsPod(style: settings.style, lit: controlsHover.value))
                .onHover { controlsHover.value = $0 }
                .animation(.easeOut(duration: 0.18), value: controlsHover.value)
                // The system only lets us control the app it is currently reporting.
                .disabled(!np.canControl)
                .opacity(np.canControl ? 1 : 0.35)
                .help(np.canControl ? "" : L("openToControl", appName(np.bundleID ?? "")))
                Spacer()
                HStack(spacing: 0) {
                    VolumeControl(open: volumeOpen)
                    if !volumeOpen.value { sourceSwitcher.transition(.opacity) }
                }
                .padding(.trailing, -3)
                .frame(width: 106, alignment: .trailing)
                .animation(NotchMoves.change, value: volumeOpen.value)
            }
        }
    }

    /// While something is carried in: one surface split in two, "Shelf" on the left and "Make a shortcut"
    /// on the right (with shortcuts on). Both names stay up the whole time; the one under the item
    /// lights up with a solid outline and a fill, and says what letting go does. The split is the
    /// same line NotchDrop uses, anywhere in the notch, so what is lit is what happens.
    /// Where the cover's light may be, from this height down; nil where the music isn't in view.
    /// Alone, the music colors the whole panel. Below agents' rows (or Foco), the light starts behind the
    /// player, so a command stays on graphite. On the shelf's or agents' own page, under a question, a
    /// result or a plan, there is none: that backdrop doesn't change when the track does.
    /// Its bottom too: the shelf, the shortcuts or a new request below the player stay out of it.
    private var coverLight: (top: CGFloat, bottom: CGFloat)? {
        guard ui.showMedia, ui.toast == nil, ui.question == nil, ui.result == nil, ui.plan == nil, !ui.mirrorOn else { return nil }
        let total = ui.expandedSize.height
        let incoming = ui.incoming.isEmpty ? 0 : ui.incomingExtra + NotchState.bottomPad
        if ui.paged { return ui.currentPage == .main ? (0, total - incoming) : nil }
        var y = ui.notchH + NotchState.topPad
        if ui.activityRows > 0 { y += NotchState.activityHeight * CGFloat(ui.activityRows) + NotchState.separator }
        if ui.showFocus { y += NotchState.focusHeight + NotchState.separator }
        let above = ui.activityRows > 0 || ui.showFocus
        let below = ui.showShelf || ui.showLauncher || incoming > 0
        return (above ? y : 0, below ? y + NotchState.mediaHeight : total)
    }

    /// The cover's light and the lyrics' glow, cut to the player's bounds (a soft edge where something else begins).
    private func coverMask(_ light: (top: CGFloat, bottom: CGFloat), total: CGFloat) -> LinearGradient {
        var stops: [Gradient.Stop] = []
        if light.top > 0 {
            stops += [.init(color: .clear, location: max(0, light.top - 4) / total),
                      .init(color: .black, location: min(total, light.top + 28) / total)]
        } else { stops.append(.init(color: .black, location: 0)) }
        if light.bottom < total {
            stops += [.init(color: .black, location: max(0, light.bottom - 28) / total),
                      .init(color: .clear, location: min(total, light.bottom + 4) / total)]
        } else { stops.append(.init(color: .black, location: 1)) }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var dropSurface: some View {
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return HStack(spacing: 0) {
            DropTarget(on: ui.dropTargeted, symbol: "tray.and.arrow.down", title: L("shelfTarget"),
                       idle: shelf.isEmpty ? L("shelfIdle") : L("alreadyOnShelf", shelf.items.count),
                       active: L("dropOnShelf"), wide: true, reduce: reduce)
            if settings.launcherEnabled {
                Rectangle().fill(Color.white.opacity(0.16)).frame(width: 1).padding(.vertical, 14)
                DropTarget(on: ui.launcherDropTargeted, symbol: "plus.app", title: L("dropShortcut"),
                           idle: L("shortcutIdle"), active: L("dropToShortcut"), wide: false, reduce: reduce)
                    .frame(width: NotchState.shortcutTargetWidth)
                    .background(GeometryReader { g in
                        Color.clear
                            .onAppear { ui.shortcutZone = g.frame(in: .named("notchDrop")) }
                            .onChange(of: g.frame(in: .named("notchDrop"))) { ui.shortcutZone = $0 }
                            .onDisappear { ui.shortcutZone = .null }
                    })
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.white.opacity(0.24), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        .animation(reduce ? .easeOut(duration: 0.12) : NotchMoves.touch, value: ui.dropTargeted)
        .animation(reduce ? .easeOut(duration: 0.12) : NotchMoves.touch, value: ui.launcherDropTargeted)
    }

    /// One of the two destinations while something is carried in (see NotchView.dropSurface). Lit, it gets a
/// solid white outline and a fill (never the accent, which may be nearly black) and says what letting go does.
struct DropTarget: View {
    var on: Bool
    var symbol: String
    var title: String
    var idle: String
    var active: String
    var wide: Bool
    var reduce: Bool
    var body: some View {
        let icon = Image(systemName: on ? symbol + ".fill" : symbol)
            .font(.system(size: wide ? 20 : 18, weight: .semibold))
            .symbolEffect(.bounce, value: reduce ? false : on)
        let words = VStack(alignment: wide ? .leading : .center, spacing: 2) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(on ? active : idle).font(.system(size: 11, weight: on ? .semibold : .regular))
                .opacity(on ? 0.95 : 0.6)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        Group {
            if wide { HStack(spacing: 10) { icon; words } }
            else { VStack(spacing: 5) { icon; words }.multilineTextAlignment(.center) }
        }
        .foregroundColor(.white.opacity(on ? 1 : 0.62))
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(on ? 0.17 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(on ? 0.9 : 0), lineWidth: 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Where a carried item would land, followed as it moves: right of the divider (top to bottom) it becomes
/// a shortcut, left of it it goes on the shelf, exactly as dropSurface lights them.
struct NotchDrop: DropDelegate {
    let ui: NotchState
    let shelf: Shelf

    private func overShortcut(_ info: DropInfo) -> Bool {
        // The divider's middle (half a point left of the target) splits the notch: right of it, top to bottom, is the shortcut.
        Settings.shared.launcherEnabled && !ui.shortcutZone.isNull && info.location.x >= ui.shortcutZone.minX - 0.5
    }
    private func update(_ info: DropInfo) {
        let shortcut = overShortcut(info)
        if ui.launcherDropTargeted != shortcut { ui.launcherDropTargeted = shortcut }
        if ui.dropTargeted != !shortcut { ui.dropTargeted = !shortcut }
    }
    func validateDrop(info: DropInfo) -> Bool { ui.nusyReply == nil }
    func dropEntered(info: DropInfo) { update(info) }
    func dropUpdated(info: DropInfo) -> DropProposal? { update(info); return DropProposal(operation: .copy) }
    func dropExited(info: DropInfo) {
        ui.dropTargeted = false
        ui.launcherDropTargeted = false
    }
    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: Shelf.dropTypes)
        let shortcut = overShortcut(info)
        dropExited(info: info)
        if shortcut { return Launcher.shared.accept(providers) }
        return withAnimation(NotchMoves.change) { shelf.accept(providers) }
    }
}

/// A wide, short strip: files sit side by side and scroll sideways.
    private var shelfSection: some View {
        Group {
            if ui.dragging {
                dropSurface
            } else {
                HStack(spacing: 4) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: NotchState.itemGap) {
                            ForEach(shelf.items) { entry in ShelfItem(entry: entry, shelf: shelf, big: ui.paged) }
                            // A few files on a wide shelf: the empty room says what it's for.
                            if ui.paged && shelf.items.count < 4 { shelfRoom }
                        }
                        .animation(NotchMoves.change, value: shelf.items)
                    }
                    Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: ui.paged ? 72 : 46).padding(.horizontal, 4)
                    VStack(spacing: ui.paged ? 10 : 4) {
                        // AirDrop (or Messages, Mail…) for the selection, or everything.
                        ControlButton(symbol: "square.and.arrow.up", size: 12, color: .white.opacity(0.7), box: 28) {
                            ui.onShare?(shelf.shareEntries)
                        }
                        .help(shelf.shareTitle)
                        .accessibilityLabel(shelf.shareTitle)
                        // With a selection the trash removes just that, otherwise everything.
                        ControlButton(symbol: "trash", size: 12, color: .white.opacity(0.7), box: 28, label: shelf.trashTitle) {
                            withAnimation(NotchMoves.change) {
                                shelf.selection.isEmpty ? shelf.clear() : shelf.remove(shelf.selection)
                            }
                        }
                        .help(shelf.trashTitle)
                    }
                }
                .padding(.horizontal, 4).padding(.vertical, 6)
                // One soft bed for the files, not a panel inside the panel.
                // The items' corners (10) plus the room around them.
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.055)))
            }
        }
        .frame(height: ui.paged ? NotchState.shelfPageHeight : NotchState.shelfHeight)
    }

    /// Where the next file goes: an outlined tile the size of one, never a button.
    private var shelfRoom: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus").font(.system(size: 13, weight: .medium))
            Text(L("dropHere")).font(.system(size: 9.5, weight: .medium))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
        }
        .foregroundColor(.white.opacity(0.32))
        .padding(.horizontal, 6)
        .frame(width: 80, height: 96)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// Live camera, mirrored like a real mirror, to check yourself before a call.
    private var mirrorSection: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05))
            switch camera.state {
            case .running, .starting:
                CameraPreview(camera: camera)
                if camera.state == .starting { ProgressView().controlSize(.small) }
            case .denied:
                VStack(spacing: 8) {
                    Image(systemName: "video.slash").font(.system(size: 22)).foregroundColor(.white.opacity(0.6))
                    Text(L("cameraDenied"))
                        .font(.system(size: 12)).foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    Button(L("openSettings")) { CameraMirror.openPrivacySettings() }.controlSize(.small)
                }
                .padding(16)
            case .unavailable:
                Label(L("noCamera"), systemImage: "video.slash")
                    .font(.system(size: 12)).foregroundColor(.white.opacity(0.6))
            case .off:
                EmptyView()
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7))
        .overlay(alignment: .topTrailing) {
            ControlButton(symbol: "xmark", size: 11, color: .white.opacity(0.9), box: 26) { ui.mirrorOn = false }
                .background(Circle().fill(Color.black.opacity(0.45)))
                .padding(8)
        }
        .frame(height: NotchState.mirrorHeight)
    }

    private func toastSection(_ t: NotchState.Toast) -> some View {
        HStack(spacing: 12) {
            let color = t.tint ?? (t.ok ? .green : .orange)
            Image(systemName: t.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(color)
                .frame(width: 34, height: 34)
                .background(Circle().fill(color.opacity(0.16)))
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 13.5, weight: .semibold)).foregroundColor(.white)
                if let detail = t.detail {
                    Text(detail).font(.system(size: 11.5)).foregroundColor(.white.opacity(0.6)).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if let level = t.level {
                let color: Color = level > 0.5 ? .green : level > 0.2 ? .yellow : .red
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(color).frame(width: max(5, 64 * CGFloat(level)))
                }
                .frame(width: 64, height: 5)
            }
            if let link = t.link {
                Button {
                    UpcomingEvent.open(link)
                    ui.toast = nil
                } label: {
                    Label(L("joinCall"), systemImage: "video.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(Capsule(style: .continuous).fill(Color.white.opacity(0.92)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(link.host ?? link.absoluteString)
            }
        }
        .frame(height: NotchState.toastHeight)
        .transition(.opacity)
    }

    private var expanded: some View {
        VStack(spacing: 0) {
            if ui.mirrorOn {
                mirrorSection
            } else if let toast = ui.toast {
                toastSection(toast)
            } else if let r = ui.result, ui.question == nil {
                ResultView(item: r, activities: activities)
                    .id(r.id + (r.summary ?? ""))
                    .transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            } else if let p = ui.plan, ui.question == nil {
                PlanView(item: p, activities: activities) { ui.planID = nil; ui.plan = nil }
                    .id("plan-" + p.id)
                    .transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            } else if let q = ui.question {
                // The agent takes over; the music keeps going in the strip at the bottom.
                QuestionView(item: q, activities: activities, np: np, ui: ui)
                    .id(q.id + (q.question ?? ""))
                    .transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            } else {
                VStack(spacing: 0) { regularSections }
                    .transition(.modifier(active: SoftSwap(amount: 1), identity: SoftSwap(amount: 0)))
            }
            if !ui.incoming.isEmpty && !ui.mirrorOn && ui.toast == nil {
                incomingSection
                    .transition(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                                ? .opacity : .opacity.combined(with: .offset(y: -10)))
            }
        }
        .animation(NotchMoves.settle, value: ui.question.map { $0.id + ($0.question ?? "") })
        .padding(.top, ui.notchH + NotchState.topPad)
        .padding(.horizontal, NotchState.hPad)
        .padding(.bottom, NotchState.bottomPad)
        .frame(width: ui.expandedSize.width, height: ui.expandedSize.height, alignment: .top)
        // Clicking the notch itself (the black band where the camera sits) toggles the mirror.
        .overlay(alignment: .top) {
            Color.clear
                .frame(height: ui.notchH)
                .contentShape(Rectangle())
                .onTapGesture { ui.mirrorOn.toggle() }
                .help(L("cameraMirror"))
                .allowsHitTesting(settings.mirrorEnabled)
        }
        // Beside the camera, like status lights built into the bezel: volume on the left, mic on the right.
        // A notice is only that: none of the open notch's buttons beside the camera.
        .overlay(alignment: .top) { if ui.toast == nil { ears } }
        .overlay(alignment: .topLeading) { if ui.toast == nil { leadingCorner } }
        .overlay(alignment: .topTrailing) { if ui.toast == nil { corner } }
    }

    /// In the band beside the camera, at the near end: what can be done from here (ask Nusy, the mirror).
    /// Both ends hold their buttons, so the band is balanced around the camera.
    private var leadingCorner: some View {
        HStack(spacing: 2) {
            if settings.commandBarEnabled {
                // The notch closes first, then the typing bubble comes out of it: never one over the other.
                CornerButton(symbol: "sparkle", help: L("cmd.menu")) { if let ask = ui.onAsk { ask() } else { CommandBar.shared.show() } }
            }
            if let update = updates.available {
                CornerButton(symbol: "arrow.down.circle.fill", help: updates.installing ? L("updateDownloading") : L("updateTo", update.version),
                             tint: Color(red: 0.74, green: 0.62, blue: 1)) { updates.install() }
                    .disabled(updates.installing).opacity(updates.installing ? 0.45 : 1)
            // The camera lives with the camera, not among the music's buttons. (Two fit here: while there's an
            // update, the mirror opens from the black band itself.)
            } else if settings.mirrorEnabled && !ui.mirrorOn {
                CornerButton(symbol: "camera", help: L("cameraMirror")) { ui.mirrorOn = true }
            }
        }
        .padding(.leading, NotchState.hPad - 6)
        .frame(height: ui.notchH)
    }

    /// At the far end: putting the notch away (or bringing it back), and the menu (also on a right click).
    private var corner: some View {
        HStack(spacing: 0) {
            CornerButton(symbol: settings.minimized ? "arrow.up.left.and.arrow.down.right" : "minus",
                         help: L(settings.minimized ? "minimizeOff" : "minimize")) { ui.onMinimize?() }
            CornerButton(symbol: "ellipsis", help: L("menuOpen")) { ui.onMenu?() }
        }
        .padding(.trailing, NotchState.hPad - 6)
        .frame(height: ui.notchH)
    }

    private var ears: some View {
        // The buttons at the far end keep their own room, the same on both sides so the camera stays centered.
        let band = OpenBand(width: ui.expandedSize.width, notchW: ui.notchW, scale: ui.scale)
        return HStack(spacing: 0) {
            ZStack {
                if let l = ui.level { levelView(l) }
            }
            .frame(width: band.ear, alignment: .trailing)
            Color.clear.frame(width: band.camera)
            ZStack {
                if micShown {
                    Button { NotificationCenter.default.post(name: AppDelegate.micToggleRequested, object: nil) } label: {
                        Label(mic.muted ? L("micMuted") : L("micLive"), systemImage: mic.muted ? "mic.slash.fill" : "mic.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .labelStyle(.iconOnly)
                            .foregroundColor(mic.muted ? .red : .orange)
                            .frame(width: 22, height: 18)
                            .background(Capsule().fill((mic.muted ? Color.red : Color.orange).opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                    .help(mic.muted ? L("unmuteMic") : L("muteMic"))
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: band.ear, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .frame(height: ui.notchH)
        .animation(NotchMoves.change, value: ui.level)
        .animation(NotchMoves.change, value: mic.muted)
    }

    private func levelView(_ l: NotchState.Level) -> some View {
        HStack(spacing: 7) {
            Image(systemName: l.icon)
                .font(.system(size: 11, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 18)
            if let v = l.value {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.18))
                        Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(v))
                    }
                }
                .frame(width: 64, height: 5)
                .animation(NotchMoves.touch, value: v)
            }
        }
        .foregroundColor(.white.opacity(0.9))
        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .trailing)))
    }

    /// Each section slides down after the one above it.
    private func rise(_ index: Int) -> Rise {
        let p = profile
        let shown = [ui.activityRows > 0, ui.showFocus, ui.showMedia, ui.showShelf, ui.showLauncher].prefix(index).filter { $0 }.count
        return Rise(delay: p.contentDelay + p.stagger * Double(shown), enabled: p.stagger > 0)
    }

    /// Requests that came in while the pointer was in the notch: below everything, so nothing being
    /// reached for moves, each on a tinted card that says who is asking and what. They are answered
    /// here, or at the top next time the notch opens.
    private var incomingSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.down.circle.fill").font(.system(size: 10, weight: .semibold))
                Text(L("newRequest")).font(.system(size: 11, weight: .semibold))
                Text("·").opacity(0.5)
                Text(L("answerWhenReady")).font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.6))
                Spacer(minLength: 0)
            }
            .foregroundColor(.orange)
            .lineLimit(1)
            .frame(height: NotchState.incomingHeader, alignment: .bottom)
            .accessibilityElement(children: .combine)
            ForEach(ui.incoming) { item in
                ActivityRow(item: item, activities: activities, onChoice: { a in
                    // A question to pick from opens in full: asked for, so it may take the notch.
                    if ui.held?.contains(a.id) == false { ui.held?.append(a.id) }
                    ui.heldAsked.insert(NotchState.askKey(a))
                })
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.orange.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 0.8))
                .padding(.horizontal, -10)
                .padding(.top, 6)
                .frame(height: NotchState.incomingCard, alignment: .bottom)
            }
        }
        .frame(height: ui.incomingExtra, alignment: .top)
    }

    private var activitySection: some View {
        // Held: the rows stay as they were when the pointer came in (see NotchState.held).
        let all = ui.held.map { ids in ids.compactMap { id in activities.items.first { $0.id == id } } } ?? activities.items
        let rows = min(ui.activityRows, all.count)
        let extra = all.count - rows
        // What's waiting always shows; the chip turns through the rest.
        let start = extra > 0 ? activityPage.value % all.count : 0
        let waiting = all.contains(where: { $0.state == .waiting })
        let isRequest: (Activity) -> Bool = { $0.state == .waiting }
        // With a request up, "+N" pages through the rest around it (see ActivityBrowse); Back restores the rows.
        let browse = extra > 0 ? ui.browse : nil
        let slots: [Activity?] = browse.map { ActivityBrowse.rows(all, rows: rows, page: $0, pinned: isRequest) }
            ?? (extra > 0 && !waiting ? (0..<rows).map { all[($0 + start) % all.count] } : Array(all.prefix(rows)))
        let visible = slots.compactMap { $0 }
        return VStack(spacing: 0) {
            ForEach(slots.enumerated().map { ActivitySlot(id: $0.element?.id ?? "empty-\($0.offset)", item: $0.element) }) { slot in
              if let item = slot.item {
                ActivityRow(item: item, activities: activities, onPlan: { ui.planID = $0.id; ui.plan = $0 },
                            // Held, a question asked in a listed row opens in full only when asked to.
                            onChoice: ui.held == nil ? nil : { a in ui.heldAsked.insert(NotchState.askKey(a)) })
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(item.state == .waiting ? Color.orange.opacity(0.10) : .clear)
                        .padding(.horizontal, -5))
                    .overlay(alignment: .bottom) {
                        if item.id != visible.last?.id {
                            Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1).padding(.leading, 42)
                                .allowsHitTesting(false)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
              } else {
                // The last page is short: the empty slot keeps the rows below where they were.
                Color.clear.frame(height: NotchState.activityHeight)
              }
            }
        }
        .frame(height: NotchState.activityHeight * CGFloat(rows), alignment: .top)
        .overlay(alignment: .topTrailing) {
            if extra > 0 {
                let browseChips = browse != nil || waiting
                let more = browse.map { ActivityBrowse.remaining(all, rows: rows, page: $0, pinned: isRequest) } ?? extra
                HStack(spacing: 0) {
                    if browse != nil {
                        Button { withAnimation(NotchMoves.change) { ui.browse = nil } } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left").font(.system(size: 8.5, weight: .bold))
                                Text(L("back")).font(.system(size: 10.5, weight: .semibold))
                            }
                            .modifier(ActivityChip())
                        }
                        .buttonStyle(.plain)
                        .help(L("back"))
                    }
                    if more > 0 || !browseChips {
                        Button {
                            withAnimation(NotchMoves.change) {
                                // A request on screen stays put: page around it instead of turning the rows.
                                if browseChips { ui.browse = (browse ?? 0) + 1 } else { activityPage.value += rows }
                            }
                        } label: {
                            Text("+\(more)").font(.system(size: 10.5, weight: .semibold).monospacedDigit()).modifier(ActivityChip())
                        }
                        .buttonStyle(.plain)
                        .help(L("seeAllActivities", all.count))
                        .accessibilityLabel(L("seeAllActivities", all.count))
                    }
                }
                .padding(.horizontal, 3)
                .offset(x: 6, y: -6)
            }
        }
        .animation(NotchMoves.change, value: activities.items)
    }

    /// One page at a time, sliding sideways, with the tabs below.
    private var pagedSections: some View {
        let current = ui.currentPage
        let forward = ui.pageForward
        let still = settings.effectiveMotion == .minimal
        return VStack(spacing: 0) {
            ZStack(alignment: .top) {
                pageContent(current)
                    .id(current)
                    .transition(still ? .opacity : .asymmetric(
                        insertion: .modifier(active: SoftSwap(amount: 0.7), identity: SoftSwap(amount: 0))
                            .combined(with: .offset(x: forward ? 46 : -46)),
                        removal: .opacity.combined(with: .offset(x: forward ? -46 : 46))))
            }
            // Shorter pages share the tallest one's height, so the tabs never move under the pointer.
            // Lists (agents, shelf) start at the top like lists do; the player and the shortcuts sit in the middle.
            .frame(height: ui.pagedHeight, alignment: current == .activities || current == .shelf ? .top : .center)
            NotchTabs(pages: ui.pages, current: current, musicTint: np.accent, focusTint: foco.color, mainIsFocus: !ui.showMedia,
                      shelf: shelf.items.count, activities: activities.items.count, pending: activities.pendingCount,
                      peek: { ui.peek($0) }) { ui.choose($0) }
        }
        .animation(still ? .easeOut(duration: 0.12) : NotchMoves.settle, value: current)
    }

    @ViewBuilder private func pageContent(_ p: NotchState.Page) -> some View {
        switch p {
        case .main:
            VStack(spacing: 0) {
                if ui.showFocus { focusSection }
                if ui.showFocus && ui.showMedia { hairline }
                if ui.showMedia { mediaSection }
            }
        case .shelf: shelfSection
        case .activities:
            VStack(spacing: 0) {
                activitySection
                // The page shares the tallest one's height: the room left under the rows shows the plan's next steps.
                let spare = ui.pagedHeight - NotchState.activityHeight * CGFloat(min(ui.activityRows, activities.items.count))
                if spare >= PlanPeek.minHeight, ui.browse == nil,
                   let a = activities.items.first(where: { $0.hasPlan && !$0.finished && $0.state != .waiting }) {
                    PlanPeek(item: a, height: spare) { ui.planID = a.id; ui.plan = a }
                        .transition(.opacity)
                }
            }
        case .launcher: LauncherView(launcher: Launcher.shared, accent: np.accent, big: true, flat: settings.playerLayout == .studio).frame(height: ui.launcherHeight(big: true))
        }
    }

    @ViewBuilder private var regularSections: some View {
        if ui.paged {
            pagedSections
        } else {
            stackedSections
        }
    }

    @ViewBuilder private var stackedSections: some View {
            if ui.activityRows > 0 { activitySection.modifier(rise(0)) }
            if ui.showFocus {
                if ui.activityRows > 0 { hairline }
                focusSection.modifier(rise(1))
            }
            if ui.showMedia {
                if ui.showFocus || ui.activityRows > 0 { hairline }
                mediaSection.modifier(rise(2))
            }
            if ui.showShelf {
                if ui.activityRows > 0 || ui.showFocus || ui.showMedia { hairline }
                shelfSection.modifier(rise(3))
            }
            if ui.isEmpty && ui.showLauncher {
                HStack(spacing: 6) {
                    Image(systemName: "music.note").font(.system(size: 10.5, weight: .semibold))
                    Text(L("nothingPlaying")).fontWeight(.semibold)
                    Text("·").opacity(0.5)
                    Text(L("dragHint")).opacity(0.75)
                }
                .font(.system(size: 11.5)).foregroundColor(.white.opacity(0.5)).lineLimit(1)
                .frame(maxWidth: .infinity).frame(height: NotchState.emptyNoteHeight)
            }
            if ui.showLauncher {
                hairline
                LauncherView(launcher: Launcher.shared, accent: np.accent, flat: settings.playerLayout == .studio)
                    .frame(height: ui.launcherHeight)
                    .modifier(rise(4))
            }
            if ui.isEmpty && !ui.showLauncher {
                VStack(spacing: 4) {
                    Label(L("nothingPlaying"), systemImage: "music.note")
                        .font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.55))
                    Text(L("dragHint"))
                        .font(.system(size: 11)).foregroundColor(.white.opacity(0.56))
                    if settings.mirrorEnabled {
                        Button { ui.mirrorOn = true } label: {
                            Label(L("cameraMirror"), systemImage: "camera")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(.white.opacity(0.8))
                        .padding(.top, 4)
                    }
                }
                .frame(height: NotchState.emptyHeight)
            }
    }
}

// MARK: - Settings window

/// Automation permission (Apple Events) for the players we script.
final class Permissions: ObservableObject {
    enum State { case notInstalled, granted, denied, ask }
    @Published private(set) var states: [String: State] = [:]
    @Published private(set) var camera: State = .ask
    @Published private(set) var screen: State = .ask
    private let queue = DispatchQueue(label: "notch.permissions")
    private var timer: Timer?

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    private static func check(_ bundleID: String, ask: Bool) -> State {
        guard appURL(bundleID) != nil else { return .notInstalled }
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        switch AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, ask) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        default: return .ask  // not decided yet, or the app isn't running so we can't tell
        }
    }

    func refresh() {
        let before = states
        queue.async {
            var s: [String: State] = [:]
            for p in Player.allCases {
                // A player that isn't open can't answer: asking anyway, every 2 s, only filled the system log.
                // What was known stays until it opens again.
                let open = !NSRunningApplication.runningApplications(withBundleIdentifier: p.bundleID).isEmpty
                s[p.bundleID] = open || before[p.bundleID] == nil ? Self.check(p.bundleID, ask: false) : before[p.bundleID]
            }
            let cam: State
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: cam = .granted
            case .denied, .restricted: cam = .denied
            default: cam = .ask
            }
            DispatchQueue.main.async {
                let newly = s.contains { $0.value == .granted && self.states[$0.key] != .granted && self.states[$0.key] != nil } || (cam == .granted && self.camera != .granted)
                defer { if newly { SettingsWindow.shared.comeBack() } }
                self.states = s
                if self.camera != cam { self.camera = cam }
                let scr: State = CGPreflightScreenCaptureAccess() ? .granted : .ask
                if self.screen != scr { self.screen = scr }
            }
        }
    }

    /// macOS only asks while the target app is running, so open it quietly first if needed.
    func request(_ bundleID: String) {
        SettingsWindow.shared.expectReturn()
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        if !running, let url = appURL(bundleID) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            NSWorkspace.shared.openApplication(at: url, configuration: config)
        }
        queue.asyncAfter(deadline: .now() + (running ? 0 : 2.5)) {
            _ = Self.check(bundleID, ask: true)
            // refresh() reads what's shown, so it starts on the main thread.
            DispatchQueue.main.async { self.refresh(); SettingsWindow.shared.comeBack() }
        }
    }

    func requestScreen() {
        SettingsWindow.shared.expectReturn()
        // Only the first request shows a prompt; after that, go to the settings pane.
        if !CGRequestScreenCaptureAccess(),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        refresh()
    }

    func requestCamera() {
        SettingsWindow.shared.expectReturn()
        AVCaptureDevice.requestAccess(for: .video) { _ in self.refresh(); DispatchQueue.main.async { SettingsWindow.shared.comeBack() } }
    }

    func openSystemSettings() {
        SettingsWindow.shared.expectReturn()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// A captioned card: the same as in Settings, so the welcome screen and Settings look like one app.
func glassSection<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
    SettingsSectionCard(title, content: content)
}

/// Optional extras, shared by the walkthrough, Settings and the notch menu's submenu.
struct AddOnsList: View {
    @ObservedObject var settings = Settings.shared
    /// Settings lists every add-on; the walkthrough only has room for the first few.
    var extras = false
    /// Settings has a pane of its own for the agents; the walkthrough shows them here.
    var showActivities = true
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle(L("addonOCR"), isOn: $settings.ocrEnabled)
            Toggle(L("addonMirror"), isOn: $settings.mirrorEnabled)
            Toggle(L("addonLyrics"), isOn: $settings.lyricsEnabled.animation(.spring(response: 0.35)))
                .help(L("addonLyricsHint"))
            if settings.lyricsEnabled {
                Toggle(L("lyricsClosed"), isOn: $settings.lyricsClosed)
                    .padding(.leading, 20)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if showActivities {
                Toggle(L("addonActivities"), isOn: $settings.activitiesEnabled.animation(.spring(response: 0.35)))
                    .help(L("activitiesHint"))
                if settings.activitiesEnabled {
                    ActivitiesSetup().transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            Toggle(L("headphonesHQ"), isOn: $settings.keepHeadphonesHQ)
                .help(L("headphonesHQHint"))
            if extras {
                Divider().opacity(0.5)
                addon(L("addonGestures"), L("addonGesturesHint"), $settings.gesturesEnabled)
                addon(L("addonMic"), L("addonMicHint"), $settings.micEnabled)
                addon(L("addonLid"), L("addonLidHint"), $settings.lidPauseEnabled)
                addon(L("addonHaptics"), L("addonHapticsHint"), $settings.hapticsEnabled)
                addon(L("addonGlow"), L("addonGlowHint"), $settings.edgeGlowEnabled)
                addon(L("addonBattery"), L("addonBatteryHint"), $settings.batteryEnabled)
                addon(L("addonNextEvent"), L("addonNextEventHint"), $settings.nextEventEnabled)
                addon(L("addonClipboard"), L("addonClipboardHint"), $settings.clipboardHistory)
                addon(L("addonOpenKey"), L("addonOpenKeyHint"), $settings.openKeyEnabled)
                addon(L("addonCommand"), L("addonCommandHint"), $settings.commandBarEnabled)
            }
            // Only for people who have the Foco study-timer app.
            if appURL(FocoTimer.bundleID) != nil {
                Toggle(L("showFoco"), isOn: $settings.showFoco)
            }
        }
        .toggleStyle(SettingsSwitchStyle())
        .controlSize(.small)
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addon(_ title: String, _ hint: String, _ on: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: on)
            Text(hint)
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One site, app or Shortcut in Settings. Its buttons stay quiet until the pointer is on the row.
struct LauncherSettingsRow: View {
    let item: LaunchItem
    let icon: NSImage?
    let first: Bool
    let last: Bool
    @StateObject private var hover = Box(false)

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: item.kind == .shortcut ? "square.stack.3d.up.fill" : "globe").foregroundColor(.secondary)
                }
            }
            .frame(width: 22, height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.08)))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Text(item.kind == .site ? Self.short(item.target) : L("kind." + item.kind.rawValue))
                    .font(.system(size: 11.5)).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                button("chevron.up", L("moveUp"), off: first) { Launcher.shared.move(item, by: -1) }
                button("chevron.down", L("moveDown"), off: last) { Launcher.shared.move(item, by: 1) }
                button("xmark", L("remove"), off: false) { Launcher.shared.remove(item) }
            }
            .opacity(hover.value ? 1 : 0.5)
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(hover.value ? 0.055 : 0)))
        .contentShape(Rectangle())
        .onHover { hover.value = $0 }
        .animation(.easeOut(duration: 0.12), value: hover.value)
    }

    private func button(_ symbol: String, _ name: String, off: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(off ? 0.25 : 0.85))
                .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(off).help(name).accessibilityLabel(name + ", " + item.title)
    }

    /// "https://www.youtube.com/" reads as youtube.com.
    static func short(_ target: String) -> String {
        var t = target
        for p in ["https://", "http://", "www."] where t.hasPrefix(p) { t.removeFirst(p.count) }
        return t.hasSuffix("/") ? String(t.dropLast()) : t
    }
}

/// Which sites, apps and Shortcuts sit at the bottom of the open notch.
struct LauncherSettings: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var launcher = Launcher.shared
    @StateObject private var site = Box("")
    @StateObject private var bad = Box(false)
    @StateObject private var available = Box<[String]>([])

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(L("launcherShow"), isOn: $settings.launcherEnabled).toggleStyle(SettingsSwitchStyle()).font(.system(size: 13))
            Text(L("launcherHint")).font(.system(size: 11.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            if settings.launcherEnabled {
                VStack(spacing: 2) {
                    ForEach(launcher.items) { item in
                        LauncherSettingsRow(item: item, icon: launcher.icons[item.target],
                                            first: launcher.items.first == item, last: launcher.items.last == item)
                    }
                }
                .padding(.horizontal, -8)   // the rows' own inset: the icons line up with the text above
                .animation(SettingsMotion.on ? .spring(response: 0.32, dampingFraction: 0.85) : nil, value: launcher.items)
                HStack(spacing: 6) {
                    TextField(L("launcherSitePlaceholder"), text: $site.value)
                        .textFieldStyle(SettingsFieldStyle()).controlSize(.small)
                        .onSubmit(addSite)
                    Button(L("add"), action: addSite).controlSize(.small)
                        .disabled(site.value.isEmpty || launcher.tiles.count >= Launcher.maxTiles)
                }
                if bad.value {
                    Text(L("launcherBadSite")).font(.system(size: 11.5)).foregroundColor(.red)
                }
                HStack(spacing: 8) {
                    Button(L("launcherAddApp")) { pickApp() }
                        .controlSize(.small).disabled(launcher.tiles.count >= Launcher.maxTiles)
                    Menu(L("launcherAddShortcut")) {
                        if available.value.isEmpty { Text(L("launcherNoShortcuts")) }
                        ForEach(available.value, id: \.self) { name in
                            Button(name) { launcher.addShortcut(name) }
                                .disabled(launcher.shortcuts.contains { $0.target == name })
                        }
                    }
                    .controlSize(.small).fixedSize()
                    .disabled(launcher.shortcuts.count >= Launcher.maxShortcuts)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { Launcher.availableShortcuts { available.value = $0 } }
    }

    private func addSite() {
        bad.value = !launcher.addSite(site.value)
        if !bad.value { site.value = "" }
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach(launcher.addApp)
    }
}

/// The lid angle to pause at, with the live angle to find a good one.
struct LidSettings: View {
    @ObservedObject var lid: LidSensor
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if lid.available {
                HStack(spacing: 10) {
                    Text(L("lidAngle", Int(settings.lidThreshold))).font(.system(size: 13).monospacedDigit())
                        .frame(width: 170, alignment: .leading)
                    Slider(value: $settings.lidThreshold, in: 15...100, step: 1)
                }
                if let a = lid.angle {
                    Text(L("lidNow", Int(a.rounded())))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundColor(a < settings.lidThreshold ? .orange : .secondary)
                }
            } else {
                Label(L("lidUnavailable"), systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12)).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { lid.watching = true }
        .onDisappear { lid.watching = false }
    }
}

/// How to install and use the notch command.
struct ActivitiesHelp: View {
    static let install = "sudo mkdir -p /usr/local/bin && sudo ln -sf /Applications/NotchUser.app/Contents/Resources/notch /usr/local/bin/notch"
    @StateObject private var copied = Box<Bool>(false)
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("terminalHint"))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 8) {
                Text(Self.install)
                    .font(.system(size: 10.5, design: .monospaced))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.3)))
                Button(copied.value ? L("copied") : L("copyCommand")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.install, forType: .string)
                    copied.value = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied.value = false }
                }
                .controlSize(.small)
            }
            Text("notch run npm test    notch notify \"Build ok\"    notch progress build 40")
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundColor(.white.opacity(0.6))
        }
    }
}

/// Motion style, speed and magnetism.
struct MotionSettings: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsTabs(all: Settings.Motion.allCases, selection: $settings.motion, title: \.title)
            Text(L("motionHint." + settings.motion.rawValue))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Text(L("motionSpeed")).font(.system(size: 13)).frame(width: 90, alignment: .leading)
                Text(L("slower")).font(.system(size: 11.5)).foregroundColor(.secondary)
                Slider(value: $settings.motionSpeed, in: 0.6...1.6)
                Text(L("faster")).font(.system(size: 11.5)).foregroundColor(.secondary)
            }
            .disabled(settings.motion == .minimal)
            .opacity(settings.motion == .minimal ? 0.5 : 1)
            Divider()
            SettingsToggleRow(title: L("magnetism"), isOn: $settings.magnetism)
            Divider()
            SettingsToggleRow(title: L("quietInFullscreen"), detail: L("quietInFullscreenHint"), isOn: $settings.quietInFullscreen)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                Label(L("reduceMotionOn"), systemImage: "figure.walk")
                    .font(.system(size: 11)).foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L("tryIt")) { NotificationCenter.default.post(name: Settings.previewRequested, object: nil) }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How big the open notch is and how far the closed one sticks out.
struct AgentPrefs: View {
    @ObservedObject var settings = Settings.shared
    @StateObject private var results = Box<[Agent: Bool?]>([:])
    @StateObject private var checking = Box(false)
    @StateObject private var rules = Box(TrustedCommands.all())

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsToggleRow(title: L("privateAgents"), isOn: $settings.privateAgents)
            Divider()
            SettingsToggleRow(title: L("duckForAgents"), isOn: $settings.duckForAgents)
            Divider()
            SettingsToggleRow(title: L("agentActions"), isOn: $settings.agentActions)
            Divider()
            Text(L("approveKeys")).font(.system(size: 11.5)).foregroundColor(.secondary)
            HStack {
                Button(L("verifyAgents")) { verify() }.controlSize(.small).disabled(checking.value)
                if checking.value { ProgressView().controlSize(.small).scaleEffect(0.7) }
                Spacer()
            }
            ForEach(Array(results.value.keys).sorted { $0.rawValue < $1.rawValue }) { agent in
                let ok = results.value[agent] ?? nil
                HStack(spacing: 6) {
                    Image(systemName: ok == true ? "checkmark.circle.fill" : ok == false ? "xmark.circle.fill" : "minus.circle")
                        .foregroundColor(ok == true ? .green : ok == false ? .red : .secondary)
                    Text("\(agent.name): \(L(ok == true ? "agentOK" : ok == false ? "agentBroken" : "agentOff"))")
                }
                .font(.system(size: 11.5))
            }
            if !rules.value.isEmpty {
                Text(L("alwaysAllowed")).font(.system(size: 12)).padding(.top, 2)
                ForEach(rules.value) { rule in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(rule.command).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                            Text((rule.folder as NSString).abbreviatingWithTildeInPath).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button(L("remove")) {
                            rules.value = TrustedCommands.all().filter { $0 != rule }
                            TrustedCommands.save(rules.value)
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { rules.value = TrustedCommands.all() }
    }

    private func verify() {
        checking.value = true
        DispatchQueue.global(qos: .userInitiated).async {
            var found: [Agent: Bool?] = [:]
            for agent in Agent.allCases { found[agent] = .some(AgentHooks.works(agent)) }
            DispatchQueue.main.async {
                results.value = found
                checking.value = false
            }
        }
    }
}

struct ThemeSettings: View {
    enum AccentFrom: String, CaseIterable, Identifiable { case album, fixed; var id: String { rawValue } }
    @ObservedObject var settings = Settings.shared
    static let swatches = ["#FF5E57", "#FF9F0A", "#FFD60A", "#30D158", "#40C8E0", "#0A84FF", "#8A5CF6", "#FF2D92", "#FFFFFF"]

    private var pick: Binding<Color> {
        Binding(get: { settings.fixedAccent ?? .white }, set: { settings.accentHex = $0.hex })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsChoice(name: L("backdropTitle"), all: Settings.Backdrop.allCases, selection: $settings.backdrop, title: \.title)
            VStack(alignment: .leading, spacing: 6) {
                SettingsChoice(name: L("accentColor"), all: AccentFrom.allCases,
                               selection: Binding(get: { settings.accentHex != nil ? .fixed : .album },
                                                  set: { settings.accentHex = $0 == .fixed ? (settings.accentHex ?? "#8A5CF6") : nil })) { L($0 == .fixed ? "accentFixed" : "accentAlbum") }
                if settings.accentHex != nil {
                    HStack(spacing: 7) {
                        ForEach(Array(Self.swatches.enumerated()), id: \.offset) { index, hex in
                            let on = settings.accentHex == hex
                            Button { settings.accentHex = hex } label: {
                                Circle().fill(Color(hex: hex) ?? .white)
                                    .frame(width: 20, height: 20)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(on ? 0.95 : 0.15), lineWidth: on ? 2 : 0.5))
                                    .scaleEffect(on ? 1.12 : 1)
                                    .animation(.spring(response: 0.25, dampingFraction: 0.65), value: on)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L("color." + ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "white"][index]))
                            .accessibilityAddTraits(on ? [.isSelected] : [])
                        }
                        ColorPicker(L("accentColor"), selection: pick, supportsOpacity: false).labelsHidden().controlSize(.small)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: settings.accentHex != nil)
            HStack {
                Text(L("roundness")).font(.system(size: 13))
                Slider(value: $settings.roundness, in: 0.4...1.5)
            }
            Toggle(L("eventEffects"), isOn: $settings.eventEffects)
                .toggleStyle(SettingsSwitchStyle()).controlSize(.small).font(.system(size: 13))
            HStack {
                Spacer()
                Button(L("tryIt")) { NotificationCenter.default.post(name: Settings.previewRequested, object: nil) }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ClosedLayoutSettings: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(L("closedLeft"), $settings.closedLeft)
            row(L("closedRight"), $settings.closedRight)
            Text(L("closedHint")).font(.system(size: 11.5)).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func row(_ title: String, _ value: Binding<Settings.ClosedSlot>) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            SettingsTabs(all: Settings.ClosedSlot.allCases, selection: value, title: \.title, height: 26).frame(width: 340)
        }
    }
}

/// Said before it happens, and louder once it has: at the smallest sides, Nusy leaves the closed notch.
struct NusyNarrowNote: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        let out = settings.sidesTooNarrow
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: out ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundColor(out ? .orange : .secondary)
                .accessibilityHidden(true)
            Text(L(out ? "nusyNarrowOut" : "nusyNarrowHint"))
                .foregroundColor(out ? .primary : .secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
        .accessibilityElement(children: .combine)
    }
}

struct SizeSettings: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            row(L("notchSize"), $settings.notchScale, 0.85...1.25)
            row(L("sideSize"), $settings.sideScale, Settings.sideRange)
            if settings.nusyInNotch { NusyNarrowNote() }
            Text(L("sizeHint"))
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(L("reset")) {
                    settings.notchScale = 1
                    settings.sideScale = 1
                }
                .controlSize(.small)
                .disabled(settings.notchScale == 1 && settings.sideScale == 1)
                Spacer()
                Button(L("tryIt")) { NotificationCenter.default.post(name: Settings.previewRequested, object: nil) }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Open the notch while the size is being changed, to see it.
        .onChange(of: settings.notchScale) { _, _ in
            NotificationCenter.default.post(name: Settings.previewRequested, object: nil)
        }
    }

    private func row(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 13)).frame(width: 190, alignment: .leading)
            Slider(value: value, in: range)
            Text("\(Int((value.wrappedValue * 100).rounded()))%")
                .font(.system(size: 12).monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

/// Under the Live activities switch: what shows up on its own, and the agents to connect.
struct ActivitiesSetup: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SetupRow(icon: "hammer.fill", color: .blue, title: L("autoTasks"), hint: L("autoTasksHint")) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green).font(.system(size: 14))
            }
            ForEach(Agent.allCases) { agent in
                Divider().opacity(0.5)
                AgentRow(agent: agent)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
    }
}

struct SetupRow<Trailing: View>: View {
    var icon: String
    var color: Color
    var title: String
    var hint: String
    var hintColor: Color = .secondary
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundColor(color)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Text(hint).font(.system(size: 11.5)).foregroundColor(hintColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

/// One agent: Connect → a short spinner → "Connected" (with Disconnect next to it).
struct AgentRow: View {
    var agent: Agent
    @StateObject private var connected: Box<Bool>
    @StateObject private var working = Box<Bool?>(nil)  // connecting (true) or disconnecting (false)
    @StateObject private var error = Box(false)

    init(agent: Agent) {
        self.agent = agent
        _connected = StateObject(wrappedValue: Box(AgentHooks.installed(agent)))
    }

    private var hint: String {
        if error.value { return L("agentSettingsError", AgentHooks.configURL(agent).path.replacingOccurrences(of: NSHomeDirectory(), with: "~")) }
        if connected.value { return L(agent == .codex ? "codexTrust" : "claudeRestart") }
        return L("agentHint." + agent.rawValue)
    }

    var body: some View {
        SetupRow(icon: agent.icon, color: agent.color, title: agent.settingsName, hint: hint,
                 hintColor: error.value ? .red : .secondary) {
            control
        }
    }

    @ViewBuilder private var control: some View {
        if let target = working.value {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small).scaleEffect(0.8)
                Text(L(target ? "connecting" : "disconnecting")).font(.system(size: 11)).foregroundColor(.secondary)
            }
            .fixedSize()
            .transition(.opacity)
        } else if connected.value {
            HStack(spacing: 8) {
                // The bounce goes on the check alone: on the whole label it pushed the text past the capsule.
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill").symbolEffect(.bounce, value: connected.value)
                    Text(L("connected")).lineLimit(1)
                }
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.green)
                .fixedSize()
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.green.opacity(0.14)))
                Button(L("disconnect")) { toggle() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize()
            }
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        } else {
            Button(L("connect")) { toggle() }
                .controlSize(.small)
                .fixedSize()
                .transition(.opacity)
        }
    }

    private func toggle() {
        let on = !connected.value
        withAnimation(.easeOut(duration: 0.15)) { working.value = on }
        let started = Date()
        let agent = agent
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = (try? AgentHooks.set(agent, on)) != nil
            let installed = AgentHooks.installed(agent)
            // Long enough to see that something happened, even though writing takes a moment.
            let wait = max(0, 0.7 - Date().timeIntervalSince(started))
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    working.value = nil
                    error.value = !ok
                    connected.value = installed
                }
            }
        }
    }
}

/// One row per permission (players, camera, screen), shared by the walkthrough and Settings.
struct PermissionsList: View {
    @ObservedObject var perms: Permissions
    @ObservedObject var settings = Settings.shared
    var onScreenRequest: () -> Void = {}

    // Camera and Screen Recording only show up when the add-on that needs them is on.
    var body: some View {
        VStack(spacing: 10) {
            ForEach(Player.allCases, id: \.self) { p in
                if p != Player.allCases.first { SettingsLine() }
                playerRow(p)
            }
            if settings.mirrorEnabled {
                SettingsLine()
                cameraRow
            }
            if settings.ocrEnabled {
                SettingsLine()
                screenRow
            }
        }
    }

    private var allowed: some View {
        SettingsAllowed()
    }

    private func row<Status: View>(icon: AnyView, title: String, hint: String?, @ViewBuilder status: () -> Status) -> some View {
        HStack(spacing: 12) {
            icon.frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let hint {
                    Text(hint).font(.system(size: 11.5)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            status()
        }
    }

    private func symbol(_ name: String) -> AnyView {
        AnyView(SettingsTile(symbol: name))
    }

    private func playerRow(_ p: Player) -> some View {
        let icon: AnyView = appIcon(p.bundleID).map { AnyView(Image(nsImage: $0).resizable()) } ?? symbol("music.note")
        return row(icon: icon, title: p == .music ? "Apple Music" : "Spotify", hint: nil) {
            switch perms.states[p.bundleID] ?? .ask {
            case .notInstalled:
                Text(L("notInstalled")).font(.system(size: 12)).foregroundColor(.secondary)
            case .granted:
                allowed
            case .denied:
                Button(L("openSettings")) { perms.openSystemSettings() }.controlSize(.small)
            case .ask:
                Button(L("allow")) { perms.request(p.bundleID) }.buttonStyle(SettingsPillStyle(primary: true)).controlSize(.small)
            }
        }
    }

    private var cameraRow: some View {
        row(icon: symbol("camera.fill"), title: L("camera"), hint: L("cameraHint")) {
            switch perms.camera {
            case .granted:
                allowed
            case .denied:
                Button(L("openSettings")) { CameraMirror.openPrivacySettings() }.controlSize(.small)
            default:
                Button(L("allow")) { perms.requestCamera() }.buttonStyle(SettingsPillStyle(primary: true)).controlSize(.small)
            }
        }
    }

    private var screenRow: some View {
        row(icon: symbol("text.viewfinder"), title: L("screenRecording"), hint: L("screenRecordingHint")) {
            if perms.screen == .granted {
                allowed
            } else {
                Button(L("allow")) {
                    onScreenRequest()
                    perms.requestScreen()
                }
                .buttonStyle(SettingsPillStyle(primary: true)).controlSize(.small)
            }
        }
    }
}

struct LaunchAtLoginToggle: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Toggle(L("launchAtLogin"), isOn: $settings.launchAtLogin)
    }
}

// MARK: - First-run walkthrough

final class OnboardingModel: ObservableObject {
    static let pages = 5
    @Published var page = 0
    /// Screen Recording only takes effect after a relaunch, so remember if it was asked for.
    var screenRequested = false
}

/// Shown once, the first time the app opens: welcome and language, what it does,
/// every permission in one place, and a few last options.
struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel
    @ObservedObject var perms: Permissions
    @ObservedObject var settings = Settings.shared
    var onFinish: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Group {
                switch model.page {
                case 0: welcomePage
                case 1: featuresPage
                case 2: addonsPage
                case 3: permissionsPage
                default: readyPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .id(model.page)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 40)),
                                    removal: .opacity.combined(with: .offset(x: -40))))
            footer
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .padding(.bottom, 22)
        .frame(width: 500, height: 610)
        // Settings' own look: black, the Aurora, the same cards, switches and buttons.
        .background {
            SettingsBackdrop(scene: settings.settingsScene)
                .overlay(LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .center))
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .tint(SettingsInk.accent)
        .toggleStyle(SettingsSwitchStyle())
        .buttonStyle(SettingsPillStyle())
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: model.page)
        .animation(.easeInOut(duration: 0.2), value: settings.language)
    }

    // MARK: Pages

    private var welcomePage: some View {
        VStack(spacing: 14) {
            // Nusy says hello first: the face of the app, alive.
            NusyAlive(look: .body(dark: settings.nusyTheme == .dark), awake: true, hop: 1)
                .frame(width: 96, height: 52)
                .padding(.bottom, 4)
            Text(L("welcomeTitle")).font(.system(size: 26, weight: .bold))
            Text(L("welcomeSub"))
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: 8)
            glassSection(L("language")) {
                SettingsTabs(all: Settings.Language.allCases, selection: $settings.language, title: \.title)
            }
            glassSection(L("appearance")) {
                StylePicker()
            }
        }
    }

    /// Four cards, one per thing it does: read in a glance, nothing to set yet.
    private var featuresPage: some View {
        VStack(spacing: 16) {
            Text(L("featuresTitle")).font(.system(size: 22, weight: .bold))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                feature("music.note", .pink, L("featMusic"), L("featMusicDesc"))
                feature("sparkles", .orange, L("featAgents"), L("featAgentsDesc"))
                feature("square.grid.2x2.fill", .purple, L("featLauncher"), L("featLauncherDesc"))
                feature("tray.full.fill", .blue, L("featShelf"), L("featShelfDesc"))
            }
        }
    }

    private func feature(_ icon: String, _ color: Color, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundColor(SettingsInk.accent)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(SettingsInk.accent.opacity(0.13)))
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SettingsInk.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SettingsInk.line, lineWidth: 1))
        .modifier(SettingsRise())
    }

    /// Every add-on, the agents among them: a page of its own that scrolls, so nothing is cut off.
    private var addonsPage: some View {
        VStack(spacing: 10) {
            Text(L("addonsTitle")).font(.system(size: 22, weight: .bold))
            Text(L("addonsSub"))
                .font(.system(size: 12.5))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical, showsIndicators: true) {
                glassSection("") { AddOnsList(extras: true) }
                    .padding(.bottom, 4)
            }
        }
    }

    private var permissionsPage: some View {
        VStack(spacing: 12) {
            Text(L("permissions")).font(.system(size: 22, weight: .bold))
            Text(L("permissionsSub"))
                .font(.system(size: 12.5))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            glassSection("") {
                PermissionsList(perms: perms, onScreenRequest: { model.screenRequested = true })
            }
        }
    }

    private var readyPage: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            // Ready: Nusy hops for it.
            NusyAlive(look: .body(dark: settings.nusyTheme == .dark), awake: true, hop: model.page)
                .frame(width: 96, height: 52)
            Text(L("readyTitle")).font(.system(size: 24, weight: .bold))
            glassSection(L("behavior")) {
                VStack(alignment: .leading, spacing: 9) {
                    LaunchAtLoginToggle(settings: settings)
                }
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 8) {
                Label(L("tipHover"), systemImage: "cursorarrow.motionlines")
                if settings.ocrEnabled {
                    Label(L("tipOCR"), systemImage: "text.viewfinder")
                }
                Label(L("tipMenu"), systemImage: "contextualmenu.and.cursorarrow")
                Label(L("tipDrag"), systemImage: "hand.draw")
                if settings.activitiesEnabled { Label(L("tipAgents"), systemImage: "keyboard") }
            }
            .labelStyle(TipLabel())
            .font(.system(size: 12.5))
            .foregroundColor(.white.opacity(0.75))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            if model.screenRequested {
                Text(L("relaunchNote"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Footer

    private var footer: some View {
        let last = model.page == OnboardingModel.pages - 1
        return HStack {
            Button(L("back")) { model.page -= 1 }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.6))
                .opacity(model.page > 0 ? 1 : 0)
                .disabled(model.page == 0)
                .frame(width: 110, alignment: .leading)
            Spacer()
            HStack(spacing: 7) {
                ForEach(0..<OnboardingModel.pages, id: \.self) { i in
                    Capsule()
                        .fill(i == model.page ? SettingsInk.accent : Color.white.opacity(0.22))
                        .frame(width: i == model.page ? 18 : 7, height: 7)
                }
            }
            Spacer()
            Button {
                if last { onFinish() } else { model.page += 1 }
            } label: {
                Text(last ? L("getStarted") : L("next"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.black)
                    .frame(width: 96, height: 32)
                    .background(Capsule().fill(SettingsInk.accent))
                    .shadow(color: SettingsInk.accent.opacity(0.3), radius: 8)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .frame(width: 110, alignment: .trailing)
        }
    }
}

// MARK: - Command bar: type what you want, the notch does it

/// One thing typed, understood: what it will do (shown before Enter) and doing it.
struct NotchCommand {
    var title: String
    var icon: String
    /// A question ("what time is it"): the toast it returns is the answer, said by Nusy.
    var answers = false
    var completionIsDeferred = false
    /// It shows what it has to show by itself ("mostrar última resposta"): nothing is said afterwards,
    /// and nothing under way is cancelled for it.
    var presentsItself = false
    var run: () -> NotchState.Toast?

    init(title: String, icon: String, answers: Bool = false, completionIsDeferred: Bool = false, presentsItself: Bool = false, run: @escaping () -> NotchState.Toast?) {
        self.title = title; self.icon = icon; self.answers = answers; self.completionIsDeferred = completionIsDeferred; self.presentsItself = presentsItself; self.run = run
    }
}

/// Reads plain sentences in English, Portuguese or Spanish ("abre o spotify", "timer 10 min",
/// "next", "nota comprar pão") into local actions. Weather uses the explicitly supplied city online.
enum CommandReader {
    /// An app by the name on disk ("Calculator") and the one the Mac shows you ("Calculadora").
    struct App { let name: String; let shown: String; let url: URL }
    /// Installed apps, read when the bar opens (a few hundred names, a few milliseconds).
    static var apps: [App] = []
    static var shortcuts: [String] = []
    static weak var np: NowPlaying?

    private static var refreshedAt = Date.distantPast
    /// The app list, read again only when it may be out of date (it costs a folder scan).
    static func refreshIfStale() {
        if apps.isEmpty || Date().timeIntervalSince(refreshedAt) > 120 { refresh() }
    }

    static func refresh() {
        refreshedAt = Date()
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var found: [App] = []
        for dir in ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", home + "/Applications"] {
            for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where name.hasSuffix(".app") {
                let path = dir + "/" + name
                let shown = fm.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
                found.append(App(name: String(name.dropLast(4)), shown: shown, url: URL(fileURLWithPath: path)))
            }
        }
        // The Finder lives with the system's own apps.
        let finder = "/System/Library/CoreServices/Finder.app"
        if fm.fileExists(atPath: finder) { found.append(App(name: "Finder", shown: "Finder", url: URL(fileURLWithPath: finder))) }
        apps = found
        Launcher.availableShortcuts { shortcuts = $0 }
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
    }

    /// "10 min", "1 hora e 30", "90 segundos" → what FocoTimer.parse reads ("10m", "1h30m", "90s").
    static func duration(_ text: String) -> TimeInterval? {
        var t = " " + fold(text) + " "
        let units: [([String], String)] = [
            (["horas", "hora", "hours", "hour", "hrs", "hr"], "h"),
            (["minutos", "minuto", "minutes", "minute", "mins", "min"], "m"),
            (["segundos", "segundo", "seconds", "second", "secs", "seg", "sec"], "s"),
        ]
        for (words, unit) in units {
            for w in words { t = t.replacingOccurrences(of: " " + w + " ", with: unit + " ") }
        }
        for joiner in [" e ", " and ", " y "] { t = t.replacingOccurrences(of: joiner, with: " ") }
        let compact = t.replacingOccurrences(of: " ", with: "")
        guard !compact.isEmpty else { return nil }
        // "1h30" means 1 h 30 min.
        if compact.range(of: #"^\d+h\d+$"#, options: .regularExpression) != nil { return FocoTimer.parse(compact + "m") }
        return FocoTimer.parse(compact)
    }

    /// The words that ask for something, and what's left after them.
    private static func split(_ t: String, _ verbs: [String]) -> String? {
        for v in verbs.sorted(by: { $0.count > $1.count }) {
            if t == v { return "" }
            if t.hasPrefix(v + " ") { return String(t.dropFirst(v.count + 1)).trimmingCharacters(in: .whitespaces) }
        }
        return nil
    }

    private static func dropArticle(_ s: String) -> String {
        for a in ["o ", "a ", "os ", "as ", "the ", "el ", "la ", "um ", "uma "] where s.hasPrefix(a) { return String(s.dropFirst(a.count)) }
        return s
    }

    /// Your own words after the command word ("nota Comprar Pão" keeps the capitals).
    private static func originalRest(_ input: String) -> String? {
        input.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init)
    }

    /// Other ways people ask for the same app.
    static let aliases: [String: String] = [
        "configuracoes do sistema": "system settings", "ajustes do sistema": "system settings", "preferencias do sistema": "system settings", "ajustes do mac": "system settings",
        "system preferences": "system settings", "configuracion del sistema": "system settings",
        "loja": "app store", "terminal": "terminal", "camera": "photo booth", "navegador": "safari", "browser": "safari",
        "agenda": "calendar", "calendario": "calendar", "lembretes": "reminders", "recordatorios": "reminders", "notas": "notes", "fotos": "photos",
        "calculadora": "calculator", "mapas": "maps", "contatos": "contacts", "relogio": "clock", "monitor de atividade": "activity monitor",
        "email": "mail", "e-mail": "mail", "mensagens": "messages", "zap": "whatsapp", "zapzap": "whatsapp",
    ]

    /// An open app, by the name you see: asked to quit, the normal way (it can ask to save first).
    private static func closing(_ raw: String) -> NotchCommand? {
        let name = dropArticle(fold(raw))
        guard name.count >= 3 else { return nil }
        let wanted = aliases[name] ?? name
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        func names(_ a: NSRunningApplication) -> [String] {
            [a.localizedName, a.bundleURL?.deletingPathExtension().lastPathComponent].compactMap { $0.map(fold) }
        }
        guard let app = running.first(where: { names($0).contains(wanted) })
                ?? running.first(where: { names($0).contains { n in n.hasPrefix(wanted) || n.split(separator: " ").contains { $0.hasPrefix(wanted) } } }),
              app.bundleIdentifier != ActivityFiles.appID else { return nil }
        let title = app.localizedName ?? name
        return NotchCommand(title: L("cmd.close", title), icon: "xmark.app") { app.terminate(); return nil }
    }

    /// Something to open by name: a shortcut tile, an app, a Shortcut, or a web address.
    /// A name only matches by its start from three letters on: "s" + Enter must not open some app.
    static func target(_ raw: String) -> NotchCommand? {
        let name = dropArticle(fold(raw))
        guard !name.isEmpty else { return nil }
        let prefixOK = name.count >= 3
        let launcher = Launcher.shared
        if let item = launcher.items.first(where: { fold($0.title) == name }) ?? (prefixOK ? launcher.items.first(where: { fold($0.title).hasPrefix(name) }) : nil) {
            let icon = item.kind == .site ? "globe" : item.kind == .shortcut ? "square.stack.3d.up.fill" : "app.fill"
            return NotchCommand(title: L(item.kind == .shortcut ? "cmd.runShortcut" : "cmd.open", item.title), icon: icon) {
                launcher.open(item); return nil
            }
        }
        // Its name in your language or on disk; whole name first, then the start of any of its words
        // ("chrome" finds Google Chrome), from three letters on.
        let wanted = aliases[name] ?? name
        func names(_ a: App) -> [String] { [fold(a.shown), fold(a.name)] }
        func wordStarts(_ a: App) -> Bool {
            names(a).contains { n in n.hasPrefix(wanted) || n.split(separator: " ").contains { $0.hasPrefix(wanted) } }
        }
        if let app = apps.first(where: { names($0).contains(wanted) }) ?? (prefixOK ? apps.first(where: wordStarts) : nil) {
            return NotchCommand(title: L("cmd.open", app.shown), icon: "app.fill") {
                NSWorkspace.shared.openApplication(at: app.url, configuration: .init()); return nil
            }
        }
        if let sc = shortcuts.first(where: { fold($0) == name }) {
            return NotchCommand(title: L("cmd.runShortcut", sc), icon: "square.stack.3d.up.fill") {
                launcher.open(LaunchItem(kind: .shortcut, target: sc, title: sc)); return nil
            }
        }
        if name.contains("."), !name.contains(" "), let url = Launcher.siteURL(raw.trimmingCharacters(in: .whitespaces)) {
            return NotchCommand(title: L("cmd.open", url.host ?? name), icon: "globe") { NSWorkspace.shared.open(url); return nil }
        }
        return nil
    }

    /// What Enter does: what was understood, or, failing that, a web search for the words.
    static func read(_ input: String) -> NotchCommand? {
        if let c = understand(input) { return c }
        let words = input.trimmingCharacters(in: .whitespaces)
        guard words.count >= 2 else { return nil }
        return NotchCommand(title: L("cmd.search", words), icon: "magnifyingglass") {
            var c = URLComponents(string: "https://www.google.com/search")!
            c.queryItems = [URLQueryItem(name: "q", value: words)]
            if let u = c.url { NSWorkspace.shared.open(u) }
            return nil
        }
    }

    static func understand(_ supplied: String) -> NotchCommand? {
        let input = NusyCommandIntent.prepared(supplied)
        let t = fold(input)
        guard !t.isEmpty else { return nil }
        // "Mostra a última resposta": read again from memory, before anything that could do something.
        if let recall = NusyLastReply.shared.command(for: input) { return recall }
        // Weather questions keep meaningful words such as “pode” before generic command cleanup.
        if let everyday = NusyEverydayIntent.parse(supplied) ?? NusyEverydayIntent.parse(input) { return NusyEverydayActions.command(for: everyday) }
        // "E amanhã?", "e em Dourados?", right after the weather.
        // "E amanhã?", "e na sexta?", right after the agenda: whichever of the two was asked last.
        let agendaLast = (NusyAgenda.readAt ?? .distantPast) > (NusyEverydayActions.askedAt ?? .distantPast)
        if agendaLast, let more = NusyAgenda.following(input) { return more }
        if let more = NusyEverydayActions.following(input) { return NusyEverydayActions.command(for: .weather(more)) }
        // The person's own routines come first: only names they gave.
        if let intent = NusyRoutineIntent.parse(input, names: NusyRoutines.shared.names) { return NusyRoutines.command(for: intent) }
        // Several things in one sentence, each of them understood by itself.
        let several = NusyMeaning.parts(input)
        if !several.isEmpty, several.allSatisfy({ NusyRoutines.step($0) != nil }) { return NusyRoutines.command(doing: several) }
        // Reminders and the calendar, kept on this Mac.
        if let intent = NusyAgendaIntent.parse(input) { return NusyAgenda.command(for: intent) }
        // Files, folders and the terminal: found on this Mac, no AI.
        if let intent = NusyFileIntent.parse(input), NusyFiles.applies(intent), !(NusyAI.shared.cloud != nil && NusyAI.shared.availability == .available && intent.named.map(NusyMeaning.isVague) == true) { return NusyFiles.command(for: intent) }
        // With a model that looks things up, the browser opens only when that's what was asked for.
        let quiet = NusyAI.shared.searchesQuietly && !NusyAIPlan.asksToOpen(input)
        if let intent = NusyCommandIntent.parse(input) {
            // Not understood as it is: a model that knows how to ask may still make sense of it.
            let smart = NusyAI.shared.cloud != nil && NusyAI.shared.availability == .available
            if smart {
                switch intent {
                case .unsupported: return nil
                // "Abre isso", "pesquisa aquilo": no name in it, only the conversation says what it is.
                case .webSearch(let q), .spotifySearch(let q), .youtubeSearch(let q): if NusyMeaning.isVague(q) { return nil }
                case .music(let m): if NusyMeaning.isVague(m.query) { return nil }
                case .openApp(let n): if NusyMeaning.isVague(n) { return nil }
                default: break
                }
            }
            // "Abre o Safari e o Notion"
            if case .openApp(let n) = intent, target(n) == nil {
                let apps = NusyMeaning.names(n)
                if !apps.isEmpty, apps.allSatisfy({ target($0) != nil }) { return NusyRoutines.command(doing: apps.map { "abre " + $0 }) }
                // No such app here: it may be something else that was meant.
                if smart { return nil }
            }
            if case .webSearch = intent, quiet {} else { return NusyCommandActions.command(for: intent) }
        }
        if MacHealth.isRequest(input) {
            return NotchCommand(title: L("healthCommand"), icon: "stethoscope", answers: true) {
                let report = MacHealth.report(MacHealth.capture())
                return .init(icon: "stethoscope", title: report.title, detail: report.detail, ok: report.ok)
            }
        }
        let launcher = Launcher.shared
        // The timer and the volume in a whole sentence: said again in the short form read below.
        let short: String?
        switch NusyDeviceIntent.parse(t) {
        case .start(let length): short = duration(length).flatMap { $0 <= 24 * 3600 ? "timer " + FocoTimer.compact($0) : nil }
        case .cancel: short = "timer off"
        case .left: short = "quanto falta"
        case .volume(let n): short = "volume \(n)"
        case nil: short = nil
        }
        // Already short: read below, not again here.
        if let short, short != t { return understand(short) }

        // Questions: answered right away.
        let questions: [(words: [String], title: String, icon: String, answer: () -> NotchState.Toast)] = [
            (["que horas sao", "que hora e", "que horas", "horas", "hora", "what time is it", "time", "que hora es"], "cmd.time", "clock", {
                let f = DateFormatter(); f.timeStyle = .short; f.dateStyle = .none
                let d = DateFormatter(); d.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
                return .init(icon: "clock", title: f.string(from: Date()), detail: d.string(from: Date()), ok: true)
            }),
            (["que dia e hoje", "que dia e", "qual a data de hoje", "qual e a data de hoje", "data de hoje", "what day is it", "what day is today", "what's the date", "whats the date",
              "que dia es hoy", "que fecha es hoy"], "cmd.date", "calendar", {
                let d = DateFormatter(); d.setLocalizedDateFormatFromTemplate("EEEEdMMMMyyyy")
                return .init(icon: "calendar", title: d.string(from: Date()), detail: nil, ok: true)
            }),
            (["que musica e essa", "qual musica", "que musica e", "o que esta tocando", "que musica ta tocando", "qual e a musica",
              "what's playing", "whats playing", "what song is this", "que cancion es", "que suena"], "cmd.song", "music.note", {
                guard let np, np.hasMedia else { return .init(icon: "music.note", title: L("cmd.nothingPlaying"), detail: nil, ok: false) }
                return .init(icon: "music.note", title: np.title, detail: np.artist.isEmpty ? nil : np.artist, ok: true)
            }),
            (["bateria", "quanto de bateria", "como esta a bateria", "battery", "how much battery", "cuanta bateria"], "cmd.battery", "battery.75", {
                guard let b = Battery.level() else { return .init(icon: "powerplug", title: L("cmd.noBattery"), detail: nil, ok: true) }
                return .init(icon: b.plugged ? "bolt.fill" : "battery.75", title: "\(b.percent)%",
                             detail: L(b.plugged ? "batteryCharging" : "batteryUnplugged"), ok: b.percent > 15 || b.plugged)
            }),
            (["quanto falta", "quanto tempo falta", "tempo restante", "how much time left", "time left", "cuanto falta"], "cmd.timeLeft", "timer", {
                guard let foco = FocoTimer.current, foco.session != nil else { return .init(icon: "timer", title: L("cmd.noTimer"), detail: nil, ok: false) }
                return .init(icon: "timer", title: FocoTimer.clock(foco.remaining(at: Date())), detail: L("cmd.left"), ok: true)
            }),
            (["obrigado", "obrigada", "valeu", "thanks", "thank you", "gracias"], "cmd.thanks", "heart.fill", {
                NusyBrain.shared.happy()
                return .init(icon: "heart.fill", title: L("cmd.welcome"), detail: nil, ok: true)
            }),
        ]
        for q in questions where q.words.contains(t) {
            return NotchCommand(title: L(q.title), icon: q.icon, answers: true) { q.answer() }
        }
        // Louder, quieter, in steps of 10%.
        let up = ["aumenta o volume", "aumentar o volume", "aumenta", "mais alto", "sobe o volume", "volume mais alto", "louder", "volume up", "sube el volumen"]
        let down = ["abaixa o volume", "abaixar o volume", "abaixa", "mais baixo", "diminui o volume", "volume mais baixo", "quieter", "volume down", "baja el volumen"]
        if up.contains(t) || down.contains(t) {
            let step: Float = up.contains(t) ? 0.1 : -0.1
            return NotchCommand(title: L(step > 0 ? "cmd.louder" : "cmd.quieter"), icon: step > 0 ? "speaker.wave.3.fill" : "speaker.wave.1.fill") {
                guard let v = SystemVolume.get(), let now = SystemVolume.set(min(1, max(0, v + step))) else { return nil }
                return .init(icon: SystemVolume.icon(now), title: L("cmd.volume", Int((now * 100).rounded())), detail: nil, ok: true)
            }
        }
        // Timer
        if let rest = split(t, ["timer", "temporizador", "cronometro", "alarme"]) {
            if ["off", "stop", "para", "parar", "cancela", "cancelar", "cancel"].contains(rest) {
                return NotchCommand(title: L("timerCancel"), icon: "timer") { FocoTimer.current?.stopOwn(); return nil }
            }
            guard let secs = duration(rest.isEmpty ? "25" : rest), secs <= 24 * 3600 else { return nil }
            return NotchCommand(title: L("cmd.timer", FocoTimer.spoken(secs)), icon: "timer") {
                FocoTimer.current?.startOwn(seconds: secs); return nil
            }
        }
        // Keep awake
        if let rest = split(t, ["manter acordado", "mantem acordado", "mantem o mac acordado", "manter o mac acordado", "keep the mac awake", "keep my mac awake", "stay awake", "manten el mac despierto", "mantener el mac despierto", "manten despierto", "acordado", "cafe", "awake", "keep awake", "cafeina", "despierto"]) {
            let secs = rest.isEmpty ? nil : NusyDeviceIntent.awake(rest, length: duration)
            // A length that wasn't understood must not become "until I turn it off".
            guard rest.isEmpty || secs != nil else { return nil }
            return NotchCommand(title: L("cmd.awake", secs.map(FocoTimer.spoken) ?? L("untilOff")), icon: "cup.and.heat.waves.fill") {
                launcher.keepAwake(for: secs); return nil
            }
        }
        if ["dormir", "pode dormir", "sleep", "para de manter acordado", "parar de manter acordado"].contains(t) {
            return NotchCommand(title: L("keepAwakeStop"), icon: "moon.zzz.fill") { launcher.stopAwake(); return nil }
        }
        // Music
        let music: [(words: [String], title: String, icon: String, act: (NowPlaying) -> Void)] = [
            (["proxima", "proxima musica", "pula", "pula a musica", "pula essa", "pula essa musica", "passa a musica", "passa para a proxima", "toca a proxima", "next song", "pular", "next", "skip", "siguiente"], "cmd.next", "forward.fill", { $0.next() }),
            (["anterior", "musica anterior", "volta a musica", "toca a anterior", "volta", "voltar", "previous", "back", "atras"], "cmd.previous", "backward.fill", { $0.previous() }),
            (["pausa", "pausar", "pause", "pausa a musica", "pausar a musica", "pausa o spotify", "pause the music", "para a musica", "stop music"], "cmd.pause", "pause.fill", { if $0.isPlaying { $0.playPause() } }),
            (["toca", "tocar", "play", "continua", "continuar", "resume", "reproducir"], "cmd.play", "play.fill", { if !$0.isPlaying { $0.playPause() } }),
        ]
        let modes: [(words: [String], title: String, icon: String, act: (NowPlaying) -> Void)] = [
            (["aleatorio", "modo aleatorio", "ativa o aleatorio", "ativa o modo aleatorio", "liga o aleatorio", "embaralha", "embaralhar", "shuffle", "shuffle on", "aleatorio on"], "shuffleOn", "shuffle", { $0.setShuffle(true) }),
            (["desativa o aleatorio", "desativa o modo aleatorio", "desliga o aleatorio", "tira do aleatorio", "shuffle off"], "shuffleOff", "shuffle", { $0.setShuffle(false) }),
            (["repete", "repetir", "repete a musica", "repetir a musica", "modo repetir", "ativa o repetir", "repeat", "repeat on", "repite"], "repeatOn", "repeat", { $0.setRepeat(.one) }),
            (["para de repetir", "parar de repetir", "desativa o repetir", "desliga o repetir", "nao repete", "repeat off"], "repeatOff", "repeat", { $0.setRepeat(.off) }),
            (["curte", "curtir", "curte a musica", "curte essa musica", "curtir musica", "curtir essa musica", "gostei dessa musica", "salva essa musica", "like", "like this song", "me gusta"], "likeSong", "heart.fill", { $0.setLiked(true) }),
            (["descurte", "descurtir", "descurte essa musica", "descurtir essa musica", "unlike", "unlike this song"], "unlikeSong", "heart.slash", { $0.setLiked(false) }),
        ]
        for m in music + modes where m.words.contains(t) {
            return NotchCommand(title: L(m.title), icon: m.icon) { if let np { m.act(np) }; return nil }
        }
        if let rest = split(t, ["volume", "vol", "volumen"]), rest.range(of: #"^\d{1,3}\s*%?$"#, options: .regularExpression) != nil, let n = Int(rest.filter(\.isNumber)), (0...100).contains(n) {
            return NotchCommand(title: L("cmd.volume", n), icon: SystemVolume.icon(Float(n) / 100)) {
                _ = SystemVolume.set(Float(n) / 100); return nil
            }
        }
        // "Para", "cancela", "deixa pra lá": what's playing, or the answer and whatever it was waiting for.
        if ["para", "pare", "parar", "chega", "cancela", "cancelar", "deixa pra la", "deixa para la", "esquece", "stop", "cancel", "never mind", "nevermind", "olvidalo"].contains(t) {
            return NotchCommand(title: L("cmd.stopAll"), icon: "stop.fill") {
                NusyFiles.forgetPending()
                NusyRoutines.shared.stop()
                if let np, np.isPlaying, ["para", "pare", "parar", "stop", "chega"].contains(t) { np.playPause() }
                return nil
            }
        }
        // A note keeps your own words, not the folded ones.
        if let rest = split(t, ["nota", "anota", "anotar", "note", "apunta"]), !rest.isEmpty {
            let text = (originalRest(input) ?? rest).replacingOccurrences(of: #"^a[ií]\s*[:,]?\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            return NotchCommand(title: L("cmd.note", text), icon: "pencil") {
                let m = QuickNote.shared.model
                m.text = m.text.isEmpty ? text : m.text + "\n" + text
                return .init(icon: "pencil", title: L("cmd.noted"), detail: text, ok: true)
            }
        }
        if ["bloquear", "bloqueia", "bloquear tela", "bloqueia a tela", "bloquear a tela", "trava a tela", "travar a tela", "bloqueia o mac", "lock the screen", "lock", "lock screen", "bloquea"].contains(t) {
            return NotchCommand(title: L("lockScreen"), icon: "lock.fill") { Launcher.lockScreen(); return nil }
        }
        if let rest = split(t, ["pesquisa", "pesquisar", "procura", "procurar", "google", "search", "busca", "buscar"]), !rest.isEmpty, !quiet {
            let q = originalRest(input) ?? rest
            return NotchCommand(title: L("cmd.search", q), icon: "magnifyingglass") {
                var c = URLComponents(string: "https://www.google.com/search")!
                c.queryItems = [URLQueryItem(name: "q", value: q)]
                if let u = c.url { NSWorkspace.shared.open(u) }
                return nil
            }
        }
        let links: [(words: [String], title: String, icon: String, url: String)] = [
            (["plano", "plan", "ver o plano"], "seePlan", "list.bullet", "notchuser://plan"),
            (["ajustes", "configuracoes", "settings", "preferencias", "preferences"], "settings", "gearshape", "notchuser://settings"),
            (["letra", "letras", "lyrics"], "addonLyrics", "quote.bubble", "notchuser://lyrics"),
        ]
        for l in links where l.words.contains(t) {
            return NotchCommand(title: L(l.title), icon: l.icon) {
                if let u = URL(string: l.url) { NSWorkspace.shared.open(u) }; return nil
            }
        }
        if let rest = split(t, ["atalho", "shortcut", "roda", "rodar", "run", "executa", "atajo"]),
           let sc = shortcuts.first(where: { fold($0) == rest }) ?? (rest.count >= 3 ? shortcuts.first(where: { fold($0).hasPrefix(rest) }) : nil) {
            return NotchCommand(title: L("cmd.runShortcut", sc), icon: "square.stack.3d.up.fill") {
                launcher.open(LaunchItem(kind: .shortcut, target: sc, title: sc)); return nil
            }
        }
        if let rest = split(t, ["abre", "abrir", "abra", "open", "abri", "inicia", "launch"]) { return target(rest) }
        if let rest = split(t, ["fecha", "fechar", "feche", "close", "quit", "cierra", "cerrar", "sai do", "sair do", "sai da", "sair da"]) {
            return closing(rest)
        }
        // Just a length of time: a timer. Just a name: open it.
        if t.first?.isNumber == true, let secs = duration(t), secs <= 24 * 3600 {
            return NotchCommand(title: L("cmd.timer", FocoTimer.spoken(secs)), icon: "timer") {
                FocoTimer.current?.startOwn(seconds: secs); return nil
            }
        }
        // As it was typed: capitals matter in a link.
        return target(input)
    }
}

/// Speaking to the command bar: Apple's speech recognition, on the Mac itself when the language
/// allows. Listens only while the bar shows it's listening, and stops after a short silence.
final class VoiceInput {
    static let shared = VoiceInput()
    private var engine: AVAudioEngine { NusyAudioCapture.shared.engine }
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var quiet: DispatchWorkItem?
    private var limit: DispatchWorkItem?
    private var sessionID = UUID()
    private var lastText = ""
    private var authorizing = false
    private var tapped = false
    private(set) var listening = false
    /// The words so far, and whether they're final.
    var onText: ((String, Bool) -> Void)?
    var onListening: ((Bool) -> Void)?
    /// Why it couldn't listen (no permission, no recognizer for the language).
    var onProblem: ((String) -> Void)?

    private var interruptions: [NSObjectProtocol] = []
    private init() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            interruptions.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.cancel() })
        }
        interruptions.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: NusyAudioCapture.shared.engine, queue: .main) { [weak self] _ in
            if self?.listening == true { self?.cancel() }
        })
    }

    private var locale: Locale {
        switch Settings.shared.resolved {
        case "pt": return Locale(identifier: "pt-BR")
        case "es": return Locale(identifier: "es-ES")
        default: return Locale(identifier: "en-US")
        }
    }

    func toggle() { listening ? finish() : start() }

    private let log = Logger(subsystem: "io.github.notchuser", category: "voice")

    func start() {
        guard !listening, !authorizing, !NusyTrainer.shared.active, !NusyVoiceLearning.shared.active else { return }
        sessionID = UUID()
        lastText = ""
        quiet?.cancel(); limit?.cancel()
        task?.cancel(); request?.endAudio()
        let id = sessionID
        authorizing = true
        log.notice("bar: asking to listen")
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                guard id == self.sessionID else { return }
                self.log.notice("bar: speech permission \(status.rawValue, privacy: .public)")
                guard status == .authorized else { self.fail(L("voiceNoSpeech")); return }
                AVCaptureDevice.requestAccess(for: .audio) { ok in
                    DispatchQueue.main.async {
                        guard id == self.sessionID else { return }
                        self.authorizing = false
                        self.log.notice("bar: microphone permission \(ok, privacy: .public)")
                        guard ok else { self.fail(L("voiceNoMic")); return }
                        guard !NusyTrainer.shared.active, !NusyVoiceLearning.shared.active else { self.cleanUp(); return }
                        // One listener at a time: "Nusy" waits while the bar listens.
                        NusyWake.shared.pause(true)
                        self.begin()
                    }
                }
            }
        }
    }

    private func begin() {
        guard !listening, let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            log.notice("bar: no recognizer for \(self.locale.identifier, privacy: .public)")
            fail(L("voiceUnavailable")); return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        // On the Mac when the language allows it: then what you say never leaves it.
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        req.taskHint = .search
        guard recognizer.supportsOnDeviceRecognition else { fail(L("wakeNoDevice")); return }
        let id = sessionID
        var meter = VoiceMeter()   // only touched by the capture's own queue
        do {
            try NusyAudioCapture.shared.subscribe("command", priority: 10) { buffer, samples, _ in
                req.append(buffer)
                // Nusy moves with the voice, as when it's called by name.
                guard let level = meter.feed(samples, at: ProcessInfo.processInfo.systemUptime) else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, id == self.sessionID, self.listening else { return }
                    NusyBrain.shared.voice(level)
                }
            }
            tapped = true
        } catch { fail(L("voiceNoMic")); return }
        log.notice("bar: listening (\(self.locale.identifier, privacy: .public), on device: \(recognizer.supportsOnDeviceRecognition, privacy: .public))")
        req.contextualStrings = ["Nusy", "Nuzi"]
        request = req
        listening = true
        NusyBrain.shared.express(.listening)
        onListening?(true)
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async { self?.receive(result, error, session: id) }
        }
        // Never listens for long.
        let l = DispatchWorkItem { [weak self] in self?.finish() }
        limit = l
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: l)
    }

    /// How loud the voice is over the room, ten times a second. Keeps only that number, never the sound.
    struct VoiceMeter {
        private var floor: Float = 0.01, peak: Float = 0, last = -1.0
        mutating func feed(_ samples: [Float], at now: Double) -> Double? {
            for i in stride(from: 0, to: samples.count, by: 4) { peak = max(peak, abs(samples[i])) }
            guard now - last >= 0.1 else { return nil }
            last = now
            let p = peak
            peak = 0
            let voice = p > max(0.02, floor * 2.5)
            // The room is learned while nobody talks (and forgotten slowly if it only got louder).
            floor += (min(p, 0.2) - floor) * (voice ? 0.002 : 0.05)
            return voice ? Double(min(1, sqrt(p) * 1.6)) : 0
        }
    }

    private func receive(_ result: SFSpeechRecognitionResult?, _ error: Error?, session id: UUID) {
        guard id == sessionID, listening || result?.isFinal == true else { return }
        if let result {
            let text = result.bestTranscription.formattedString
            if error == nil && !result.isFinal && text == lastText && quiet != nil { return }
            lastText = text
            onText?(text, result.isFinal)
            if result.isFinal { cleanUp(); return }
            // A short pause ends it.
            quiet?.cancel()
            let endpointLimit = Date().addingTimeInterval(1.2)
            let q = DispatchWorkItem { [weak self] in self?.finishAfterPause(session: id, limit: endpointLimit) }
            quiet = q
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: q)
        }
        if let error {
            log.notice("bar: recognition ended: \(error.localizedDescription, privacy: .public)")
            cleanUp()
        }
    }

    private func finishAfterPause(session id: UUID, limit: Date) {
        guard id == sessionID, listening else { return }
        if NusyAudioCapture.shared.voiceIsRecent && Date() < limit {
            let q = DispatchWorkItem { [weak self] in self?.finishAfterPause(session: id, limit: limit) }
            quiet = q
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: q)
        } else { finish() }
    }

    /// Stops listening; the last words arrive as final.
    func finish() {
        guard listening else { return }
        stopEngine()
        request?.endAudio()
        NusyBrain.shared.express(.thinking)
        listening = false
        onListening?(false)
        // If the recognizer has nothing more to say, don't wait on it.
        let id = sessionID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, id == self.sessionID else { return }
            let text = self.lastText
            let deliver = self.onText
            self.cleanUp()
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { deliver?(text, true) }
        }
    }

    /// Throws away what was heard (the bar was closed).
    func cancel() { cleanUp() }

    private func stopEngine() {
        NusyAudioCapture.shared.unsubscribe("command")
        tapped = false
    }

    private func fail(_ message: String) {
        cleanUp()
        NusyBrain.shared.express(.confused)
        onProblem?(message)
    }

    private func cleanUp() {
        sessionID = UUID()
        lastText = ""
        authorizing = false
        NusyBrain.shared.endListening()
        quiet?.cancel(); quiet = nil
        limit?.cancel(); limit = nil
        stopEngine()
        task?.cancel(); task = nil
        request?.endAudio(); request = nil
        if listening { listening = false; onListening?(false) }
        NusyWake.shared.pause(false)
    }
}

/// A panel that takes typing without bringing the whole app forward, like Spotlight.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The bar that drops from the notch on ⌃⌥K: type, see what it'll do, Enter.
final class CommandBar: NSObject, NSWindowDelegate {
    static let shared = CommandBar()
    private var panel: KeyPanel?
    final class Model: ObservableObject {
        /// A "?" by itself opens the ideas; anything else typed puts them away.
        @Published var text = "" {
            didSet {
                guard text != oldValue else { return }
                if NusyDiscovery.isAsking(text) { if !ideas.open { showIdeas() } } else if ideas.open { ideas.hide() }
            }
        }
        /// "O que posso pedir agora?": the list under the field.
        @Published var ideas = NusyDiscoveryMenu() {
            didSet { if ideas.open != oldValue.open { onIdeas?(ideas.open) } }
        }
        /// What the app knows now (what's playing, a timer): set by the bar, replaceable in tests.
        var context: () -> NusyDiscovery.Context = { .init() }
        var language: () -> String = { Settings.shared.resolved }
        var onIdeas: ((Bool) -> Void)?
        /// A phrase went into the field: the field gets the focus back, caret at the end.
        var onPicked: ((String) -> Void)?

        func showIdeas() { ideas.show(NusyDiscovery.suggestions(for: context(), language: language())) }

        /// A key while the ideas are open; true when it was theirs, so the field never sees it
        /// (the Enter that picks a phrase does not send it too).
        @discardableResult
        func press(_ key: NusyDiscoveryMenu.Key) -> Bool { apply(ideas.press(key)) }
        func pick(_ i: Int) { apply(ideas.pick(i)) }

        @discardableResult
        private func apply(_ outcome: NusyDiscoveryMenu.Outcome) -> Bool {
            switch outcome {
            case .ignored: return false
            case .handled: return true
            case .fill(let phrase): text = phrase; onPicked?(phrase); return true
            // Escape: the list goes, the bar stays; the "?" that opened it goes too.
            case .closed: if NusyDiscovery.isAsking(text) { text = "" }; return true
            }
        }
        @Published var listening = false
        @Published var problem: String?
        /// Counts what wasn't understood: the field shakes.
        @Published var refused: CGFloat = 0
        /// It grows out of this point when the loose mascot opens it.
        @Published var originX: CGFloat = 0.5
        @Published var originY: CGFloat = 0
        @Published var grown = true
        var command: NotchCommand? { CommandReader.understand(text) ?? NusyAI.shared.fallbackCommand(for: text) ?? CommandReader.read(text) }
    }
    let model = Model()
    /// Where the closed bar is, the screen's usable area and how high the panel may go (under the notch).
    private var closedFrame = NSRect.zero
    private var visibleFrame = NSRect.zero
    private var ceiling: CGFloat = 0
    private var keys: Any?

    /// What the app already knows, nothing asked of the system: the player it watches and its own timer.
    static func discoveryContext(np: NowPlaying?, timerRunning: Bool, meeting: Bool = false) -> NusyDiscovery.Context {
        let media: NusyDiscovery.Media
        if let np, np.hasMedia { media = !np.canControl ? .uncontrollable : np.isPlaying ? .playing : .paused } else { media = .none }
        return .init(media: media, timerRunning: timerRunning, meeting: meeting)
    }

    /// The keys the ideas list answers to: arrows, Enter and Escape, with no ⌘⌃⌥.
    static func discoveryKey(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> NusyDiscoveryMenu.Key? {
        guard modifiers.intersection([.command, .control, .option]).isEmpty else { return nil }
        switch keyCode {
        case 125: return .down
        case 126: return .up
        case 36, 76: return .enter
        case 53: return .escape
        default: return nil
        }
    }

    override init() {
        super.init()
        model.context = { Self.discoveryContext(np: CommandReader.np, timerRunning: FocoTimer.current?.session != nil,
                                                         meeting: UpcomingEvent.shared.callNow(at: Date()) != nil) }
        model.onIdeas = { [weak self] open in self?.ideasChanged(open) }
        model.onPicked = { [weak self] phrase in self?.picked(phrase) }
        let voice = VoiceInput.shared
        voice.onListening = { [weak self] on in self?.model.listening = on }
        voice.onProblem = { [weak self] why in self?.model.problem = why }
        voice.onText = { [weak self] text, final in
            guard let self, self.isOpen else { return }
            self.model.text = text
            // Said clearly enough to know what to do: done, no Enter needed. A search waits for Enter.
            if final, !text.isEmpty, CommandReader.understand(text) != nil || NusyAI.shared.fallbackCommand(for: text) != nil {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isOpen, self.model.text == text else { return }
                    self.submit()
                }
            }
        }
    }

    /// The microphone in the bar, or ⌃⌥K while the bar is open.
    func listen() {
        model.problem = nil
        VoiceInput.shared.toggle()
    }
    /// Says how it went, in the notch.
    var onResult: ((NotchState.Toast) -> Void)?
    private static let size = NSSize(width: 470, height: 52)

    var isOpen: Bool { panel?.isVisible == true }

    /// ⌃⌥K: opens the bar; pressed again while it's open, it listens.
    func toggle() { isOpen ? listen() : show() }

    /// `mascot`: the loose Nusy it comes out of; without one, under the notch. `fromNotch`: asked from the
    /// open notch, which has just closed: the bubble grows out of it instead of only fading in.
    /// `ideas`: opens with "O que posso pedir agora?" showing (from the Nusy menu).
    func show(from mascot: CGRect? = nil, fromNotch: Bool = false, ideas: Bool = false) {
        NusySimpleWake.shared.stopFollowing()
        NusyAI.shared.cancel(hideResponse: true)
        CommandReader.refresh()
        model.text = ""
        model.problem = nil
        model.ideas.hide()
        if panel == nil {
            let p = KeyPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.isReleasedWhenClosed = false
            p.delegate = self
            let host = NSHostingController(rootView: CommandBarView(
                model: model, submit: { [weak self] in self?.submit() }, cancel: { [weak self] in self?.close() },
                listen: { [weak self] in self?.listen() }))
            // The bar sets the panel's size itself (it grows downward for the ideas, never up into the notch).
            host.sizingOptions = []
            p.contentViewController = host
            panel = p
        }
        if keys == nil {
            // Arrows, Enter and Escape reach the ideas before the field: the Enter that picks never sends.
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let p = self.panel, p.isKeyWindow, self.model.ideas.open,
                      let key = Self.discoveryKey(keyCode: event.keyCode, modifiers: event.modifierFlags) else { return event }
                // A word still being composed (accents, other alphabets) keeps its Enter and Escape.
                if let editor = p.firstResponder as? NSTextView, editor.hasMarkedText() { return event }
                return self.model.press(key) ? nil : event
            }
        }
        guard let p = panel, let s = NusyBubble.preferredScreen else { return }
        // Just under the notch, as if it came out of it.
        let top = s.frame.maxY - (s.hasNotch ? s.safeAreaInsets.top : 24) - 8
        var frame = NSRect(x: s.frame.midX - Self.size.width / 2, y: top - Self.size.height, width: Self.size.width, height: Self.size.height)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        model.grown = true
        let loose = mascot.flatMap { m in NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: m.midX, y: m.midY)) }).map { (m, $0) } }
        if loose != nil || fromNotch {
            if let (mascot, screen) = loose {
                let place = NusyCommandLayout.place(Self.size, mascot: mascot, visible: screen.visibleFrame)
                frame = place.frame
                model.originX = place.anchorX; model.originY = place.above ? 1 : 0
            } else {
                // From the notch's middle, downward.
                model.originX = 0.5; model.originY = 0
            }
            model.grown = still
            if !still {
                p.hasShadow = false
                DispatchQueue.main.async { [weak self] in
                    withAnimation(NotchMoves.change) { self?.model.grown = true }
                }
                // The shadow follows the final shape.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { p.hasShadow = true; p.invalidateShadow() }
            }
        }
        p.setFrame(frame, display: false)
        closedFrame = frame
        let screen = loose?.1 ?? s
        visibleFrame = screen.visibleFrame
        // Under the notch it never climbs toward the camera; beside the loose Nusy, the menu bar is the limit.
        ceiling = loose != nil ? screen.visibleFrame.maxY : frame.maxY
        p.alphaValue = 0
        p.makeKeyAndOrderFront(nil)
        // Typing right after ⌃⌥K must land in the field: focus it now, not when SwiftUI gets to it.
        p.contentView?.layoutSubtreeIfNeeded()
        if let field = Self.textField(in: p.contentView) { p.makeFirstResponder(field) }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.16; p.animator().alphaValue = 1 }
        NusySounds.play(.call)
        if ideas { model.showIdeas() }
    }

    /// The ideas opened or closed: the panel takes the room below the bar, or gives it back once they've gone.
    private func ideasChanged(_ open: Bool) {
        guard let p = panel, p.isVisible || open else { return }
        let target = NusyDiscovery.frame(closed: closedFrame, open: open, count: model.ideas.items.count,
                                         visible: visibleFrame, ceiling: ceiling)
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if open {
            p.setFrame(target, display: true)
            p.invalidateShadow()
            NSAccessibility.post(element: p, notification: .announcementRequested, userInfo: [
                .announcement: L("discoveryTitle") + " " + L("discoveryOpened", model.ideas.items.count),
                .priority: NSAccessibilityPriorityLevel.high.rawValue])
        } else {
            // Let the list fade first; it shrinks only if it's still closed by then.
            DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0 : 0.2)) { [weak self] in
                guard let self, let p = self.panel, !self.model.ideas.open else { return }
                p.setFrame(self.closedFrame, display: true)
                p.invalidateShadow()
            }
        }
    }

    /// A phrase is in the field: focus back there, caret at the end, ready to edit or send.
    private func picked(_ phrase: String) {
        DispatchQueue.main.async { [weak self] in
            guard let p = self?.panel, let field = Self.textField(in: p.contentView) else { return }
            p.makeFirstResponder(field)
            if let editor = field.currentEditor() {
                editor.selectedRange = NSRange(location: (editor.string as NSString).length, length: 0)
            }
            NSAccessibility.post(element: field, notification: .announcementRequested, userInfo: [
                .announcement: L("discoveryChosen", phrase), .priority: NSAccessibilityPriorityLevel.high.rawValue])
        }
    }

    private static func textField(in view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let f = view as? NSTextField, f.isEditable { return f }
        for sub in view.subviews { if let f = textField(in: sub) { return f } }
        return nil
    }

    func close() {
        VoiceInput.shared.cancel()
        guard let p = panel, p.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.12; p.animator().alphaValue = 0 }, completionHandler: { p.orderOut(nil) })
    }

    private func submit() {
        if VoiceInput.shared.listening { VoiceInput.shared.finish() }
        // A "?" alone is never sent: it asks for ideas.
        if NusyDiscovery.isAsking(model.text) { if !model.ideas.open { model.showIdeas() }; return }
        guard let c = model.command else {
            NusySounds.play(.clarify)
            if !model.text.trimmingCharacters(in: .whitespaces).isEmpty {
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { model.refused += 1 }
                else { withAnimation(.linear(duration: 0.3)) { model.refused += 1 } }
            }
            return
        }
        let input = model.text
        if !c.presentsItself, CommandReader.understand(input) != nil { NusyAI.shared.cancel(); NusyAI.shared.rememberDirect(input) }
        close()
        perform(c)
    }

    /// Does it and says how it went: from the bar, or from a button under an answer.
    func perform(_ c: NotchCommand) {
        if c.presentsItself { _ = c.run(); return }
        NusyBrain.shared.express(.thinking)
        let toast = c.run() ?? .init(icon: c.icon, title: c.title, detail: nil, ok: true)
        if c.answers {
            let answer = toast.detail.map { toast.title + "\n" + $0 } ?? toast.title
            if c.completionIsDeferred && toast.ok {
                    NusyBubble.shared.show(answer, expression: .thinking)
                } else {
                    NusyBubble.shared.done(answer, linger: NusyBubble.reading(answer), expression: toast.ok ? .answering : .confused)
                }
        } else {
            NusyBrain.shared.express(toast.ok ? .happy : .confused)
            NusySounds.play(toast.ok ? .complete : .clarify)
            onResult?(toast)
        }
    }

    // Clicking anywhere else puts it away.
    func windowDidResignKey(_ notification: Notification) { close() }
}

/// Only the field: write (or speak) and Enter.
struct CommandBarView: View {
    @ObservedObject var model: CommandBar.Model
    var submit: () -> Void
    var cancel: () -> Void
    var listen: () -> Void
    @FocusState private var focused: Bool
    private var empty: Bool { model.text.trimmingCharacters(in: .whitespaces).isEmpty }
    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The bar as it always is; "O que posso pedir agora?" opens below it, never over the notch.
    var body: some View {
        VStack(spacing: NusyDiscovery.gap) {
            bar
            if model.ideas.open {
                CommandIdeasView(menu: model.ideas, pick: model.pick, hover: { model.ideas.highlight($0) })
                    // Reduce Motion: it only fades in, it doesn't slide.
                    .transition(still ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(width: NusyDiscovery.width, height: NusyDiscovery.panelHeight(count: model.ideas.items.count, open: model.ideas.open), alignment: .top)
        .animation(still ? .easeOut(duration: 0.12) : NotchMoves.change, value: model.ideas.open)
        .environment(\.colorScheme, .dark)
    }

    private var bar: some View {
        HStack(spacing: 10) {
            // The app's warm light when there's something to send or it's listening.
            Image(systemName: "sparkle").font(.system(size: 15, weight: .semibold))
                .foregroundColor(empty && !model.listening ? .white.opacity(0.6) : SettingsInk.accent)
                .animation(.easeOut(duration: 0.18), value: empty)
            TextField("", text: $model.text, prompt: Text(model.listening ? L("voiceListening") : model.problem ?? L("cmd.placeholder")).foregroundColor(.white.opacity(0.45)))
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(.white)
                .focused($focused)
                .onSubmit(submit)
                .accessibilityLabel(L("cmd.placeholder"))
            // Speak while it's empty (⌃⌥K again does the same); send once something is written.
            Button(action: empty || model.listening ? listen : submit) {
                Image(systemName: model.listening ? "waveform" : empty ? "mic.fill" : "arrow.up")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(empty && !model.listening ? .white.opacity(0.75) : .black)
                    .symbolEffect(.variableColor.iterative, isActive: model.listening)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(empty && !model.listening ? Color.white.opacity(0.1) : SettingsInk.accent))
                    .animation(.easeOut(duration: 0.18), value: empty)
            }
            .buttonStyle(.plain)
            .help(empty || model.listening ? L("voiceHelp") : L("cmd.send"))
            .accessibilityLabel(empty || model.listening ? L("voiceHelp") : L("cmd.send"))
        }
        .padding(.leading, 18).padding(.trailing, 10)
        .frame(width: NusyDiscovery.width, height: NusyDiscovery.barHeight)
        .background(Capsule().fill(LinearGradient(colors: [Color.black.opacity(0.94), NotchInk.ember.opacity(0.96)], startPoint: .top, endPoint: .bottom)))
        // Listening: the edge glows in the warm light, as the notch does.
        .overlay(Capsule().strokeBorder(model.listening ? SettingsInk.accent.opacity(0.7) : Color.white.opacity(0.12), lineWidth: model.listening ? 1.2 : 0.8))
        .shadow(color: SettingsInk.accent.opacity(model.listening ? 0.35 : 0), radius: 14)
        .animation(.easeInOut(duration: 0.25), value: model.listening)
        .clipShape(Capsule())
        .modifier(CommandShake(count: model.refused))
        .scaleEffect(model.grown ? 1 : 0.16, anchor: UnitPoint(x: model.originX, y: model.originY))
        .opacity(model.grown ? 1 : 0)
        .onExitCommand(perform: cancel)
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}

/// "O que posso pedir agora?": up to three phrases in the bar's own black and warm light. A click (or Enter
/// on the highlighted one) only fills the field; sending stays a separate, deliberate step.
struct CommandIdeasView: View {
    let menu: NusyDiscoveryMenu
    var pick: (Int) -> Void
    var hover: (Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("discoveryTitle"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white.opacity(0.6))
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(menu.items.enumerated()), id: \.offset) { i, idea in
                let on = menu.highlighted == i
                Button { pick(i) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: idea.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(SettingsInk.accent)
                            .frame(width: 18)
                        Text(idea.phrase)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if on { Image(systemName: "return").font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(0.5)) }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: NusyDiscovery.rowHeight)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(on ? 0.12 : 0)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 6)
                .onHover { inside in if inside { hover(i) } else if on { hover(nil) } }
                .accessibilityLabel(idea.phrase)
                .accessibilityHint(L("discoveryRowHint"))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Text(L("discoveryHint"))
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.45))
                .lineLimit(1)
                .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 12)
        }
        .frame(width: NusyDiscovery.width, height: NusyDiscovery.chrome + CGFloat(menu.items.count) * NusyDiscovery.rowHeight, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(LinearGradient(colors: [Color.black.opacity(0.94), NotchInk.ember.opacity(0.96)], startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("discoveryTitle"))
    }
}

/// Not understood: a short shake, the words stay to be fixed.
struct CommandShake: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat { get { count } set { count = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(count * .pi * 4), y: 0))
    }
}

/// The pencil in the quick row: a small note under the notch, kept as you type, ready to copy or
/// hand to the Notes app. One note, not a notes app.
final class QuickNote: NSObject, NSWindowDelegate {
    static let shared = QuickNote()
    private var window: NSPanel?
    final class Model: ObservableObject {
        @Published var text = UserDefaults.standard.string(forKey: "quickNote") ?? "" {
            didSet { UserDefaults.standard.set(text, forKey: "quickNote") }
        }
    }
    let model = Model()

    func show() {
        if window == nil {
            let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 240),
                            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .utilityWindow], backing: .buffered, defer: false)
            w.title = L("quickNote")
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.level = .floating
            w.isReleasedWhenClosed = false
            w.hidesOnDeactivate = false
            w.appearance = NSAppearance(named: .darkAqua)
            w.minSize = NSSize(width: 280, height: 160)
            w.delegate = self
            w.contentViewController = NSHostingController(rootView: QuickNoteView(model: model) { [weak w] in w?.close() })
            w.setContentSize(NSSize(width: 360, height: 240))
            // In the top right corner the first time, clear of the open notch; then wherever it was left.
            if !w.setFrameUsingName("QuickNoteCorner"), let s = NSScreen.screens.first(where: { $0.hasNotch }) ?? NSScreen.main {
                w.setFrameTopLeftPoint(NSPoint(x: s.visibleFrame.maxX - w.frame.width - 16, y: s.visibleFrame.maxY - 12))
            }
            w.setFrameAutosaveName("QuickNoteCorner")
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        // The notch was open for the click: let it go back, the note is where the work is now.
        NotificationCenter.default.post(name: Self.opened, object: nil)
    }
    static let opened = Notification.Name("NotchUser.quickNoteOpened")

    /// A new note in Apple's Notes app with this text (Notes asks for permission the first time).
    static func sendToNotes(_ text: String) {
        let body = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: "\n", with: "<br>")
        let escaped = body.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"Notes\" to make new note with properties {body:\"\(escaped)\"}")?.executeAndReturnError(&err)
            if let err {
                let refused = err[NSAppleScript.errorNumber] as? Int == -1743
                DispatchQueue.main.async {
                    Launcher.shared.onEvent?(.init(icon: "note.text", title: L("notesFailed"), detail: L(refused ? "notesRefused" : "notesKept"), ok: false))
                }
                return
            }
            if let notes = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Notes") {
                NSWorkspace.shared.openApplication(at: notes, configuration: .init())
            }
        }
    }
}

struct QuickNoteView: View {
    @ObservedObject var model: QuickNote.Model
    var close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $model.text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SettingsInk.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SettingsInk.line, lineWidth: 1))
                .overlay(alignment: .topLeading) {
                    if model.text.isEmpty {
                        Text(L("quickNoteHint")).font(.system(size: 13)).foregroundColor(.secondary.opacity(0.7))
                            .padding(.horizontal, 11).padding(.vertical, 6).allowsHitTesting(false)
                    }
                }
            HStack(spacing: 8) {
                Button { model.text = "" } label: { Image(systemName: "trash") }
                    .help(L("clear")).disabled(model.text.isEmpty)
                Spacer()
                Button(L("copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.text, forType: .string)
                }
                .disabled(model.text.isEmpty)
                Button(L("toNotes")) { QuickNote.sendToNotes(model.text) }.disabled(model.text.isEmpty)
                    .buttonStyle(SettingsPillStyle(primary: true))
            }
            .controlSize(.small)
            .buttonStyle(SettingsPillStyle())
        }
        .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 4)
        // Black like the notch it opens from, with the app's own buttons.
        .background(LinearGradient(colors: [.black, NotchInk.ember], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .tint(SettingsInk.accent)
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: close)
    }
}

/// A tip line: the icon in a fixed column, so the texts line up.
struct TipLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon.frame(width: 18).foregroundColor(.white.opacity(0.55))
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Centered, translucent window: the walkthrough on first launch, Settings afterwards.
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private var window: NSWindow?
    private let perms = Permissions()
    var lid: LidSensor?

    private var showingWelcome = false
    private let d = UserDefaults.standard

    /// Already open: it comes forward as it was left. Opened again: on the section used last.
    func show(welcome: Bool, pane: SettingsModel.Pane? = nil, nusyTab: NusySettingsTab? = nil) {
        if let pane { SettingsModel.shared.pane = pane }
        if let nusyTab { SettingsModel.shared.nusyTab = nusyTab }
        if let w = window, w.isVisible || w.isMiniaturized, welcome == showingWelcome {
            if w.isMiniaturized { w.deminiaturize(nil) }
            return front(w)
        }
        showingWelcome = welcome
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 600),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = L("settings")
            // An empty toolbar only sets the three window buttons in from the corner.
            w.toolbar = NSToolbar(identifier: "settings")
            w.toolbarStyle = .unified
            w.titlebarSeparatorStyle = .none
            w.isMovableByWindowBackground = true
            w.isOpaque = false
            w.backgroundColor = .clear
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.delegate = self
            window = w
        }
        guard let w = window else { return }
        if welcome {
            w.styleMask.remove(.resizable)
            w.minSize = NSSize(width: 500, height: 610)
            let model = OnboardingModel()
            let view = OnboardingView(model: model, perms: perms) { [weak self] in self?.finishOnboarding(model) }
            w.contentViewController = NSHostingController(rootView: view)
            w.setContentSize(NSSize(width: 500, height: 610))
        } else {
            w.styleMask.insert(.resizable)
            w.contentViewController = NSHostingController(rootView: SettingsView(perms: perms, lid: lid))
            w.minSize = NSSize(width: 780, height: 560)
            w.setContentSize(NSSize(width: 940, height: 680))
        }
        w.center()
        perms.start()
        // While a window is open it's an app like any other, in the Dock and ⌘Tab: a permission prompt gives the
        // keyboard back to it, instead of to whatever was open before.
        NSApp.setActivationPolicy(.regular)
        front(w)
    }
    private func front(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    // MARK: Coming back after macOS asked something

    private var away: Date?
    /// macOS is about to ask, or its own Settings to open. It may even close the app to apply the answer: remembered for then too.
    func expectReturn() {
        guard window?.isVisible == true, !showingWelcome else { return }
        away = Date()
        d.set(Date().timeIntervalSince1970, forKey: "settingsAway")
    }
    /// Answered: in front again, on the same section. Only after an answer that was asked for from here.
    func comeBack() {
        guard let since = away, Date().timeIntervalSince(since) < 600, let w = window, w.isVisible else { return }
        forgetReturn()
        front(w)
        w.orderFrontRegardless()
        // The prompt is still closing: whoever it gives the keyboard to, this stays in front.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak w] in
            guard let self, let w, w.isVisible, !NSApp.isActive || !w.isKeyWindow else { return }
            self.front(w)
            w.orderFrontRegardless()
        }
    }
    private func forgetReturn() { away = nil; d.removeObject(forKey: "settingsAway") }
    /// At launch: macOS closed the app to apply a permission (Screen Recording does), with Settings open.
    func reopenAfterPermission() {
        let since = d.double(forKey: "settingsAway")
        forgetReturn()
        if since > 0, Date().timeIntervalSince1970 - since < 600 { show(welcome: false, pane: .permissions) }
    }

    private func finishOnboarding(_ model: OnboardingModel) {
        Settings.shared.onboarded = true
        // macOS only applies Screen Recording access after the app restarts.
        if model.screenRequested {
            AppLocation.relaunch(Bundle.main.bundleURL)
        } else {
            window?.close()
        }
    }


    func windowWillClose(_ notification: Notification) {
        NusyHearing.shared.diagnosticsVisible = false
        NusyHearing.shared.endTest()
        if NusyTrainer.shared.active { NusyTrainer.shared.cancel() }
        if NusyVoiceLearning.shared.active { NusyVoiceLearning.shared.cancel() }
        perms.stop()
        forgetReturn()
        Settings.shared.onboarded = true
        // Back to living only in the notch.
        DispatchQueue.main.async { [weak self] in
            guard let w = self?.window, !w.isVisible else { return }
            NSApp.setActivationPolicy(.accessory)
            // Nothing of it goes on behind: the timers, the background and Nusy's portrait end here.
            w.contentViewController = nil
        }
    }
}

// MARK: - Window

final class NotchPanel: NSPanel {
    /// Hiding the app (from the Dock, while Settings is open) never hides the notch.
    override var canHide: Bool { get { false } set {} }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class HostingView<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    /// The right-click menu, built fresh each time it opens.
    var menuProvider: (() -> NSMenu?)?
    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() ?? super.menu(for: event) }
}

/// Which displays have a window in full screen (a film, a game, a full-screen app). Checked when the
/// space or the front app changes, and again as the full-screen animation settles; no polling.
final class FullscreenWatch {
    static let shared = FullscreenWatch()
    private(set) var covered: Set<CGDirectDisplayID> = []
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.soon() })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                object: nil, queue: .main) { [weak self] _ in self?.soon() })
        check()
    }

    /// Entering or leaving full screen animates for about a second: look now and as it settles.
    private func soon() {
        check()
        for delay in [0.4, 1.0, 2.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.check() }
        }
    }

    func check() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first else { covered = []; return }
        let me = ProcessInfo.processInfo.processIdentifier
        var found: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            // The screen's frame in window-list coordinates (origin at the top left of the primary display).
            let f = screen.frame
            let frame = CGRect(x: f.minX, y: primary.frame.maxY - f.maxY, width: f.width, height: f.height)
            func bounds(_ w: [String: Any]) -> CGRect? {
                (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
            }
            // In full screen the system lays its own black strip across the top (where the menu bar was);
            // a maximized window with the Dock hidden can match the size, never this.
            let strip = list.contains { w in
                guard (w[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.mainMenuWindow)),
                      let r = bounds(w) else { return false }
                return abs(r.minY - frame.minY) < 2 && abs(r.minX - frame.minX) < 2 && r.width >= frame.width - 2
            }
            let top = screen.safeAreaInsets.top + 2
            let full = list.contains { w in
                guard (w[kCGWindowLayer as String] as? Int) == 0,
                      (w[kCGWindowOwnerPID as String] as? Int32) != me,
                      (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                      let r = bounds(w) else { return false }
                guard abs(r.minX - frame.minX) < 2, r.width >= frame.width - 2, r.maxY >= frame.maxY - 2 else { return false }
                // Over the menu bar's place (a display without a notch), or just under the notch with the strip.
                return abs(r.minY - frame.minY) < 2 || (strip && r.minY <= frame.minY + top)
            }
            if full { found.insert(screen.displayID) }
        }
        covered = found
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    var hasNotch: Bool { safeAreaInsets.top > 0 }
}

/// One notch per display: the real notch on the MacBook screen, a pill at the top of the others.
final class NotchController {
    let ui = NotchState()
    private let camera: CameraMirror
    private let np: NowPlaying
    let activities: Activities
    let mic: MicMonitor
    private var mirrorWatch: AnyCancellable?
    let panel: NotchPanel
    let displayID: CGDirectDisplayID
    var peekUntil = Date.distantPast
    var keyOpenUntil = Date.distantPast
    private var nusyNear = false
    /// Closed on purpose (the quick note opened from it): it stays shut until the mouse goes away and comes back.
    private var heldShut = false

    /// ✦ pressed in the open notch: it closes (and stays shut under the pointer), and once it has,
    /// the typing bubble grows out of it. With Reduce Motion, only a short pause and a fade.
    func askNusy() {
        heldShut = true
        peekUntil = .distantPast; keyOpenUntil = .distantPast; previewUntil = .distantPast
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0.08 : 0.28)) { CommandBar.shared.show(fromNotch: true) }
    }
    private var hadReply = false
    private var nusyAt = Date.distantPast
    /// With "open only with a click": clicked, and not closed since.
    private var clicked = false
    private var wasInside = false
    /// Put away, it closes at once, under the pointer too. Brought back, it stays open as it is.
    func toggleMinimized() {
        Settings.shared.minimized.toggle()
        if Settings.shared.minimized { previewUntil = .distantPast; closeUntilMouseLeaves() }
    }
    func closeUntilMouseLeaves() {
        heldShut = true
        peekUntil = .distantPast
        keyOpenUntil = .distantPast
    }
    /// Opens the notch whatever it holds, to try the motion and size settings.
    var previewUntil = Date.distantPast
    /// Until when the layout preview shows its example song (only while nothing plays).
    var demoUntil = Date.distantPast
    var levelUntil = Date.distantPast
    private var swipe: CGFloat = 0
    private var swiped = false
    /// Keeps the notch open on the mirror for a moment, e.g. right after camera access was granted.
    var mirrorHoldUntil = Date.distantPast
    var toastUntil = Date.distantPast
    private var hoverSince: Date?
    private var leftSince: Date?
    /// Restarts the short grace period before the notch closes (e.g. once its menu is dismissed).
    func leaveDelayFromNow() { leftSince = Date() }

    init(screen: NSScreen, np: NowPlaying, shelf: Shelf, foco: FocoTimer, camera: CameraMirror, activities: Activities, mic: MicMonitor) {
        displayID = screen.displayID
        self.camera = camera
        self.np = np
        self.activities = activities
        self.mic = mic
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        let host = HostingView(rootView: NotchView(np: np, ui: ui, shelf: shelf, foco: foco, camera: camera,
                                                   activities: activities, mic: mic))
        host.menuProvider = { [weak self] in self.map { NotchMenu.build(for: $0, shelf: shelf) } }
        ui.onAsk = { [weak self] in self?.askNusy() }
        ui.onMinimize = { [weak self] in self?.toggleMinimized() }
        ui.onOpen = { [weak self] in
            guard let self, !self.ui.expanded else { return }
            self.clicked = true
            self.heldShut = false
            // Asked for without the pointer (VoiceOver): open for a while, as from the keyboard.
            if !self.wasInside { self.keyOpenUntil = Date().addingTimeInterval(8) }
        }
        ui.onShare = { [weak host] entries in
            guard !entries.isEmpty, let host, let window = host.window else { return }
            let payload: [Any] = entries.map { entry in
                switch entry.kind {
                case .file: return URL(fileURLWithPath: entry.value)
                case .link: return URL(string: entry.value) ?? entry.value
                case .text: return entry.value
                }
            }
            let point = host.convert(window.mouseLocationOutsideOfEventStream, from: nil)
            let anchor = host.bounds.contains(point) ? point : CGPoint(x: host.bounds.midX, y: host.bounds.midY)
            NSSharingServicePicker(items: payload).show(relativeTo: CGRect(origin: anchor, size: CGSize(width: 1, height: 1)), of: host, preferredEdge: .minY)
        }
        ui.onMenu = { [weak self] in
            guard let self else { return }
            let mouse = NSEvent.mouseLocation
            // Under the button, as any menu of a button, but below the menu bar: a menu that starts inside
            // the bar gets its top hidden behind a scroll arrow, and it creeps along as the pointer moves up.
            let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
            let top = min(mouse.y - 16, (screen?.visibleFrame.maxY ?? mouse.y) - 4)
            NotchMenu.build(for: self, shelf: shelf).popUp(positioning: nil, at: NSPoint(x: mouse.x - 12, y: top), in: nil)
        }
        // The panel has a fixed frame; without this every redraw also recomputes window constraints.
        host.sizingOptions = []
        panel.contentView = host
        layout(screen)
        panel.orderFrontRegardless()
        // The camera follows the mirror: on when it opens, off as soon as it closes.
        mirrorWatch = ui.$mirrorOn.removeDuplicates().dropFirst().sink { [weak self] on in
            guard let self else { return }
            if on { self.camera.start() } else { self.camera.stop() }
        }
    }

    var screen: NSScreen? { ScreenList.all.first { $0.displayID == displayID } }

    func layout(_ s: NSScreen) {
        if s.hasNotch, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            ui.notchW = s.frame.width - l.width - r.width
            ui.notchH = s.safeAreaInsets.top
        } else {
            // No notch: a small black pill hanging from the top edge, as tall as the menu bar.
            let bar = s.frame.maxY - s.visibleFrame.maxY
            ui.notchW = 130
            ui.notchH = bar > 0 ? bar : 28
        }
        ui.replyAvailableWidth = min(560, s.visibleFrame.width)
        // Room for the largest open notch (size setting) and its shadow.
        let w = NotchState.maxExpandedWidth * NotchState.maxScale, h = (ui.maxExpandedHeight + 40) * NotchState.maxScale
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY - h, width: w, height: h), display: true)
    }

    func close() { panel.orderOut(nil) }

    /// Quick squash-and-stretch, like the island reacting to something new.
    /// A request arriving below the rest: a quiet rise, only a fade with Reduce Motion.
    static var incomingMotion: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeOut(duration: 0.2) : NotchMoves.settle
    }

    /// A request needs the person: it brings up the agents' page, unless the pointer is already in
    /// the notch, where it waits below everything instead of taking the place of what was being reached for.
    func attention() {
        if ui.held == nil { ui.go(to: .activities) }
    }

    func bump(_ color: Color = .white) {
        ui.bump = true
        ui.pulseColor = color
        ui.pulse += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { self.ui.bump = false }
    }

    /// The closed notch sings along while the song plays (not while something is being dropped).
    func updateLyric(fileDrag: Bool = false) {
        let s = Settings.shared
        let timed = Lyrics.shared.status == .ready  // plain lyrics are only roughly placed: not under the camera
        let line = s.lyricsEnabled && s.lyricsClosed && timed && np.isPlaying && !fileDrag ? Lyrics.shared.line : nil
        guard ui.lyric != line else { return }
        if let line { ui.lyricWidth = Lyrics.width(line) }
        ui.lyric = line
    }

    func showLevel(_ l: NotchState.Level) {
        ui.level = l
        levelUntil = Date().addingTimeInterval(1.3)
    }

    /// Two fingers on the notch: up and down for the volume, sideways for the previous or next song.
    func scroll(_ e: NSEvent) -> Bool {
        guard ui.nusyReply == nil else { return false }
        guard Settings.shared.gesturesEnabled else { return false }
        if e.phase.contains(.began) || e.phase.contains(.mayBegin) {
            swipe = 0
            swiped = false
        }
        // In the direction the fingers move, whatever the natural scrolling setting.
        let inverted = e.isDirectionInvertedFromDevice
        let up = inverted ? -e.scrollingDeltaY : e.scrollingDeltaY
        let right = inverted ? e.scrollingDeltaX : -e.scrollingDeltaX
        guard up != 0 || right != 0 else { return true }
        // The momentum after the fingers lift would keep changing things.
        let coasting = !e.momentumPhase.isEmpty
        if abs(right) > abs(up) {
            // Sideways over the shelf scrolls the shelf.
            let fromTop = panel.frame.height - e.locationInWindow.y
            guard np.hasMedia, !ui.showShelf || !ui.expanded || fromTop < ui.shelfTop * ui.scale else { return false }
            // …and over the quick buttons, their row.
            guard !ui.expanded || !ui.showLauncher || fromTop < ui.launcherTop * ui.scale else { return false }
            guard e.hasPreciseScrollingDeltas, !swiped, !coasting else { return true }
            swipe += right
            if abs(swipe) > 70 {
                swiped = true
                let forward = swipe > 0
                forward ? np.next() : np.previous()
                showLevel(.init(icon: forward ? "forward.fill" : "backward.fill", value: nil))
                Haptics.play(.tap)
                bump(np.accent)
            }
            return true
        }
        guard !coasting, let v = SystemVolume.get() else { return true }
        let step = e.hasPreciseScrollingDeltas ? Float(up) / 350 : (up > 0 ? 1 : -1) / 16
        if let now = SystemVolume.set(v + step) {
            showLevel(.init(icon: SystemVolume.icon(now), value: Double(now)))
            // A tick at both ends, like reaching the end of a slider.
            if (now == 0 || now == 1) && now != v { Haptics.play(.tap) }
        }
        return true
    }

    /// Whether this notch needs the fast hover loop: it is open, peeking, or the mouse is close.
    private var lastRect: NSRect?
    func isHot(_ mouse: NSPoint) -> Bool {
        guard let s = screen else { return false }
        // Just past the reach of magnetism (110 pt): the browser's tabs below it stay in the slow loop.
        let zone = lastRect.map { $0.insetBy(dx: -140, dy: -140) }
            ?? NSRect(x: s.frame.midX - 420, y: s.frame.maxY - 260, width: 840, height: 260)
        return ui.expanded || Date() < peekUntil || Date() < keyOpenUntil || Date() < previewUntil || Date() < levelUntil || zone.contains(mouse)
    }

    /// While the right-click menu is open the notch holds still: the mouse is over the menu, not
    /// the notch, and closing it would also close the menu.
    var menuOpen = false
    let menuWatcher = MenuWatcher()

    func tick(fileDrag: Bool, np: NowPlaying, shelf: Shelf, foco: FocoTimer, activities: Activities) {
        guard let s = screen, !menuOpen else { return }

        if fileDrag != ui.dragging { ui.dragging = fileDrag }
        // While something is carried in, the notch shows only the big drop zone.
        let showShelf = !shelf.isEmpty || fileDrag
        // Settings is previewing a layout with nothing playing: an example song, never sent to a player.
        let demo = !np.hasMedia && Date() < demoUntil
        if ui.demoPlayer != demo { ui.demoPlayer = demo }
        let showMedia = (np.hasMedia || demo) && !fileDrag
        let showFocus = foco.session != nil && !fileDrag
        if ui.showMedia != showMedia { ui.showMedia = showMedia }
        if ui.showShelf != showShelf { ui.showShelf = showShelf }
        if ui.showFocus != showFocus { ui.showFocus = showFocus }
        let showLauncher = Settings.shared.launcherEnabled && !fileDrag
        if ui.showLauncher != showLauncher { ui.showLauncher = showLauncher }
        let launcherTiles = !Launcher.shared.tiles.isEmpty
        if ui.launcherTiles != launcherTiles { ui.launcherTiles = launcherTiles }
        updateLyric(fileDrag: fileDrag)
        // Held (the pointer is inside): only what was listed when it came in, in the same places.
        let held = ui.held.map(Set.init)
        let listed = ApprovalTarget.listed(held: ui.held, items: activities.items)
        // Held, a question takes the notch only if it was already up when the pointer came in (or was opened).
        let question = fileDrag ? nil : listed.first { $0.isChoice && (held == nil || ui.heldAsked.contains(NotchState.askKey($0))) }
        if ui.question != question { ui.question = question }
        // A card that wasn't up when the pointer came in waits for the next opening.
        let result = fileDrag || question != nil ? nil
            : held == nil ? activities.result : ui.result.flatMap { r in activities.result.flatMap { $0.id == r.id ? $0 : nil } }
        if ui.result != result { ui.result = result }
        let plan = fileDrag || question != nil || result != nil || ui.planID == nil ? nil
            : activities.items.first { $0.id == ui.planID && $0.hasPlan && $0.state == .running }
        if ui.plan != plan { ui.plan = plan }
        let rows = fileDrag ? 0 : min(listed.count, NotchState.maxActivities)
        // A request asked since the pointer came in goes to the cards below, unless its row is on
        // screen right now (it then gets its buttons in place, which moves nothing).
        let rowsOnScreen = question == nil && result == nil && plan == nil && (!ui.paged || ui.currentPage == .activities)
        let inPlace = rowsOnScreen ? Set(listed.prefix(rows).map(\.id)) : []
        let incoming = fileDrag ? [] : ApprovalTarget.incoming(held: ui.held, heldAsked: ui.heldAsked, items: activities.items, inPlace: inPlace)
        if ui.incoming != incoming { withAnimation(Self.incomingMotion) { ui.incoming = incoming } }
        if ui.activityRows != rows { ui.activityRows = rows }
        // "+N" pages only while there are more than fit.
        if ui.browse != nil && listed.count <= rows { ui.browse = nil }
        // A clock on the right: Foco's countdown, or how long the activity has been going.
        let settings = Settings.shared
        let clockShown = np.hasMedia && (settings.closedLeft == .clock || settings.closedRight == .clock)
        let timerShown = foco.session != nil || clockShown || (!np.hasMedia && !activities.items.isEmpty && !activities.waiting)
        let paired = foco.session != nil ? np.hasMedia : UpcomingEvent.shared.current(at: Date()) != nil
        let beside: ClosedSide.Content = paired ? .symbolAndClock : timerShown ? .clock : .picture
        if ui.beside != beside { ui.beside = beside }
        let scale = CGFloat(min(max(Settings.shared.notchScale, 0.85), Double(NotchState.maxScale)))
        if ui.scale != scale { ui.scale = scale }
        if ui.level != nil && Date() >= levelUntil { ui.level = nil }

        let byClick = Settings.shared.openOnClick
        // Hidden and opened only by a click, it comes into sight under the pointer, to be clicked.
        let quiet = (Settings.shared.minimized || Settings.shared.quietInFullscreen && FullscreenWatch.shared.covered.contains(s.displayID))
            && !(byClick && wasInside && !heldShut)
        if ui.quiet != quiet { ui.quiet = quiet }
        let extended = !quiet && NotchState.isExtended(np: np, shelf: shelf, foco: foco, activities: activities, mic: mic)
        var sz = ui.size(extended: extended)
        if ui.expanded && ui.nusyReply == nil { sz = CGSize(width: sz.width * scale, height: sz.height * scale) }
        let rect = NSRect(x: s.frame.midX - sz.width / 2, y: s.frame.maxY - sz.height, width: sz.width, height: sz.height)
            .insetBy(dx: -2, dy: -2)
        lastRect = rect
        let replyScreen = NusyBubble.recentPreferredScreen
        if replyScreen?.displayID == displayID {
            if !ui.expanded { NusyBrain.shared.notchFrame = rect }
            NusyBubble.shared.updateAnchor(state: ui, window: panel, screen: s)
        }
        let mouse = NSEvent.mouseLocation
        // Open, it keeps a little slack below and beside it: reaching for the tabs on its bottom edge
        // (or overshooting a button) isn't leaving.
        let inside = ui.expanded
            ? NSRect(x: rect.minX - 8, y: rect.minY - 16, width: rect.width + 16, height: rect.height + 16).contains(mouse)
            : rect.contains(mouse)
        wasInside = inside
        // Magnetism: how close the cursor is to the closed notch, in steps so it redraws rarely.
        var near: CGFloat = 0
        if !ui.expanded && Settings.shared.magnetism {
            let dx = max(rect.minX - mouse.x, 0, mouse.x - rect.maxX)
            let dy = max(rect.minY - mouse.y, 0)
            near = (max(0, 1 - hypot(dx, dy) / 110) * 8).rounded() / 8
        }
        if ui.proximity != near { ui.proximity = near }
        // Cursor-following near the notch; rest itself follows input across the whole Mac.
        if Settings.shared.nusyInNotch {
            let dx = max(rect.minX - mouse.x, 0, mouse.x - rect.maxX), dy = max(rect.minY - mouse.y, 0)
            let close = !ui.expanded && hypot(dx, dy) < 160
            if close {
                NusyBrain.shared.cursor(CGPoint(x: (mouse.x * 2).rounded() / 2, y: (mouse.y * 2).rounded() / 2))
            } else if nusyNear {
                NusyBrain.shared.cursor(nil)
            }
            nusyNear = close
        }
        // While carrying something, a big area below the notch already opens it, so it can be
        // dropped well before the top edge (which would trigger Mission Control).
        let dragZone = NSRect(x: s.frame.midX - 320, y: s.frame.maxY - 220, width: 640, height: 220)
        let dragNear = fileDrag && (dragZone.contains(mouse) || rect.contains(mouse))
        let now = Date()

        // Small delays so passing the cursor through the menu bar doesn't pop it open,
        // and a brief exit doesn't snap it shut.
        if inside { hoverSince = hoverSince ?? now; leftSince = nil }
        else { leftSince = leftSince ?? now; hoverSince = nil }
        // On Nusy (a click on it opens the command bar) the notch stays shut, and so it does while the bar is
        // open. Leaving it for the rest of the notch starts the wait over, a little longer.
        let onNusy = !ui.expanded && Settings.shared.nusyInNotch && Settings.shared.nusyClick && inside && NusyBrain.shared.notchHit(mouse, notch: rect)
        if onNusy { hoverSince = nil; nusyAt = now }
        else if CommandBar.shared.isOpen && !ui.expanded { hoverSince = nil }
        let patience = now.timeIntervalSince(nusyAt) < 1.5 ? 0.45 : 0.12
        // The pointer came into the open notch: from now until it closes, nothing moves under it.
        if ui.expanded && inside && ui.held == nil && !fileDrag {
            ui.held = activities.items.map(\.id)
            ui.heldAsked = Set(activities.items.filter { $0.state == .waiting }.map(NotchState.askKey))
        }
        let hovering = ui.expanded
            ? (inside || now.timeIntervalSince(leftSince ?? now) < 0.25)
            : (inside && !onNusy && ui.nusyReply == nil && now.timeIntervalSince(hoverSince ?? now) >= patience)
        // Stay open while macOS asks for camera permission (the mouse goes to that prompt).
        // With the pointer on its way to Join, the notice doesn't leave from under it; once pressed, the notch closes.
        if let t = ui.toast { if now >= toastUntil && !(t.link != nil && inside) { ui.toast = nil } } else { toastUntil = .distantPast }
        // Under a reply it stays as it is, and when the reply goes it doesn't pop open in its place.
        if ui.nusyReply != nil { hadReply = true }
        else if hadReply { hadReply = false; heldShut = heldShut || (inside && !ui.expanded) }
        if heldShut && !inside && ui.nusyReply == nil { heldShut = false }
        // A click that led nowhere (the pointer left first) isn't kept for the next visit.
        if !inside && !ui.expanded { clicked = false }
        let want = (hovering && !heldShut && (!byClick || ui.expanded || clicked)) || dragNear || camera.asking || now < mirrorHoldUntil || now < toastUntil || now < previewUntil || now < keyOpenUntil
            || (now < peekUntil && (np.hasMedia || foco.session != nil || !activities.items.isEmpty))
        // Dragging a file in needs the drop zone, not the mirror; nor is there one with the add-on off.
        if ui.mirrorOn && (fileDrag || !Settings.shared.mirrorEnabled) { ui.mirrorOn = false }

        if want != ui.expanded {
            // Closing the notch closes the mirror, which turns the camera off.
            if !want && ui.mirrorOn { ui.mirrorOn = false }
            // It opens next time on the page that was chosen last.
            if !want { ui.backToChosen() }
            if !want { clicked = false }
            if !want { ui.planID = nil }
            // Closed, the order goes back to normal: next time a waiting request is at the top.
            if !want { ui.held = nil; ui.heldAsked = []; ui.incoming = [] }
            if !want { ui.browse = nil }
            ui.expanded = want
            if want {
                shelf.prune()
                if (hovering || dragNear) && Settings.shared.hapticsEnabled {
                    NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                }
            }
        }
        if inside { peekUntil = .distantPast; keyOpenUntil = .distantPast }
        if ui.expanded && rows > 0 { activities.markSeen() }
        // What ⌃⌥↩ and ⌃⌥⌫ may answer: the request this notch presents first, and since when.
        let shownRows = ui.browse.map { ActivityBrowse.rows(listed, rows: rows, page: $0, pinned: { $0.state == .waiting }).compactMap { $0 } }
            ?? Array(listed.prefix(rows))
        let order = ApprovalTarget.presented(expanded: ui.expanded, hidden: ui.mirrorOn || ui.toast != nil || ui.nusyReply != nil,
                                             rowsOnScreen: rowsOnScreen, rows: shownRows, incoming: incoming, closedTop: activities.items.first)
        ApprovalTarget.track(&ui.approval, expanded: ui.expanded, order: order, now: now)
        let lift = inside && !onNusy && !ui.expanded && !heldShut
        if ui.hovering != lift {
            ui.hovering = lift
            if lift && Settings.shared.nusyEnabled { NusyBrain.shared.hello() }
        }
        let ignore = !(inside || dragNear)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }
}

enum QuitRequest {
    /// Only that service's own tidying up; a person, another app, an update or the end of the session always quit it.
    static func ignored(from path: String, reason: OSType?) -> Bool { path == "/usr/libexec/linkd" && (reason ?? 0) == 0 }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let np = NowPlaying()
    let shelf = Shelf()
    let foco = FocoTimer()
    let camera = CameraMirror()
    let audioGuard = AudioGuard()
    let activities = Activities()
    let mic = MicMonitor()
    let battery = Battery()
    private var openHotKey: HotKey?
    private var commandHotKey: HotKey?
    let lid = LidSensor()
    static let micToggleRequested = Notification.Name("NotchUser.micToggleRequested")
    private var ocrHotKey: HotKey?
    private var micHotKey: HotKey?
    /// Only there while a command waits, so nothing else loses these keys.
    private var approveKeys: [HotKey] = []
    /// ⌃1 to ⌃4: the open notch's pages. Only there while it's open.
    private var pageKeys: [HotKey] = []
    private func updatePageKeys() {
        let open = controllers.first { $0.ui.expanded && $0.ui.paged && $0.ui.nusyReply == nil }
        if open == nil { if !pageKeys.isEmpty { pageKeys.removeAll() }; return }
        guard pageKeys.isEmpty else { return }
        pageKeys = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4].enumerated().map { n, key in
            HotKey(keyCode: key, modifiers: controlKey) { [weak self] in
                guard let c = self?.controllers.first(where: { $0.ui.expanded && $0.ui.paged }), n < c.ui.pages.count else { return }
                c.ui.choose(c.ui.pages[n])
                // Being used: it doesn't close under the keys.
                c.peekUntil = max(c.peekUntil, Date().addingTimeInterval(3))
            }
        }
    }
    private var duckWatch: AnyCancellable?

    /// Siri takes a look at the apps running, and the system service that does it (linkd) believes it was
    /// the one that opened this one: a minute later it asks it to quit, to leave things as they were.
    /// Opened again, or clicked in the Dock: its Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SettingsWindow.shared.show(welcome: !Settings.shared.onboarded)
        return false
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let log = Logger(subsystem: "io.github.notchuser", category: "quit")
        guard let e = NSAppleEventManager.shared().currentAppleEvent, e.eventClass == kCoreEventClass, e.eventID == kAEQuitApplication,
              let pid = e.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value else { return .terminateNow }
        var path = [CChar](repeating: 0, count: 4096)
        let from = proc_pidpath(pid, &path, UInt32(path.count)) > 0 ? String(cString: path) : ""
        // Logging out, restarting and shutting down say so.
        let reason = e.attributeDescriptor(forKeyword: kAEQuitReason)?.typeCodeValue ?? e.paramDescriptor(forKeyword: kAEQuitReason)?.typeCodeValue
        let keep = QuitRequest.ignored(from: from, reason: reason)
        log.notice("quit asked by \(from, privacy: .public): \(keep ? "kept running" : "quitting", privacy: .public)")
        return keep ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        np.restoreVolumeNow()
    }
    private var waitingWatch: AnyCancellable?
    /// What lowering the lid did, so raising it undoes exactly that.
    private var lidPausedMusic = false
    private var lidMutedMic = false
    var controllers: [NotchController] = []
    var hoverTimer: Timer?
    private var tickInterval = 0.0
    private var lastMouse = NSPoint.zero
    private var mouseMovedAt = Date.distantPast
    private var idleDragCount = NSPasteboard(name: .drag).changeCount

    func applicationDidFinishLaunching(_ n: Notification) {
        AppLocation.offerMove()
        Shelf.current = shelf
        NusyCloudAI.register()
        // A call stays a little longer, so there is time to press Join.
        NusyAgenda.watchNextEvent { [weak self] toast in self?.showToast(toast, seconds: toast.link != nil ? 12 : 6) }
        ClipboardHistory.shared.update()
        NusyBrain.shared.conversing = { NusyBubble.shared.isPresented }
        rebuild()
        for name in [NSApplication.didChangeScreenParametersNotification, Settings.screensChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.rebuild() }
        }
        np.onTrackChange = { [weak self] in
            // Put away by hand, a new song is no reason to come back.
            if Settings.shared.minimized { return }
            guard Settings.shared.peekOnTrackChange else {
                self?.controllers.forEach { $0.bump() }
                return
            }
            self?.peek(3)
        }
        // Study <-> break switches peek open like a notification.
        foco.onPhaseChange = { [weak self] in self?.peek(4) }
        Activities.current = activities
        Launcher.shared.onEvent = { [weak self] toast in
            self?.showToast(toast, seconds: 2.4)
            if !toast.ok { Haptics.play(.failure) }
        }
        Updates.shared.onChecked = { [weak self] found in
            switch found {
            case true?: self?.peek(5)
            case false?: self?.showToast(.init(icon: "checkmark.circle.fill", title: L("upToDate"), detail: Updates.current, ok: true))
            case nil: self?.showToast(.init(icon: "wifi.exclamationmark", title: L("checkFailed"), detail: nil, ok: false))
            }
        }
        foco.onFinished = { [weak self] label in
            guard let self else { return }
            self.showToast(.init(icon: "timer", title: L("timerDone"), detail: label.isEmpty ? nil : label, ok: true), seconds: 6)
            NSSound(named: "Glass")?.play()
            Haptics.play(.tap)
            if Settings.shared.edgeGlowEnabled { EdgeGlow.shared.flash(.systemGreen) }
        }
        shelf.onAdd = { [weak self] in
            self?.controllers.forEach { $0.bump(); $0.ui.go(to: .shelf) }
            Haptics.play(.tap)
        }
        // A question from an agent stays up a little longer than a finished build.
        activities.onAttention = { [weak self] in
            // A question to pick from holds the notch longer than a yes/no.
            self?.peek(self?.activities.question != nil ? 25 : 6)
            self?.controllers.forEach { $0.attention() }
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            // With VoiceOver, who is asking and what, without having to find the row first.
            if let a = self?.activities.items.first(where: { $0.state == .waiting }) {
                let text = String(format: L(a.isChoice ? "agentAsks" : "agentWants"), a.title, a.question ?? "")
                NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                     userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
        }
        activities.onFinish = { [weak self] done in
            guard let self else { return }
            let failed = done.contains { $0.state == .failed }
            // Commands with a known result (run through notch or NotchUser run) get the full signal;
            // agents finishing a turn and builds noticed in the background, just a tap.
            if done.contains(where: { $0.id.hasPrefix("notch-") || $0.id.hasPrefix("run-") }) {
                Haptics.play(failed ? .failure : .success)
                EdgeGlow.shared.flash(failed ? .systemRed : .systemGreen)
            } else {
                Haptics.play(.tap)
            }
            self.controllers.forEach {
                $0.bump(failed ? .red : .green)
                $0.ui.sweepColor = failed ? .red : .green
                $0.ui.sweep += 1
            }
            if !failed { NusyBrain.shared.happy() }
            // An agent's result card stays long enough to read.
            self.peek(done.contains { $0.agent != nil && $0.summary != nil } ? 8 : 3)
        }
        // Answered: show the player coming back, then let the notch close if the mouse is away.
        activities.onAnswered = { [weak self] in
            self?.controllers.forEach { c in c.peekUntil = min(c.peekUntil, Date().addingTimeInterval(1.6)) }
        }
        DispatchQueue.global(qos: .utility).async { AgentHooks.upgrade() }
        activities.update()
        NotificationCenter.default.addObserver(forName: Settings.activitiesChanged, object: nil, queue: .main) { [weak self] _ in
            self?.activities.update()
        }
        waitingWatch = activities.$items
            .map { $0.contains { $0.state == .waiting && !$0.isChoice } }
            .removeDuplicates()
            .sink { [weak self] waiting in
                guard let self else { return }
                self.approveKeys = !waiting ? [] : [
                    HotKey(keyCode: kVK_Return, modifiers: controlKey | optionKey) { [weak self] in self?.answerByKey("allow") },
                    HotKey(keyCode: kVK_Delete, modifiers: controlKey | optionKey) { [weak self] in self?.answerByKey("deny") },
                ]
            }
        // Only NotchUser has both the music and the agents: the song steps back while one waits for you.
        duckWatch = activities.$items
            .map { $0.contains { $0.state == .waiting } }
            .removeDuplicates()
            .sink { [weak self] waiting in
                guard let self else { return }
                self.np.duck(waiting && Settings.shared.duckForAgents)
            }
        Updates.shared.start()
        NotificationCenter.default.addObserver(forName: Settings.updatesChanged, object: nil, queue: .main) { _ in Updates.shared.start() }
        setUpAddOns()
        Lyrics.shared.attach(np)
        // Lines change on the song's beat, not the mouse loop's: tell the notches right away.
        Lyrics.shared.onChange = { [weak self] in self?.controllers.forEach { $0.updateLyric() } }
        np.start()
        foco.start()
        if !Settings.shared.onboarded { SettingsWindow.shared.show(welcome: true) } else { SettingsWindow.shared.reopenAfterPermission() }
        audioGuard.update()
        updateOCRHotKey()
        logScreenAccess()
        NotificationCenter.default.addObserver(forName: Settings.ocrChanged, object: nil, queue: .main) { [weak self] _ in
            self?.updateOCRHotKey()
        }
        ScreenText.shared.onResult = { [weak self] result in
            switch result {
            case .copied(let text):
                let preview = text.replacingOccurrences(of: "\n", with: " ")
                self?.showToast(.init(icon: "doc.on.clipboard.fill", title: L("textCopied"), detail: String(preview.prefix(90)), ok: true))
            case .nothing:
                self?.showToast(.init(icon: "text.viewfinder", title: L("noTextFound"), detail: L("noTextHint"), ok: false))
            case .needsPermission:
                self?.showToast(.init(icon: "lock.fill", title: L("screenPermissionNeeded"), detail: L("screenPermissionHint"), ok: false), seconds: 5)
            }
        }
        NotificationCenter.default.addObserver(forName: Settings.audioChanged, object: nil, queue: .main) { [weak self] _ in
            self?.audioGuard.update()
        }
        // Coming back from the permission prompt, show the mirror without another click.
        camera.onGranted = { [weak self] in
            guard let c = self?.controllers.first(where: { $0.screen?.hasNotch == true }) ?? self?.controllers.first else { return }
            c.mirrorHoldUntil = Date().addingTimeInterval(6)
            c.ui.mirrorOn = true
        }
        setTickRate(hot: true)
        // Mouse events wake the fast loop the moment the cursor heads for a notch
        // (mouse events need no Accessibility permission).
        let wake: (NSEvent) -> Void = { [weak self] _ in
            NusyBrain.shared.inputDidResume()
            self?.wakeIfNear()
        }
        let mouseInput: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                               .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .scrollWheel]
        NSEvent.addGlobalMonitorForEvents(matching: mouseInput, handler: wake)
        NSEvent.addLocalMonitorForEvents(matching: mouseInput) { e in wake(e); return e }
        // Gestures on the notch: scrolls over a notch window go to its controller first.
        NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
            guard let c = self?.controllers.first(where: { $0.panel === e.window }) else { return e }
            return c.scroll(e) ? nil : e
        }
    }

    /// 30 checks a second near the notch, 4 a second otherwise.
    /// `still`: near the notch, but the mouse isn't moving: there's nothing to follow 30 times a second.
    private func setTickRate(hot: Bool, still: Bool = false) {
        let interval = !hot ? 0.25 : still ? 0.08 : 1.0 / 30
        guard interval != tickInterval || hoverTimer == nil else { return }
        tickInterval = interval
        hoverTimer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        hoverTimer = t
    }

    private func wakeIfNear() {
        guard tickInterval != 1.0 / 30 else { return }
        let mouse = NSEvent.mouseLocation
        if NSEvent.pressedMouseButtons & 1 != 0 || controllers.contains(where: { $0.isHot(mouse) }) {
            setTickRate(hot: true)
            tick()
        }
    }

    /// Keeps one controller per display that should show the notch.
    func rebuild() {
        ScreenList.reset()
        let screens = NSScreen.screens.filter { $0.hasNotch || Settings.shared.showOnAllScreens }
        controllers.removeAll { c in
            guard !screens.contains(where: { $0.displayID == c.displayID }) else { return false }
            c.close()
            return true
        }
        for s in screens where !controllers.contains(where: { $0.displayID == s.displayID }) {
            controllers.append(NotchController(screen: s, np: np, shelf: shelf, foco: foco, camera: camera,
                                               activities: activities, mic: mic))
        }
        for c in controllers { if let s = c.screen { c.layout(s) } }
    }

    /// Logs what macOS reports about Screen Recording access, through two different APIs.
    private func logScreenAccess() {
        let log = Logger(subsystem: "io.github.notchuser", category: "ocr")
        log.notice("screen access at launch: preflight \(CGPreflightScreenCaptureAccess(), privacy: .public)")
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            log.notice("screen access at launch: ScreenCaptureKit \(error == nil && content != nil ? "ok" : "denied: \(error?.localizedDescription ?? "-")", privacy: .public)")
        }
    }

    /// ⌃⌥↩ and ⌃⌥⌫ answer the request the notch presents first, once it has been there for a moment.
    private func answerByKey(_ reply: String) {
        // Brought up to date first: a request that just took the top place isn't armed yet.
        tick()
        // Only what's on screen: a request behind others, or one screen disagreeing with another, is never answered blind.
        guard let a = ApprovalTarget.target(controllers.map(\.ui.approval), items: activities.items, now: Date()) else { return }
        activities.answer(a, reply)
        Haptics.play(.tap)
    }

    private func updateOCRHotKey() {
        ocrHotKey = Settings.shared.ocrEnabled
            ? HotKey(keyCode: kVK_ANSI_2, modifiers: cmdKey | shiftKey) {
                Logger(subsystem: "io.github.notchuser", category: "ocr").notice("⌘⇧2 pressed")
                ScreenText.shared.capture()
            }
            : nil
    }

    /// Shows a short message in the notch (on the MacBook screen, or the first one).
    func showToast(_ toast: NotchState.Toast, seconds: TimeInterval = 2.8) {
        guard let c = mainController else { return }
        c.ui.toast = toast
        c.toastUntil = Date().addingTimeInterval(seconds)
        c.bump(toast.ok ? .green : .orange)
        setTickRate(hot: true)
    }

    private var mainController: NotchController? {
        controllers.first(where: { $0.screen?.hasNotch == true }) ?? controllers.first
    }

    // MARK: Add-ons: microphone, lid, activities, quick actions

    private func setUpAddOns() {
        mic.update()
        lid.update()
        SettingsWindow.shared.lid = lid
        updateMicHotKey()
        let center = NotificationCenter.default
        battery.onEvent = { [weak self] toast in
            self?.showToast(toast, seconds: 3)
            if !toast.ok { Haptics.play(.failure) }
        }
        battery.update()
        center.addObserver(forName: Settings.batteryChanged, object: nil, queue: .main) { [weak self] _ in self?.battery.update() }
        updateOpenHotKey()
        updateCommandHotKey()
        center.addObserver(forName: Settings.openKeyChanged, object: nil, queue: .main) { [weak self] _ in
            self?.updateOpenHotKey()
            self?.updateCommandHotKey()
        }
        CommandReader.np = np
        NusyFloat.shared.start()
        NusyLastReply.shared.start()
        if Settings.shared.nusyEnabled && Settings.shared.nusySounds { NusySound.shared.prepare() }
        NusyWake.shared.onWake = { NusyAI.shared.cancel() }
        NusyWake.shared.update()
        CommandBar.shared.onResult = { [weak self] toast in self?.showToast(toast, seconds: 2.2) }
        center.addObserver(forName: QuickNote.opened, object: nil, queue: .main) { [weak self] _ in
            self?.controllers.forEach { $0.closeUntilMouseLeaves() }
        }
        center.addObserver(forName: Settings.micChanged, object: nil, queue: .main) { [weak self] _ in
            self?.mic.update()
            self?.updateMicHotKey()
        }
        center.addObserver(forName: Settings.lidChanged, object: nil, queue: .main) { [weak self] _ in self?.lid.update() }
        center.addObserver(forName: Self.micToggleRequested, object: nil, queue: .main) { [weak self] _ in self?.toggleMic() }
        center.addObserver(forName: Settings.previewRequested, object: nil, queue: .main) { [weak self] note in
            guard let self, let c = self.mainController else { return }
            // A player layout was picked: shown with the music playing, or with an example song.
            let layout = note.object as? String == PlayerLayout.key
            c.previewUntil = Date().addingTimeInterval(layout ? DemoTrack.seconds : 2.5)
            if layout {
                c.demoUntil = c.previewUntil
                if Settings.shared.pagesEnabled { c.ui.go(to: .main) }
            }
            self.setTickRate(hot: true)
        }

        lid.onLowered = { [weak self] in
            guard let self else { return }
            if self.np.isPlaying && self.np.canControl {
                self.np.playPause()
                self.lidPausedMusic = true
            }
            if !self.mic.muted, self.mic.toggle() == true { self.lidMutedMic = true }
            if self.lidPausedMusic || self.lidMutedMic {
                self.showToast(.init(icon: "laptopcomputer", title: L("lidPaused"), detail: nil, ok: true))
            }
        }
        lid.onRaised = { [weak self] in
            guard let self else { return }
            if self.lidPausedMusic {
                self.lidPausedMusic = false
                if !self.np.isPlaying { self.np.playPause() }
            }
            if self.lidMutedMic {
                self.lidMutedMic = false
                if self.mic.muted { _ = self.mic.toggle() }
            }
        }

        QuickActions.onResult = { [weak self] toast in
            self?.showToast(toast, seconds: 3.2)
            Haptics.play(toast.ok ? .tap : .failure)
        }
    }

    /// ⌃⌥N: opens the notch without the mouse; again (or moving the mouse in and out) closes it.
    private func updateCommandHotKey() {
        commandHotKey = Settings.shared.commandBarEnabled
            ? HotKey(keyCode: kVK_ANSI_K, modifiers: controlKey | optionKey) { CommandBar.shared.toggle() }
            : nil
    }

    private func updateOpenHotKey() {
        openHotKey = Settings.shared.openKeyEnabled
            ? HotKey(keyCode: kVK_ANSI_N, modifiers: controlKey | optionKey) { [weak self] in
                guard let self, let c = self.mainController else { return }
                if c.ui.expanded {
                    c.keyOpenUntil = .distantPast
                    c.peekUntil = .distantPast
                } else {
                    c.keyOpenUntil = Date().addingTimeInterval(12)
                }
                self.setTickRate(hot: true)
            }
            : nil
    }

    private func updateMicHotKey() {
        micHotKey = Settings.shared.micEnabled
            ? HotKey(keyCode: kVK_ANSI_M, modifiers: controlKey | optionKey) { [weak self] in self?.toggleMic() }
            : nil
    }

    private func toggleMic() {
        switch mic.toggle() {
        case true?:
            showToast(.init(icon: "mic.slash.fill", title: L("micMuted"), detail: L("micMutedHint"), ok: false))
        case false?:
            showToast(.init(icon: "mic.fill", title: L("micLive"), detail: nil, ok: true))
        case nil:
            showToast(.init(icon: "mic.badge.xmark", title: L("micMuteFailed"), detail: nil, ok: false))
        }
        Haptics.play(.tap)
    }

    // MARK: notchuser:// (sent by the notch command, see Tools/notch)

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(handle)
    }

    /// notify, start, progress, done, clear and glow; values come as query items.
    private func handle(_ url: URL) {
        guard url.scheme == "notchuser", let action = url.host else { return }
        var q: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            if let v = item.value, !v.isEmpty { q[item.name] = String(v.prefix(200)) }
        }
        let id = q["id"] ?? "default"
        let ok = q["ok"].map { $0 == "1" || $0 == "true" || $0 == "ok" } ?? true
        switch action {
        case "notify":
            showToast(.init(icon: q["icon"] ?? (ok ? "bell.fill" : "exclamationmark.triangle.fill"),
                            title: q["title"] ?? "NotchUser", detail: q["detail"], ok: ok), seconds: 3.5)
            Haptics.play(ok ? .tap : .failure)
            if let g = q["glow"] { EdgeGlow.shared.flash(Self.color(g)) }
        case "start", "progress", "done":
            // Into the same folder as everything else, so they list, expire and alert like the rest.
            let fileID = "notch-" + id
            // A link can come from any web page, so it can't fill the folder.
            let links = (try? FileManager.default.contentsOfDirectory(atPath: ActivityFiles.dir.path))?.filter { $0.hasPrefix("notch-") }.count ?? 0
            if links >= 20 && ActivityFiles.read(fileID) == nil { return }
            var a = ActivityFiles.read(fileID) ?? Activity(id: fileID, title: q["title"] ?? id, state: .running, started: Date())
            a.id = fileID
            if let v = q["title"] { a.title = v }
            if let v = q["detail"] { a.detail = v }
            if let v = q["icon"] { a.icon = v }
            if let v = q["value"].flatMap(Double.init) { a.progress = min(max(v, 0), 1) }
            if action == "done" {
                a.state = ok ? .done : .failed
                if ok { a.progress = nil }
            } else {
                if a.finished { a.started = Date() }
                a.state = .running
                a.icon = a.icon ?? "terminal.fill"
            }
            ActivityFiles.write(a)
            setTickRate(hot: true)
        case "clear":
            if let one = q["id"] {
                ActivityFiles.remove("notch-" + one)
            } else {
                let files = (try? FileManager.default.contentsOfDirectory(atPath: ActivityFiles.dir.path)) ?? []
                for f in files where f.hasPrefix("notch-") && f.hasSuffix(".json") { ActivityFiles.remove(String(f.dropLast(5))) }
            }
        case "glow":
            EdgeGlow.shared.flash(Self.color(q["color"] ?? "white"))
        case "timer":
            // notchuser://timer?seconds=1500&title=Tea, or ?off=1
            if q["off"] != nil { foco.stopOwn(); return }
            guard let seconds = q["seconds"].flatMap(Double.init), seconds >= 1 else { return }
            foco.startOwn(seconds: seconds, label: q["title"] ?? "")
            peek(3)
        case "settings":
            // notchuser://settings?pane=agents
            SettingsWindow.shared.show(welcome: false, pane: q["pane"].flatMap(SettingsModel.Pane.init(rawValue:)), nusyTab: q["tab"].flatMap(NusySettingsTab.init(rawValue:)))
        case "welcome":
            // The first-launch walkthrough again (Settings has a button for it too).
            SettingsWindow.shared.show(welcome: true)
        case "nusy":
            // Nusy says something beside the notch, blinks and goes (also handy from your own Shortcuts).
            let said = String((q["say"] ?? L("wakeOK")).prefix(600))
            NusyBubble.shared.done(said, linger: NusyBubble.reading(said), remember: false)
        case "awake":
            // notchuser://awake?hours=2, ?minutes=30, nothing for until turned off, ?off=1 to stop.
            if q["off"] != nil { Launcher.shared.stopAwake(); return }
            let seconds = q["hours"].flatMap(Double.init).map { $0 * 3600 } ?? q["minutes"].flatMap(Double.init).map { $0 * 60 }
            // "nan" or "inf" from a link would make a date that never comes: only real lengths.
            if let s = seconds, !s.isFinite { return }
            Launcher.shared.keepAwake(for: seconds.map { min(max($0, 60), 24 * 3600) })
        case "plan":
            // Opens the plan of the agent that's working (the first one that keeps a plan).
            guard let c = mainController, let a = activities.items.first(where: { $0.hasPlan && $0.state == .running }) else { return }
            c.ui.planID = a.id
            c.peekUntil = Date().addingTimeInterval(8)
            setTickRate(hot: true)
        case "lyrics":
            // Opens (or closes) the lyrics view, e.g. from a keyboard shortcut in Shortcuts.
            guard Settings.shared.lyricsEnabled, let c = mainController else { return }
            c.ui.lyricsMode.toggle()
            if c.ui.lyricsMode { c.peekUntil = Date().addingTimeInterval(5) }
            setTickRate(hot: true)
        default:
            break
        }
    }

    /// A color name (green, red, orange, blue, purple, white) or #RRGGBB.
    private static func color(_ s: String) -> NSColor {
        switch s.lowercased() {
        case "green": return .systemGreen
        case "red": return .systemRed
        case "orange": return .systemOrange
        case "yellow": return .systemYellow
        case "blue": return .systemBlue
        case "purple": return .systemPurple
        case "pink": return .systemPink
        default:
            let hex = s.hasPrefix("#") ? String(s.dropFirst()) : s
            guard hex.count == 6, let v = UInt32(hex, radix: 16) else { return .white }
            return NSColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
    }

    func peek(_ seconds: TimeInterval) {
        for c in controllers {
            c.peekUntil = Date().addingTimeInterval(seconds)
            c.bump()
        }
        setTickRate(hot: true)
    }

    func tick() {
        // Something is being dragged when the button is down and the drag pasteboard changed
        // since the button was last up (no Accessibility permission needed).
        let dragPB = NSPasteboard(name: .drag)
        let mouseDown = NSEvent.pressedMouseButtons & 1 != 0
        if !mouseDown {
            idleDragCount = dragPB.changeCount
            Shelf.draggingOut = false
        }
        // Entries dragged *out* of the shelf don't count: the layout must stay put under them.
        // The type list is only fetched once a drag has really started (it's a round trip
        // to the pasteboard server).
        var fileDrag = false
        if mouseDown && !Shelf.draggingOut && dragPB.changeCount != idleDragCount {
            let types = dragPB.types ?? []
            fileDrag = types.contains(.fileURL) || types.contains(.URL) || types.contains(.string)
        }
        controllers.forEach { $0.tick(fileDrag: fileDrag, np: np, shelf: shelf, foco: foco, activities: activities) }
        updatePageKeys()
        let viewing = controllers.contains { $0.ui.lyricsMode }
        if Lyrics.shared.viewing != viewing { Lyrics.shared.viewing = viewing }
        let mouse = NSEvent.mouseLocation
        if mouse != lastMouse { lastMouse = mouse; mouseMovedAt = Date() }
        setTickRate(hot: mouseDown || controllers.contains(where: { $0.isHot(mouse) }),
                    still: !mouseDown && Date().timeIntervalSince(mouseMovedAt) > 1)
    }
}

/// No menu bar shows for this app, but ⌘C, ⌘V, ⌘X, ⌘A and ⌘Z in its text fields (Settings, the
/// quick note) still go through the main menu's Edit items: without them, pasting does nothing.
func editMenu() -> NSMenu {
    let bar = NSMenu()
    let edit = NSMenu(title: "Edit")
    let items: [(String, Selector, String, NSEvent.ModifierFlags)] = [
        ("Undo", Selector(("undo:")), "z", .command), ("Redo", Selector(("redo:")), "z", [.command, .shift]),
        ("Cut", #selector(NSText.cut(_:)), "x", .command), ("Copy", #selector(NSText.copy(_:)), "c", .command),
        ("Paste", #selector(NSText.paste(_:)), "v", .command), ("Select All", #selector(NSText.selectAll(_:)), "a", .command),
    ]
    for (title, action, key, mods) in items {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        edit.addItem(i)
    }
    // The first one is the app's own; closing a window is all it offers (⌘Q would close the notch too).
    let app = NSMenu(title: "NotchUser")
    app.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
    app.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
    let first = NSMenuItem()
    first.submenu = app
    bar.addItem(first)
    let holder = NSMenuItem()
    holder.submenu = edit
    bar.addItem(holder)
    return bar
}

@main
enum Main {
    static func main() {
        // `NotchUser run …`, `NotchUser claude-hook`…: a command-line call, not the app.
        if let code = CLI.run(Array(CommandLine.arguments.dropFirst())) { exit(code) }
        signal(SIGPIPE, SIG_IGN) // writing to a dead helper must not kill the app
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.mainMenu = editMenu()
        app.run()
    }
}
