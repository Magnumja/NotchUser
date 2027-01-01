import AppKit
import SwiftUI

final class SettingsModel: ObservableObject {
    enum Pane: String, CaseIterable, Identifiable {
        case general, appearance, motion, nusy, agents, addons, permissions
        var id: String { rawValue }
        var title: String { self == .nusy ? "Nusy" : L(rawValue) }
        var icon: String {
            switch self {
            case .general: return "gearshape.fill"
            case .appearance: return "paintbrush.fill"
            case .motion: return "wand.and.stars"
            case .nusy: return "eyes"
            case .agents: return "sparkles"
            case .addons: return "puzzlepiece.extension.fill"
            case .permissions: return "hand.raised.fill"
            }
        }
    }
    static var personalization: [Pane] { [.general, .appearance, .motion, .nusy] }
    static var integrations: [Pane] { [.agents, .addons, .permissions] }
    /// One for the window: leaving it and coming back finds it on the same section.
    static let shared = SettingsModel()
    private init() {}
    @Published var pane: Pane = Pane(rawValue: UserDefaults.standard.string(forKey: "settingsPane") ?? "") ?? .general {
        didSet { UserDefaults.standard.set(pane.rawValue, forKey: "settingsPane") }
    }
    @Published var nusyTab: NusySettingsTab = .presence
    @Published var search = ""
}

/// Where each option is, for the search field.
struct SettingsHit: Identifiable {
    let title: String, pane: SettingsModel.Pane
    var tab: NusySettingsTab? = nil
    var words = ""
    var id: String { pane.rawValue + title }
    var place: String { pane.title + (tab.map { " › " + $0.title } ?? "") }

    static var all: [SettingsHit] {
        func t(_ pt: String, _ en: String, _ es: String) -> String { SettingsCopy.text(pt, en, es) }
        return [
            .init(title: L("language"), pane: .general, words: "idioma lingua language"), .init(title: L("launchAtLogin"), pane: .general, words: "iniciar login startup"),
            .init(title: L("checkUpdates"), pane: .general, words: "atualizar update versao"), .init(title: L("pages"), pane: .general, words: "abas paginas tabs"),
            .init(title: L("otherScreens"), pane: .general, words: "monitor tela screen"), .init(title: L("theme"), pane: .appearance, words: "cor fundo estilo vidro glass style color"),
            .init(title: t("Fundo dos Ajustes", "Settings background", "Fondo de los ajustes"), pane: .appearance, words: "aurora preto fundo"),
            .init(title: L("closedLayout"), pane: .appearance, words: "fechado lados"),
            .init(title: L("playerLayout"), pane: .appearance, words: "studio cinematic classico classic player musica onda layout disposicao reproductor diseno"), .init(title: L("size"), pane: .motion, words: "tamanho escala"), .init(title: L("motion"), pane: .motion, words: "animacao velocidade"),
            .init(title: L("openOnClick"), pane: .general, words: "clicar mouse hover passar click clic raton abrir"), .init(title: L("minimize"), pane: .general, words: "esconder minimizado discreto preto hide black ocultar"), .init(title: L("quietInFullscreen"), pane: .motion, words: "tela cheia filme jogo fullscreen movie pantalla completa"), .init(title: L("peekOnTrack"), pane: .general, words: "musica faixa track cancion"),
            .init(title: L("nusyPlace"), pane: .nusy, tab: .presence, words: "lugar posicao solta flutuar"), .init(title: t("Personalidade visual", "Visual personality", "Personalidad visual"), pane: .nusy, tab: .presence, words: "tema nusy"),
            .init(title: L("nusyWake"), pane: .nusy, tab: .listening, words: "escuta voz microfone ouvir chamar hey"), .init(title: t("Ouvir só na tomada", "Hear only while plugged in", "Oír solo enchufado"), pane: .nusy, tab: .listening, words: "bateria energia"),
            .init(title: t("Continuar a conversa sem dizer Nusy", "Go on without saying Nusy", "Seguir sin decir Nusy"), pane: .nusy, tab: .listening), .init(title: L("nusySounds"), pane: .nusy, tab: .sounds, words: "som volume"),
            .init(title: t("Inteligência", "Intelligence", "Inteligencia"), pane: .nusy, tab: .services, words: "ia ai chave api key claude openai deepseek gasto custo modelo busca internet"),
            .init(title: t("Rotinas", "Routines", "Rutinas"), pane: .nusy, tab: .services, words: "modo rotina"), .init(title: t("Memória", "Memory", "Memoria"), pane: .nusy, tab: .services, words: "preferencia"),
            .init(title: t("Previsão do tempo", "Weather forecast", "Pronóstico del tiempo"), pane: .nusy, tab: .services, words: "clima cidade"),
            .init(title: L("agentPrefs"), pane: .agents, words: "claude code codex agentes"), .init(title: L("terminalActivities"), pane: .agents, words: "terminal notch comando"),
            .init(title: L("addonLauncher"), pane: .addons, words: "atalhos apps sites"), .init(title: "Spotify", pane: .addons, words: "musica curtir like"), .init(title: L("addonCommand"), pane: .addons, words: "barra comando atalho teclado"),
            .init(title: L("addonGestures"), pane: .addons, words: "gestos"), .init(title: L("addonBattery"), pane: .addons, words: "bateria"), .init(title: L("addonLyrics"), pane: .addons, words: "letra"), .init(title: L("addonNextEvent"), pane: .addons, words: "compromisso agenda calendario evento reuniao"), .init(title: L("addonClipboard"), pane: .addons, words: "copiar colar area de transferencia clipboard historico"), .init(title: L("addonMirror"), pane: .addons, words: "camera espelho"),
            .init(title: L("permissions"), pane: .permissions, words: "permitir acesso microfone pastas lembretes agenda camera tela acessibilidade senha"),
        ]
    }
    static func find(_ query: String) -> [SettingsHit] {
        func fold(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased() }
        let words = fold(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return Array(all.filter { h in let text = fold(h.title + " " + h.words + " " + h.place); return words.allSatisfy { text.contains($0) } }.prefix(9))
    }
}

struct SettingsSidebarRow: View {
    let pane: SettingsModel.Pane
    let on: Bool
    let highlight: Namespace.ID
    let action: () -> Void
    @StateObject private var hover = Box(false)
    @StateObject private var beat = Box(0)
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SettingsIcon(pane: pane, on: on, beat: beat.value)
                Text(pane.title).font(.system(size: 13, weight: on ? .semibold : .medium)).foregroundColor(.white.opacity(on ? 0.96 : hover.value ? 0.9 : 0.74))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 34)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.11))
                        .matchedGeometryEffect(id: "highlight", in: highlight)
                } else if hover.value {
                    RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.05))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Only when chosen: passing over the list shouldn't set every icon moving.
        .onHover { hover.value = $0 }
        .onChange(of: on) { _, now in if now, SettingsMotion.on { beat.value += 1 } }
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// Settings in landscape: sections on the left, their options on the right, on the notch's own black.
struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var perms: Permissions
    var lid: LidSensor?
    @ObservedObject private var model = SettingsModel.shared
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 216)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(SettingsInk.card))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(SettingsInk.line, lineWidth: 1))
                .padding(8)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: model.pane.icon)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(SettingsInk.accent)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 10).fill(SettingsInk.accent.opacity(0.12)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.pane.title).font(.system(size: 26, weight: .bold))
                            .id(model.pane).transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity))
                            .accessibilityAddTraits(.isHeader)
                        Text(model.pane.subtitle).font(.system(size: 13)).foregroundColor(SettingsInk.hint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .shadow(color: .black.opacity(0.9), radius: 6)
                }
                .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 14)
                Rectangle().fill(SettingsInk.line).frame(height: 1).padding(.horizontal, 24)
                    .accessibilityHidden(true)
                ScrollView {
                    content(model.pane)
                        .padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 32)
                        .frame(maxWidth: 760, alignment: .topLeading)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .scrollIndicators(.automatic)
                .id(model.pane)
                // What scrolls under the title fades into the black.
                .mask(VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 10)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 26)
                })
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .frame(minWidth: 780, minHeight: 560)
        .background {
            SettingsBackdrop(scene: settings.settingsScene)
                // Quieter behind the words.
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.62), .black.opacity(0.5), .clear], startPoint: .top, endPoint: .bottom).frame(height: 190) }
                .id(settings.settingsScene).transition(.opacity)
                .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .tint(SettingsInk.accent)
        .buttonStyle(SettingsPillStyle())
        .toggleStyle(SettingsSwitchStyle())
        .textFieldStyle(SettingsFieldStyle())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: model.pane)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: settings.language)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("NotchUser").font(.system(size: 14.5, weight: .bold))
                    Text("v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""))
                        .font(.system(size: 11)).foregroundColor(SettingsInk.hint)
                }
            }
            .padding(.horizontal, 8).padding(.top, 52).padding(.bottom, 14)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5, weight: .medium)).foregroundColor(SettingsInk.hint)
                TextField(SettingsCopy.text("Buscar", "Search", "Buscar"), text: $model.search).textFieldStyle(.plain).font(.system(size: 12.5))
                    .onSubmit { if let h = SettingsHit.find(model.search).first { open(h) } }
                    .onExitCommand { model.search = "" }
                if !model.search.isEmpty {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundColor(SettingsInk.hint) }
                        .buttonStyle(.plain).accessibilityLabel(SettingsCopy.text("Limpar busca", "Clear search", "Borrar búsqueda"))
                }
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.07)))
            .padding(.bottom, 12)
            if model.search.trimmingCharacters(in: .whitespaces).isEmpty {
                sidebarCaption(SettingsCopy.text("Personalizar", "Personalize", "Personalizar"))
                ForEach(SettingsModel.personalization) { pane in sidebarRow(pane) }
                sidebarCaption(SettingsCopy.text("Recursos e acesso", "Features & access", "Funciones y acceso")).padding(.top, 14)
                ForEach(SettingsModel.integrations) { pane in sidebarRow(pane) }
            } else {
                let hits = SettingsHit.find(model.search)
                if hits.isEmpty { Text(SettingsCopy.text("Nada encontrado", "Nothing found", "Nada encontrado")).font(.system(size: 12.5)).foregroundColor(SettingsInk.hint).padding(8) }
                ForEach(hits) { h in
                    Button { open(h) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(h.title).font(.system(size: 12.5, weight: .medium)).foregroundColor(.white.opacity(0.92)).lineLimit(1)
                            Text(h.place).font(.system(size: 11)).foregroundColor(SettingsInk.hint).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 5).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.bottom, 14)
        .frame(maxHeight: .infinity, alignment: .top)
    }
    private func open(_ h: SettingsHit) {
        if let t = h.tab { model.nusyTab = t }
        model.pane = h.pane
        model.search = ""
    }

    private func sidebarRow(_ pane: SettingsModel.Pane) -> some View {
        SettingsSidebarRow(pane: pane, on: model.pane == pane, highlight: highlight) { model.pane = pane }
    }

    private func sidebarCaption(_ text: String) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(0.5))
            .padding(.horizontal, 10).padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func content(_ pane: SettingsModel.Pane) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            switch pane {
            case .general:
                SettingsSectionCard(L("language")) {
                    SettingsTabs(all: Settings.Language.allCases, selection: $settings.language, title: \.title)
                }
                SettingsSectionCard(L("notchShows")) {
                    SettingsToggleRow(title: L("minimize"), detail: L("minimizeHint"), isOn: $settings.minimized)
                    Divider()
                    SettingsToggleRow(title: L("openOnClick"), detail: L("openOnClickHint"), isOn: $settings.openOnClick)
                }
                SettingsSectionCard(L("behavior")) {
                    SettingsToggleRow(title: L("peekOnTrack"), isOn: $settings.peekOnTrackChange)
                    Divider()
                    SettingsToggleRow(title: L("pages"), isOn: $settings.pagesEnabled)
                    if settings.pagesEnabled { PageOrderRow(order: $settings.pageOrder) }
                    Divider()
                    SettingsToggleRow(title: L("otherScreens"), isOn: $settings.showOnAllScreens)
                }
                SettingsSectionCard(SettingsCopy.text("Início e atualizações", "Startup & updates", "Inicio y actualizaciones")) {
                    SettingsToggleRow(title: L("launchAtLogin"), isOn: $settings.launchAtLogin)
                    Divider()
                    SettingsToggleRow(title: L("checkUpdates"), isOn: $settings.checkUpdates)
                }
                SettingsSectionCard(SettingsCopy.text("Explore o NotchUser", "Explore NotchUser", "Explora NotchUser")) {
                    SettingsNavigationRow(title: "Nusy", detail: SettingsCopy.text("Presença, audição e sons da sua companhia.", "Your companion’s presence, listening and sounds.", "Presencia, audición y sonidos de tu compañía."), symbol: "eyes") { model.pane = .nusy }
                    Divider()
                    SettingsNavigationRow(title: L("welcomeAgain"), detail: SettingsCopy.text("Reveja os primeiros passos do aplicativo.", "Revisit the app’s first steps.", "Revisa los primeros pasos de la aplicación."), symbol: "sparkles") { SettingsWindow.shared.show(welcome: true) }
                }
            case .appearance:
                SettingsSectionCard(SettingsCopy.text("Estilo", "Style", "Estilo")) { StylePicker() }
                SettingsSectionCard(L("playerLayout")) { PlayerLayoutPicker() }
                SettingsSectionCard(SettingsCopy.text("Fundo dos Ajustes", "Settings background", "Fondo de los ajustes")) { SettingsScenePicker() }
                SettingsSectionCard(L("theme")) { ThemeSettings() }
                SettingsSectionCard(L("closedLayout")) { ClosedLayoutSettings() }
            case .nusy:
                NusySettings()
            case .motion:
                SettingsSectionCard(L("motion")) { MotionSettings() }
                SettingsSectionCard(L("size")) { SizeSettings() }
            case .agents:
                // NotchUser's own thing: everything about the coding agents in one place.
                SettingsSectionCard("") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(L("addonActivities"), isOn: $settings.activitiesEnabled.animation(.spring(response: 0.35)))
                            .font(.system(size: 13))
                        Text(L("activitiesHint")).font(.system(size: 11.5)).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if settings.activitiesEnabled {
                            ActivitiesSetup().transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if settings.activitiesEnabled {
                    SettingsSectionCard(L("agentPrefs")) { AgentPrefs() }
                }
                SettingsSectionCard(L("terminalActivities")) { ActivitiesHelp() }
            case .addons:
                SettingsSectionCard(L("addonLauncher")) { LauncherSettings() }
                SettingsSectionCard("Spotify") { SpotifySettings() }
                SettingsSectionCard(SettingsCopy.text("Extras", "Extras", "Extras")) { AddOnsList(extras: true, showActivities: false) }
                Text(L("addonsSub"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                if settings.lidPauseEnabled, let lid {
                    SettingsSectionCard(L("addonLid")) { LidSettings(lid: lid) }
                }
            case .permissions:
                if settings.nusyEnabled { SettingsSectionCard("Nusy") { NusyPermissionsList() } }
                SettingsSectionCard(SettingsCopy.text("Notch", "Notch", "Notch")) {
                    VStack(spacing: 12) {
                        PermissionsList(perms: perms)
                        Text(L("permHint"))
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}


extension SettingsModel.Pane {
    var subtitle: String {
        switch self {
        case .general: return SettingsCopy.text("Escolha como o NotchUser se integra ao seu dia.", "Choose how NotchUser fits into your day.", "Elige cómo NotchUser se integra en tu día.")
        case .appearance: return SettingsCopy.text("Estilo, cores e informações exibidas no notch.", "Style, colors and information shown in the notch.", "Estilo, colores e información del notch.")
        case .motion: return SettingsCopy.text("Ajuste o movimento e o espaço ocupado na tela.", "Adjust motion and the space used on screen.", "Ajusta el movimiento y el espacio en pantalla.")
        case .nusy: return SettingsCopy.text("Um espaço para cuidar da sua companhia no Mac.", "A space for your little Mac companion.", "Un espacio para tu compañía en el Mac.")
        case .agents: return SettingsCopy.text("Acompanhe tarefas e conecte seus agentes de código.", "Follow tasks and connect your coding agents.", "Sigue tareas y conecta tus agentes de código.")
        case .addons: return SettingsCopy.text("Atalhos e recursos extras, do seu jeito.", "Shortcuts and extra features, your way.", "Atajos y funciones adicionales, a tu manera.")
        case .permissions: return SettingsCopy.text("Entenda e gerencie os acessos do aplicativo.", "Understand and manage the app’s access.", "Comprende y administra los accesos de la aplicación.")
        }
    }
}
