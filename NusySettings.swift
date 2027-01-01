import AppKit
import SwiftUI

enum NusySettingsTab: String, CaseIterable, Identifiable {
    case presence, listening, sounds, services
    var id: Self { self }
    var title: String {
        switch self {
        case .presence: return SettingsCopy.text("Presença", "Presence", "Presencia")
        case .listening: return SettingsCopy.text("Audição", "Listening", "Audición")
        case .sounds: return SettingsCopy.text("Sons", "Sounds", "Sonidos")
        case .services: return SettingsCopy.text("Serviços", "Services", "Servicios")
        }
    }
}

/// A destination of its own; switching tabs never starts a recording or changes preferences.
struct NusySettings: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject private var model = SettingsModel.shared
    @StateObject private var hops = Box(0)
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSectionCard("") {
                HStack(spacing: 16) {
                    // Asleep, a touch wakes her; awake, it makes her hop.
                    NusyAlive(look: .body(dark: settings.nusyTheme == .dark), awake: settings.nusyEnabled, hop: hops.value) {
                        if settings.nusyEnabled { hops.value += 1 } else { settings.nusyEnabled = true }
                    }
                    .frame(width: 78, height: 42).padding(.trailing, 8).padding(.vertical, 6)
                    .help(settings.nusyEnabled ? "" : SettingsCopy.text("Clique para acordar a Nusy", "Click to wake Nusy", "Haz clic para despertar a Nusy"))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(SettingsCopy.text("Sua companhia no Mac", "Your Mac companion", "Tu compañía en el Mac"))
                            .font(.system(size: 15, weight: .semibold))
                        Text(settings.nusyEnabled
                             ? SettingsCopy.text("Pisca, escuta e responde no seu ritmo.", "Blinks, listens and responds at your pace.", "Parpadea, escucha y responde a tu ritmo.")
                             : SettingsCopy.text("Dormindo. Clique nela ou na chave para acordar.", "Asleep. Click on her or the switch to wake her.", "Dormida. Haz clic en ella o en el interruptor."))
                            .font(.system(size: 12)).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .contentTransition(.opacity).animation(.easeInOut(duration: 0.25), value: settings.nusyEnabled)
                    }
                    Spacer(minLength: 8)
                    SettingsSwitch(isOn: $settings.nusyEnabled)
                        .accessibilityRepresentation { Toggle(L("nusyOn"), isOn: $settings.nusyEnabled).toggleStyle(.switch) }
                }
            }
            SettingsTabs(all: NusySettingsTab.allCases, selection: $model.nusyTab, title: \.title).accessibilityLabel(SettingsCopy.text("Opções da Nusy", "Nusy options", "Opciones de Nusy"))
            Group {
                switch model.nusyTab {
                case .presence: NusyPresenceSettings()
                case .listening: NusyListeningSettings()
                case .sounds: NusySoundSettings()
                case .services: NusyServicesSettings()
                }
            }
        }
    }
}

private struct NusyPresenceSettings: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionCard(SettingsCopy.text("Personalidade visual", "Visual personality", "Personalidad visual")) {
                HStack(spacing: 12) {
                    ForEach(Settings.NusyTheme.allCases) { theme in themeCard(theme) }
                }
                Text(L("nusyHint")).font(.system(size: 12)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SettingsSectionCard(SettingsCopy.text("Lugar e movimento", "Position & motion", "Posición y movimiento")) {
                SettingsChoice(name: L("nusyPlace"), all: Settings.NusyPlace.allCases, selection: $settings.nusyPlace, title: \.title)
                if settings.nusyPlace == .notch {
                    SettingsChoice(name: L("nusySide"), all: Settings.NusySide.allCases, selection: $settings.nusySide, title: \.title)
                    if settings.sidesTooNarrow { NusyNarrowNote() }
                } else {
                    Text(L("nusyFloatHint")).font(.system(size: 12)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                SettingsChoice(name: L("nusyMotion"), all: Settings.NusyMotion.allCases, selection: $settings.nusyMotion, title: \.title)
                SettingsToggleRow(title: L("nusyFollow"), isOn: $settings.nusyFollow)
                    .disabled(settings.nusyMotion == .off || settings.nusyPlace == .floating)
                if settings.nusyPlace == .floating {
                    Text(SettingsCopy.text("O olhar acompanha o cursor quando a Nusy está no notch.", "Cursor following is available when Nusy lives in the notch.", "La mirada sigue el cursor cuando Nusy está en el notch."))
                        .font(.system(size: 12)).foregroundColor(.secondary)
                }
            }
            SettingsSectionCard(SettingsCopy.text("Interação", "Interaction", "Interacción")) {
                SettingsToggleRow(title: L("nusyClick"), isOn: $settings.nusyClick)
                Text(SettingsCopy.text("Após dois minutos sem usar o Mac, ela fecha os olhos. Ao voltar, eles abrem suavemente.", "After two minutes without input, its eyes close. They gently open when you return.", "Tras dos minutos sin usar el Mac, cierra los ojos. Se abren suavemente al volver."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(!settings.nusyEnabled)
    }
    private func themeCard(_ theme: Settings.NusyTheme) -> some View {
        let selected = settings.nusyTheme == theme, dark = theme == .dark
        return Button { settings.nusyTheme = theme } label: {
            VStack(spacing: 12) {
                NusyAlive(look: .body(dark: dark), awake: settings.nusyEnabled, hop: selected ? 1 : 0)
                    .frame(width: 58, height: 31).accessibilityHidden(true)
                HStack(spacing: 6) {
                    Text(theme.title).font(.system(size: 12, weight: .medium))
                    if selected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                }.foregroundColor(dark ? .white : .black)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(dark ? Color(white: 0.07) : Color(white: 0.92)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(selected ? SettingsInk.accent : Color.primary.opacity(0.12), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain).accessibilityLabel(theme.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private struct NusyListeningSettings: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject private var power = NusyPower.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionCard(SettingsCopy.text("Chamar pelo nome", "Call by name", "Llamar por su nombre")) {
                SettingsToggleRow(title: L("nusyWake"), isOn: $settings.nusyWake).disabled(!settings.nusyEnabled)
                if settings.nusyWake {
                    SettingsToggleRow(title: SettingsCopy.text("Ouvir só na tomada", "Hear only while plugged in", "Oír solo enchufado"),
                                      detail: SettingsCopy.text("Na bateria, o microfone fica desligado; a barra de comando e o atalho continuam.", "On battery the microphone stays off; the command bar and shortcut still work.", "Con batería el micrófono queda apagado; la barra y el atajo siguen."), isOn: $settings.nusyWakeOnPower)
                    SettingsToggleRow(title: SettingsCopy.text("Aprender como eu chamo", "Learn how I call her", "Aprender cómo la llamo"),
                                      detail: SettingsCopy.text("Quando ela não entende “Ei, Nusy” e logo depois entende, guarda como o reconhecedor escreveu o seu jeito. Fica neste Mac, e aparece em “Jeitos que você ensinou”.", "When she misses “Ei, Nusy” and gets it right after, she keeps how the recognizer wrote your way of saying it. It stays on this Mac and shows under learned forms.", "Cuando no entiende “Ei, Nusy” y justo después sí, guarda cómo el reconocedor escribió tu forma. Queda en este Mac."), isOn: $settings.nusyAutoLearn)
                    SettingsToggleRow(title: SettingsCopy.text("Continuar a conversa sem dizer Nusy", "Go on without saying Nusy", "Seguir sin decir Nusy"),
                                      detail: SettingsCopy.text("Por 6 segundos depois de uma resposta, ela atende perguntas e pedidos. Conversas comuns são ignoradas.", "For 6 seconds after an answer it takes questions and requests. Ordinary talk is ignored.", "Durante 6 segundos tras una respuesta atiende preguntas y peticiones. Ignora las charlas."), isOn: $settings.nusyFollowUp)
                }
                Text(SettingsCopy.text("A escuta mantém o microfone ligado e usa reconhecimento local. O som não sai deste Mac.", "Listening keeps the microphone active and uses local recognition. Sound never leaves this Mac.", "La escucha mantiene el micrófono activo y usa reconocimiento local. El sonido no sale de este Mac."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                if settings.nusyEnabled && settings.nusyWake && !power.allowsListening {
                    Label(SettingsCopy.text("Esperando a tomada para ouvir", "Waiting to be plugged in to hear", "Esperando el enchufe para oír"), systemImage: "powerplug").font(.system(size: 12)).foregroundColor(.secondary)
                } else if settings.nusyEnabled && settings.nusyWake { NusyHearingView() }
                else {
                    Label(SettingsCopy.text("Escuta por nome desativada", "Name listening is off", "Escucha por nombre desactivada"), systemImage: "mic.slash")
                        .font(.system(size: 12)).foregroundColor(.secondary)
                }
            }
            SettingsSectionCard(SettingsCopy.text("Jeitos que você ensinou", "Learned name forms", "Formas que has enseñado")) {
                Text(SettingsCopy.text("Ensine como o reconhecedor escreve seu chamado ou gerencie os jeitos já salvos. Esse treino de grafias é separado do modelo acústico.", "Teach the recognizer’s spelling of your call or manage saved forms. Spelling practice is separate from the acoustic model.", "Enseña cómo el reconocedor escribe tu llamada o administra las formas guardadas. Este aprendizaje es independiente del modelo acústico."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                NusyTeachView()
            }
        }
    }
}

private struct NusySoundSettings: View {
    @ObservedObject var settings = Settings.shared
    var body: some View {
        SettingsSectionCard(SettingsCopy.text("Pequenos sinais sonoros", "Little sound cues", "Pequeñas señales sonoras")) {
            SettingsToggleRow(title: L("nusySounds"), isOn: $settings.nusySounds)
            Text(SettingsCopy.text("Três batidinhas da mesma família: estou aqui, consegui e pode repetir? O volume é independente do volume do Mac.", "Three related taps: I’m here, done, and could you repeat that? The volume is independent of the Mac’s volume.", "Tres toques de la misma familia: aquí estoy, listo y ¿puedes repetir? El volumen es independiente del volumen del Mac."))
                .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            if settings.nusySounds {
                Divider()
                HStack(spacing: 12) {
                    Text(L("nusySoundVolume")).font(.system(size: 13))
                    Slider(value: $settings.nusySoundVolume, in: 0...1).accessibilityLabel(L("nusySoundVolume"))
                    Text("\(Int(settings.nusySoundVolume * 100))%")
                        .font(.system(size: 12).monospacedDigit()).frame(width: 38, alignment: .trailing)
                }
                HStack(spacing: 12) {
                    Button { NusySounds.play(.call) } label: { Label(L("nusySoundCall"), systemImage: "play.fill") }
                    Button { NusySounds.play(.complete) } label: { Label(L("nusySoundComplete"), systemImage: "play.fill") }
                    Button { NusySounds.play(.clarify) } label: { Label(L("nusySoundClarify"), systemImage: "play.fill") }
                }.controlSize(.regular)
            }
        }.disabled(!settings.nusyEnabled)
    }
}

private struct NusyServicesSettings: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var ai = NusyAI.shared
    @StateObject private var modelStatus = Box("ollamaChecking")
    @StateObject private var refresh = Box(0)
    @StateObject private var noteDraft = Box("")
    private var engine: Binding<String> {
        Binding(get: { ai.cloud ?? (ai.useOllama ? "ollama" : "apple") }, set: { v in
            if NusyCloudProvider(rawValue: v) != nil { ai.cloud = v; return }
            if ai.cloud != nil { ai.cloud = nil }
            ai.useOllama = v == "ollama"
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionCard(SettingsCopy.text("Inteligência", "Intelligence", "Inteligencia")) {
                SettingsToggleRow(title: SettingsCopy.text("Entender pedidos com IA", "Understand requests with AI", "Entender peticiones con IA"), isOn: $ai.enabled)
                Picker(SettingsCopy.text("Quem responde", "Who answers", "Quién responde"), selection: engine) {
                    Text(SettingsCopy.text("Apple Intelligence · neste Mac, grátis", "Apple Intelligence · on this Mac, free", "Apple Intelligence · en este Mac, gratis")).tag("apple")
                    Text(SettingsCopy.text("Llama 3.2 3B · Ollama, neste Mac", "Llama 3.2 3B · Ollama, on this Mac", "Llama 3.2 3B · Ollama, en este Mac")).tag("ollama")
                    Divider()
                    ForEach(NusyCloudProvider.allCases) { p in
                        Text(p.title + SettingsCopy.text(" · sua chave", " · your key", " · tu clave")).tag(p.rawValue)
                    }
                }.disabled(!ai.enabled)
                if let p = ai.cloud.flatMap(NusyCloudProvider.init(rawValue:)) {
                    NusyCloudSettingsView(provider: p).id(p)
                } else if ai.useOllama {
                    HStack {
                        Text(L(modelStatus.value)).font(.caption).foregroundColor(.secondary)
                        Button(SettingsCopy.text("Verificar", "Check", "Verificar")) { refresh.value += 1 }
                            .controlSize(.small)
                    }.task(id: refresh.value) {
                        modelStatus.value = "ollamaChecking"
                        let status = await NusyOllamaAI.statusKey()
                        if !Task.isCancelled { modelStatus.value = status }
                    }
                } else {
                    Label(L("aiStatus_" + ai.status.rawValue), systemImage: ai.status == .available ? "checkmark.circle" : "info.circle")
                        .font(.system(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    Text(SettingsCopy.text("Comandos conhecidos continuam diretos. Quando precisar, a Nusy usa a IA da Apple neste Mac para interpretar seu pedido ou conversar. Não envia áudio nem conversas a um serviço de IA na nuvem.", "Known commands stay direct. When needed, Nusy uses Apple’s AI on this Mac to understand your request or chat. Audio and conversations are not sent to a cloud AI service.", "Los comandos conocidos siguen siendo directos. Cuando hace falta, Nusy usa la IA de Apple en este Mac para entender o conversar. No envía audio ni conversaciones a un servicio de IA en la nube."))
                        .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Text(SettingsCopy.text("Clima e informações do Mac vêm das consultas do app. O contexto recente fica só na memória e some após 15 minutos sem conversa.", "Weather and Mac information come from the app’s tools. Recent context stays in memory and expires after 15 minutes without talking.", "El clima y la información del Mac vienen de las consultas de la app. El contexto reciente queda en memoria y caduca tras 15 minutos sin conversar."))
                    .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Button(SettingsCopy.text("Apagar contexto da conversa", "Clear conversation context", "Borrar contexto de conversación")) { ai.forgetConversation() }.controlSize(.small)
            }
            SettingsSectionCard(SettingsCopy.text("Memória", "Memory", "Memoria")) {
                SettingsToggleRow(title: SettingsCopy.text("Usar minha preferência nas conversas", "Use my preference in conversations", "Usar mi preferencia en las conversaciones"), isOn: $ai.useSavedNote)
                if ai.useSavedNote {
                    TextField(SettingsCopy.text("Ex.: prefiro explicações com exemplos", "E.g. I prefer explanations with examples", "Ej.: prefiero explicaciones con ejemplos"), text: $noteDraft.value, axis: .vertical)
                        .textFieldStyle(SettingsFieldStyle()).lineLimit(2...5)
                        .accessibilityLabel(SettingsCopy.text("Preferência pessoal", "Personal preference", "Preferencia personal"))
                    HStack {
                        Button(SettingsCopy.text("Salvar preferência", "Save preference", "Guardar preferencia")) {
                            ai.saveNote(noteDraft.value); noteDraft.value = ai.savedNote
                        }.disabled(noteDraft.value == ai.savedNote || noteDraft.value.count > 400)
                        Text("\(noteDraft.value.count)/400").foregroundColor(.secondary).font(.caption)
                    }
                }
                if !ai.savedNote.isEmpty {
                    Button(SettingsCopy.text("Apagar preferência salva", "Delete saved preference", "Borrar preferencia guardada")) {
                        ai.saveNote(""); noteDraft.value = ""
                    }
                }
                Text(SettingsCopy.text("A Nusy guarda neste Mac apenas a preferência que você salvar aqui.", "Nusy stores only the preference you save here on this Mac.", "Nusy guarda en este Mac solo la preferencia que guardes aquí.")).font(.caption).foregroundColor(.secondary)
            }
            SettingsSectionCard(SettingsCopy.text("Rotinas", "Routines", "Rutinas")) { NusyRoutinesList() }
            SettingsSectionCard(SettingsCopy.text("Previsão do tempo", "Weather forecast", "Pronóstico del tiempo")) {
                Text(L("weatherCityLabel")).font(.system(size: 13, weight: .medium))
                TextField(L("weatherCityPlaceholder"), text: $settings.nusyWeatherCity)
                    .textFieldStyle(SettingsFieldStyle()).font(.system(size: 13)).accessibilityLabel(L("weatherCityLabel"))
                Text(L("weatherPrivacy")).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Link("Open-Meteo", destination: URL(string: "https://open-meteo.com/")!).buttonStyle(.plain).foregroundColor(SettingsInk.accent).font(.system(size: 12))
            }
        }
        .onAppear { ai.refreshAvailability(); noteDraft.value = ai.savedNote }
        .onChange(of: settings.nusyEnabled) { _ in ai.refreshAvailability() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in ai.refreshAvailability() }
    }
}

/// The person's own key and model. The key is typed here, kept in the Keychain and never shown again.
private struct NusyCloudSettingsView: View {
    let provider: NusyCloudProvider
    @ObservedObject private var cloud = NusyCloudSettings.shared
    @StateObject private var draft = Box("")
    @StateObject private var hasKey = Box(false)
    @StateObject private var models = Box<[String]>([])
    @StateObject private var custom = Box("")
    @StateObject private var status = Box("")
    @StateObject private var busy = Box(false)
    private var backend: NusyCloudAI { NusyCloudAI(provider: provider) }
    private var choices: [String] {
        let now = cloud.model(provider)
        return models.value.contains(now) ? models.value : [now] + models.value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if hasKey.value {
                HStack {
                    Label(NusyKeychain.isQuiet(provider) ? SettingsCopy.text("Chave guardada neste Mac, sem pedir senha", "Key kept on this Mac, without asking for the password", "Clave guardada en este Mac, sin pedir contraseña")
                          : SettingsCopy.text("Chave guardada nas Chaves deste Mac", "Key kept in this Mac’s Keychain", "Clave guardada en el Llavero de este Mac"), systemImage: "key.fill")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Button(SettingsCopy.text("Remover", "Remove", "Quitar"), role: .destructive) {
                        NusyKeychain.remove(provider); hasKey.value = false; models.value = []; status.value = ""
                        NusyAI.shared.forgetConversation(); NusyAI.shared.refreshAvailability()
                    }.controlSize(.small)
                }
                Picker(SettingsCopy.text("Modelo", "Model", "Modelo"), selection: Binding(get: { cloud.model(provider) }, set: { cloud.setModel($0, for: provider); status.value = "" })) {
                    ForEach(choices, id: \.self) { Text($0).tag($0) }
                }
                HStack {
                    TextField(SettingsCopy.text("Ou escreva o nome do modelo", "Or type the model’s name", "O escribe el nombre del modelo"), text: $custom.value)
                        .textFieldStyle(SettingsFieldStyle()).font(.system(size: 12))
                    Button(SettingsCopy.text("Usar", "Use", "Usar")) { cloud.setModel(custom.value, for: provider); custom.value = ""; status.value = "" }
                        .controlSize(.small).disabled(custom.value.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    Button(SettingsCopy.text("Carregar modelos da conta", "Load my account’s models", "Cargar modelos de la cuenta")) { run { models.value = try await backend.models() } }
                    Button(SettingsCopy.text("Testar (1 pedido pequeno)", "Test (1 small request)", "Probar (1 petición pequeña)")) { run { try await backend.check(); status.value = "cloudOK" } }
                    if busy.value { ProgressView().controlSize(.small) }
                }.controlSize(.small).disabled(busy.value)
                if !status.value.isEmpty { Text(L(status.value)).font(.system(size: 12)).foregroundColor(status.value == "cloudOK" ? .green : .orange) }
                Stepper(value: $cloud.limit, in: 10...1000, step: 10) {
                    Text(SettingsCopy.text("Limite: \(cloud.limit) pedidos por dia", "Limit: \(cloud.limit) requests a day", "Límite: \(cloud.limit) peticiones al día")).font(.system(size: 13))
                }
                SettingsToggleRow(title: SettingsCopy.text("Buscar na internet quando precisar", "Look things up on the web when needed", "Buscar en internet cuando haga falta"),
                                  detail: SettingsCopy.text("Sem abrir o navegador. Na Claude e na OpenAI, cada busca custa cerca de 1 centavo de dólar; no DeepSeek, só os tokens.", "Without opening the browser. On Claude and OpenAI each search costs about 1 US cent; on DeepSeek, only tokens.", "Sin abrir el navegador. En Claude y OpenAI cada búsqueda cuesta cerca de 1 centavo de dólar; en DeepSeek, solo los tokens."), isOn: $cloud.search)
                if cloud.search {
                    Stepper(value: $cloud.searchLimit, in: 5...300, step: 5) {
                        Text(SettingsCopy.text("Até \(cloud.searchLimit) buscas por dia (hoje: \(cloud.searches))", "Up to \(cloud.searchLimit) searches a day (today: \(cloud.searches))", "Hasta \(cloud.searchLimit) búsquedas al día (hoy: \(cloud.searches))")).font(.system(size: 13))
                    }
                }
                Text(SettingsCopy.text("Hoje: \(cloud.requests) pedidos, \(cloud.tokens) tokens, cerca de \(cloud.money(cloud.spent)). No mês: \(cloud.money(cloud.spentMonth)).", "Today: \(cloud.requests) requests, \(cloud.tokens) tokens, about \(cloud.money(cloud.spent)). This month: \(cloud.money(cloud.spentMonth)).", "Hoy: \(cloud.requests) peticiones, \(cloud.tokens) tokens, cerca de \(cloud.money(cloud.spent)). Este mes: \(cloud.money(cloud.spentMonth)).")
                     + (cloud.unpriced ? " " + SettingsCopy.text("Parte do uso de hoje foi num modelo cujo preço não conheço.", "Part of today’s use was on a model whose price isn’t known.", "Parte del uso de hoy fue en un modelo cuyo precio no conozco.") : "")
                     + " " + SettingsCopy.text("É uma estimativa; a conta de verdade é a do provedor.", "An estimate; the real bill is the provider’s.", "Es una estimación; la cuenta real es la del proveedor."))
                    .onAppear { cloud.refreshRate() }
                    .font(.system(size: 12)).foregroundColor(.secondary)
            } else {
                SecureField(SettingsCopy.text("Cole sua chave de API", "Paste your API key", "Pega tu clave de API"), text: $draft.value)
                    .textFieldStyle(SettingsFieldStyle()).font(.system(size: 13))
                HStack {
                    Button(SettingsCopy.text("Guardar", "Save", "Guardar")) {
                        let key = draft.value.trimmingCharacters(in: .whitespacesAndNewlines)
                        draft.value = ""
                        if NusyKeychain.save(key, for: provider) {
                            hasKey.value = true; NusyAI.shared.refreshAvailability()
                            run { models.value = try await backend.models() }
                        } else { status.value = "aiTryAgain" }
                    }.disabled(draft.value.trimmingCharacters(in: .whitespacesAndNewlines).count < 10)
                    Link(SettingsCopy.text("Criar uma chave", "Create a key", "Crear una clave"), destination: provider.keysURL).buttonStyle(.plain).foregroundColor(SettingsInk.accent).font(.system(size: 12))
                }
                if !status.value.isEmpty { Text(L(status.value)).font(.system(size: 12)).foregroundColor(.orange) }
            }
            Text(SettingsCopy.text("O que vai para o provedor: o texto do pedido que os comandos diretos não entenderam, a conversa recente e sua preferência salva. Se ela procurar um arquivo, vão nomes e pastas, nunca o conteúdo. Do terminal, só nome, estado e tempo. O áudio não sai do Mac.",
                                   "What goes to the provider: the text of requests direct commands didn’t understand, recent conversation and your saved preference. When looking for a file, names and folders, never contents. From the terminal, only name, state and time. Audio never leaves the Mac.",
                                   "Qué va al proveedor: el texto de las peticiones que los comandos directos no entendieron, la conversación reciente y tu preferencia. Al buscar un archivo, nombres y carpetas, nunca el contenido. Del terminal, solo nombre, estado y tiempo. El audio no sale del Mac."))
                .font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { hasKey.value = NusyKeychain.has(provider) }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy.value = true; status.value = ""
        Task { @MainActor in
            do { try await work() } catch { status.value = NusyCloudAI.message(for: error) }
            busy.value = false
        }
    }
}
