import SwiftUI

struct PHAccountView: View {
    @ObservedObject private var session = PHSessionStore.shared
    @ObservedObject private var favorites = PHFavoritesStore.shared

    @State private var email = ""
    @State private var password = ""
    @State private var twoFactorCode = ""
    @State private var needs2FA = false
    @State private var isSubmitting = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack(spacing: 16) {
                    Text("Cuenta de Pornhub")
                        .font(.title2.weight(.bold))
                    Spacer()
                }
                .padding(.horizontal, 60)

                if let profile = session.profile {
                    signedInCard(profile)
                        .padding(.horizontal, 60)
                } else {
                    signInCard
                        .padding(.horizontal, 60)
                }
            }
            .padding(.top, 52)
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
    }

    private func signedInCard(_ profile: PHUserProfile) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 22) {
                PHRemoteImage(url: profile.avatarURL) {
                    ZStack {
                        Color.accentColor.opacity(0.25)
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 46))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(Circle())

                VStack(alignment: .leading, spacing: 6) {
                    Text(profile.displayName)
                        .font(.title2.weight(.bold))
                    Label("Sesión activa en Pornhub", systemImage: "checkmark.seal.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.green)
                    Text("\(favorites.items.count) videos guardados en Favoritos")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.callout)
                    .foregroundStyle(.green)
            }

            if let activeError = errorMessage ?? session.lastSyncError {
                Text(activeError)
                    .font(.callout)
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 18) {
                Button {
                    Task {
                        errorMessage = nil
                        let synced = await session.syncRemoteFavorites()
                        if let err = session.lastSyncError {
                            errorMessage = err
                        } else {
                            statusMessage = "Favoritos sincronizados (\(synced) de tu cuenta · \(favorites.items.count) en total)."
                        }
                    }
                } label: {
                    if session.isSyncing {
                        ProgressView()
                    } else {
                        Label("Sincronizar favoritos", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.isSyncing)

                Button {
                    Task {
                        errorMessage = nil
                        await session.refreshSessionAndSync()
                        if session.isSignedIn {
                            statusMessage = "Sesión verificada en Pornhub."
                        }
                    }
                } label: {
                    Label("Verificar sesión", systemImage: "checkmark.shield")
                }
                .buttonStyle(.bordered)
                .disabled(session.isSyncing)

                Button(role: .destructive) {
                    session.signOut()
                    statusMessage = nil
                    errorMessage = nil
                } label: {
                    Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.bordered)
            }
            .focusSection()
        }
        .padding(32)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var signInCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let activeError = errorMessage ?? session.lastSyncError {
                Text(activeError)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.orange)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.green)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 18) {
                Label("Iniciar sesión en Pornhub", systemImage: "person.badge.key.fill")
                    .font(.title3.weight(.bold))

                Text("Conecta tu cuenta de Pornhub para sincronizar tus videos favoritos entre la web y tu Apple TV. Tus Favoritos e Historial locales también funcionan sin iniciar sesión.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                TextField("Correo electrónico o usuario", text: $email)
                    .textContentType(.username)
                    .autocorrectionDisabled(true)
                    .accessibilityIdentifier("login_email_field")

                SecureField("Contraseña", text: $password)
                    .textContentType(.password)
                    .accessibilityIdentifier("login_password_field")

                if needs2FA {
                    TextField("Código de verificación 2FA", text: $twoFactorCode)
                        .autocorrectionDisabled(true)
                        .accessibilityIdentifier("login_2fa_field")
                }

                HStack(spacing: 16) {
                    Button {
                        Task { await signIn() }
                    } label: {
                        if isSubmitting {
                            ProgressView()
                        } else {
                            Label("Entrar", systemImage: "arrow.right.circle.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSubmitting || email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
                    .accessibilityIdentifier("login_submit_button")

                    if !email.isEmpty || !password.isEmpty || needs2FA {
                        Button("Limpiar") {
                            email = ""
                            password = ""
                            twoFactorCode = ""
                            needs2FA = false
                            errorMessage = nil
                            Task { await PHClient.shared.clearPendingAuth() }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .focusSection()
            }
            .padding(32)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private func signIn() async {
        isSubmitting = true
        errorMessage = nil
        statusMessage = nil
        do {
            let result = try await PHClient.shared.signIn(
                email: email,
                password: password,
                twoFactorCode: twoFactorCode
            )
            session.setAuthenticatedSession(cookieHeader: result.cookieHeader, profile: result.profile)
            await session.syncRemoteFavorites()
            password = ""
            twoFactorCode = ""
            needs2FA = false
            statusMessage = "Sesión iniciada como \(result.profile.displayName)."
        } catch PHClientError.twoFactorRequired(let msg) {
            needs2FA = true
            errorMessage = msg
        } catch {
            errorMessage = error.localizedDescription
        }
        isSubmitting = false
    }
}
