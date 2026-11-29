import Foundation
import Combine
import SwiftUI
import AVFoundation
import AppKit

struct NusyAcousticSample: Codable, Identifiable {
    let id: UUID
    let date: Date
    let positive: Bool
    let split: String
    let session: UUID
    let features: [[Float]]
    var enrollment: UUID? = nil
    var ordinal: Int? = nil
    var noiseVariant: [[Float]]? = nil
    var wakePhrase: String? = nil
    var filename: String { id.uuidString + ".wav" }
}
struct NusyHearingFeedback: Codable, Identifiable {
    let id: UUID
    let date: Date
    let label: String
    let model: UUID?
    let score: Float
    let audio: String?
}

/// No capture or persistent voice data until the user explicitly opts into enrollment.
final class NusyVoiceLearning: ObservableObject {
    static let shared = NusyVoiceLearning()
    @Published private(set) var samples: [NusyAcousticSample] = []
    @Published private(set) var feedback: [NusyHearingFeedback] = []
    @Published private(set) var model: NusyAcousticModel?
    @Published private(set) var previous: NusyAcousticModel?
    @Published private(set) var active = false
    @Published private(set) var recording = false
    @Published private(set) var busy = false
    @Published private(set) var pending = false
    @Published private(set) var progress = 0
    @Published var message = ""
    @Published var consent = false
    @Published var saveFeedbackAudio = false
    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "nusyAcousticEnabled"); if !active { NusyWake.shared.retryListening() } }
    }
    @Published var cooldown: Double {
        didSet { UserDefaults.standard.set(min(3, max(0, cooldown)), forKey: "nusyAcousticCooldown"); if !active { NusyWake.shared.retryListening() } }
    }
    @Published private(set) var thresholdOverride: Float?
    var thresholdRange: ClosedRange<Double>? {
        guard let model, let upper = model.calibrationNegative.max(), let lower = model.calibrationPositive.min(), lower - upper > 0.0002 else { return nil }
        return Double(upper + 0.0001)...Double(lower)
    }
    var hasStoredData: Bool { FileManager.default.fileExists(atPath: directory.path) }
    var usableModel: NusyAcousticModel? { enabled && model?.valid == true ? model : nil }
    func setThreshold(_ value: Float?) {
        guard !active else { return }
        if let value, let range = thresholdRange { thresholdOverride = Float(min(range.upperBound, max(range.lowerBound, Double(value)))) }
        else { thresholdOverride = nil }
        NusyWake.shared.retryListening()
    }
    private var draft: [NusyAcousticSample] = []
    private var pendingPCM: [Float] = []
    private var generation = UUID()
    private var stageSession = UUID()
    private var stage = "train"
    private var deferred: DispatchWorkItem?
    private var interruptions: [NSObjectProtocol] = []
    private var settingsWatch: AnyCancellable?
    private var mayLearn: Bool { consent && Settings.shared.nusyEnabled && Settings.shared.nusyWake }
    private func checkLearningPermission() -> Bool {
        guard mayLearn else {
            if active { cancel(); message = "Calibração cancelada porque a Nusy, a escuta ou o consentimento foram desativados." }
            return false
        }
        return true
    }
    let directory: URL
    init(directory overrideDirectory: URL? = nil) {
        directory = overrideDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("NotchUser/NusyHearing", isDirectory: true)
        enabled = UserDefaults.standard.bool(forKey: "nusyAcousticEnabled")
        cooldown = min(3, max(0, UserDefaults.standard.double(forKey: "nusyAcousticCooldown")))
        func read<T: Decodable>(_ name: String, _ type: T.Type) -> T? {
            let url = directory.appendingPathComponent(name)
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 16_000_000,
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(type, from: data)
        }
        samples = read("samples.json", [NusyAcousticSample].self) ?? []
        feedback = read("feedback.json", [NusyHearingFeedback].self) ?? []
        model = read("model.json", NusyAcousticModel.self).flatMap { $0.valid ? $0 : nil }
        previous = read("previous.json", NusyAcousticModel.self).flatMap { $0.valid ? $0 : nil }
        settingsWatch = Settings.shared.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.active else { return }
                _ = self.checkLearningPermission()
            }
        }
        if FileManager.default.fileExists(atPath: directory.appendingPathComponent("model.json").path), model == nil {
            enabled = false
            UserDefaults.standard.set(false, forKey: "nusyAcousticEnabled")
            message = "A chamada mudou para “Ei, Nusy”. Para usar sua voz no modelo pessoal, calibre a frase inteira. Suas gravações anteriores continuam disponíveis."
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            interruptions.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.active else { return }
                self.cancel(); self.message = "Calibração interrompida pelo bloqueio ou repouso. Nenhuma gravação será retomada automaticamente."
            })
        }
        interruptions.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: NusyAudioCapture.shared.engine, queue: .main) { [weak self] _ in
            guard let self, self.active, self.recording else { return }
            self.cancel(); self.message = "O microfone mudou. Inicie novamente a calibração com o dispositivo escolhido."
        })
    }
    private func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }
    private func write<T: Encodable>(_ value: T, _ name: String) throws {
        try prepareDirectory()
        let url = directory.appendingPathComponent(name)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    private func savePCM(_ pcm: [Float], filename: String) throws {
        try prepareDirectory()
        // PCM16 WAV, canonical mono 16 kHz. Generated filenames only.
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: s.utf8) }
        func u16(_ v: UInt16) { var v = v.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        func u32(_ v: UInt32) { var v = v.littleEndian; withUnsafeBytes(of: &v) { data.append(contentsOf: $0) } }
        text("RIFF"); u32(UInt32(36 + pcm.count * 2)); text("WAVEfmt "); u32(16); u16(1); u16(1); u32(16000); u32(32000); u16(2); u16(16); text("data"); u32(UInt32(pcm.count * 2))
        for sample in pcm { u16(UInt16(bitPattern: Int16(max(-32767, min(32767, sample.isFinite ? sample * 32767 : 0))))) }
        let url = directory.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    var prompt: String {
        let p = progress
        let positive = p < 12 || (16..<20).contains(p) || (24..<28).contains(p)
        let variation = ["em voz normal", "um pouco mais baixo", "um pouco mais longe", "um pouco mais rápido"][p % 4]
        if positive { return "Diga apenas “Ei, Nusy” \(variation). Espere o indicador antes de falar." }
        return ["Diga apenas “Nusy”, sem o “Ei”.", "Diga “Ei, luzes”.", "Diga “não, use isso”.", "Grave o ambiente ou uma música, sem dizer Nusy."][p % 4]
    }
    var phase: String { progress < 16 ? "Exemplos · treino" : progress < 24 ? "Calibração do limiar" : "Avaliação reservada" }
    /// Only resume an ordered prefix of one enrollment. Never mix holdouts
    /// from different runs or silently fill holes left by deleted examples.
    private var resumable: [NusyAcousticSample] {
        guard let last = samples.last else { return [] }
        let rows: [NusyAcousticSample]
        if let group = last.enrollment {
            rows = samples.filter { $0.enrollment == group }
            guard rows.enumerated().allSatisfy({ $0.element.ordinal == $0.offset }) else { return [] }
        } else {
            // Older installs had session IDs only. A single unfinished training
            // session has unambiguous ownership; later stages require new IDs.
            guard model == nil, last.split == "train" else { return [] }
            rows = Array(samples.reversed().prefix {
                $0.enrollment == nil && $0.split == "train" && $0.session == last.session
            }.reversed())
            guard rows.count <= 16 else { return [] }
        }
        guard rows.count < 32 else { return [] }
        for (index, row) in rows.enumerated() {
            let split = index < 16 ? "train" : index < 24 ? "calibration" : "evaluation"
            let positive = index < 12 || (16..<20).contains(index) || (24..<28).contains(index)
            guard row.wakePhrase == "Ei, Nusy", row.split == split, row.positive == positive else { return [] }
        }
        return rows
    }
    var resumeCount: Int { resumable.count }
    private var enrollmentID = UUID()
    func begin(resuming: Bool = false) {
        guard mayLearn, !active, !VoiceInput.shared.listening, !NusyTrainer.shared.active else { return }
        generation = UUID(); stageSession = UUID(); stage = "train"
        let rows = resuming ? resumable : []
        guard !resuming || !rows.isEmpty else { return }
        enrollmentID = rows.last?.enrollment ?? UUID()
        draft = rows
        if let last = rows.last { stageSession = last.session; stage = last.split }
        active = true; progress = rows.count; pendingPCM = []; pending = false
        message = "32 gravações distintas: 20 chamadas e 12 negativos. As últimas 8 avaliam o modelo sem ajustar o limiar."
        NusyWake.shared.pause(true)
    }
    func record() {
        guard checkLearningPermission(), active, !recording, !pending, !busy else { return }
        let id = generation
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                guard self.active, self.generation == id, self.checkLearningPermission() else { return }
                guard granted else { self.message = "Permissão do microfone necessária."; return }
                self.capture(id)
            }
        }
    }
    private func capture(_ id: UUID) {
        let nextStage = progress < 16 ? "train" : progress < 24 ? "calibration" : "evaluation"
        if stage != nextStage { stage = nextStage; stageSession = UUID() }
        var pcm: [Float] = [] // accessed only by the shared audio worker
        do {
            try NusyAudioCapture.shared.subscribe("acoustic-enrollment", priority: 30) { [weak self] _, samples, _ in
                guard pcm.count < 38400 else { return }
                pcm += samples.prefix(38400 - pcm.count)
                if pcm.count == 38400 {
                    let copy = pcm
                    DispatchQueue.main.async {
                        guard let self, self.active, id == self.generation, self.checkLearningPermission() else { return }
                        self.deferred?.cancel(); self.recording = false
                        NusyAudioCapture.shared.unsubscribe("acoustic-enrollment")
                        self.pendingPCM = copy; self.pending = true
                        let quality = NusySampleQuality.analyze(copy)
                        let positive = self.progress < 12 || (16..<20).contains(self.progress) || (24..<28).contains(self.progress)
                        if (positive && !quality.accepted) || (!positive && (quality.issue == .clipped || quality.issue == .empty)) {
                            self.pending = false; self.pendingPCM = []
                            self.message = Self.qualityMessage(quality.issue)
                        } else { self.message = "Confirme se gravou o exemplo solicitado. A transcrição não define o rótulo." }
                    }
                }
            }
            recording = true; message = "Gravando por 2,4 segundos…"
            let timeout = DispatchWorkItem { [weak self] in
                guard let self, id == self.generation, self.recording else { return }
                NusyAudioCapture.shared.unsubscribe("acoustic-enrollment")
                self.recording = false; self.message = "Não chegou áudio suficiente. Verifique o microfone e tente novamente."
            }
            deferred = timeout; DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: timeout)
        } catch { message = error.localizedDescription; recording = false }
    }
    static func qualityMessage(_ issue: NusySampleQuality.Issue?) -> String {
        switch issue {
        case .quiet, .empty: return "Áudio vazio ou muito baixo. Aproxime-se e grave novamente."
        case .clipped: return "Áudio saturado. Fale mais baixo ou afaste o microfone."
        case .duration: return "Diga apenas o nome, com uma pequena pausa antes e depois."
        default: return "Não consegui separar a chamada do ruído. Grave novamente com uma pausa antes e depois."
        }
    }
    func retry() { pending = false; pendingPCM = []; message = "Pronto para outra gravação." }
    func accept() {
        guard checkLearningPermission(), active, pending, !recording else { return }
        let positive = progress < 12 || (16..<20).contains(progress) || (24..<28).contains(progress)
        let pcm = pendingPCM, quality = NusySampleQuality.analyze(pcm)
        let input = positive ? Array(pcm[quality.range]) : pcm
        let id = generation, split = stage, session = stageSession, index = progress
        busy = true; pending = false
        NusyAudioCapture.shared.worker.async {
            let frontend = NusyMFCC()
            let features = frontend.extract(input)
            // The last positive training example supplies the extra reference.
            // Variants of validation recordings never enter the reference bank.
            let variant = (index == 11 || split != "train")
                ? frontend.noiseAugmentedReference(input, seed: UInt32(index)) : nil
            DispatchQueue.main.async {
                guard self.active, id == self.generation, self.checkLearningPermission() else { return }
                self.busy = false
                let sample = NusyAcousticSample(id: UUID(), date: Date(), positive: positive, split: split, session: session, features: features, enrollment: self.enrollmentID, ordinal: index, noiseVariant: variant, wakePhrase: "Ei, Nusy")
                do {
                    // Persist PCM only after both consent and explicit confirmation of its label.
                    try self.savePCM(pcm, filename: sample.filename)
                    var saved = self.samples
                    var confirmed = self.draft
                    if let first = confirmed.first, first.enrollment == nil {
                        // Upgrade legacy metadata together with the next confirmed example.
                        for index in confirmed.indices {
                            confirmed[index].enrollment = self.enrollmentID
                            confirmed[index].ordinal = index
                        }
                        saved.replaceSubrange((saved.count - confirmed.count)..<saved.count, with: confirmed)
                    }
                    saved.append(sample)
                    try self.write(saved, "samples.json")
                    self.samples = saved; self.draft = confirmed + [sample]; self.progress += 1
                    self.pendingPCM = []
                    if self.progress == 32 { self.finish() }
                    else { self.message = self.progress == 16 || self.progress == 24 ? "Nova etapa: mude um pouco a distância ou a entonação. As gravações anteriores não serão reutilizadas nesta etapa." : "Exemplo salvo somente neste Mac." }
                } catch { self.message = "Não foi possível salvar: \(error.localizedDescription)"; self.pending = true }
            }
        }
    }
    private func finish() {
        busy = true; message = "Comparando os exemplos e avaliando o modelo…"
        let rows = draft, id = generation
        NusyAudioCapture.shared.worker.async {
            let pos = rows.filter { $0.split == "train" && $0.positive }.map(\.features)
            let neg = rows.filter { $0.split == "train" && !$0.positive }.map { Array($0.features.prefix(160)) }
            func data(_ split: String, _ positive: Bool) -> [[[Float]]] { rows.filter { $0.split == split && $0.positive == positive }.map(\.features) }
            // Four references cover the prompted variations without running twelve DTW passes per tick.
            var references = [0, 3, 6, 9].compactMap { pos.indices.contains($0) ? pos[$0] : nil }
            if let extra = rows.first(where: { $0.split == "train" && $0.positive && $0.noiseVariant != nil })?.noiseVariant {
                references.append(extra)
            }
            func variants(_ split: String, positive: Bool) -> [[[Float]]?] {
                guard references.count > 4 else { return [] }
                return rows.filter { $0.split == split && $0.positive == positive }.map(\.noiseVariant)
            }
            let result = Result { try NusyAcousticMatcher.calibrate(positives: references, negatives: neg, calibrationPositive: data("calibration", true), calibrationNegative: data("calibration", false), evaluationPositive: data("evaluation", true), evaluationNegative: data("evaluation", false),
                calibrationVariants: (variants("calibration", positive: true), variants("calibration", positive: false)),
                evaluationVariants: (variants("evaluation", positive: true), variants("evaluation", positive: false))) }
            DispatchQueue.main.async {
                guard self.active, self.generation == id, self.checkLearningPermission() else { return }
                self.busy = false
                switch result {
                case .success(let model):
                    do {
                        if let current = self.model { try self.write(current, "previous.json"); self.previous = current }
                        try self.write(model, "model.json"); self.thresholdOverride = nil; self.model = model
                        self.message = "Modelo pessoal passou nas 8 gravações reservadas. Esse teste pequeno não comprova precisão no uso diário."
                        self.enabled = true
                    } catch { self.message = "Modelo não salvo: \(error.localizedDescription)" }
                case .failure(let error): self.message = error.localizedDescription
                }
                self.active = false; self.draft = []; NusyWake.shared.pause(false)
            }
        }
    }
    func cancel() {
        generation = UUID(); deferred?.cancel(); deferred = nil
        NusyAudioCapture.shared.unsubscribe("acoustic-enrollment")
        active = false; busy = false; recording = false; pending = false; pendingPCM = []; draft = []
        NusyWake.shared.pause(false)
    }
    func remove(_ sample: NusyAcousticSample) {
        guard !active else { return }
        do {
            try clearModels()
            let remaining = samples.filter { $0.id != sample.id }
            let audio = directory.appendingPathComponent(sample.filename)
            if FileManager.default.fileExists(atPath: audio.path) { try FileManager.default.removeItem(at: audio) }
            try write(remaining, "samples.json")
            samples = remaining
            // Models contain features derived from recordings; deleting any source invalidates both.
            message = "Gravação excluída. Os modelos derivados também foram removidos; faça nova calibração."
        } catch { message = "Falha ao excluir: \(error.localizedDescription)" }
    }
    private func clearModels() throws {
        thresholdOverride = nil; model = nil; previous = nil; enabled = false
        for name in ["model.json", "previous.json"] {
            let url = directory.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
    }
    func reset() {
        cancel()
        do {
            if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
            thresholdOverride = nil; model = nil; previous = nil; samples = []; feedback = []; enabled = false; consent = false; saveFeedbackAudio = false
            message = "Gravações, modelos e feedback excluídos deste Mac."
        } catch { message = "Falha ao excluir os dados: \(error.localizedDescription)" }
    }
    func rollback() {
        guard !active, let old = previous, old.valid else { return }
        do {
            // A failed backup must never replace the active model on disk behind the UI’s back.
            if let current = model { try write(current, "previous.json") }
            try write(old, "model.json")
            previous = model
            thresholdOverride = nil; model = old; enabled = true; message = "Modelo anterior restaurado."
        } catch { message = error.localizedDescription }
    }
    func label(_ label: String) {
        guard !active else { return }
        let token = generation
        let score = NusyHearing.shared.acousticScore, modelID = model?.id
        let save = consent && saveFeedbackAudio
        NusyAudioCapture.shared.perform { ring, _ in
            let pcm = save ? ring.samples(from: ring.endSample - 32000) : []
            DispatchQueue.main.async {
                guard token == self.generation else { return }
                let id = UUID(), name = pcm.isEmpty ? nil : id.uuidString + ".wav"
                let entry = NusyHearingFeedback(id: id, date: Date(), label: label, model: modelID, score: score, audio: name)
                do {
                    if let name { try self.savePCM(pcm, filename: name) }
                    let rows = self.feedback + [entry]
                    try self.write(rows, "feedback.json"); self.feedback = rows
                    self.message = "Feedback salvo. Não altera o modelo automaticamente."
                } catch { self.message = error.localizedDescription }
            }
        }
    }
    func exportManifest() {
        guard !active, model != nil else { return }
        // Timing labels need human annotation: do not invent word boundaries from a model prediction.
        let rows = samples.map { row -> [String: Any] in
            ["id": row.id.uuidString, "path": row.filename, "split": row.split,
             "session": row.session.uuidString, "group": row.session.uuidString,
             "events": [] as [[String: Double]], "needsWordBoundaryAnnotation": row.positive]
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: ["model": "model.json", "datasetKind": "human-recordings", "recordings": rows], options: [.prettyPrinted, .sortedKeys])
            let url = directory.appendingPathComponent("evaluation-manifest-needs-annotations.json")
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            message = "Manifesto exportado. Anote o início e o fim de cada chamada antes de avaliar. Gravações antigas devem ficar em um conjunto separado."
        } catch { message = error.localizedDescription }
    }
    func play(_ sample: NusyAcousticSample) { NSWorkspace.shared.open(directory.appendingPathComponent(sample.filename)) }
}

struct NusyAcousticView: View {
    @ObservedObject var learning = NusyVoiceLearning.shared
    @StateObject private var expanded = Box(false)
    var body: some View {
        DisclosureGroup("Audição acústica pessoal · experimental", isExpanded: $expanded.value) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Compara o som da sua voz, sem depender da grafia. Precisa de 20 chamadas e 12 exemplos negativos. Não é treinamento de pesos de uma rede neural.")
                Toggle("Autorizo guardar minhas gravações e características acústicas somente neste Mac", isOn: $learning.consent)
                    .disabled(learning.active)
                if learning.active {
                    Text("\(learning.phase) · \(learning.progress + 1)/32").fontWeight(.medium)
                    Text(learning.prompt)
                    if learning.recording { ProgressView("Ouvindo…") }
                    else if learning.busy { ProgressView("Analisando…") }
                    else if learning.pending {
                        HStack { Button("Confirmar exemplo") { learning.accept() }; Button("Gravar de novo") { learning.retry() } }
                    } else { Button("Gravar exemplo") { learning.record() } }
                    Button("Cancelar calibração") { learning.cancel() }
                } else {
                    if learning.resumeCount > 0 {
                        Button("Continuar calibração · \(learning.resumeCount)/32") { learning.begin(resuming: true) }
                            .disabled(!learning.consent || !Settings.shared.nusyEnabled || !Settings.shared.nusyWake)
                    }
                    Button(learning.model == nil ? "Calibrar com minha voz" : "Fazer nova calibração") { learning.begin() }
                        .disabled(!learning.consent || !Settings.shared.nusyEnabled || !Settings.shared.nusyWake)
                    if let model = learning.model {
                        Toggle("Usar detector acústico pessoal", isOn: $learning.enabled)
                        Text("MFCC + DTW · limiar \(model.threshold, specifier: "%.3f") · \(model.id.uuidString.prefix(8))\nTeste reservado: \(model.evaluationPositive.count) chamadas e \(model.evaluationNegative.count) negativos. Sem validação em ambiente real prolongado.")
                        HStack { Text("Intervalo entre chamadas"); Slider(value: $learning.cooldown, in: 0...3, step: 0.25); Text("\(learning.cooldown, specifier: "%.2f") s") }
                        if let range = learning.thresholdRange {
                            Text("Limiar temporário de teste: \(learning.thresholdOverride ?? model.threshold, specifier: "%.3f")")
                            Slider(value: Binding(get: { Double(learning.thresholdOverride ?? model.threshold) }, set: { learning.setThreshold(Float($0)) }), in: range)
                                .accessibilityLabel("Limiar acústico experimental")
                            Button("Restaurar limiar calibrado") { learning.setThreshold(nil) }
                            if learning.thresholdOverride != nil { Text("Ajuste experimental em memória. Não é uma nova avaliação de precisão.").foregroundColor(.orange) }
                        }
                        Button("Exportar manifesto de avaliação") { learning.exportManifest() }
                        if learning.previous != nil { Button("Restaurar modelo anterior") { learning.rollback() } }
                    }
                    HStack {
                        Button("Reconheceu certo") { learning.label("correct") }
                        Button("Chamei e não ouviu") { learning.label("missed") }
                        Button("Ativou sem chamar") { learning.label("false-positive") }
                    }
                    Toggle("Anexar os últimos 2 s ao próximo feedback", isOn: $learning.saveFeedbackAudio).disabled(!learning.consent)
                    Text("Feedback humano: \(learning.feedback.filter { $0.label == "correct" }.count) corretos · \(learning.feedback.filter { $0.label == "missed" }.count) perdidos · \(learning.feedback.filter { $0.label == "false-positive" }.count) falsos. Não há retreinamento automático.")
                    if !learning.samples.isEmpty {
                        Text("Gravações locais: \(learning.samples.count)")
                        ScrollView {
                            VStack(alignment: .leading, spacing: 5) {
                                ForEach(learning.samples) { sample in
                                    HStack {
                                        Text("\(sample.positive ? (sample.wakePhrase ?? "Nusy") : "Negativo") · \(sample.split) · \(sample.date.formatted(date: .numeric, time: .shortened))")
                                        Spacer()
                                        Button("Ouvir") { learning.play(sample) }
                                        Button(role: .destructive) { learning.remove(sample) } label: { Image(systemName: "trash") }.accessibilityLabel("Excluir gravação e modelos derivados")
                                    }
                                }
                            }
                        }.frame(maxHeight: 130)
                    }
                    if learning.hasStoredData {
                        Button("Excluir todas as gravações, modelos e feedback", role: .destructive) { learning.reset() }
                    }
                }
                if !learning.message.isEmpty { Text(learning.message).foregroundColor(.secondary).textSelection(.enabled) }
                NusyHearingDiagnostics()
            }
            .font(.system(size: 11)).controlSize(.small)
            .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
        }
        .onAppear { NusyHearing.shared.diagnosticsVisible = expanded.value }
        .onChange(of: expanded.value) { NusyHearing.shared.diagnosticsVisible = $0 }
        .onDisappear { NusyHearing.shared.diagnosticsVisible = false; if learning.active { learning.cancel() } }
    }
}

/// Fast telemetry changes do not rebuild saved recordings or calibration controls.
private struct NusyHearingDiagnostics: View {
    @ObservedObject var hearing = NusyHearing.shared
    var body: some View {
        Text("\(hearing.mode)\n\(hearing.microphone) · entrada \(Int(hearing.sampleRate)) Hz → mono 16 kHz\nAtividade por energia: \(hearing.activity ? "sim" : "não") · buffers perdidos: \(hearing.droppedBuffers)\nSimilaridade acústica: \(hearing.acousticScore, specifier: "%.3f") (não é probabilidade)\nDetecções: \(hearing.detections) · atraso estimado: \(hearing.delayMS.map { String(format: "%.0f ms", $0) } ?? "—")\n\(hearing.resources)")
            .foregroundColor(.secondary).textSelection(.enabled)
    }
}
