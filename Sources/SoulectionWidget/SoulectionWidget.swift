import SwiftUI
import WidgetKit

/// The Now Playing widget (Home Screen, medium size): the show's cover, the song, the artist
/// and the show, with a play/pause button. The app writes what's playing into the shared App
/// Group (see WidgetShare.swift in the app) and asks the widget to refresh whenever it changes.
/// The button opens soulectionradio://playpause, which the app turns into play or pause.

private let appGroup = "group.com.hotwheelz3000.SoulectionRadio"

struct NowEntry: TimelineEntry {
    let date: Date
    let song: String
    let artist: String
    let show: String
    let playing: Bool
    let cover: Data?
    /// False when the App Group isn't there (the signing dropped it): the widget can't see
    /// what the app plays, and says so.
    let linked: Bool

    static let sample = NowEntry(
        date: .now, song: "Song title", artist: "Artist", show: "Soulection Radio Show #754",
        playing: true, cover: nil, linked: true
    )
}

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        let entry = load()
        completion(context.isPreview && entry.song.isEmpty ? .sample : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        // The app asks for a refresh whenever the song changes or the music starts or stops.
        completion(Timeline(entries: [load()], policy: .never))
    }

    private func load() -> NowEntry {
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        let defaults = UserDefaults(suiteName: appGroup)
        let cover = container.flatMap { try? Data(contentsOf: $0.appendingPathComponent("widget-cover.jpg")) }
        return NowEntry(
            date: .now,
            song: defaults?.string(forKey: "song") ?? "",
            artist: defaults?.string(forKey: "artist") ?? "",
            show: defaults?.string(forKey: "show") ?? "",
            playing: defaults?.bool(forKey: "playing") ?? false,
            cover: cover,
            linked: container != nil
        )
    }
}

struct NowPlayingView: View {
    let entry: NowEntry

    private var title: String {
        if !entry.linked { return "Can’t see the app (no App Group)" }
        return entry.song.isEmpty ? "Nothing playing" : entry.song
    }

    var body: some View {
        HStack(spacing: 14) {
            cover
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.show.isEmpty ? "Soulection Radio" : entry.show)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !entry.artist.isEmpty {
                    Text(entry.artist)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Link(destination: URL(string: "soulectionradio://playpause")!) {
                Image(systemName: entry.playing ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(.white))
            }
            .accessibilityLabel(entry.playing ? "Pause" : "Play")
        }
        .containerBackground(for: .widget) { Color(red: 0.07, green: 0.07, blue: 0.08) }
        .widgetURL(URL(string: "soulectionradio://open"))
    }

    @ViewBuilder private var cover: some View {
        if let data = entry.cover, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(1, contentMode: .fill)
                .frame(width: 92, height: 92)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.1))
                .frame(width: 92, height: 92)
                .overlay(Image(systemName: "music.note").font(.title).foregroundStyle(.white.opacity(0.5)))
        }
    }
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: NowProvider()) { entry in
            NowPlayingView(entry: entry)
        }
        .configurationDisplayName("Now Playing")
        .description("The song playing in Soulection Radio, with play and pause.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct SoulectionWidgets: WidgetBundle {
    var body: some Widget { NowPlayingWidget() }
}
