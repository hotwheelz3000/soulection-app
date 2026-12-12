import SwiftUI
import UIKit

/// Songs search: finds a song or artist across the tracklists of every show you've opened or
/// played, and plays that show from that song. A native sheet, so on iOS 26 it's real Liquid
/// Glass; its rows use the app's Theme.
struct SongSearchView: View {
    let enhance: Enhance
    @State private var query = ""
    @State private var results: [SongResult] = []
    /// The song just queued with Play next, shown for a moment at the bottom.
    @State private var queued: String?
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                searchBox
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
                            // Swipe right: Play next (VoiceOver lists it as an action).
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    enhance.playNext(result)
                                    queued = result.song
                                } label: {
                                    Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
                                }
                                .tint(Theme.progressRGB.color)
                            }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: query) { _, new in results = enhance.library.search(new) }
            .navigationTitle("Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let queued {
                Text("Playing next: \(queued)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: .capsule)
                    .padding(.bottom, 16)
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: queued)
        .task(id: queued) {
            guard let current = queued else { return }
            UIAccessibility.post(notification: .announcement, argument: "Playing next: \(current)")
            try? await Task.sleep(for: .seconds(2))
            if queued == current { queued = nil }
        }
        .tint(.white)
        .presentationDetents([.large])
        .presentationBackground(searchBackground)
        .task {
            // After the sheet has slid up, so the keyboard comes up with it.
            try? await Task.sleep(for: .milliseconds(400))
            typing = true
        }
    }

    /// Glass on iOS 26 (the sheet's own material shows through), the app's dark color before.
    private var searchBackground: AnyShapeStyle {
        if #available(iOS 26, *) {
            return AnyShapeStyle(Theme.background.opacity(0.55))
        }
        return AnyShapeStyle(Theme.background)
    }

    /// The app's own search box (iOS doesn't always show its built-in one in a sheet): a glass
    /// pill at the top, ready to type in when the sheet opens.
    private var searchBox: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField("Song or artist", text: $query)
                .focused($typing)
                .foregroundStyle(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { typing = false }
            if !query.isEmpty {
                Button {
                    query = ""
                    typing = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.ultraThinMaterial, in: .capsule)
        .overlay(Capsule().stroke(.white.opacity(0.14)))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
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
