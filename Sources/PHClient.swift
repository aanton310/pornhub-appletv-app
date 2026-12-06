import Foundation

enum PHClientError: LocalizedError {
    case invalidURL
    case networkFailure(String)
    case noPlayableStream
    case twoFactorRequired(String)
    case captchaRequired
    case unauthorizedSession

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL inválida."
        case .networkFailure(let detail):
            return detail
        case .noPlayableStream:
            return "No se encontró un flujo de video compatible para Apple TV."
        case .twoFactorRequired(let detail):
            return detail
        case .captchaRequired:
            return "Pornhub solicitó una verificación reCAPTCHA adicional en tu red."
        case .unauthorizedSession:
            return "La sesión no es válida o expiró. Vuelve a iniciar sesión."
        }
    }
}

actor PHClient {
    static let shared = PHClient()

    private let browserUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 40
        cfg.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
            "Accept-Language": "es-ES,es;q=0.9,en;q=0.8",
            "Cookie": "accessAgeDisclaimerPH=1; age_verified=1"
        ]
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - Feeds, Categories & Search

    func fetchHomeFeeds() async throws -> (trending: [PHVideoCard], recent: [PHVideoCard], topRated: [PHVideoCard]) {
        async let t = fetchFeed(path: "/video?o=ht", page: 1)
        async let r = fetchFeed(path: "/video", page: 1)
        async let top = fetchFeed(path: "/video?o=tr", page: 1)
        return try await (t, r, top)
    }

    func fetchFeed(path: String, page: Int = 1) async throws -> [PHVideoCard] {
        var components = URLComponents(string: "https://www.pornhub.com\(path)")
        if page > 1 {
            var items = components?.queryItems ?? []
            items.append(URLQueryItem(name: "page", value: String(page)))
            components?.queryItems = items
        }
        guard let url = components?.url else {
            throw PHClientError.invalidURL
        }
        let html = try await getString(url: url, referer: "https://www.pornhub.com/")
        return parseVideoCards(from: html)
    }

    func search(query: String, order: PHSortOrder = .relevance, page: Int = 1) async throws -> [PHVideoCard] {
        let trimmed = Self.normalizeSearchQuery(query)
        var components = URLComponents(string: trimmed.isEmpty ? "https://www.pornhub.com/video" : "https://www.pornhub.com/video/search")
        var queryItems: [URLQueryItem] = []
        if !trimmed.isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: trimmed))
        }
        if let o = order.queryValue {
            queryItems.append(URLQueryItem(name: "o", value: o))
        }
        if page > 1 {
            queryItems.append(URLQueryItem(name: "page", value: String(page)))
        }
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }
        guard let url = components?.url else {
            throw PHClientError.invalidURL
        }
        let html = try await getString(url: url, referer: "https://www.pornhub.com/")
        return parseVideoCards(from: html)
    }

    nonisolated static func normalizeSearchQuery(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    func fetchCategories() async throws -> [PHCategory] {
        // Curated popular categories + dynamic fallback
        let curated: [PHCategory] = [
            PHCategory(name: "Tendencias", path: "/video?o=ht"),
            PHCategory(name: "Más recientes", path: "/video"),
            PHCategory(name: "Mejor valorados", path: "/video?o=tr"),
            PHCategory(name: "Más vistos", path: "/video?o=mv"),
            PHCategory(name: "Amateur", path: "/video?c=3"),
            PHCategory(name: "Anal", path: "/video?c=35"),
            PHCategory(name: "Asiáticas", path: "/video?c=1"),
            PHCategory(name: "Big Tits", path: "/video?c=8"),
            PHCategory(name: "Latina", path: "/video?c=26"),
            PHCategory(name: "Lesbianas", path: "/video?c=27"),
            PHCategory(name: "MILF", path: "/video?c=29"),
            PHCategory(name: "POV", path: "/video?c=41"),
            PHCategory(name: "Rubias", path: "/video?c=9"),
            PHCategory(name: "Tríos", path: "/video?c=65"),
            PHCategory(name: "Hentai", path: "/video?c=36"),
            PHCategory(name: "4K / HD", path: "/video?hd=1")
        ]
        return curated
    }

    // MARK: - Video Detail & Stream Extraction

    func fetchVideoDetail(vkey: String) async throws -> PHVideoDetail {
        let safeKey = vkey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? vkey
        guard let url = URL(string: "https://www.pornhub.com/view_video.php?viewkey=\(safeKey)") else {
            throw PHClientError.invalidURL
        }
        let html = try await getString(url: url, referer: "https://www.pornhub.com/")

        let rawTitle = firstCapture(in: html, pattern: #"<span\s+class="inlineFree">([^<]+)</span>"#)
            ?? firstCapture(in: html, pattern: #"<h1[^>]*>(.*?)</h1>"#)
            ?? firstCapture(in: html, pattern: #"<meta\s+property="og:title"\s+content="([^"]+)""#)
            ?? "Video"
        let title = decodeHTML(stripTags(rawTitle)).trimmingCharacters(in: .whitespacesAndNewlines)

        let author = decodeHTML(
            firstCapture(in: html, pattern: #"class="videoUploaderBlock[^"]*"[^>]*>.*?<a[^>]*>([^<]+)</a>"#)
            ?? firstCapture(in: html, pattern: #"class="uploaderLink"[^>]*>([^<]+)</a>"#)
            ?? firstCapture(in: html, pattern: #""video_uploader_name"\s*:\s*"([^"]+)""#)
            ?? firstCapture(in: html, pattern: #""author"\s*:\s*\{\s*"@type"\s*:\s*"Person"\s*,\s*"name"\s*:\s*"([^"]+)""#)
            ?? "Pornhub"
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        let duration = firstCapture(in: html, pattern: #""video_duration"\s*:\s*"?(\d+)"?"#)
            .flatMap { Int($0) }
            .map(formatSeconds) ?? ""

        let thumbStr = (firstCapture(in: html, pattern: #""image_url"\s*:\s*"([^"]+)""#)?
            .replacingOccurrences(of: "\\/", with: "/")
            ?? firstCapture(in: html, pattern: #"<meta\s+property="og:image"\s+content="([^"]+)""#))
            .map(decodeHTML)
        let thumbnailURL = thumbStr.flatMap(URL.init(string:))

        let views = firstCapture(in: html, pattern: #"<li class="views">\s*<span>([^<]+)</span>"#)
            ?? firstCapture(in: html, pattern: #"<span class="count">([^<]+)</span>"#)
            ?? ""
        let rating = firstCapture(in: html, pattern: #"<span class="percent">([^<]+)</span>"#)
            ?? firstCapture(in: html, pattern: #"<span class="voteCount">([^<]+)</span>"#)
            ?? ""

        var streams = extractStreams(from: html)
        // Resolve MP4 JSON endpoints if no direct HLS streams were found
        if streams.isEmpty {
            streams = await extractMP4FallbackStreams(from: html, referer: url.absoluteString)
        }
        streams.sort { $0.qualityRank > $1.qualityRank }

        let tags = matchAll(in: html, pattern: #"class="item"[^>]*data-label="tag"[^>]*>([^<]+)</a>"#)
            .map { decodeHTML($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let related = parseVideoCards(from: html).filter { $0.vkey != vkey }

        return PHVideoDetail(
            vkey: vkey,
            title: title.isEmpty ? "Video" : title,
            author: author.isEmpty ? "Pornhub" : author,
            duration: duration,
            views: views,
            rating: rating,
            thumbnailURL: thumbnailURL,
            tags: Array(tags.prefix(12)),
            streams: streams,
            related: Array(related.prefix(20))
        )
    }

    func makePlayableStream(for detail: PHVideoDetail, preferred: PHStreamOption? = nil) throws -> PHPlayableStream {
        guard let option = preferred ?? detail.streams.first else {
            throw PHClientError.noPlayableStream
        }
        return PHPlayableStream(
            streamURL: option.streamURL,
            headers: [
                "Referer": "https://www.pornhub.com/",
                "User-Agent": browserUA
            ],
            title: detail.title,
            subtitle: "\(detail.author) · \(option.quality)p"
        )
    }

    // MARK: - HTML & Stream Parsing

    private func extractBalancedJSONArray(afterKey key: String, in text: String) -> String? {
        guard let keyRange = text.range(of: key),
              let openBracket = text[keyRange.upperBound...].firstIndex(of: "[") else {
            return nil
        }

        var depth = 0
        var inString = false
        var escaped = false
        var idx = openBracket

        while idx < text.endIndex {
            let ch = text[idx]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else {
                if ch == "\"" {
                    inString = true
                } else if ch == "[" {
                    depth += 1
                } else if ch == "]" {
                    depth -= 1
                    if depth == 0 {
                        return String(text[openBracket...idx])
                    }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private func extractStreams(from html: String) -> [PHStreamOption] {
        guard let rawJSON = extractBalancedJSONArray(afterKey: "\"mediaDefinitions\"", in: html),
              let data = rawJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        var options: [PHStreamOption] = []
        var seenURLs = Set<String>()

        for item in arr {
            let format = (item["format"] as? String ?? "").lowercased()
            guard format == "hls",
                  let rawURL = item["videoUrl"] as? String,
                  let url = URL(string: rawURL),
                  seenURLs.insert(rawURL).inserted else {
                continue
            }
            let quality: String
            if let q = item["quality"] as? String, !q.isEmpty {
                quality = q
            } else if let qInt = item["quality"] as? Int {
                quality = String(qInt)
            } else {
                quality = "Auto"
            }
            options.append(PHStreamOption(quality: quality, format: format, streamURL: url))
        }
        return options
    }

    private func extractMP4FallbackStreams(from html: String, referer: String) async -> [PHStreamOption] {
        guard let rawJSON = extractBalancedJSONArray(afterKey: "\"mediaDefinitions\"", in: html),
              let data = rawJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        for item in arr {
            let format = (item["format"] as? String ?? "").lowercased()
            guard format == "mp4",
                  let rawURL = item["videoUrl"] as? String,
                  let jsonURL = URL(string: rawURL) else {
                continue
            }
            if let mp4Data = try? await getData(url: jsonURL, referer: referer),
               let mp4Arr = try? JSONSerialization.jsonObject(with: mp4Data) as? [[String: Any]] {
                var options: [PHStreamOption] = []
                for entry in mp4Arr {
                    if let videoURLStr = entry["videoUrl"] as? String,
                       let videoURL = URL(string: videoURLStr) {
                        let q = (entry["quality"] as? String) ?? String(entry["quality"] as? Int ?? 720)
                        options.append(PHStreamOption(quality: q, format: "mp4", streamURL: videoURL))
                    }
                }
                if !options.isEmpty {
                    return options
                }
            }
        }
        return []
    }

    private func parseVideoCards(from html: String) -> [PHVideoCard] {
        // Split on each data-video-vkey="..."; parse bounded card slice
        let parts = html.components(separatedBy: "data-video-vkey=\"")
        guard parts.count > 1 else { return [] }

        var cards: [PHVideoCard] = []
        var seen = Set<String>()

        for chunk in parts.dropFirst() {
            let slice = String(chunk.prefix(4200))
            guard let endQuote = slice.firstIndex(of: "\"") else { continue }
            let vkey = String(slice[..<endQuote]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !vkey.isEmpty, vkey.count <= 32, seen.insert(vkey).inserted else { continue }

            let rawTitle = firstCapture(in: slice, pattern: #"alt="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"title="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"class="thumbnailTitle"[^>]*>([^<]+)</a>"#)
                ?? ""
            let title = decodeHTML(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            let posterStr = (firstCapture(in: slice, pattern: #"data-poster="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"data-src="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"<img[^>]+src="(https?://[^"]+)""#))
                .map(decodeHTML)
            let thumbnailURL = posterStr.flatMap(URL.init(string:))

            let previewStr = firstCapture(in: slice, pattern: #"data-webm="([^"]+)""#).map(decodeHTML)
            let previewURL = previewStr.flatMap(URL.init(string:))

            let duration = (firstCapture(in: slice, pattern: #"class="[^"]*\btime\b[^"]*"[^>]*>([^<]+)<"#)
                ?? firstCapture(in: slice, pattern: #"<var class="duration">([^<]+)</var>"#))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let author = decodeHTML(
                firstCapture(in: slice, pattern: #"class="uploaderLink"[^>]*>([^<]+)</a>"#)
                ?? firstCapture(in: slice, pattern: #"class="usernameWrap"[^>]*>.*?<a[^>]*>([^<]+)</a>"#)
                ?? ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)

            let views = (firstCapture(in: slice, pattern: #"<div class="videoViews">.*?</i>\s*([^<]+)</div>"#)
                ?? firstCapture(in: slice, pattern: #"<div class="views">([^<]+)</div>"#)
                ?? firstCapture(in: slice, pattern: #"<span class="views"><var>([^<]+)</var>"#))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rating = firstCapture(in: slice, pattern: #"<div class="value">([^<]+)</div>"#) ?? ""
            let isHD = slice.contains("hd-thumbnail") || slice.contains(">HD<") || slice.contains("720") || slice.contains("1080")

            cards.append(
                PHVideoCard(
                    vkey: vkey,
                    title: title,
                    duration: duration,
                    thumbnailURL: thumbnailURL,
                    previewVideoURL: previewURL,
                    author: author,
                    views: views,
                    rating: rating,
                    isHD: isHD
                )
            )
        }
        return cards
    }

    // MARK: - Account Authentication & Remote Favorites Sync

    func signIn(email: String, password: String, twoFactorCode: String = "") async throws -> (cookieHeader: String, profile: PHUserProfile) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            throw PHClientError.networkFailure("Ingresa tu correo o usuario y contraseña.")
        }

        let authConfig = URLSessionConfiguration.ephemeral
        authConfig.timeoutIntervalForRequest = 20
        authConfig.httpCookieStorage = HTTPCookieStorage()
        authConfig.httpCookieAcceptPolicy = .always
        authConfig.httpAdditionalHeaders = [
            "User-Agent": browserUA,
            "Accept-Language": "es-ES,es;q=0.9,en;q=0.8"
        ]
        let authSession = URLSession(configuration: authConfig)

        guard let loginURL = URL(string: "https://www.pornhub.com/login") else {
            throw PHClientError.invalidURL
        }
        var loginReq = URLRequest(url: loginURL)
        loginReq.setValue("accessAgeDisclaimerPH=1; age_verified=1", forHTTPHeaderField: "Cookie")
        let (loginData, loginResp) = try await authSession.data(for: loginReq)
        let loginHTML = String(data: loginData, encoding: .utf8) ?? ""
        let resolvedHost = (loginResp.url?.host) ?? "www.pornhub.com"

        guard let csrfToken = firstCapture(in: loginHTML, pattern: #"name="token"\s+value="([^"]+)""#) else {
            throw PHClientError.networkFailure("No se pudo obtener el token de acceso de Pornhub.")
        }
        let redirectVal = firstCapture(in: loginHTML, pattern: #"class="js-redirect"[^>]*value="([^"]*)""#) ?? ""

        guard let authURL = URL(string: "https://\(resolvedHost)/front/authenticate") else {
            throw PHClientError.invalidURL
        }

        var postReq = URLRequest(url: authURL)
        postReq.httpMethod = "POST"
        postReq.setValue("https://\(resolvedHost)", forHTTPHeaderField: "Origin")
        postReq.setValue("https://\(resolvedHost)/login", forHTTPHeaderField: "Referer")
        postReq.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        postReq.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")

        var items: [URLQueryItem] = [
            URLQueryItem(name: "email", value: trimmedEmail),
            URLQueryItem(name: "password", value: password),
            URLQueryItem(name: "token", value: csrfToken),
            URLQueryItem(name: "redirect", value: redirectVal),
            URLQueryItem(name: "from", value: "pc_login_modal_:login"),
            URLQueryItem(name: "remember_me", value: "1")
        ]
        let trimmed2FA = twoFactorCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed2FA.isEmpty {
            items.append(URLQueryItem(name: "two_step_verification_code", value: trimmed2FA))
        }
        var bodyComp = URLComponents()
        bodyComp.queryItems = items
        postReq.httpBody = bodyComp.percentEncodedQuery?.data(using: .utf8)

        let (authData, _) = try await authSession.data(for: postReq)
        guard let json = try? JSONSerialization.jsonObject(with: authData) as? [String: Any] else {
            throw PHClientError.networkFailure("Respuesta inesperada del servidor de Pornhub.")
        }

        let successVal = String(describing: json["success"] ?? "0").lowercased()
        let showCaptcha = (json["showCaptcha"] as? Bool) ?? (String(describing: json["showCaptcha"] ?? "") == "1")
        let needs2FA = (json["twoFactorAuthentication"] as? Bool) ?? false
        let message = decodeHTML(stripTags(json["message"] as? String ?? ""))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if needs2FA {
            throw PHClientError.twoFactorRequired(message.isEmpty ? "Ingresa el código de verificación en 2 pasos (2FA)." : message)
        }
        if showCaptcha || message.lowercased().contains("captcha") {
            throw PHClientError.captchaRequired
        }
        guard successVal == "1" || successVal == "true" else {
            throw PHClientError.networkFailure(message.isEmpty ? "Credenciales no válidas." : message)
        }

        let cookies = authConfig.httpCookieStorage?.cookies(for: authURL) ?? authConfig.httpCookieStorage?.cookies ?? []
        var cookieMap: [String: String] = [
            "accessAgeDisclaimerPH": "1",
            "age_verified": "1"
        ]
        for c in cookies {
            cookieMap[c.name] = c.value
        }
        let cookieHeader = cookieMap.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
        let profile = try await probeAuthenticatedUser(cookieHeader: cookieHeader)
        return (cookieHeader, profile)
    }

    func probeAuthenticatedUser(cookieHeader: String) async throws -> PHUserProfile {
        guard let url = URL(string: "https://www.pornhub.com/") else {
            throw PHClientError.unauthorizedSession
        }
        var req = URLRequest(url: url)
        req.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw PHClientError.networkFailure("No se pudo verificar la sesión en Pornhub.")
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        let isLoggedIn = html.contains("loggedIn:  1") || html.contains("loggedIn: 1") || html.contains("\"loggedIn\":1") || html.contains("\"isLoggedIn\":1")

        let username = firstCapture(in: html, pattern: #"href="/users/([^/"?]+)"#)
            ?? firstCapture(in: html, pattern: #""username"\s*:\s*"([^"]+)""#)
            ?? ""

        guard isLoggedIn || !username.isEmpty else {
            throw PHClientError.unauthorizedSession
        }

        let cleanUser = username.isEmpty ? "Usuario" : decodeHTML(username)
        let avatar = firstCapture(in: html, pattern: #"class="[^"]*userAvatar[^"]*"[^>]*src="(https?://[^"]+)""#) ?? ""
        return PHUserProfile(
            username: cleanUser,
            displayName: cleanUser,
            profileURLString: "https://www.pornhub.com/users/\(cleanUser)",
            avatarURLString: avatar
        )
    }

    func fetchRemoteFavorites(username: String, cookieHeader: String) async throws -> [PHVideoCard] {
        let safeUser = username.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? username
        guard let url = URL(string: "https://www.pornhub.com/users/\(safeUser)/videos/favorites") else {
            throw PHClientError.invalidURL
        }
        var req = URLRequest(url: url)
        req.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")

        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, http.statusCode == 401 || http.statusCode == 403 {
            throw PHClientError.unauthorizedSession
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        return parseVideoCards(from: html)
    }

    func setRemoteFavorite(vkey: String, isFavorite: Bool, cookieHeader: String) async throws {
        let safeKey = vkey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? vkey
        guard let detailURL = URL(string: "https://www.pornhub.com/view_video.php?viewkey=\(safeKey)") else { return }
        var detailReq = URLRequest(url: detailURL)
        detailReq.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        detailReq.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
        detailReq.setValue(cookieHeader, forHTTPHeaderField: "Cookie")

        let (detailData, _) = try await session.data(for: detailReq)
        let detailHTML = String(data: detailData, encoding: .utf8) ?? ""
        guard let itemId = firstCapture(in: detailHTML, pattern: #""itemIdNum"\s*:\s*(\d+)"#),
              let token = firstCapture(in: detailHTML, pattern: #"GS_LIKE_FAV\s*=\s*\{[^}]*"token"\s*:\s*"([^"]+)""#),
              let favURL = URL(string: "https://www.pornhub.com/video/favourite") else {
            return
        }

        var postReq = URLRequest(url: favURL)
        postReq.httpMethod = "POST"
        postReq.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        postReq.setValue("https://www.pornhub.com", forHTTPHeaderField: "Origin")
        postReq.setValue(detailURL.absoluteString, forHTTPHeaderField: "Referer")
        postReq.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        postReq.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        postReq.setValue(cookieHeader, forHTTPHeaderField: "Cookie")

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "id", value: itemId),
            URLQueryItem(name: "token", value: token),
            URLQueryItem(name: "toggle", value: isFavorite ? "1" : "0")
        ]
        postReq.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        _ = try? await session.data(for: postReq)
    }

    func signOutRemote(cookieHeader: String) async {
        guard let url = URL(string: "https://www.pornhub.com/user/logout") else { return }
        var req = URLRequest(url: url)
        req.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.pornhub.com/", forHTTPHeaderField: "Referer")
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        _ = try? await session.data(for: req)
    }

    // MARK: - Networking & Helpers

    private func getString(url: URL, referer: String) async throws -> String {
        let data = try await getData(url: url, referer: referer)
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    private func getData(url: URL, referer: String) async throws -> Data {
        var req = URLRequest(url: url)
        req.setValue(browserUA, forHTTPHeaderField: "User-Agent")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        req.setValue("text/html,application/xhtml+xml,application/json,*/*", forHTTPHeaderField: "Accept")
        if url.host?.contains("pornhub.com") == true,
           let cookie = await MainActor.run(body: { PHSessionStore.shared.cookieHeader }),
           !cookie.isEmpty {
            req.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw PHClientError.networkFailure("Error HTTP \(http.statusCode) al conectar con Pornhub.")
        }
        return data
    }

    private func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges >= 2 else { return nil }
        let r = match.range(at: 1)
        return r.location != NSNotFound ? ns.substring(with: r) : nil
    }

    private func matchAll(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard m.numberOfRanges >= 2 else { return nil }
            let r = m.range(at: 1)
            return r.location != NSNotFound ? ns.substring(with: r) : nil
        }
    }

    private func stripTags(_ input: String) -> String {
        input.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private func decodeHTML(_ input: String) -> String {
        input
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#039;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }

    private func formatSeconds(_ totalSeconds: Int) -> String {
        let h = totalSeconds / 3600
        let m = (totalSeconds % 3600) / 60
        let s = totalSeconds % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }
}
