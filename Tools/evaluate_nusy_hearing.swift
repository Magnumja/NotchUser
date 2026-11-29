import Foundation
import AVFoundation
import CryptoKit

struct Manifest: Codable {
    struct Recording: Codable {
        struct Event: Codable { let start: Double; let end: Double }
        let id: String
        let path: String
        let split: String
        let session: String
        let group: String
        let events: [Event]
        let needsWordBoundaryAnnotation: Bool?
    }
    let model: String
    let datasetKind: String
    let recordings: [Recording]
}
func fail(_ text: String) -> Never { FileHandle.standardError.write(Data((text + "\n").utf8)); exit(1) }
func percentile(_ values: [Double], _ q: Double) -> Any {
    guard !values.isEmpty else { return NSNull() }
    let sorted = values.sorted(), p = Double(values.count - 1) * q
    let lo = Int(floor(p)), hi = Int(ceil(p))
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (p - Double(lo))
}
func main() throws {
    guard CommandLine.arguments.count == 2 else { fail("Uso: evaluate_nusy_hearing manifesto.json > resultado.json") }
    let manifestURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    let base = manifestURL.deletingLastPathComponent()
    func resolve(_ path: String) -> URL { path.hasPrefix("/") ? URL(fileURLWithPath: path) : base.appendingPathComponent(path).standardizedFileURL }
    let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
    guard ["synthetic", "human-recordings"].contains(manifest.datasetKind) else { fail("Declare datasetKind: synthetic ou human-recordings.") }
    let model = try JSONDecoder().decode(NusyAcousticModel.self, from: Data(contentsOf: resolve(manifest.model)))
    guard model.valid else { fail("Modelo inválido ou sem calibração/avaliação aprovada.") }
    var ids = Set<String>(), hashes = Set<String>(), sessions: [String: String] = [:], groups: [String: String] = [:]
    for row in manifest.recordings {
        if row.needsWordBoundaryAnnotation == true && row.events.isEmpty { fail("Anote os limites da chamada em \(row.path) antes de avaliar.") }
        guard ["train", "calibration", "evaluation"].contains(row.split), !row.id.isEmpty, !row.session.isEmpty, !row.group.isEmpty,
              ids.insert(row.id).inserted else { fail("ID repetido ou split/sessão/grupo inválido: \(row.id)") }
        for (key, value) in [(row.session, sessions[row.session]), (row.group, groups[row.group])] {
            if let value, value != row.split { fail("Vazamento entre splits: sessão/grupo \(key).") }
        }
        sessions[row.session] = row.split; groups[row.group] = row.split
        var hasher = SHA256()
        let handle = try FileHandle(forReadingFrom: resolve(row.path))
        while let data = try handle.read(upToCount: 65536), !data.isEmpty { hasher.update(data: data) }
        try handle.close()
        let hash = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard hashes.insert(hash).inserted else { fail("Áudio duplicado, inclusive com nome diferente: \(row.path)") }
    }
    let evaluation = manifest.recordings.filter { $0.split == "evaluation" }
    guard !evaluation.isEmpty else { fail("Sem gravações de avaliação. Não é possível calcular métricas reais.") }
    let wall = Date(); var initial = rusage(); getrusage(RUSAGE_SELF, &initial)
    var totalSeconds = 0.0, negativeSeconds = 0.0, totalEvents = 0, hits = 0, falsePositives = 0, negativeFalsePositives = 0
    var delays: [Double] = [], details: [[String: Any]] = []
    for row in evaluation {
        let file = try AVAudioFile(forReading: resolve(row.path))
        let duration = Double(file.length) / file.processingFormat.sampleRate
        let events = row.events.sorted { $0.start < $1.start }
        for (i, event) in events.enumerated() {
            guard event.start.isFinite, event.end.isFinite, event.start >= 0, event.end > event.start, event.end <= duration,
                  i == 0 || event.start >= events[i - 1].end else { fail("Intervalos inválidos ou sobrepostos em \(row.path)") }
        }
        guard let converter = NusyAudioPreprocessor(input: file.processingFormat),
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024) else { fail("Formato não suportado: \(row.path)") }
        let detector = NusyPersonalWakeWordEngine(model: model)
        var cursor: Int64 = 0, matched = Set<Int>(), detections: [[String: Any]] = []
        var excluded: [(Double, Double)] = []
        for event in events {
            let a = max(0, event.start - 0.15), b = min(duration, event.end + 0.5)
            if let last = excluded.last, a <= last.1 { excluded[excluded.count - 1].1 = max(b, last.1) }
            else { excluded.append((a, b)) }
        }
        while file.framePosition < file.length {
            try file.read(into: input)
            guard let canonical = converter.process(input), let ptr = canonical.floatChannelData?[0] else { continue }
            let samples = Array(UnsafeBufferPointer(start: ptr, count: Int(canonical.frameLength)))
            cursor += Int64(samples.count)
            if let detection = detector.process(samples, endingAt: cursor) {
                let at = Double(cursor) / 16000, first = Double(detection.start) / 16000, last = Double(detection.end) / 16000
                let target = events.indices.first { !matched.contains($0) && first >= events[$0].start - 0.15 && last >= events[$0].start && last <= events[$0].end + 0.5 && at <= events[$0].end + 1 }
                if let target { matched.insert(target); hits += 1; delays.append((at - events[target].end) * 1000) }
                else {
                    falsePositives += 1
                    if !excluded.contains(where: { first >= $0.0 && first <= $0.1 }) { negativeFalsePositives += 1 }
                }
                detections.append(["start": first, "end": last, "emittedAt": at, "score": detection.score, "matched": target != nil])
            }
        }
        totalSeconds += duration; totalEvents += events.count
        negativeSeconds += max(0, duration - excluded.reduce(0) { $0 + $1.1 - $1.0 })
        details.append(["id": row.id, "seconds": duration, "calls": events.count, "hits": matched.count, "detections": detections])
    }
    var final = rusage(); getrusage(RUSAGE_SELF, &final)
    func cpu(_ usage: rusage) -> Double { Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6 }
    let cpuSeconds = cpu(final) - cpu(initial), negativeHours = negativeSeconds / 3600
    let result: [String: Any] = [
        "datasetKind": manifest.datasetKind, "model": model.id.uuidString, "evaluationRecordings": evaluation.count, "audioSeconds": totalSeconds,
        "calls": totalEvents, "hits": hits, "misses": totalEvents - hits, "falsePositives": falsePositives,
        "recall": totalEvents > 0 ? Double(hits) / Double(totalEvents) as Any : NSNull(),
        "FRR": totalEvents > 0 ? Double(totalEvents - hits) / Double(totalEvents) as Any : NSNull(),
        "precision": hits + falsePositives > 0 ? Double(hits) / Double(hits + falsePositives) as Any : NSNull(),
        "negativeHours": negativeHours, "negativeFalseActivations": negativeFalsePositives,
        "falseActivationsPerNegativeHour": negativeHours > 0 ? Double(negativeFalsePositives) / negativeHours as Any : NSNull(),
        "zeroFA95PercentUpperBoundPerHour": negativeFalsePositives == 0 && negativeHours > 0 ? -log(0.05) / negativeHours as Any : NSNull(),
        "algorithmicLatencyMS": ["p50": percentile(delays, 0.5), "p95": percentile(delays, 0.95), "p99": percentile(delays, 0.99)],
        "offlineWallSeconds": Date().timeIntervalSince(wall), "offlineCPUSeconds": cpuSeconds,
        "realtimeEquivalentCPUPercent": totalSeconds > 0 ? cpuSeconds / totalSeconds * 100 : 0,
        "maxRSSBytes": final.ru_maxrss, "records": details,
        "limits": ["Latência de streaming estimada pelas anotações; não inclui hardware, agendamento do app, animação ou som.", "Recursos da ferramenta offline; não equivalem a CPU/RAM do app residente.", "Hashes e sessões/grupos distintos não provam diversidade acústica. Confira a origem e a separação dos dados e pesos.", "Poucos segundos sem falso positivo não validam a meta de 1 FA/8 h. Nenhuma métrica é fabricada quando faltam dados."]
    ]
    let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
    FileHandle.standardOutput.write(data); print("")
}
do { try main() } catch { fail(error.localizedDescription) }
