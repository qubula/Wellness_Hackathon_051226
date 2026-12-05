import XCTest
@testable import SettleSound
import SettleCore

@MainActor
final class OfflinePreviewTests: XCTestCase {
    /// Renders the simulated 30 s session to tools/out/sound_preview.wav and checks the
    /// audio is clean: no NaN, peak < 0.9, no discontinuities, actually audible.
    func testRenderSessionPreviewWav() throws {
        let engine = SoundEngine()
        // #filePath = <repo>/Packages/SettleKit/Tests/SettleSoundTests/OfflinePreviewTests.swift
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SettleSoundTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // SettleKit
            .deletingLastPathComponent()   // Packages
            .deletingLastPathComponent()   // <repo>
        let out = repoRoot.appendingPathComponent("tools/out/sound_preview.wav")
        let stats = try engine.renderOfflinePreview(to: out, seconds: 30, sampleRate: 44100)
        print("sound_preview stats: \(stats)")

        XCTAssertEqual(stats.frames, 30 * 44100)
        XCTAssertEqual(stats.sampleRate, 44100)
        XCTAssertEqual(stats.nanCount, 0, "no NaN")
        XCTAssertLessThan(stats.peak, 0.9, "peak below 0.9 (conservative master)")
        XCTAssertGreaterThan(stats.peak, 0.1, "not silent")
        XCTAssertGreaterThan(stats.rms, 0.01, "audible pad")
        XCTAssertLessThan(stats.maxDelta, 0.2, "no discontinuities/clicks")

        let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
        let size = attrs[.size] as? Int ?? 0
        XCTAssertEqual(size, 44 + 30 * 44100 * 4, "valid 16-bit stereo WAV")
    }

    /// 20 s Energise (power round) + 20 s Relax → tools/out/sound_preview_programs.wav.
    @MainActor
    func testRenderProgramsPreviewWav() throws {
        let engine = SoundEngine()
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SettleSoundTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // SettleKit
            .deletingLastPathComponent()   // Packages
            .deletingLastPathComponent()   // <repo>
        let out = repoRoot.appendingPathComponent("tools/out/sound_preview_programs.wav")
        let stats = try engine.renderProgramsPreview(to: out, secondsPerProgram: 20, sampleRate: 44100)
        print("programs preview stats: \(stats)")

        XCTAssertEqual(stats.frames, 40 * 44100)
        XCTAssertEqual(stats.nanCount, 0, "no NaN")
        XCTAssertLessThan(stats.peak, 0.9, "no clipping")
        XCTAssertGreaterThan(stats.peak, 0.1, "audible")
        XCTAssertLessThan(stats.maxDelta, 0.2, "no discontinuities")

        let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
        let size = attrs[.size] as? Int ?? 0
        XCTAssertEqual(size, 44 + 40 * 44100 * 4)
    }

    /// 30 s compressed (12×) preview of a Relax + an Energise session → sound_preview_v3.wav.
    @MainActor
    func testRenderV3PreviewWav() throws {
        let engine = SoundEngine()
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SettleSoundTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // SettleKit
            .deletingLastPathComponent()   // Packages
            .deletingLastPathComponent()   // <repo>
        let out = repoRoot.appendingPathComponent("tools/out/sound_preview_v3.wav")
        let stats = try engine.renderV3Preview(to: out, sampleRate: 44100)
        print("v3 preview stats: \(stats)")

        XCTAssertEqual(stats.frames, 30 * 44100)
        XCTAssertEqual(stats.nanCount, 0, "no NaN")
        XCTAssertLessThan(stats.peak, 0.9, "no clipping")
        XCTAssertGreaterThan(stats.peak, 0.1, "audible")
        XCTAssertLessThan(stats.maxDelta, 0.2, "no discontinuities")

        let attrs = try FileManager.default.attributesOfItem(atPath: out.path)
        let size = attrs[.size] as? Int ?? 0
        XCTAssertEqual(size, 44 + 30 * 44100 * 4)
    }
}
