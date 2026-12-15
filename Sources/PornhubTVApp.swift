import SwiftUI
import UIKit

enum PHTab: Hashable {
    case home
    case categories
    case favorites
    case history
    case search
    case account

    var rootReturnTitle: String {
        switch self {
        case .home: return "Volver a Inicio"
        case .categories: return "Volver a Categorías"
        case .favorites: return "Volver a Favoritos"
        case .history: return "Volver a Historial"
        case .search: return "Volver a Buscar"
        case .account: return "Cuenta"
        }
    }

    var systemImageName: String {
        switch self {
        case .home: return "house.fill"
        case .categories: return "square.grid.2x2.fill"
        case .favorites: return "heart.fill"
        case .history: return "clock.arrow.circlepath"
        case .search: return "magnifyingglass"
        case .account: return "person.crop.circle.fill"
        }
    }
}

// =========================================================================
// CONFIGURACIÓN DE LA APLICACIÓN (EDITA SOLO ESTA SECCIÓN EN CADA APP)
// =========================================================================
private struct ConfiguracionBloqueo {
    // 1. Escribe aquí a qué aplicación corresponde este código (ej. "JK Anime", "PelisPlus HD")
    static let nombreAppOriginal = "Pornhub"

    // 2. Contraseña de texto para desbloquear (distingue mayúsculas y minúsculas)
    static let contrasenaCorrecta = "PBTV"
}
// =========================================================================

@main
struct PornhubTVApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var estaDesbloqueada = false
    @State private var contrasenaIngresada = ""
    @State private var errorContrasena = false

    // Calcula automáticamente la primera y última letra del nombre original (ej. "Pornhub" -> "PB")
    private var inicialesDisfraz: String {
        let limpio = ConfiguracionBloqueo.nombreAppOriginal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let primera = limpio.first, let ultima = limpio.last, limpio.count > 1 else {
            return limpio.uppercased()
        }
        return "\(primera)\(ultima)".uppercased()
    }

    var body: some Scene {
        WindowGroup {
            if estaDesbloqueada {
                PHRootTabContainer()
            } else {
                PantallaBloqueoNativaView(
                    iniciales: inicialesDisfraz,
                    contrasenaIngresada: $contrasenaIngresada,
                    errorContrasena: $errorContrasena,
                    validarAction: verificarContrasena
                )
            }
        }
        // Vuelve a bloquearse al salir al menú principal o suspender el Apple TV
        .onChange(of: scenePhase) { _, nuevaFase in
            if nuevaFase == .background || nuevaFase == .inactive {
                estaDesbloqueada = false
                contrasenaIngresada = ""
                errorContrasena = false
            }
        }
    }

    private func verificarContrasena() {
        if contrasenaIngresada == ConfiguracionBloqueo.contrasenaCorrecta {
            errorContrasena = false
            estaDesbloqueada = true
        } else {
            errorContrasena = true
            contrasenaIngresada = ""
        }
    }
}

// MARK: - Vista de Bloqueo con Teclado Nativo tvOS (Focus Engine)
struct PantallaBloqueoNativaView: View {
    let iniciales: String
    @Binding var contrasenaIngresada: String
    @Binding var errorContrasena: Bool
    var validarAction: () -> Void

    @State private var mayusculasActivas = false
    @State private var modoSimbolos = false

    // Distribución de filas estilo teclado nativo de tvOS
    private var filasTeclado: [[String]] {
        if modoSimbolos {
            return [
                ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
                ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""],
                [".", ",", "?", "!", "'", "_", "#", "%", "*", "+"]
            ]
        } else {
            let base = [
                ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                ["a", "s", "d", "f", "g", "h", "j", "k", "l", "ñ"],
                ["z", "x", "c", "v", "b", "n", "m"]
            ]
            return mayusculasActivas
                ? base.map { $0.map { $0.uppercased() } }
                : base
        }
    }

    var body: some View {
        ZStack {
            // Fondo negro puro de tvOS
            Color.black.ignoresSafeArea()

            VStack(spacing: 32) {
                // Encabezado discreto con las iniciales y el candado
                VStack(spacing: 10) {
                    Text(iniciales)
                        .font(.caption.monospaced())
                        .foregroundColor(Color.white.opacity(0.25))

                    Image(systemName: "lock.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                }

                // Visor de puntos ocultos (muestra cuántos caracteres llevas sin revelar el texto)
                HStack(spacing: 12) {
                    if contrasenaIngresada.isEmpty {
                        Text("Ingresa la contraseña")
                            .font(.headline)
                            .foregroundColor(Color.white.opacity(0.3))
                    } else {
                        ForEach(0..<contrasenaIngresada.count, id: \.self) { _ in
                            Circle()
                                .fill(Color.white)
                                .frame(width: 14, height: 14)
                        }
                    }
                }
                .frame(height: 36)
                .padding(.horizontal, 30)
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)

                if errorContrasena {
                    Text("Contraseña incorrecta")
                        .foregroundColor(.red)
                        .font(.callout)
                }

                // Teclado interactivo 100% SwiftUI con botones nativos de tvOS
                VStack(spacing: 14) {
                    ForEach(filasTeclado, id: \.self) { fila in
                        HStack(spacing: 14) {
                            ForEach(fila, id: \.self) { tecla in
                                Button {
                                    errorContrasena = false
                                    contrasenaIngresada.append(tecla)
                                } label: {
                                    Text(tecla)
                                        .font(.title3.weight(.medium))
                                        .frame(width: 58, height: 58)
                                }
                                .buttonStyle(.card)
                            }
                        }
                    }

                    // Fila de controles especiales nativos
                    HStack(spacing: 16) {
                        if !modoSimbolos {
                            Button {
                                mayusculasActivas.toggle()
                            } label: {
                                Image(systemName: mayusculasActivas ? "shift.fill" : "shift")
                                    .frame(width: 80, height: 58)
                            }
                            .buttonStyle(.card)
                            .accessibilityIdentifier("lock_shift_button")
                        }

                        Button {
                            modoSimbolos.toggle()
                        } label: {
                            Text(modoSimbolos ? "ABC" : "123 / #")
                                .font(.callout.bold())
                                .frame(width: 110, height: 58)
                        }
                        .buttonStyle(.card)

                        Button {
                            errorContrasena = false
                            contrasenaIngresada.append(" ")
                        } label: {
                            Text("Espacio")
                                .font(.callout)
                                .frame(width: 180, height: 58)
                        }
                        .buttonStyle(.card)

                        Button {
                            if !contrasenaIngresada.isEmpty {
                                contrasenaIngresada.removeLast()
                            }
                        } label: {
                            Image(systemName: "delete.left")
                                .frame(width: 80, height: 58)
                        }
                        .buttonStyle(.card)

                        Button {
                            validarAction()
                        } label: {
                            Text("Entrar")
                                .font(.callout.bold())
                                .foregroundColor(.green)
                                .frame(width: 130, height: 58)
                        }
                        .buttonStyle(.card)
                        .accessibilityIdentifier("lock_enter_button")
                    }
                    .padding(.top, 6)
                }
            }
            .padding()
        }
    }
}

struct PHRootTabContainer: View {
    @ObservedObject private var session = PHSessionStore.shared

    @State private var selectedTab: PHTab = .home
    @State private var homePath: [PHNavTarget] = []
    @State private var categoriesPath: [PHNavTarget] = []
    @State private var favoritesPath: [PHNavTarget] = []
    @State private var historyPath: [PHNavTarget] = []
    @State private var searchPath: [PHNavTarget] = []
    @State private var searchResetNonce = 0
    @State private var lastTabReselectAt: Date = .distantPast

    @State private var activeStream: PHPlayableStream?
    @State private var isResolving = false
    @State private var playbackError: String?

    private var tabSelection: Binding<PHTab> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                if newTab == selectedTab {
                    handleTabReselect(newTab)
                } else {
                    selectedTab = newTab
                }
            }
        )
    }

    var body: some View {
        ZStack {
            PHAmbientBackground()

            TabView(selection: tabSelection) {
                NavigationStack(path: $homePath) {
                    PHHomeView(
                        onOpenVideo: { openVideo($0, in: .home) },
                        onPlayVideo: playVideoDirectly
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .home)
                    }
                }
                .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                .tag(PHTab.home)
                .tabItem {
                    Label("Inicio", systemImage: "house.fill")
                }

                NavigationStack(path: $categoriesPath) {
                    PHCategoriesView(onOpenVideo: { openVideo($0, in: .categories) })
                        .navigationDestination(for: PHNavTarget.self) { target in
                            detailView(for: target, tab: .categories)
                        }
                }
                .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                .tag(PHTab.categories)
                .tabItem {
                    Label("Categorías", systemImage: "square.grid.2x2.fill")
                }

                NavigationStack(path: $favoritesPath) {
                    PHFavoritesView(
                        onOpenVideo: { openVideo($0, in: .favorites) },
                        onExploreCategories: { selectedTab = .categories },
                        onGoAccount: { selectedTab = .account }
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .favorites)
                    }
                }
                .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                .tag(PHTab.favorites)
                .tabItem {
                    Label("Favoritos", systemImage: "heart.fill")
                }

                NavigationStack(path: $historyPath) {
                    PHHistoryView(
                        onOpenVideo: { openVideo($0, in: .history) },
                        onGoHome: { selectedTab = .home }
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .history)
                    }
                }
                .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                .tag(PHTab.history)
                .tabItem {
                    Label("Historial", systemImage: "clock.arrow.circlepath")
                }

                NavigationStack(path: $searchPath) {
                    PHSearchView(
                        onOpenVideo: { openVideo($0, in: .search) },
                        resetTrigger: searchResetNonce
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .search)
                    }
                }
                .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                .tag(PHTab.search)
                .tabItem {
                    Label("Buscar", systemImage: "magnifyingglass")
                }

                PHAccountView()
                    .background(PHTabReselectBridge { handleTabReselect(selectedTab) })
                    .tag(PHTab.account)
                    .tabItem {
                        Label(
                            session.profile?.displayName ?? "Cuenta",
                            systemImage: session.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle.badge.plus"
                        )
                    }
            }
        }
        .overlay {
            if isResolving {
                PHBusyOverlay(message: "Conectando video sin anuncios…")
            }
        }
        .fullScreenCover(item: $activeStream) { stream in
            PHFullScreenPlayerView(stream: stream)
        }
        .alert("No se pudo reproducir", isPresented: Binding(
            get: { playbackError != nil },
            set: { if !$0 { playbackError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(playbackError ?? "")
        }
        .task {
            await session.refreshSessionAndSync()
        }
    }

    @ViewBuilder
    private func detailView(for target: PHNavTarget, tab: PHTab) -> some View {
        let canPopToRoot = pathCount(for: tab) > 1
        PHVideoDetailView(
            vkey: target.vkey,
            seedCard: target.seedCard,
            rootTitle: canPopToRoot ? tab.rootReturnTitle : nil,
            rootSystemImage: canPopToRoot ? tab.systemImageName : nil,
            isPlayerPresented: activeStream != nil,
            onPopToRoot: canPopToRoot ? { popToRoot(tab: tab) } : nil,
            onPlayStream: { stream, card in
                PHHistoryStore.shared.record(card)
                activeStream = stream
            },
            onOpenRelated: { openVideo($0, in: tab) }
        )
    }

    private func pathCount(for tab: PHTab) -> Int {
        switch tab {
        case .home: return homePath.count
        case .categories: return categoriesPath.count
        case .favorites: return favoritesPath.count
        case .history: return historyPath.count
        case .search: return searchPath.count
        case .account: return 0
        }
    }

    private func popToRoot(tab: PHTab) {
        switch tab {
        case .home: homePath = []
        case .categories: categoriesPath = []
        case .favorites: favoritesPath = []
        case .history: historyPath = []
        case .search: searchPath = []
        case .account: break
        }
    }

    private func handleTabReselect(_ tab: PHTab) {
        let now = Date()
        guard now.timeIntervalSince(lastTabReselectAt) > 0.35 else { return }
        lastTabReselectAt = now

        if pathCount(for: tab) > 0 {
            popToRoot(tab: tab)
        } else if tab == .search {
            searchResetNonce += 1
        }
    }

    private func openVideo(_ card: PHVideoCard, in tab: PHTab) {
        let target = PHNavTarget(vkey: card.vkey, seedCard: card)
        switch tab {
        case .home:
            homePath.append(target)
        case .categories:
            categoriesPath.append(target)
        case .favorites:
            favoritesPath.append(target)
        case .history:
            historyPath.append(target)
        case .search:
            searchPath.append(target)
        case .account:
            break
        }
    }

    private func playVideoDirectly(_ card: PHVideoCard) {
        isResolving = true
        Task {
            do {
                let detail = try await PHClient.shared.fetchVideoDetail(vkey: card.vkey)
                let stream = try await PHClient.shared.makePlayableStream(for: detail)
                PHHistoryStore.shared.record(detail.summaryCard)
                isResolving = false
                activeStream = stream
            } catch {
                isResolving = false
                playbackError = error.localizedDescription
            }
        }
    }
}

private struct PHTabReselectBridge: UIViewControllerRepresentable {
    let onReselect: () -> Void

    func makeUIViewController(context: Context) -> PHTabBridgeViewController {
        let vc = PHTabBridgeViewController()
        vc.onReselect = onReselect
        return vc
    }

    func updateUIViewController(_ uiViewController: PHTabBridgeViewController, context: Context) {
        uiViewController.onReselect = onReselect
        uiViewController.attachIfPossible()
    }
}

private final class PHTabBridgeViewController: UIViewController {
    var onReselect: (() -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachIfPossible()
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        attachIfPossible()
    }

    func attachIfPossible() {
        guard let tbc = tabBarController, let onReselect else { return }
        PHTabBarBridgeCoordinator.install(on: tbc, onReselect: onReselect)
    }
}

private final class PHTabBarBridgeCoordinator: NSObject, UITabBarControllerDelegate, UIGestureRecognizerDelegate {
    private static var associatedKey: UInt8 = 0

    weak var tabBarController: UITabBarController?
    weak var originalDelegate: UITabBarControllerDelegate?
    var onReselect: () -> Void
    private var lastTrigger: Date = .distantPast

    private init(tabBarController: UITabBarController, onReselect: @escaping () -> Void) {
        self.tabBarController = tabBarController
        self.onReselect = onReselect
        super.init()
    }

    static func install(on tbc: UITabBarController, onReselect: @escaping () -> Void) {
        if let existing = objc_getAssociatedObject(tbc, &associatedKey) as? PHTabBarBridgeCoordinator {
            existing.onReselect = onReselect
            if tbc.delegate !== existing {
                existing.originalDelegate = tbc.delegate
                tbc.delegate = existing
            }
            return
        }

        let coordinator = PHTabBarBridgeCoordinator(tabBarController: tbc, onReselect: onReselect)
        if tbc.delegate !== coordinator {
            coordinator.originalDelegate = tbc.delegate
            tbc.delegate = coordinator
        }

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(handleSelectPress(_:)))
        tap.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        tap.delaysTouchesEnded = false
        tap.delegate = coordinator
        tbc.view.addGestureRecognizer(tap)

        objc_setAssociatedObject(tbc, &associatedKey, coordinator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    @objc private func handleSelectPress(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let tbc = tabBarController else { return }
        let focusedView = (UIFocusSystem.focusSystem(for: tbc.view)?.focusedItem as? UIView)
            ?? (tbc.view.window?.windowScene?.focusSystem?.focusedItem as? UIView)
        guard let focusedView, Self.isFocusedInTabBar(focusedView, in: tbc) else { return }
        triggerReselect()
    }

    private func triggerReselect() {
        let now = Date()
        guard now.timeIntervalSince(lastTrigger) > 0.25 else { return }
        lastTrigger = now
        DispatchQueue.main.async {
            self.onReselect()
        }
    }

    private static func isFocusedInTabBar(_ focusedView: UIView, in tbc: UITabBarController) -> Bool {
        if focusedView.isDescendant(of: tbc.tabBar) {
            return true
        }
        var cursor: UIView? = focusedView
        while let view = cursor {
            let className = NSStringFromClass(type(of: view))
            if className.contains("TabBar") || className.contains("_UITab") {
                return true
            }
            if view === tbc.view { break }
            cursor = view.superview
        }
        if let selectedView = tbc.selectedViewController?.view,
           focusedView.isDescendant(of: tbc.view),
           !focusedView.isDescendant(of: selectedView) {
            return true
        }
        return false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    func tabBarController(
        _ tabBarController: UITabBarController,
        shouldSelect viewController: UIViewController
    ) -> Bool {
        let allowed = originalDelegate?.tabBarController?(tabBarController, shouldSelect: viewController) ?? true
        if allowed && viewController === tabBarController.selectedViewController {
            triggerReselect()
        }
        return allowed
    }

    func tabBarController(
        _ tabBarController: UITabBarController,
        didSelect viewController: UIViewController
    ) {
        originalDelegate?.tabBarController?(tabBarController, didSelect: viewController)
    }

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return originalDelegate?.responds(to: aSelector) ?? false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let originalDelegate, originalDelegate.responds(to: aSelector) {
            return originalDelegate
        }
        return super.forwardingTarget(for: aSelector)
    }
}
