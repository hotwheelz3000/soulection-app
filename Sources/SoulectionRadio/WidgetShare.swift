import UIKit
import WidgetKit

/// Shares what's playing with the Now Playing widget (Sources/SoulectionWidget). The page
/// sends the song, artist, show, cover link and play state (bridge op "widget"); they're
/// written to the App Group both share, the cover is downloaded once per show (small, as a
/// file in the group's folder), and the widget is asked to refresh. If the App Group isn't
/// there (the signing dropped it), nothing is written and the widget says so.
@MainActor
enum WidgetShare {
    static let appGroup = "group.com.hotwheelz3000.SoulectionRadio"
    /// The widget's play/pause button opens soulectionradio://playpause; the app posts this.
    static let playPause = Notification.Name("SoulectionWidgetPlayPause")

    private static var lastKey = ""
    private static var lastCover = ""

    static func update(_ body: [String: Any]) {
        let song = body["song"] as? String ?? ""
        let artist = body["artist"] as? String ?? ""
        let show = body["show"] as? String ?? ""
        let cover = body["cover"] as? String ?? ""
        let playing = body["playing"] as? Bool ?? false
        let key = [song, artist, show, cover, playing ? "1" : "0"].joined(separator: "\u{1}")
        guard key != lastKey,
              let defaults = UserDefaults(suiteName: appGroup),
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        else { return }
        lastKey = key
        defaults.set(song, forKey: "song")
        defaults.set(artist, forKey: "artist")
        defaults.set(show, forKey: "show")
        defaults.set(playing, forKey: "playing")
        if cover != lastCover, let url = URL(string: cover), url.scheme == "https" {
            lastCover = cover
            let file = folder.appendingPathComponent("widget-cover.jpg")
            Task {
                guard let result = try? await URLSession.shared.data(from: url),
                      let small = shrink(result.0), cover == lastCover
                else { return }
                try? small.write(to: file, options: .atomic)
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Widgets only show small pictures: the cover at 300×300.
    private static func shrink(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let size = CGSize(width: 300, height: 300)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return small.jpegData(compressionQuality: 0.85)
    }
}
