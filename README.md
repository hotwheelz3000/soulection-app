# Soulection Radio (Unofficial)

An unofficial iPhone and iPad app for [Soulection Radio](https://radio.soulection.com/). It's the same site you'd open in Safari, as a real app on your home screen: it keeps playing with the screen off and adds likes, listening history, playlists, a sleep timer, a random show button and an endless Mixtape.

> **Unofficial fan project.** Not affiliated with, endorsed by or connected to Soulection. The app shows the official site; all shows, music, names and artwork belong to Soulection and the artists. No ads, accounts or tracking.

## Download

**Stable:** [SoulectionRadio-5.4.ipa](https://github.com/hotwheelz3000/soulection-app/releases/download/v5.4/SoulectionRadio-5.4.ipa), a tested build whose link never changes. A version tag (`v5.4`), or running the build by hand with "stable" set to one, publishes one.

**Newest build:** **[Download Soulection Radio](https://github.com/hotwheelz3000/soulection-app/releases/latest)**: open the link, then tap the `.ipa` file under **Assets** (named with the version and build, e.g. `SoulectionRadio-5.0-24.ipa`; the first build of a version has no build number).

The link always has the newest build. Each build has its own file name, so downloads never clash.

## How to install

The app isn't on the App Store, so you install it yourself (iOS 17 or later):

1. **Download the `.ipa`** from the link above.
2. **Install it** with [Sideloadly](https://sideloadly.io) (Mac or Windows), [AltStore](https://altstore.io) or a signing service such as Signulous.
3. **Trust it:** Settings → General → VPN & Device Management → your Apple ID → **Trust**. If iOS asks, turn on **Developer Mode** in Settings → Privacy & Security and restart.

With a free Apple ID the app stops opening after 7 days; install it again the same way. Your likes and history stay.

## What it does

**Listening**
- **Plays with the screen off,** and doesn't stop other audio when you open it.
- **Lock screen and Dynamic Island** show the song, artist and cover; next / previous jump between songs in the show.
- **Big player:** tap the player at the bottom, or swipe it up (from the player or its tab). Big artwork, a draggable progress bar, previous / play / next, a heart, the sleep timer and AirPlay. **Playing from** opens the show's page. Swipe down to close; if it's open when you leave the app, it's still open when you come back.
- **Songs search:** in the Likes panel, tap **Songs** to find a song or artist in the tracklists of every show you've opened or played (small typos still match). Tap a result to play that show from that song.
- **Now Playing widget:** a medium Home Screen widget (the show's cover, song, artist, show and a play/pause button). The app shares what's playing through an App Group (`group.com.hotwheelz3000.SoulectionRadio`, in `SoulectionRadio.entitlements` and `SoulectionWidget.entitlements`); the widget code is in `Sources/SoulectionWidget`. Its button opens `soulectionradio://playpause`. If the signing drops the App Group, the widget says so. When the version changes, change it in `SoulectionWidget-Info.plist` too (the workflow copies it on build anyway).
- **Show colors:** the whole app takes its colors from the playing show's cover (page, tracklists, outlines, players, progress bars; the blue times brighten to stay readable). Every bar and panel is solid (no glass since 5.5).
- **Up Next:** the songs coming up (in Likes, History or Mixtape) or the show's songs. Tap one to play it, or its heart to like it.
- **Play next:** like YouTube Music, swipe a song right in Up Next, a show's song list or Songs search and it plays when the current song ends (newest first). Queued songs wait in Up Next under "Playing next"; swipe one left to take it out. Up Next keeps the rest of the show (or Likes / History / Mixtape) below them, and that picks up where it was afterwards. (VoiceOver gets a Play next button on each song.)
- **Repeat:** the button right of Next in the big player: off, Repeat all (the show or list starts over), Repeat one (the song loops).
- **Mixtape kinds:** press and hold the cassette for Random or Smart (songs related to your Likes, picked by the Rust core from the tracklists the app has seen).
- **Swipe to skip:** swipe the mini player left for the next song, right for the one before. (VoiceOver gets Previous / Next buttons.) The back button in the big player restarts the song first, like Spotify.
- **Where you left off:** after the app is closed, it opens with the last song in the mini player, paused at the same spot (Mixtape and playlists too). Tap play to carry on.
- **Starting a show:** the Soulection logo spins in the play button until the sound starts.
- **The playing song is marked** in a show's tracklist with small moving bars.
- **Smooth switches between shows:** with the app open, the volume dips at the end of a song and comes back up on the next one.
- **Phone calls:** the music pauses for a call and comes back after.
- **Works on iPad:** panels and the big player stay at a comfortable width in the middle of the screen.

**Likes and History**
- **Heart any song** in a tracklist or either player. Likes are kept in the app.
- **Likes and History** (the heart at the top): search, swipe left to remove, tap a cover to open its show at that song.
- **⋯ More:** share a song, or open it on Spotify or Apple Music.
- **Play them as a playlist:** **Play in order**, **Shuffle**, or tap a song to start there, across shows and with the screen off.
- **Continue listening:** at the top of History, the shows you were in the middle of. Tap one to pick it back up where you left off.
- **History** keeps your last 500 songs; **Clear** asks twice and offers to export first.

**Extras**
- **Random show:** the dice plays a random show from the start, right where you are.
- **Mixtape:** endless random songs, each from a different show. Each one goes into Likes and History; remove any you don't want.
- **Sleep timer:** 5, 15 or 30 minutes, 1 hour, end of song, end of show or your own time, with **+5 min** while it runs. The music fades out, even with the screen off.
- **New show notifications,** plus a **NEW** label on new shows until you open them. For alerts while the app is closed, keep Background App Refresh on and don't swipe the app away (iOS decides when it checks).
- **Welcome player:** "This is Soulection Radio." Its play button starts the newest show.
- **Top bar** on every page, on one line with the site's search box: Back, Forward and Home on the left; Likes, dice, Mixtape, sleep timer and Help (**?**) on the right. Press and hold an icon for its name. On pages without a search box, a Search button takes you to it.
- **Tidier iPhone home page:** the Trending tracks row is hidden, so Featured episodes lead straight into All episodes.

**Backup**
- **On this iPhone, always:** `Soulection Radio Backup.json` in Files → **On My iPhone → Soulection**, updated after every change. Nothing to set up; it survives updates but not deleting the app.
- **iCloud Drive (by hand):** in Likes, tap **Save a copy**, pick a folder in iCloud Drive and tap **Save** (Replace if it asks). The app reminds you every so often. Nothing stays linked: on this phone iOS won't let the app keep writing to a file outside it, so there's nothing to reconnect.
- **After a reinstall,** tap **Pick my backup** and tap your backup file. Your songs come back.
- **What's in it:** Likes, History and Continue listening.
- **Export / Import** for one-off copies.

**Accessibility**
- The app's own screens aim for **WCAG 2.2 AA**: 4.5:1 contrast, VoiceOver labels, a tap alternative for every swipe, and full keyboard use (Escape closes panels).
- **Reduce Motion** turns off the app's movement: buttons dim instead of shrinking when pressed, and loading shows as a dimmed button instead of a spin. VoiceOver announces song changes and messages.
- **Voice Control:** the app's controls are named by the words on screen, and closing a panel puts focus back on the button that opened it.

## Known limits

- **It depends on Soulection's website.** If the site changes, extras like song names, hearts or playlists may break until the app is updated. Playback keeps working.
- **Shows without song times:** some older shows list every song at 00:00:00, so the app can't tell which song is playing in them.
- **Screen-off switching** (Likes, History, Mixtape) loads the next show ahead and switches a moment early, so a song's last second or two may be cut.
- **Free Apple ID:** reinstall every 7 days.

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/hotwheelz3000/soulection-app/issues) with the version from the bottom of the help window (**?**). A screenshot or screen recording helps a lot.

## How it was made

I'm a beginner developer. I built this by describing what I wanted to Claude Code, testing each build on my iPhone and sending back screenshots and recordings of anything that felt off. I never wrote the code by hand or opened Xcode.

- **No Xcode, no Mac of my own.** The app is a Swift package built with [xtool](https://xtool.sh). Every push to `main` runs a GitHub Actions workflow on a macOS runner that builds an unsigned `.ipa` and publishes it as the latest release.
- **A web view plus injected JavaScript.** The app loads the real site in a `WKWebView`. Lock-screen info runs both on the page (working out the song from the tracklist) and inside the SoundCloud player frame. Switching shows works like a relay: the next show starts muted next to the current one and takes over, so the sound never stops and iOS keeps the app running.
- **Native where it matters.** Likes, history, backups and the sleep timer run in Swift, so they survive the website's data being cleared and keep working with the screen locked.
- **Tested before the phone.** Each feature was checked in headless Chromium against a mock of the site (with an axe-core accessibility check), then on the iPhone.

## For developers

- **Code** (`Sources/SoulectionRadio/`):
  - `FavoritesScript.swift`: the injected JavaScript for hearts, Likes/History, playlists and the player relay, both players, Up Next, the sleep timer, dice, Mixtape, Continue listening, help and the welcome screen.
  - `NowPlayingScript.swift`: lock-screen info and track buttons, on the page and inside the player frames.
  - `Favorites.swift`: storage for likes and history, backups (on the iPhone and iCloud Drive), Export/Import, the sleep timer, the volume dip, AirPlay, sharing and Spotify/Apple Music links.
  - `EnhanceScript.swift`: show colors and tracklist collection on the page. `Enhancements.swift`: show colors (found by the Rust core), the saved tracklists and their search index. `SongSearchView.swift`: the Songs search screen. `Theme.swift`: the app's colors, corners and font, used by the native screens and the injected scripts.
  - `WebView.swift`: the web view and its layout fixes. `NewShows.swift`: new-show notifications. `SoulectionRadioApp.swift`: audio setup. `ContentView.swift` / `PageAppearance.swift`: the screen and background color. `BuildInfo.swift`: the version shown in Help (written by the workflow).
- **Settings:** `xtool.yml` (name, bundle ID, icon) and `SoulectionRadio-Info.plist` (home screen name, version, background audio, file sharing). Icon: `Resources/AppIcon.png`.
- **Releases:** the title uses `CFBundleShortVersionString`, and the notes come from `RELEASE_NOTES.md`. Change both for a new version.
- **Rust core** (`rust/`): finds a cover's main colors and powers the Songs search. The workflow tests it (`cargo test`, Clippy), builds it for iPhone and writes its Swift bindings (`Sources/AppCore`, not committed).
- **Build:** every push builds; only `main` publishes the release. Or run `xtool dev build --ipa` locally (with no Rust bindings it builds without show colors).
- **Claude Code skills** in `.claude/skills/`: xtool notes, mock testing (`ios-app-testing`), the release flow, fresh-eyes review, documentation audit, the pre-release check and CI fixes (`prbuddy`).

## Updates

- **Update feed:** each release also has `source.json`, an AltStore-format source. Add this URL in a sideloading app that supports sources to see new builds as updates:

```
https://github.com/hotwheelz3000/soulection-app/releases/download/latest/source.json
```

## Checks before each build

- **JavaScript check:** `scripts/check-js.py` runs `node --check` on every script held in a Swift multi-line string. A syntax error stops the build and points at the Swift file and line.
- **Mock tests:** `scripts/mock-test.py` runs the page script in Chrome against a fake episode page and a fake player and checks Play next, Repeat one and all, and the close X on messages. They run in every build; a failure stops it.
- **Dependabot:** `.github/dependabot.yml` opens a pull request each week when the build's GitHub Actions or Rust packages have updates. Merge it to update.
