import Combine
import Foundation

@MainActor
final class PHSessionStore: ObservableObject {
    static let shared = PHSessionStore()

    @Published private(set) var profile: PHUserProfile?
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncError: String?

    private let cookieKey = "pornhub_tv_session_cookie_v1"
    private let profileKey = "pornhub_tv_user_profile_v1"

    var isSignedIn: Bool {
        profile != nil && !(cookieHeader?.isEmpty ?? true)
    }

    var cookieHeader: String? {
        UserDefaults.standard.string(forKey: cookieKey)
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let decoded = try? JSONDecoder().decode(PHUserProfile.self, from: data),
           let cookie = UserDefaults.standard.string(forKey: cookieKey),
           !cookie.isEmpty {
            self.profile = decoded
        }
    }

    func setAuthenticatedSession(cookieHeader: String, profile: PHUserProfile) {
        UserDefaults.standard.set(cookieHeader, forKey: cookieKey)
        if let encoded = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(encoded, forKey: profileKey)
        }
        self.profile = profile
        self.lastSyncError = nil
    }

    func signOut() {
        let existingCookie = cookieHeader
        UserDefaults.standard.removeObject(forKey: cookieKey)
        UserDefaults.standard.removeObject(forKey: profileKey)
        self.profile = nil
        self.lastSyncError = nil
        if let existingCookie, !existingCookie.isEmpty {
            Task {
                await PHClient.shared.signOutRemote(cookieHeader: existingCookie)
            }
        }
    }

    func refreshSessionAndSync() async {
        guard let existingCookie = cookieHeader, !existingCookie.isEmpty else { return }
        do {
            let validated = try await PHClient.shared.probeAuthenticatedUser(cookieHeader: existingCookie)
            setAuthenticatedSession(cookieHeader: existingCookie, profile: validated)
            _ = await syncRemoteFavorites()
        } catch PHClientError.unauthorizedSession {
            UserDefaults.standard.removeObject(forKey: cookieKey)
            UserDefaults.standard.removeObject(forKey: profileKey)
            self.profile = nil
            self.lastSyncError = "Tu sesión en Pornhub expiró. Inicia sesión nuevamente."
        } catch {
            // Keep cached profile on transient offline failures
        }
    }

    @discardableResult
    func syncRemoteFavorites() async -> Int {
        guard let profile, let cookie = cookieHeader, !cookie.isEmpty, !isSyncing else { return 0 }
        isSyncing = true
        lastSyncError = nil
        defer { isSyncing = false }
        do {
            let remote = try await PHClient.shared.fetchRemoteFavorites(username: profile.username, cookieHeader: cookie)
            PHFavoritesStore.shared.mergeRemote(remote)
            return remote.count
        } catch {
            lastSyncError = error.localizedDescription
            return 0
        }
    }
}
