import AppKit
import SwiftUI

struct NusyRoutine: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var steps: [String]
}

/// Several direct commands under one name, kept on this Mac. A step is always something the app already does
/// by itself: nothing that needs confirming, and nothing a model decides.
final class NusyRoutines: ObservableObject {
    static let shared = NusyRoutines()
    @Published private(set) var all: [NusyRoutine]
    private let d = UserDefaults.standard
    private var running = UUID()
    private init() { all = d.data(forKey: "nusyRoutines").flatMap { try? JSONDecoder().decode([NusyRoutine].self, from: $0) } ?? [] }
    private func save() { d.set(try? JSONEncoder().encode(all), forKey: "nusyRoutines") }
    var names: [String] { all.map(\.name) }

    func put(_ r: NusyRoutine) {
        if let i = all.firstIndex(where: { $0.id == r.id || NusyRoutineIntent.fold($0.name) == NusyRoutineIntent.fold(r.name) }) { var x = r; x.id = all[i].id; all[i] = x }
        else if all.count < NusyRoutineIntent.maxRoutines { all.append(r) }
        save()
    }
    /// "Para": the steps still to come don't happen.
    func stop() { running = UUID() }
    func remove(_ id: UUID) { all.removeAll { $0.id == id }; save() }

    /// What a step does, or nil when it can't be one.
    static func step(_ text: String) -> NotchCommand? {
        if NusyRoutineIntent.parse(text, names: shared.names) != nil { return nil }
        if let f = NusyFileIntent.parse(text) {
            switch f { case .openFolder, .openFile, .bring, .list, .large, .terminal: break; default: return nil }
        }
        if let i = NusyCommandIntent.parse(NusyCommandIntent.prepared(text)) {
            if i == .unsupported { return nil }
            if case .openApp(let app) = i, CommandReader.target(app) == nil { return nil }
        }
        return CommandReader.understand(text)
    }

    static func command(for intent: NusyRoutineIntent) -> NotchCommand {
        switch intent {
        case .create(let name, let steps):
            return NotchCommand(title: L("routineSave", name), icon: "list.star", answers: true) {
                let bad = steps.filter { step($0) == nil }
                guard bad.isEmpty else { return .init(icon: "list.star", title: L("routineBadStep", bad[0]), detail: L("routineStepHint"), ok: false) }
                let renewed = shared.names.contains { NusyRoutineIntent.fold($0) == NusyRoutineIntent.fold(name) }
                guard renewed || shared.all.count < NusyRoutineIntent.maxRoutines else { return .init(icon: "list.star", title: L("routineFull"), detail: nil, ok: false) }
                shared.put(.init(name: name, steps: steps))
                return .init(icon: "list.star", title: L(renewed ? "routineRenewed" : "routineSaved", name), detail: steps.map { "• " + $0 }.joined(separator: "\n") + "\n" + L("routineCall", name), ok: true)
            }
        case .list:
            return NotchCommand(title: L("routineList"), icon: "list.star", answers: true) {
                shared.all.isEmpty ? .init(icon: "list.star", title: L("routineNone"), detail: L("routineExample"), ok: true)
                    : .init(icon: "list.star", title: L("routineList"), detail: shared.all.prefix(8).map { "• " + $0.name + " (" + String($0.steps.count) + ")" }.joined(separator: "\n"), ok: true)
            }
        case .remove(let name):
            return NotchCommand(title: L("routineRemove", name), icon: "list.star", answers: true) {
                guard let r = shared.all.first(where: { $0.name == name }) else { return nil }
                shared.remove(r.id)
                DispatchQueue.main.async { NusyBubble.shared.offer([NusyAction(kind: .undo, title: L("actUndo")) { shared.put(r); NusyBubble.shared.done(L("routineRenewed", r.name), linger: 4) }], wait: 8) }
                return .init(icon: "list.star", title: L("routineRemoved", name), detail: nil, ok: true)
            }
        case .run(let name):
            return NotchCommand(title: L("routineRun", name), icon: "list.star", answers: true, completionIsDeferred: true) {
                guard let r = shared.all.first(where: { $0.name == name }) else { return .init(icon: "list.star", title: L("routineNone"), detail: nil, ok: false) }
                shared.begin(r)
                return .init(icon: "list.star", title: L("routineRunning", name), detail: nil, ok: true)
            }
        }
    }

    /// Asked for once, all together: not kept.
    static func command(doing steps: [String]) -> NotchCommand {
        let titles = steps.compactMap { step($0)?.title }
        return NotchCommand(title: titles.joined(separator: " + "), icon: "list.bullet", answers: true, completionIsDeferred: true) {
            shared.begin(.init(name: "", steps: steps))
            return .init(icon: "list.bullet", title: L("severalDoing", steps.count), detail: nil, ok: true)
        }
    }

    /// One after the other, in order; a step that takes its time (looking up a song) is waited for, up to 15 s.
    private func begin(_ r: NusyRoutine) {
        let id = UUID()
        running = id
        var failed: [String] = []
        // Asked as a question among them ("… e que horas são"): its answer is what's said at the end.
        var last = ""
        func next(_ i: Int) {
            guard id == running else { return }
            guard i < r.steps.count else {
                let ok = failed.isEmpty
                let text = (r.name.isEmpty ? (ok && !last.isEmpty ? last : L(ok ? "wakeOK" : "severalPartly")) : L(ok ? "routineDone" : "routinePartly", r.name)) + (ok ? "" : "\n" + failed.prefix(3).map { "• " + $0 }.joined(separator: "\n"))
                NusyBubble.shared.done(text, linger: NusyBubble.reading(text), expression: ok ? .happy : .confused)
                return
            }
            guard let c = Self.step(r.steps[i]) else { failed.append(r.steps[i]); return next(i + 1) }
            let toast = c.run()
            if toast?.ok == false { failed.append(r.steps[i]) }
            if c.answers, !c.completionIsDeferred, let toast, toast.ok { last += (last.isEmpty ? "" : "\n") + (toast.detail.map { toast.title + "\n" + $0 } ?? toast.title) }
            guard c.completionIsDeferred, let toast, toast.ok else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { next(i + 1) }
                return
            }
            // It ends its own reply, which has to be the one showing.
            NusyBubble.shared.show(toast.detail.map { toast.title + "\n" + $0 } ?? toast.title, expression: .thinking)
            let ticket = NusyBubble.shared.presentationToken
            func wait(_ left: Int) {
                guard id == running else { return }
                // Another request took its place while this one was still working: the person went on to something else.
                if NusyBubble.shared.isProcessing, ticket != NusyBubble.shared.presentationToken { return }
                if !NusyBubble.shared.isProcessing, r.name.isEmpty { last += (last.isEmpty ? "" : "\n") + NusyBubble.shared.displayedText }
                if !NusyBubble.shared.isProcessing || left == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { next(i + 1) } }
                else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { wait(left - 1) } }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { wait(50) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { next(0) }
    }
}

/// Settings: what each routine does, one step per line.
struct NusyRoutinesList: View {
    @ObservedObject private var routines = NusyRoutines.shared
    @StateObject private var editing = Box<UUID?>(nil)
    @StateObject private var name = Box("")
    @StateObject private var steps = Box("")
    @StateObject private var problem = Box("")
    private func t(_ pt: String, _ en: String, _ es: String) -> String { SettingsCopy.text(pt, en, es) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(routines.all) { r in
                if editing.value == r.id { editor } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.name).font(.system(size: 13, weight: .medium))
                            Text(r.steps.joined(separator: " · ")).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(2)
                        }
                        Spacer()
                        Button(t("Editar", "Edit", "Editar")) { open(r.id, r.name, r.steps) }.controlSize(.small)
                        Button { routines.remove(r.id) } label: { Image(systemName: "trash") }.controlSize(.small).accessibilityLabel(t("Apagar \(r.name)", "Delete \(r.name)", "Borrar \(r.name)"))
                    }
                }
            }
            if let id = editing.value, !routines.all.contains(where: { $0.id == id }) { editor }
            if editing.value == nil {
                Button(t("Nova rotina", "New routine", "Nueva rutina")) { open(UUID(), "", []) }.controlSize(.small).disabled(routines.all.count >= NusyRoutineIntent.maxRoutines)
            }
            Text(t("Diga “modo estudo” e ela faz os passos em ordem. Cada passo é um pedido direto, como “abre o Notion”, “toca lo-fi” ou “timer 25 min”.",
                   "Say “study mode” and it does the steps in order. Each step is a direct request, like “open Notion”, “play lo-fi” or “timer 25 min”.",
                   "Di “modo estudio” y hace los pasos en orden. Cada paso es una orden directa, como “abre Notion”, “toca lo-fi” o “timer 25 min”."))
                .font(.system(size: 11)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func open(_ id: UUID, _ n: String, _ s: [String]) { name.value = n; steps.value = s.joined(separator: "\n"); problem.value = ""; editing.value = id }
    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(t("Nome, como “estudo”", "Name, like “study”", "Nombre, como “estudio”"), text: $name.value).textFieldStyle(SettingsFieldStyle())
            TextEditor(text: $steps.value).font(.system(size: 12)).frame(height: 84).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.25)))
                .accessibilityLabel(t("Passos, um por linha", "Steps, one per line", "Pasos, uno por línea"))
            if !problem.value.isEmpty { Text(problem.value).font(.system(size: 11)).foregroundColor(.orange) }
            HStack {
                Button(t("Salvar", "Save", "Guardar")) { save() }
                Button(t("Cancelar", "Cancel", "Cancelar")) { editing.value = nil }
            }.controlSize(.small)
        }
    }
    private func save() {
        guard let id = editing.value else { return }
        let list = steps.value.split(whereSeparator: \.isNewline).map { String($0.trimmingCharacters(in: .whitespaces).prefix(160)) }.filter { !$0.isEmpty }
        guard let n = NusyRoutineIntent.name(name.value), !list.isEmpty, list.count <= NusyRoutineIntent.maxSteps else {
            problem.value = t("Dê um nome curto e de 1 a 10 passos.", "Give it a short name and 1 to 10 steps.", "Ponle un nombre corto y de 1 a 10 pasos."); return
        }
        if routines.all.contains(where: { $0.id != id && NusyRoutineIntent.fold($0.name) == NusyRoutineIntent.fold(n) }) {
            problem.value = t("Já existe uma com esse nome.", "There's already one with that name.", "Ya hay una con ese nombre."); return
        }
        CommandReader.refreshIfStale()
        if let bad = list.first(where: { NusyRoutines.step($0) == nil }) { problem.value = L("routineBadStep", bad); return }
        routines.put(.init(id: id, name: n, steps: list))
        editing.value = nil
    }
}
