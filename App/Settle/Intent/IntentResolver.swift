import Foundation
import SettleCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Resolves free text ("I'm stressed", "deadline tomorrow") to a SessionIntent.
/// Step 1: instant keyword/alias match (SessionIntent.keywordMatch, in SettleCore).
/// Step 2: Apple's on-device Foundation Models (macOS 26+), guided generation, 3 s timeout.
/// Fallback: calm, no reason. NO network, NO cloud API — everything runs on-device.
enum IntentResolver {

    static func resolve(_ text: String) async -> (SessionIntent, String?) {
        if let intent = SessionIntent.keywordMatch(text) {
            return (intent, nil)
        }
        if #available(macOS 26.0, *) {
            if let resolved = await modelResolve(text) {
                return resolved
            }
        }
        // DECISION: unknown input and unavailable/failed model both fall back to calm — the
        // safe default that matches "rest two fingers" starting a session with no choice.
        return (.calm, nil)
    }

    // MARK: - Step 2: on-device Foundation Models (Apple Intelligence), guarded

    @available(macOS 26.0, *)
    private static func modelResolve(_ text: String) async -> (SessionIntent, String?)? {
        #if canImport(FoundationModels)
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        let prompt = """
            The user is about to do a 5-minute breathing, sphere and sound reset on their Mac. \
            In one short sentence they say what they need right now: "\(text)". \
            Pick the single best session intent for them.
            """
        do {
            let pick = try await withTimeout(seconds: 3) {
                let session = LanguageModelSession()
                let response = try await session.respond(to: prompt, generating: IntentPick.self)
                return response.content
            }
            guard let pick,
                  let intent = SessionIntent(rawValue: pick.intent.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
            else { return nil }
            let reason = Self.shortReason(pick.reason)
            return (intent, reason.isEmpty ? nil : reason)
        } catch {
            return nil // unavailable, refused, or timed out -> caller falls back to calm
        }
        #else
        return nil
        #endif
    }

    /// Keep the model's reason to at most 12 words (the @Guide can only ask, not enforce).
    private static func shortReason(_ s: String) -> String {
        let words = s.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        return words.prefix(12).joined(separator: " ")
    }

    /// First result wins; the losing task is cancelled (Foundation Models honours cancellation).
    private static func withTimeout<T>(seconds: Double, _ body: @escaping @Sendable () async throws -> T) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { try? await body() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}

#if canImport(FoundationModels)
/// Guided-generation schema for step 2. The intent is generated as one of the raw values
/// (String + .anyOf) rather than a Generable enum, which is the most portable spelling.
@available(macOS 26.0, *)
@Generable(description: "The one session intent that best fits what the user needs right now")
private struct IntentPick {
    @Guide(description: "Exactly one of these", .anyOf(SessionIntent.allCases.map(\.rawValue)))
    var intent: String

    @Guide(description: "Why this intent fits, in at most 12 words, second person, no advice, no medical claims")
    var reason: String
}
#endif
