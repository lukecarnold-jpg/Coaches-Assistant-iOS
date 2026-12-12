import Foundation
import SwiftUI

/// Shared, Keychain-backed holder for each AI provider's API key.
/// Replaces a prior single-provider (Gemini-only) store; on first access this migrates
/// any key saved under that old store across to the Gemini slot here.
@Observable
final class AIAPIKeyStore {
    static let shared = AIAPIKeyStore()

    private static let service = "com.basketballrotation.aiAPIKey"
    private static let legacyGeminiService = "com.basketballrotation.geminiAPIKey"
    private static let legacyGeminiAccount = "geminiAPIKey"

    private var keys: [AIProvider: String]

    func apiKey(for provider: AIProvider) -> String {
        keys[provider] ?? ""
    }

    /// Persists the key, updating the in-memory copy only if the Keychain write
    /// succeeded. Returns false on failure so Settings can tell the coach.
    @discardableResult
    func setAPIKey(_ value: String, for provider: AIProvider) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard KeychainHelper.save(trimmed, account: provider.keychainAccount, service: Self.service) else {
            return false
        }
        keys[provider] = trimmed
        return true
    }

    /// Whether this provider is ready to use. The custom provider doesn't require a key
    /// (many self-hosted servers have none) but does require a base URL and model name.
    func isConfigured(_ provider: AIProvider) -> Bool {
        if provider == .custom {
            return CustomProviderSettings.shared.isConfigured
        }
        return !apiKey(for: provider).isEmpty
    }

    private init() {
        keys = [:]
        for provider in AIProvider.allCases {
            keys[provider] = KeychainHelper.read(account: provider.keychainAccount, service: Self.service)
        }

        let legacy = KeychainHelper.read(account: Self.legacyGeminiAccount, service: Self.legacyGeminiService)
        guard !legacy.isEmpty else { return }

        // Copy the legacy key only when the Gemini slot is empty. Keep the legacy item
        // if that write fails so the next launch can retry. Otherwise remove it, or a
        // key the coach has since cleared would be restored on every launch.
        if keys[.gemini]?.isEmpty ?? true {
            guard setAPIKey(legacy, for: .gemini) else { return }
        }
        KeychainHelper.save("", account: Self.legacyGeminiAccount, service: Self.legacyGeminiService)
    }
}
