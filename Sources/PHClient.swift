import Foundation

enum PHClientError: LocalizedError {
    case invalidURL
    case networkFailure(String)
    case noPlayableStream

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL inválida."
        case .networkFailure(let detail):
            return detail
        case .noPlayableStream:
            return "No se encontró un flujo de video compatible para Apple TV."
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

        let thumbStr = firstCapture(in: html, pattern: #""image_url"\s*:\s*"([^"]+)""#)?
            .replacingOccurrences(of: "\\/", with: "/")
            ?? firstCapture(in: html, pattern: #"<meta\s+property="og:image"\s+content="([^"]+)""#)
        let thumbnailURL = thumbStr.flatMap(URL.init(string:))

        let views = firstCapture(in: html, pattern: #"<li class="views">\s*<span>([^<]+)</span>"#)
            ?? firstCapture(in: html, pattern: #"<span class="count">([^<]+)</span>"#)
            ?? ""
        let rating = firstCapture(in: html, pattern: #"<span class="percent">([^<]+)</span>"#) ?? ""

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

            let posterStr = firstCapture(in: slice, pattern: #"data-poster="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"data-src="([^"]+)""#)
                ?? firstCapture(in: slice, pattern: #"<img[^>]+src="(https?://[^"]+)""#)
            let thumbnailURL = posterStr.flatMap(URL.init(string:))

            let previewStr = firstCapture(in: slice, pattern: #"data-webm="([^"]+)""#)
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
