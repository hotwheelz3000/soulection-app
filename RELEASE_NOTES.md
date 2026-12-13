## Soulection Radio 5.3

- **Repeat.** A repeat button to the right of Next in the big player, like YouTube Music: tap for Repeat all (a show starts over at its end; Likes and History start over after the last song), again for Repeat one (the song loops), again for off. It's remembered.
- **Smart Mixtape.** Press and hold the cassette to choose Random (songs from any show) or Smart (songs related to your Likes: by artists you like, and artists who play in the same shows). Smart gets better as you play more shows; until it knows about 20 shows and 10 Likes it plays random songs and tells you.
- **Typo-proof Songs search.** Small typos still find the song ("chloe timbalnd"). Exact matches come first.
- **Sharper show colors.** The app reads covers the way your eye does: white logos and dark edges no longer water down the colors, and the accent comes from the cover's real color (peach instead of grey on #754).
- **Fixes.** The big player no longer flickers for several seconds after it opens (every other frame showed it half open). The music carries on after a phone call, also a long one (then when you come back to the app, within half an hour). Closing the player from Up Next no longer shows the cover through the list, and there's no white box around Up Next's arrow after a tap. Up Next names the show ("From Show #754"). Up Next no longer flickers while music plays. Pressing back right after a queued song starts no longer leaves the music stopped behind the spinning logo. The welcome page and "?" list explain every feature.
- **Play next.** Like YouTube Music: swipe a song right in Up Next, in a show's song list or in Songs search, and it plays as soon as the song you're hearing ends. Swipe more and the newest goes first. They wait in Up Next under "Playing next" (swipe one left to take it out); skipping goes to them too. Up Next keeps the rest of the show (or Likes, History or Mixtape) under them, and afterwards that picks up where it was.
- **Liquid Glass.** The top bar, the mini player, the Likes panel and messages are see-through glass with a soft light edge, so the page shows through as you scroll. The mini player runs flush into the bottom of the screen. Turn on Reduce Transparency in Settings and the glass goes solid.
- **Show colors.** The whole app (the page, tracklists, glass, outlines, big player and progress bars) takes its color from the playing show's cover and changes smoothly when the show does. Dark covers get a deep tint of their main color (navy, plum, rust) instead of black. Text stays easy to read on every color, and the blue tracklist times brighten just enough to read on each one.
- **Songs search.** In the Likes panel, tap **Songs** and type in the search box at the top to search the tracklists of every show you've opened or played for a song or artist. Tap a result and the show plays from that song. It's in the "?" panel too.
- **Smoother big player.** Opening and closing the big player draws fewer frames' worth of work (the cover is scaled on the graphics chip, and the page is laid out once per frame), so it moves more smoothly at the same speed, and it always lands on the mini player at the bottom, even when the site rebuilds the mini player as it closes.
- **Top buttons stay put.** After the Likes panel had been open, a page without the site's search bar could take the top buttons (Back, Home, Likes, dice and the rest) with it, and they were missing when you went back. They now always come back to the top bar.

## Soulection Radio 5.2.2

- **The player really stays put now.** When music started from the resume card, the playing player came up a little shorter and then grew taller a moment later (and its times got bigger), so it jumped. It's now the full size from the first frame, and the resume card stays on top until the new one's cover has loaded, so there's no empty square either.

## Soulection Radio 5.2.1

- **The player stays put when music starts.** Tapping play on the "pick up where you left off" card used to empty the player for a moment and fill it back in. Now the card turns into the playing player in one step. Starting from the welcome card, its words cross-fade into the show's info, with no empty moment in between.

## Soulection Radio 5.2

**Feel**
- **Springier buttons:** a press shrinks quickly under your finger, then springs back with a tiny bounce. Even a very quick tap shows it.
- **Heart pop fixed:** liking a song plays a short pop again (it had been playing the song menu's bubble animation by mistake).
- **Same titles everywhere:** Sleep timer and Help ("How it works") now use the same title style as Likes, instead of small spaced-out capitals.

**Reduce Motion**
- With Reduce Motion on, buttons dim when pressed instead of shrinking, and the dice and Mixtape buttons dim while they load (they used to sit still with no sign anything was happening).

**iPad**
- Likes, Sleep timer and Help sit in the middle at a phone-like width instead of stretching across the whole screen.
- The big player keeps its cover and controls in a centered column, so Back and Next aren't out at the screen edges.

## Soulection Radio 5.1

**Accessibility**
- **Voice Control and VoiceOver:** the mini player, the songs in Likes and History, and "Playing from" in the big player are now named by the words you see on screen, so you can say what you see to tap them.
- **Focus comes back:** closing Likes, the sleep timer, Help or the big player puts VoiceOver (and the keyboard) back on the button that opened it, instead of leaving it on a hidden panel.
- **Escape with a keyboard** closes the big player's Share / Spotify / Apple Music row first, not the whole player.
- The mini player's small grab handle is skipped by VoiceOver (the player's text already opens the big player), so there's one stop instead of two.

**Battery and data**
- **Lighter while playing:** the app works out what's playing once per update instead of dozens of times, so it does less work every second.
- **Fewer repeat downloads for new-show alerts:** opening and leaving the app checks for new shows at most once every 10 minutes (iOS's own background checks still run every time).
- **Background checks finish cleanly** even when iOS runs out their time.

**Behind the scenes**
- Every build is now checked against a mock of the site first: playing, likes, Likes/History playlists (also across shows), the big player, dice, Mixtape, sleep timer, Help, back/forward and picking up where you left off, plus an accessibility scan of each panel.
- Updated the Claude Code skills in the repo.

## Soulection Radio 5.0

**New**
- **Picks up where you left off, like Spotify:** if the app was closed (by iOS or by you), it opens with the song you were on in the mini player, paused, at the same second. Tap play and it carries on: the show, or Likes, History or Mixtape with the same songs coming up.
- **Forward button** next to Back in the top bar: goes forward again after going back (dimmed when there's nowhere to go).
- **Backup on the iPhone, always:** Likes, History and Continue listening are saved in Files → On My iPhone → Soulection after every change. Nothing to set up.
- **Continue listening is backed up:** it's in the export file and the automatic backups, and comes back with an import or restore.
- **Top bar on every page:** where the site builds its top bar differently (show and song pages right now), the app's own bar covers it, with a Search button that opens the home page's search, ready to type.
- **Build numbers:** after the first build of a version, the download is named with its build number (e.g. `SoulectionRadio-5.0-24.ipa`) and Help shows "(build 24)".
- **New-show alerts more often:** the app asks iOS to check every 15 minutes, checks every 30 minutes while music plays in the background, and checks when you leave the app. Help explains the two settings that make alerts work when the app is closed.

**Fixes**
- **Top bar holds still between pages:** going back and forth no longer makes the buttons jump up under the clock for a moment.
- **Smoother long scrolls:** the list of shows loads the next batch about two screens early, so a fast scroll rarely stops on "Loading more episodes…". Covers coming up start loading right away, so they show sooner.
- **Dynamic Island keeps the cover:** in other apps it no longer falls back to a plain speaker icon when the song changes (the app now hands iOS the cover itself instead of a link to download).
- **Dice while a show plays** (also one started from its page): the new show takes over and stays; if it doesn't start, you get a message instead of nothing. The first tap is quicker too.
- **Timestamps** jump to their song again, and a long tap no longer selects text.
- **Search:** the top bar stays on one line after a search, with suggestions opening right under it.
- **iPhone home page:** the Trending tracks row is hidden; Featured episodes go straight into All episodes.
- **Back** works on the home page as soon as there's a page to go back to.
- **Swipe back** on the mini player always plays the song before (the big player's back button still restarts the song first).
- **No accidental resets:** pulling down at the top no longer reloads the page and stops the music. If the app opens without a connection, it retries by itself.
- **iCloud backup:** the reconnect reminder comes at most once a week, shows iOS's reason, and the app re-checks its link to the file after saving.
- **No shading** on a show card when a scroll starts on it.
- **Messages** are a little easier to read.
- **Cleanup:** old code removed; Likes, Sleep timer and Help share one panel, so all three close with the same smooth pull-down.

**Polish**
- **Buttons feel the same when pressed:** they all shrink slightly under your finger (before, some dimmed and the play button shrank a lot).
- **Easier to hit:** hearts, ⋯ and the big player's small icons have bigger invisible tap areas. They look the same.
- **Covers keep their edge:** a faint outline stops dark artwork blending into the black background.
- **Heart pops in** when you like a song.
- **Neater text** in Welcome and Help: titles split evenly across lines, and no single word left alone on the last line.
- With iOS **Reduce Motion** on, the press and heart animations are off.

## Soulection Radio 4.0

- **Continue listening:** in Likes (History tab), the shows you were in the middle of. Tap one to pick it back up where you were.
- **Dice while a show plays** switches like Mixtape: the new show starts muted next to the old one, then takes over. It never picks the show you're already hearing.
- **Big player:** opens by growing out of the mini player and closes back into it, without shaking. It stays open when you leave the app and come back, and swiping up to leave no longer opens it.
- **Up Next:** smooth scrolling, the arrow centred under the show name, long song names wrap.
- **Likes panel:** pulls down smoothly, closes with a flick, and has a line between History and Likes.
- **Backup through updates:** updating no longer turns backup off; **Reconnect** or **New backup** if iOS asks.
- **Feels more like an app:** the app's own screens can't be highlighted; less lag in Mixtape; the mini player always shows the song you're hearing; top bar buttons hold their spot between pages.

## Earlier versions

- **Up Next** in the big player: the songs coming up, or the show's songs. Tap one to play it, or its heart to like it.
- **Big player** slides up in one swipe and back down to close. **Swipe the mini player** to skip.
- **Starting a show:** the logo spins in the play button until the music starts.
- **Top bar** with the same buttons on every page: Back and Home on the left, your buttons on the right.
- **Dice** plays a random show right where you are. **Backup** turns on by saving one file; after a reinstall, pick that file.
