import Foundation
import AVFAudio
import CoreAudio
import SettleCore

/// SoundEngine: live breath-locked pad + heartbeat pulse (AVAudioEngine + AVAudioSourceNode, pure
/// synthesis — no samples, no third-party deps). Reads state.breath, state.pulse.smoothedBPM,
/// state.tuner (active/previous preset + blend), state.phase.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
///
/// Public API is fixed by Claude Code (init / start / tick / stop); additions are marked below.
@MainActor
public final class SoundEngine: SessionModule {
    public init() {}

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var synth: SoundSynth?
    private let params = ParamBlock()

    private weak var state: SessionState?
    private var clock: (any SessionClock)?
    private var lastPhase: SessionPhase = .idle
    private var phaseSince: TimeInterval = 0

    // MARK: - public API additions

    /// True while the live audio engine is running. False if audio init failed — the session keeps running silently.
    public var isRunning: Bool { engine?.isRunning ?? false }

    /// Renders a simulated ~30 s breathing session offline to a 16-bit PCM WAV (no audio hardware).
    /// Used by the tests to produce `tools/out/sound_preview.wav`; see `SessionPreview`.
    public func renderOfflinePreview(to url: URL, seconds: Double = 30, sampleRate: Double = 44100) throws -> SoundRenderStats {
        try SessionPreview.render(to: url, seconds: seconds, sampleRate: sampleRate)
    }

    /// Renders 20 s of Energise (power round) + 20 s of Relax to a WAV (no audio hardware).
    /// Used by the tests to produce `tools/out/sound_preview_programs.wav`.
    public func renderProgramsPreview(to url: URL, secondsPerProgram: Double = 20, sampleRate: Double = 44100) throws -> SoundRenderStats {
        try SessionPreview.renderPrograms(to: url, secondsPerProgram: secondsPerProgram, sampleRate: sampleRate)
    }

    /// Renders a 30 s compressed preview (12× speed, 15 s each) of a full 3-minute Relax and
    /// Energise session, with progress-driven evolution — `tools/out/sound_preview_v3.wav`.
    public func renderV3Preview(to url: URL, sampleRate: Double = 44100) throws -> SoundRenderStats {
        try SessionPreview.renderV3(to: url, sampleRate: sampleRate)
    }

    // MARK: - SessionModule

    public func start(state: SessionState, clock: SessionClock) {
        self.state = state
        self.clock = clock
        lastPhase = state.phase
        phaseSince = clock.now
        startEngineIfNeeded()
    }

    /// Called on the main actor ~60×/s. Copies the needed state values into the lock-free
    /// `ParamBlock` that the render callback reads. Cheap: no audio work, no allocation of note.
    public func tick(state: SessionState) {
        let now = clock?.now ?? state.now
        if state.phase != lastPhase {
            lastPhase = state.phase
            phaseSince = now
        }
        let inPhase = max(0, now - phaseSince)

        // Phase levels (brief §3). Targets are ramped here; the synth smooths them per sample,
        // so every level change is click-free.
        var level: Double
        var depth: Double
        switch state.phase {
        case .idle, .summary:
            level = 0
            depth = 0
        case .calibrating:
            let r = min(1, inPhase / 5.0)        // very gentle ~5 s fade-in at low level
            level = 0.30 * r
            depth = 0.5 * r
        case .breathing:
            level = 0.85
            depth = 1.0
        case .closing:
            let r = min(1, inPhase / 30.0)       // dims and fades out over the 30 s close
            level = 0.85 * (1 - r)
            depth = 1.0 - 0.65 * r
        }

        let active = Presets.preset(state.tuner.activePreset)
        var p = SoundParams()
        p.level = level
        p.breathPhase = min(max(state.breath.phase, 0), 1)
        p.isInhaling = state.breath.isInhaling
        p.breathCycle = state.breath.cycle
        p.breathDepth = depth
        p.bpm = state.pulse.smoothedBPM
        p.breathBPM = state.breath.breathsPerMinute
        // Experience arc (docs/experience.md): program layers, breath-step events, coherence.
        p.intent = state.intent
        p.chapter = state.experience.chapter
        p.step = state.experience.step
        p.stepProgress = state.experience.stepProgress
        p.stepCounter = state.experience.stepCounter
        p.intensity = state.experience.intensity
        p.visualEnergy = state.experience.visualEnergy
        p.coherence = state.experience.coherence
        // DECISION: `state.experience.progress` now exists in SettleCore — use it directly.
        p.progress = min(1, max(0, state.experience.progress))
        p.soundBrightnessOffset = min(0.2, max(-0.2, state.adapt.soundBrightnessOffset))
        p.bodyDrowsy = (state.body.label == .drowsy)
        p.worldIndex = state.world.index
        p.breathInputLevel = state.breathInput.level
        p.breathInputActive = state.breathInput.active
        if let prevId = state.tuner.previousPreset {
            // C1: ~8 s crossfade from the previous preset, driven by tuner.blend.
            let prev = Presets.preset(prevId)
            p.baseHzA = prev.baseHz; p.brightnessA = prev.brightness; p.airA = prev.air; p.bellsA = prev.bells
            p.baseHzB = active.baseHz; p.brightnessB = active.brightness; p.airB = active.air; p.bellsB = active.bells
            p.blend = min(max(state.tuner.blend, 0), 1)
        } else {
            p.baseHzA = active.baseHz; p.brightnessA = active.brightness; p.airA = active.air; p.bellsA = active.bells
            p.baseHzB = active.baseHz; p.brightnessB = active.brightness; p.airB = active.air; p.bellsB = active.bells
            p.blend = 1
        }
        params.store(p)
    }

    public func stop() {
        engine?.stop()
        if let sourceNode, let engine { engine.detach(sourceNode) }
        engine = nil
        sourceNode = nil
        synth = nil
    }

    // MARK: - live engine

    private func startEngineIfNeeded() {
        guard engine == nil else { return }
        let engine = AVAudioEngine()
        let hwRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let rate = hwRate > 8000 ? hwRate : 44100
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 2, interleaved: false) else { return }
        let synth = SoundSynth(sampleRate: rate)
        let params = self.params

        let source = AVAudioSourceNode(format: format) { isSilence, _, frameCount, audioBufferList in
            // Render callback: reads params lock-free, renders straight into the buffer list.
            // Never allocates, never locks.
            let n = Int(frameCount)
            let list = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard list.count >= 2, n > 0,
                  let lPtr = list[0].mData?.assumingMemoryBound(to: Float.self),
                  let rPtr = list[1].mData?.assumingMemoryBound(to: Float.self) else {
                isSilence.pointee = true
                return noErr
            }
            let p = params.load()
            if p.level < 1e-4 {
                memset(lPtr, 0, n * MemoryLayout<Float>.size)
                memset(rPtr, 0, n * MemoryLayout<Float>.size)
                isSilence.pointee = true
                return noErr
            }
            isSilence.pointee = false
            synth.render(p,
                         left: UnsafeMutableBufferPointer(start: lPtr, count: n),
                         right: UnsafeMutableBufferPointer(start: rPtr, count: n))
            return noErr
        }

        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9
        do {
            engine.prepare()
            try engine.start()
            self.engine = engine
            self.sourceNode = source
            self.synth = synth
        } catch {
            // DECISION: if there is no usable audio device (CI, some VMs) the session must keep
            // running silently — sound is a layer, never a crash source.
            print("SoundEngine: audio start failed: \(error)")
        }
    }
}
