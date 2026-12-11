import SwiftUI

/// Songs search: finds a song or artist across the tracklists of every show you've opened or
/// played, and plays that show from that song. A native sheet, so on iOS 26 it's real Liquid
/// Glass; its rows use the app's Theme.
struct SongSearchView: View {
    let enhance: Enhance
    @State private var query = ""
    @State private var results: [SongResult] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    hint
                } else if results.isEmpty {
                    Text("No songs found for \u{201C}\(query)\u{201D} in the shows you've opened.")
                        .foregroundStyle(Theme.muted)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(results) { result in
                        Button { enhance.play(result) } label: { row(result) }
                            .listRowBackground(Color.clear)
                            .accessibilityHint("Plays \(result.show) from this song")
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Song or artist")
            .onChange(of: query) { _, new in results = enhance.library.search(new) }
            .navigationTitle("Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(.white)
        .presentationDetents([.large])
        .presentationBackground(searchBackground)
    }

    /// Glass on iOS 26 (the sheet's own material shows through), the app's dark color before.
    private var searchBackground: AnyShapeStyle {
        if #available(iOS 26, *) {
            return AnyShapeStyle(Theme.background.opacity(0.55))
        }
        return AnyShapeStyle(Theme.background)
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Search every tracklist")
                .font(.headline)
                .foregroundStyle(.white)
            Text(enhance.library.showCount == 0
                 ? "Open or play a show and its songs show up here."
                 : "Songs from the \(enhance.library.showCount) \(enhance.library.showCount == 1 ? "show" : "shows") you've opened or played. Tap one to play the show from that song.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func row(_ r: SongResult) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: r.cover)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Theme.border
            }
            .frame(width: 44, height: 44)
            .clipShape(.rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.1)))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(r.song)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if !r.artist.isEmpty {
                    Text(r.artist)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                }
                Text("\(r.show) \u{00B7} \(r.time)")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "play.fill")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
    }
}
