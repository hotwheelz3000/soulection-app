import Foundation
import Observation
import UIKit
import WebKit
#if canImport(AppCore)
import AppCore
#endif

/// The 5.3 additions that run natively:
/// - Show colors: the player and glass bars take their colors from the playing show's cover
///   (main colors found by the Rust core), darkened and checked so all text stays readable.
/// - Song search: every tracklist of a show you open or play is kept in the app; the Songs
///   search finds a song or artist across all of them (the Rust core's search index) and
///   plays that show from that song.
/// - Glass: tells the page whether "Reduce Transparency" is on, so the glass turns solid.
@MainActor
@Observable
final class Enhance {
    let library = TrackLibrary()
    var searchOpen = false
    @ObservationIgnored weak var webView: WKWebView?
    @ObservationIgnored let bridge: EnhanceBridge

    /// Colors sent to the page last (sent again after the page reloads).
    @ObservationIgnored private var colors: ShowColors?
    @ObservationIgnored private var coverURL = ""
    @ObservationIgnored private var cache: [String: ShowColors] = [:]

    init() {
        bridge = EnhanceBridge()
        bridge.enhance = self
        NotificationCenter.default.addObserver(
            forName: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.sendGlass() }
        }
    }

    // MARK: Page messages

    func pageReady() {
        sendGlass()
        if let colors { send(colors) }
    }

    /// The playing show's cover changed: find its colors (cached per cover).
    func coverChanged(_ url: String) {
        guard url != coverURL else { return }
        coverURL = url
        if let cached = cache[url] { return apply(cached) }
        guard let address = URL(string: url), address.scheme == "https" else { return }
        Task {
            // One retry, a few seconds later, if the first download fails.
            for attempt in 0..<2 {
                if attempt > 0 { try? await Task.sleep(for: .seconds(4)) }
                guard coverURL == url else { return }
                if let (data, response) = try? await URLSession.shared.data(from: address),
                   (response as? HTTPURLResponse)?.statusCode == 200,
                   let found = await ShowColors.find(in: data)
                {
                    cache[url] = found
                    if coverURL == url { apply(found) }
                    return
                }
            }
        }
    }

    private func apply(_ found: ShowColors) {
        guard found != colors else { return }
        colors = found
        send(found)
    }

    private func send(_ c: ShowColors) {
        let js = "window.__srEnhance && window.__srEnhance.setColors('\(c.background.triplet)','\(c.accent.triplet)','\(c.link.triplet)');"
        webView?.evaluateJavaScript(js, completionHandler: nil)
        // Overscroll and loading areas match the page's new color.
        let color = c.background.uiColor
        webView?.backgroundColor = color
        webView?.scrollView.backgroundColor = color
    }

    private func sendGlass() {
        let on = !UIAccessibility.isReduceTransparencyEnabled
        webView?.evaluateJavaScript("window.__srEnhance && window.__srEnhance.setGlass(\(on));", completionHandler: nil)
    }

    // MARK: Song search

    /// Plays the show from the chosen song (the page's own "pick up where you left off").
    func play(_ result: SongResult) {
        searchOpen = false
        guard let literal = try? JSONEncoder().encode(result.path).base64EncodedString() else { return }
        let start = max(0, result.start)
        let js = "(function(p){p=JSON.parse(atob(p));var f=window.__soulectionFavorites;if(f&&f.playAt){f.playAt(p,\(start));}})('\(literal)')"
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }

    /// Plays the song as soon as the current song ends (the sheet stays open).
    func playNext(_ result: SongResult) {
        var song: [String: Any] = [
            "song": result.song, "artist": result.artist, "show": result.show,
            "cover": result.cover, "path": result.path, "start": max(0, result.start),
        ]
        if let end = result.end { song["end"] = end }
        guard let data = try? JSONSerialization.data(withJSONObject: song) else { return }
        let literal = data.base64EncodedString()
        let js = "(function(p){p=JSON.parse(decodeURIComponent(escape(atob(p))));var f=window.__soulectionFavorites;if(f&&f.playNext){f.playNext(p);}})('\(literal)')"
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }
}

// MARK: - Show colors

/// A dark background color and an accent from a show's cover. The background is dark enough
/// that every text grey reads at 4.5:1 on it; the accent stands out from it at 3:1 or more;
/// `link` is the site's blue (tracklist times), lightened just enough to read at 4.5:1 on it.
struct ShowColors: Equatable, Sendable {
    let background: Theme.RGB
    let accent: Theme.RGB
    let link: Theme.RGB

    /// Finds the colors of an image (JPEG, PNG or WebP), off the main thread.
    static func find(in data: Data) async -> ShowColors? {
        #if canImport(AppCore)
        return await Task.detached(priority: .utility) { () -> ShowColors? in
            guard let colors = try? imagePalette(bytes: data, count: 8), !colors.isEmpty else { return nil }
            return pick(colors.map { Theme.RGB(Int($0.r), Int($0.g), Int($0.b)) })
        }.value
        #else
        return nil
        #endif
    }

    /// Background: a deep tint of the cover's main *colorful* color, not its most common one
    /// (on dark covers that's near-black, which made the app black). It keeps the color's hue
    /// and some of its richness and is made dark only to a set level (luminance about 0.02):
    /// dark enough that the muted text grey reads at 4.5:1 or better, light enough that the
    /// tint shows (navy, plum, rust). A cover with no real color gets the usual dark grey.
    /// Accent: the most colorful of the cover's colors, lightened until it stands out from the
    /// background at 3:1; the site's orange when the cover is all greys.
    static func pick(_ colors: [Theme.RGB]) -> ShowColors? {
        guard !colors.isEmpty else { return nil }
        var background = Theme.bgRGB
        // The most common colors first (as the palette comes); the first with a real hue wins.
        if let base = colors.prefix(5).first(where: { $0.saturation >= 0.25 && max($0.r, $0.g, $0.b) >= 40 }) {
            background = base.deepTint()
        }
        var accent = Theme.progressRGB
        let colorful = colors.filter { $0.saturation > 0.3 }.sorted { $0.saturation > $1.saturation }
        search: for color in colorful {
            for amount in stride(from: 0.0, through: 0.8, by: 0.1) {
                let candidate = color.lightened(amount)
                if candidate.contrast(with: background) >= 3 {
                    accent = candidate
                    break search
                }
            }
        }
        return ShowColors(background: background, accent: accent, link: Theme.readableLink(on: background))
    }
}

// MARK: - Tracklists

struct TrackShow: Codable, Equatable {
    var path: String
    var title: String
    var cover: String
    var tracks: [Track]

    struct Track: Codable, Equatable {
        var start: Double
        var artist: String
        var song: String
    }
}

struct SongResult: Identifiable, Equatable {
    let id: String
    let song: String
    let artist: String
    let show: String
    let cover: String
    let path: String
    let start: Double
    /// Where the next song starts (nil for the last song): Play next stops here.
    var end: Double? = nil

    var time: String {
        let s = Int(start)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Every tracklist seen, kept in the app (Application Support/tracklists.json), and the search
/// index built from them.
@MainActor
@Observable
final class TrackLibrary {
    private(set) var showCount = 0
    @ObservationIgnored private var shows: [String: TrackShow] = [:]
    @ObservationIgnored private var songs: [String: SongResult] = [:]
    #if canImport(AppCore)
    @ObservationIgnored private var index = SearchIndex()
    #endif

    private static var fileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("tracklists.json")
    }

    init() {
        if let url = Self.fileURL, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: TrackShow].self, from: data)
        {
            shows = saved
        }
        rebuild()
    }

    /// Adds or updates a show's tracklist (ignored when nothing changed).
    func add(_ show: TrackShow) {
        guard show.path.hasPrefix("/episodes/"), !show.tracks.isEmpty, shows[show.path] != show else { return }
        shows[show.path] = show
        rebuild()
        save()
    }

    func search(_ query: String, limit: Int = 100) -> [SongResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        #if canImport(AppCore)
        return index.search(query: q, limit: UInt32(limit)).compactMap { songs[$0.id] }
        #else
        let words = q.lowercased().split(separator: " ")
        return songs.values
            .filter { r in
                let text = "\(r.artist) \(r.song) \(r.show)".lowercased()
                return words.allSatisfy { text.contains($0) }
            }
            .sorted { $0.path == $1.path ? $0.start < $1.start : $0.path > $1.path }
            .prefix(limit)
            .map { $0 }
        #endif
    }

    private func rebuild() {
        songs = [:]
        #if canImport(AppCore)
        index = SearchIndex()
        #endif
        for show in shows.values {
            let ordered = show.tracks.sorted { $0.start < $1.start }
            for (i, track) in ordered.enumerated() where !track.song.isEmpty {
                let next = ordered[(i + 1)...].first { $0.start > track.start }
                let result = SongResult(
                    id: "\(show.path)#\(Int(track.start))",
                    song: track.song, artist: track.artist, show: show.title,
                    cover: show.cover, path: show.path, start: track.start, end: next?.start
                )
                songs[result.id] = result
                #if canImport(AppCore)
                index.add(id: result.id, text: "\(track.artist) \(track.song) \(show.title)")
                #endif
            }
        }
        showCount = shows.count
    }

    private func save() {
        guard let url = Self.fileURL, let data = try? JSONEncoder().encode(shows) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Page bridge

/// Messages from EnhanceScript: `webkit.messageHandlers.soulectionEnhance.postMessage({op, ...})`
/// with op "ready" (page loaded), "cover" (with `url`: the playing show's cover), "show" (with
/// `path`, `title`, `cover`, `tracks`: a tracklist on screen or playing) or "songSearch" (open
/// the Songs search).
@MainActor
final class EnhanceBridge: NSObject, WKScriptMessageHandler {
    static let name = "soulectionEnhance"
    weak var enhance: Enhance?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let host = message.frameInfo.securityOrigin.host.lowercased()
        guard message.frameInfo.isMainFrame,
              host == "soulection.com" || host.hasSuffix(".soulection.com"),
              let body = message.body as? [String: Any],
              let op = body["op"] as? String,
              let enhance
        else { return }
        if let view = message.webView { enhance.webView = view }
        switch op {
        case "ready":
            enhance.pageReady()
        case "cover":
            if let url = body["url"] as? String { enhance.coverChanged(url) }
        case "show":
            if let show = Self.show(from: body) { enhance.library.add(show) }
        case "songSearch":
            enhance.searchOpen = true
        default:
            break
        }
    }

    private static func show(from body: [String: Any]) -> TrackShow? {
        guard let path = body["path"] as? String, let list = body["tracks"] as? [[String: Any]] else { return nil }
        let tracks = list.prefix(500).compactMap { t -> TrackShow.Track? in
            guard let start = (t["start"] as? NSNumber)?.doubleValue, start.isFinite, start >= 0 else { return nil }
            let song = String((t["song"] as? String ?? "").prefix(300))
            let artist = String((t["artist"] as? String ?? "").prefix(300))
            return TrackShow.Track(start: start, artist: artist, song: song)
        }
        return TrackShow(
            path: String(path.prefix(300)),
            title: String((body["title"] as? String ?? "").prefix(200)),
            cover: String((body["cover"] as? String ?? "").prefix(1000)),
            tracks: tracks
        )
    }
}
