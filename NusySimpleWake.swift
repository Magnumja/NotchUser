import AVFoundation
import Speech
import os

/// "Ei, Nusy": the plain listener. One microphone and Apple's on-device speech, one
/// sentence at a time.
///
/// It acts on the words as they come: the name makes the bubble appear right away, and as soon as
/// the voice stops, what followed is done. The recognizer's final text can't be relied on here (it
/// often ends with "no speech" after writing everything), so a run's last words stand in for it.
/// A sentence's end, by loudness, only closes that run and starts a fresh one.
///
/// The name, the commands and what Nusy says back are shared with the rest of Nusy
/// (`NusyWake.afterName`, `NusyWake.perform`), so only the hearing changed.
final class NusySimpleWake {
    static let shared = NusySimpleWake()

    private let mic = NusyMic()
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?   // guarded by lock (the tap appends)
    private var tasks: [Int: SFSpeechRecognitionTask] = [:]       // the live run and the ones finishing
    private var timer: Timer?
    private let log = Logger(subsystem: "io.github.notchuser", category: "voice")

    var onCommand: (String) -> Void = { NusyWake.shared.perform($0) }
    private(set) var running = false
    private var run = 0                 // the run that hears the microphone now
    private var runStarted = Date()
    private var awaitingUntil: Date?    // the name was said: the next sentence is what to do
    private var partial = ""            // what followed the name so far (from words as they come)
    private var lastPartial: Date?
    private var actedRuns: Set<Int> = []
    private var heard: [Int: [String]] = [:]   // what each run wrote last
    private var namedRuns: Set<Int> = []       // runs where the name was heard, whatever it became
    private var recalledRuns: Set<Int> = []    // of those, the ones where it was called over an answer
    private var partialRun = 0                 // the run that wrote `partial`
    private var lastTalk = Date.distantPast   // the bubble was last there: a conversation is going on
    // After an answer to something said by voice, the next thing may come without the name.
    private var voiceAsked = false
    private var followPending = false
    private var followUntil: Date?
    private var followRun = 0, followSaid = 0
    private var followText = ""
    private var followLast = Date.distantPast
    private var nameAt: Date?           // when the name was heard (for timing)

    // The voice, by loudness (written from the audio thread, read on main).
    private var level: Float = 0        // this moment's peak
    private var floor: Float = 0.01     // the room, slowly learned
    private var talking = false
    private var talkStarted = Date.distantPast
    private var lastVoice = Date.distantPast

    private var locale: Locale { NusyWake.shared.recognitionLocale }

    // MARK: On and off

    func start() {
        wanted = true
        guard !running else { return }
        // Asked again while macOS is still asking: the attempt in flight carries it.
        permissions.start()
    }

    /// Each answer from macOS belongs to the "ligar" that asked for it: one turned off (or off and on
    /// again) meanwhile asks nothing more, says no "no", and never starts the microphone.
    private lazy var permissions: NusyWakePermissions = {
        let p = NusyWakePermissions(asker: .init(
            speech: { done in SFSpeechRecognizer.requestAuthorization { s in DispatchQueue.main.async { done(s == .authorized) } } },
            microphone: { done in AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { done(ok) } } }))
        p.onRefused = { why in NusyBubble.shared.show(L(why == .speech ? "voiceNoSpeech" : "voiceNoMic"), linger: 4) }
        p.onGranted = { [weak self] in self?.begin() }
        return p
    }()

    private var wanted = false          // stop() may come while macOS is still asking for permission
    private var restart: DispatchWorkItem?
    private var failures = 0
    private var startedAt = Date.distantPast

    /// Headphones, a new microphone or waking up stop the capture without a word: it starts over.
    private func recover() {
        guard wanted, restart == nil else { return }
        let again = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.restart = nil
            guard self.wanted else { return }
            self.halt()
            self.begin()
        }
        restart = again
        let delay = min(30, 0.6 * pow(2, Double(min(failures, 6))))
        failures += 1
        log.notice("simple wake: microphone changed, starting over in \(delay, privacy: .public) s")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: again)
    }

    private func begin() {
        guard wanted, !running else { return }
        guard let probe = SFSpeechRecognizer(locale: locale), probe.supportsOnDeviceRecognition else {
            // Listening all the time only if nothing leaves the Mac.
            NusyBubble.shared.show(L("wakeNoDevice"), linger: 5)
            return
        }
        mic.onChange = { [weak self] in self?.recover() }
        guard mic.start({ [weak self] buffer in
            guard let self else { return }
            self.lock.lock(); let req = self.request; self.lock.unlock()
            req?.append(buffer)
        }) else {
            log.notice("simple wake: microphone didn't start")
            recover()
            return
        }
        running = true
        startedAt = Date()
        NusyHearing.shared.state = .listening
        NusyHearing.shared.problem = nil
        NusyHearing.shared.mode = "Escuta simples · Apple local"
        log.notice("simple wake: listening (\(self.locale.identifier, privacy: .public))")
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.02
        RunLoop.main.add(t, forMode: .common)
        timer = t
        newRun()
    }

    /// "Reiniciar escuta": the microphone and the recognizer from the start, now.
    func restartListening() {
        guard wanted else { return }
        restart?.cancel(); restart = nil
        failures = 0
        halt()
        begin()
    }

    func stop() {
        wanted = false
        // Off, or suspended (sleep, lock, the command bar's microphone): late answers are dropped.
        permissions.invalidate()
        restart?.cancel(); restart = nil
        failures = 0
        halt()
    }

    /// The reply was closed by hand: what comes next isn't a command any more.
    func forgetCall() {
        stopFollowing()
        guard awaitingUntil != nil else { return }
        awaitingUntil = nil; partial = ""; lastPartial = nil; nameAt = nil
        namedRuns.removeAll(); recalledRuns.removeAll()
        actedRuns.insert(run)
    }

    private func halt() {
        guard running else { return }
        running = false
        timer?.invalidate(); timer = nil
        lock.lock(); request?.endAudio(); request = nil; lock.unlock()
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        heard.removeAll(); namedRuns.removeAll(); recalledRuns.removeAll(); actedRuns.removeAll()
        partial = ""; lastPartial = nil; nameAt = nil; talking = false
        voiceAsked = false; followPending = false; followUntil = nil; followText = ""
        mic.stop()
        awaitingUntil = nil
        NusyHearing.shared.state = .off
        NusyHearing.shared.receivesAudio = false
    }

    // MARK: Runs

    /// A fresh recognizer and request for what comes next.
    private func newRun() {
        runStarted = Date()   // without a recognizer too, so it's tried again later and not ten times a second
        guard running, let r = SFSpeechRecognizer(locale: locale), r.isAvailable else { return }
        run += 1
        let id = run
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = true
        req.contextualStrings = NusyWake.recognitionHints
        req.taskHint = .search
        lock.lock(); request = req; lock.unlock()
        runStarted = Date()
        tasks[id] = r.recognitionTask(with: req) { [weak self] result, error in
            DispatchQueue.main.async { self?.received(result, error, run: id) }
        }
    }

    /// The sentence is over: its run stops taking audio and finishes; a new one listens on.
    private func endSentence() {
        let id = run
        lock.lock(); let req = request; request = nil; lock.unlock()
        req?.endAudio()
        newRun()
        // A run that never answers is let go.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, let t = self.tasks[id] else { return }
            t.cancel()
            // Too late for its words to be a command.
            self.tasks[id] = nil; self.heard[id] = nil
            self.namedRuns.remove(id); self.recalledRuns.remove(id); self.actedRuns.remove(id)
        }
    }

    private func received(_ result: SFSpeechRecognitionResult?, _ error: Error?, run id: Int) {
        guard running, tasks[id] != nil else { return }
        if let result {
            hear(result.transcriptions.prefix(5).map(\.formattedString), final: result.isFinal, run: id)
        }
        if let error {
            let e = error as NSError
            // Its kind only: never the words.
            if id == run { log.notice("simple wake: run ended by the recognizer (\(e.domain, privacy: .public) \(e.code, privacy: .public))") }
            conclude(id)
        }
        // The run taking the audio ended by itself (an error, or the recognizer deciding the sentence was over):
        // a new one listens at once. Before, nothing heard until the next sentence ended, and so a command said
        // right after "Ei, Nusy" could fall into that gap and be lost.
        if id == run, tasks[id] == nil { listenOn() }
    }
    private var lastListenOn = Date.distantPast
    private var quickEnds = 0
    private func listenOn() {
        guard running else { return }
        // A recognizer that fails at once mustn't be started again ten times a second; one that keeps failing
        // right away waits longer each time (up to 8 s), and a run that lasted is back to the short wait.
        quickEnds = Date().timeIntervalSince(runStarted) < 1.5 ? min(quickEnds + 1, 6) : 0
        let gap = quickEnds < 3 ? 0.4 : min(8, 0.4 * pow(2, Double(quickEnds - 2)))
        let wait = max(0, gap - Date().timeIntervalSince(lastListenOn))
        lastListenOn = Date().addingTimeInterval(wait)
        let id = run
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.running, self.run == id, self.tasks[id] == nil else { return }
            self.lock.lock(); let req = self.request; self.request = nil; self.lock.unlock()
            req?.endAudio()
            self.newRun()
        }
    }

    /// What a run has written so far, best reading first.
    func hear(_ readings: [String], final: Bool, run id: Int) {
        guard !actedRuns.contains(id), let best = readings.first, !best.isEmpty else {
            if final { conclude(id) }
            return
        }
        NusyHearing.shared.receive(best)
        heard[id] = readings
        if final { conclude(id); return }
        // Words also come for the run that just ended: the last ones are often the name or the command.
        guard id >= run - 1 else { return }
        let named = call(best, run: id) ?? (awaitingUntil == nil || namedRuns.contains(id)
            ? readings.dropFirst().lazy.compactMap { self.call($0, run: id) }.first : nil)
        if let rest = named {
            namedRuns.insert(id)
            called()
            // Called again before finishing: the new request replaces what was being written.
            if rest.isEmpty, !partial.isEmpty { NusyBubble.shared.show(L("voiceListening"), expression: .listening) }
            partial = rest
        } else if namedRuns.contains(id) {
            // The name was there and got rewritten into something else.
            partial = withoutName(best)
        } else if awaitingUntil != nil {
            partial = withoutGreeting(best)
        } else if let until = followUntil, id >= followRun, Date() < until || (talking && talkStarted < until) {
            followText = best; followLast = Date(); followSaid = id
        }
        guard awaitingUntil != nil else { return }
        partialRun = id
        lastPartial = Date()
        let said = trim(partial)
        if !said.isEmpty { NusyBubble.shared.show(said, expression: .listening) }
    }

    /// A run is over. The recognizer often ends with "no speech" instead of its final text: the
    /// last words it wrote are the sentence then.
    func conclude(_ id: Int) {
        tasks[id] = nil
        let readings = heard.removeValue(forKey: id)
        let wasNamed = namedRuns.remove(id) != nil, again = recalledRuns.remove(id) != nil
        if actedRuns.remove(id) != nil { return }
        guard let readings, let best = readings.first else { return }
        // Sizes only, never the words.
        log.notice("simple wake: sentence over, \(best.count, privacy: .public) letters, named \(wasNamed, privacy: .public)")
        if wasNamed {
            let said = trim(readings.lazy.compactMap { (again ? NusyWake.recall($0, alone: true) : nil) ?? self.call($0) }.first ?? withoutName(best))
            if said.isEmpty { called() } else { act(said) }
        } else {
            sentence(best, alternatives: Array(readings.dropFirst()), run: id)
        }
    }

    /// What was asked after the name. While it's answering, or just did, the name counts wherever it comes:
    /// the words before it are the end of the last request, or someone talking over the answer.
    private func call(_ text: String, run id: Int? = nil) -> String? {
        let goingOn = id.map(recalledRuns.contains) ?? false
        if goingOn || (awaitingUntil == nil && inConversation), let again = NusyWake.recall(text, alone: true) {
            if let id { recalledRuns.insert(id) }
            return again
        }
        // Still being asked something: only a whole "Ei, Nusy" starts over ("pesquisa Nusy" is a request).
        guard let first = NusyWake.afterName(text) else { return nil }
        if let again = NusyWake.recall(first, alone: false) { return again }
        return first
    }
    /// Nusy has just answered. Asked by voice, it listens on for a moment.
    func answered() {
        guard running, voiceAsked, Settings.shared.nusyFollowUp, awaitingUntil == nil else { return }
        voiceAsked = false
        followPending = true
        followText = ""
    }
    /// Typed instead, or put away: what's said around isn't for Nusy.
    func stopFollowing() {
        voiceAsked = false; followPending = false; followText = ""
        if followUntil != nil { followUntil = nil; NusyBubble.shared.hearing(false) }
    }
    private func follow(_ now: Date, quiet: Bool, voice: Bool) -> Bool {
        if followPending, !talking {
            // From a clean run: the end of the last request isn't a new one.
            followPending = false
            endSentence()
            followRun = run
            followUntil = now.addingTimeInterval(NusyFollowUp.window)
            NusyBubble.shared.hearing(true, for: NusyFollowUp.window)
            return false
        }
        guard let until = followUntil else { return false }
        if !followText.isEmpty, (quiet && now.timeIntervalSince(followLast) > 0.45) || now.timeIntervalSince(followLast) > 1.4 {
            let said = trim(followText)
            followText = ""
            if NusyFollowUp.continues(said) {
                partialRun = followSaid
                actPartial(said)
                return true
            }
        }
        if now > until, !talking || now.timeIntervalSince(until) > 8 { stopFollowing() }
        return false
    }
    private var inConversation: Bool { Date().timeIntervalSince(lastTalk) < 10 }

    private func trim(_ t: String) -> String { t.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?")) }

    private func withoutGreeting(_ text: String) -> String {
        let words = CommandReader.fold(text).split(separator: " ")
        guard let first = words.first, NusyWake.greetings.contains(trim(String(first))) else { return CommandReader.fold(text) }
        return words.dropFirst().joined(separator: " ")
    }

    /// After a rewritten name: without the "Ei", and without the next word too when only then it's a command.
    private func withoutName(_ text: String) -> String {
        let rest = withoutGreeting(text), shorter = rest.split(separator: " ").dropFirst().joined(separator: " ")
        return CommandReader.understand(trim(rest)) == nil && CommandReader.understand(trim(shorter)) != nil ? shorter : rest
    }

    // MARK: Learning the person's own call

    private var learning = NusyCallLearning(guesses: (UserDefaults.standard.data(forKey: "nusyCallGuesses")).flatMap { try? JSONDecoder().decode([String: NusyCallLearning.Guess].self, from: $0) } ?? [:])
    /// A short "Ei, …" that wasn't the name: maybe it was, written another way.
    private func maybeMissed(_ text: String) {
        guard Settings.shared.nusyAutoLearn else { return }
        let known = Set(NusyWake.recognitionHints.map { CommandReader.fold($0).replacingOccurrences(of: "ei, ", with: "") } + NusyTrainer.learned.compactMap(NusyTrainer.form))
        learning.missed(NusyCallLearning.guess(text, known: known, everyday: NusyTrainer.everyday), at: Date())
    }
    /// The name came right after: once seen twice like that, how it was written is taught. Never logged.
    private func heardAfterMiss() {
        guard Settings.shared.nusyAutoLearn else { return }
        if let form = learning.called(at: Date()) {
            NusyTrainer.learned = Array(([form] + NusyTrainer.learned.filter { $0 != form }).prefix(24))
            log.notice("simple wake: learned one more way of being called")
        }
        UserDefaults.standard.set(try? JSONEncoder().encode(learning.guesses), forKey: "nusyCallGuesses")
    }

    /// A whole sentence: the name with something to do, just the name, or what to do after it.
    private func sentence(_ text: String, alternatives: [String], run id: Int) {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        if let due = awaitingUntil, Date() < due {
            // Said after the name, on its own: unless it's the name again, it's the command.
            if let rest = call(text) {
                if rest.isEmpty { called(); return }
                act(rest); return
            }
            if !trimmed.isEmpty { act(trimmed) }
            return
        }
        if followUntil != nil, id >= followRun, call(text) == nil, NusyFollowUp.continues(trimmed) { act(trimmed); return }
        let rest = call(text) ?? alternatives.lazy.compactMap { self.call($0) }.first
        guard let rest else { maybeMissed(text); return }
        let said = rest.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
        if said.isEmpty { called() } else { act(said) }
    }

    /// The name was heard: the bubble listens for what comes next, for a few seconds.
    private func called() {
        let first = awaitingUntil == nil
        awaitingUntil = Date().addingTimeInterval(7)
        guard first else { return }
        heardAfterMiss()
        stopFollowing()
        // Whatever it was thinking or saying stops here.
        NusyAI.shared.cancel()
        nameAt = Date()
        CommandReader.refreshIfStale()
        log.notice("simple wake: heard its name")
        NusySounds.play(.call)
        Haptics.play(.tap)
        NusyBubble.shared.show(L("voiceListening"), expression: .listening)
        NusyHearing.shared.detections += 1
    }

    private func act(_ said: String) {
        let ms = { (d: Date?) in d.map { Int(Date().timeIntervalSince($0) * 1000) } ?? -1 }
        log.notice("simple wake: acting \(ms(self.lastVoice), privacy: .public) ms after the voice stopped, \(ms(self.nameAt), privacy: .public) ms after the name")
        nameAt = nil
        if awaitingUntil == nil {
            heardAfterMiss()
            // Name and command in one go: the same hello, then the command.
            log.notice("simple wake: heard its name")
            NusySounds.play(.call)
            NusyHearing.shared.detections += 1
        }
        awaitingUntil = nil
        partial = ""
        lastPartial = nil
        if followUntil != nil { followUntil = nil; followText = ""; NusyBubble.shared.hearing(false) }
        voiceAsked = true
        log.notice("simple wake: command said")
        onCommand(said)
    }

    /// Ten times a second: follows the voice to tell when a sentence ends.
    private func tick() {
        guard running else { return }
        let now = Date(), sound = mic.level()
        if NusyBubble.shared.isPresented { lastTalk = now }
        // The hardware takes a moment to start; after that, silence still sends samples.
        if now.timeIntervalSince(sound.at) > 4 { recover(); return }
        level = sound.peak
        // What Settings shows: sound is arriving, and how loud, while the test runs.
        let hearing = NusyHearing.shared, arriving = now.timeIntervalSince(sound.at) < 1
        if hearing.receivesAudio != arriving { hearing.receivesAudio = arriving }
        if hearing.state != .listening { hearing.state = .listening; hearing.problem = nil }
        if hearing.isTesting { hearing.level = min(1, max(0, (20 * log10(max(level, 0.00001)) + 60) / 50)) }
        if failures > 0, now.timeIntervalSince(startedAt) > 20 { failures = 0 }
        // The room's level, learned slowly while nobody talks; a voice is clearly above it.
        if !talking { floor = floor * 0.98 + min(level, 0.2) * 0.02 }
        let voice = level > max(0.02, floor * 2.5)
        if awaitingUntil != nil { NusyBrain.shared.voice(voice ? Double(min(1, sqrt(level) * 1.6)) : 0) }
        if voice {
            if !talking { talking = true; talkStarted = now }
            lastVoice = now
        } else if talking, now.timeIntervalSince(lastVoice) > 1.2 {
            // Silence after speaking: the sentence is complete (very short sounds are ignored). It isn't
            // what decides when to act, so it waits: cut sooner, the last words never came back.
            talking = false
            if lastVoice.timeIntervalSince(talkStarted) > 0.25 { endSentence(); return }
        }
        // A long stretch of talk (a video, a conversation) is cut into pieces anyway.
        if talking, now.timeIntervalSince(talkStarted) > 12 { talkStarted = now; endSentence(); return }
        // After the name: as soon as the voice stops and the words have caught up (while it goes on, they
        // only lag behind: wait a little more than in the silence), do what was
        // said (like a speaker would), without waiting for the recognizer's whole sentence.
        let quiet = !voice && now.timeIntervalSince(lastVoice) > 0.4
        if awaitingUntil != nil, let last = lastPartial,
           (quiet && now.timeIntervalSince(last) > 0.3) || now.timeIntervalSince(last) > (voice ? 1.4 : 0.9) {
            let said = partial.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
            lastPartial = nil
            if !said.isEmpty { actPartial(said); return }
        }
        if awaitingUntil == nil, follow(now, quiet: quiet, voice: voice) { return }
        if let due = awaitingUntil, now > due {
            // Never quiet (a video nearby), but something was said: better done than dropped.
            let said = trim(partial)
            if !said.isEmpty, CommandReader.understand(said) != nil { actPartial(said); return }
            partial = ""; lastPartial = nil; nameAt = nil
            awaitingUntil = nil
            NusyBubble.shared.dismiss()
        }
        // An idle run is renewed now and then (never kept for too long).
        if !talking, now.timeIntervalSince(runStarted) > 50 {
            endSentence()
        }
    }

    /// Done from the words as they came: that run has nothing more to say, and a clean one listens on.
    private func actPartial(_ said: String) {
        actedRuns.insert(partialRun)
        if partialRun != run { actedRuns.insert(run) }
        actedRuns = actedRuns.filter { $0 >= run - 3 }
        act(said)
        talking = false
        endSentence()
    }
}
