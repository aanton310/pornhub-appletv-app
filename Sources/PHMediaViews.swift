import AVFoundation
import AVKit
import SwiftUI
import UIKit

/// Cached image loader that always supplies the Pornhub Referer and browser User-Agent
/// required by `pix-cdn77.phncdn.com` / `phncdn.com` (which otherwise reject requests with HTTP 403).
actor PHImageLoader {
    static let shared = PHImageLoader()

    private let cache = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private let session: URLSession

    private init() {
        cache.countLimit = 300
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.urlCache = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
            "Referer": "https://www.pornhub.com/",
            "Origin": "https://www.pornhub.com",
            "Accept": "image/avif,image/webp,image/apng,image/*,*/*;q=0.8"
        ]
        self.session = URLSession(configuration: cfg)
    }

    func cachedImage(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url as NSURL) {
            return hit
        }
        if let existing = inFlight[url] {
            return await existing.value
        }

        let task = Task<UIImage?, Never> {
            var req = URLRequest(url: url)
            req.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await session.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let uiImage = UIImage(data: data) else {
                return nil
            }
            return uiImage
        }

        inFlight[url] = task
        let loaded = await task.value
        inFlight[url] = nil
        if let loaded {
            cache.setObject(loaded, forKey: url as NSURL)
        }
        return loaded
    }
}

struct PHRemoteImage<Placeholder: View>: View {
    let url: URL?
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var image: UIImage?
    @State private var loadedURL: URL?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                image = nil
                loadedURL = nil
                return
            }
            if loadedURL == url, image != nil { return }
            if let cached = await PHImageLoader.shared.cachedImage(for: url) {
                image = cached
                loadedURL = url
                return
            }
            image = nil
            if let fetched = await PHImageLoader.shared.image(for: url) {
                guard !Task.isCancelled else { return }
                image = fetched
                loadedURL = url
            }
        }
    }
}

struct PHAmbientBackground: View {
    var backdropURL: URL? = nil

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.05)

            if let backdropURL {
                PHRemoteImage(url: backdropURL) {
                    Color.clear
                }
                .opacity(0.20)
                .blur(radius: 48)
                .animation(.easeInOut(duration: 0.45), value: backdropURL)
            }

            RadialGradient(
                colors: [Color.accentColor.opacity(0.18), .clear],
                center: .topLeading,
                startRadius: 40,
                endRadius: 900
            )

            LinearGradient(
                colors: [
                    .clear,
                    Color(red: 0.04, green: 0.04, blue: 0.05).opacity(0.88),
                    Color(red: 0.025, green: 0.025, blue: 0.03)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

struct PHVideoTile: View {
    let video: PHVideoCard
    var watched: Bool = false
    var isFavorite: Bool = false

    private let width: CGFloat = 356
    private let height: CGFloat = 200

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                PHRemoteImage(url: video.thumbnailURL) {
                    ZStack {
                        LinearGradient(
                            colors: [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: "play.rectangle.fill")
                            .font(.title)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: width, height: height)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.25), .black.opacity(0.88)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack {
                    HStack(spacing: 6) {
                        if video.isHD {
                            Text("HD")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.accentColor, in: Capsule())
                        }
                        if isFavorite {
                            Image(systemName: "heart.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(5)
                                .background(Color.pink.opacity(0.85), in: Circle())
                        }
                        Spacer()
                        if watched {
                            Label("Visto", systemImage: "checkmark.circle.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.85), in: Capsule())
                        }
                    }
                    .padding(12)

                    Spacer()

                    HStack {
                        if !video.author.isEmpty {
                            Text(video.author)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                        }
                        Spacer()
                        if !video.duration.isEmpty {
                            Text(video.duration)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.75), in: Capsule())
                        }
                    }
                    .padding(12)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            }

            Text(video.title)
                .font(.callout.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(width: width, height: 50, alignment: .topLeading)
                .foregroundStyle(.primary)
        }
    }
}

struct PHBusyOverlay: View {
    let message: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.78)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ProgressView()
                    .scaleEffect(1.4)
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            .padding(42)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

struct PHNativePlayerController: UIViewControllerRepresentable {
    let stream: PHPlayableStream
    let onPlaybackError: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPlaybackError: onPlaybackError)
    }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        let options: [String: Any] = stream.headers.isEmpty
            ? [:]
            : ["AVURLAssetHTTPHeaderFieldsKey": stream.headers]
        let asset = AVURLAsset(url: stream.streamURL, options: options)
        let item = AVPlayerItem(asset: asset)

        let titleMeta = AVMutableMetadataItem()
        titleMeta.identifier = .commonIdentifierTitle
        titleMeta.value = stream.title as NSString
        let subMeta = AVMutableMetadataItem()
        subMeta.identifier = .commonIdentifierDescription
        subMeta.value = stream.subtitle as NSString
        item.externalMetadata = [titleMeta, subMeta]

        let player = AVPlayer(playerItem: item)
        context.coordinator.observe(item: item)
        controller.player = player
        controller.showsPlaybackControls = true
        player.play()
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.invalidate()
        uiViewController.player?.pause()
        uiViewController.player = nil
    }

    final class Coordinator: NSObject {
        private let onPlaybackError: (String) -> Void
        private var statusObs: NSKeyValueObservation?
        private var didNotifyError = false

        init(onPlaybackError: @escaping (String) -> Void) {
            self.onPlaybackError = onPlaybackError
        }

        func observe(item: AVPlayerItem) {
            statusObs = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
                guard let self, !self.didNotifyError else { return }
                if observedItem.status == .failed {
                    self.didNotifyError = true
                    let message = observedItem.error?.localizedDescription ?? "No se pudo cargar el video."
                    DispatchQueue.main.async {
                        self.onPlaybackError(message)
                    }
                }
            }
        }

        func invalidate() {
            statusObs?.invalidate()
            statusObs = nil
        }
    }
}

struct PHFullScreenPlayerView: View {
    let stream: PHPlayableStream
    @Environment(\.dismiss) private var dismiss
    @State private var playerError: String?

    var body: some View {
        ZStack {
            PHNativePlayerController(stream: stream) { err in
                playerError = err
            }
            .ignoresSafeArea()

            if let playerError {
                ZStack {
                    Color.black.opacity(0.86).ignoresSafeArea()
                    VStack(spacing: 20) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(.orange)
                        Text("No se pudo reproducir este flujo")
                            .font(.title3.weight(.bold))
                        Text(playerError)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 620)
                        Button("Cerrar reproductor") {
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(36)
                }
            }
        }
        .onExitCommand {
            dismiss()
        }
    }
}
