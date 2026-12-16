## Soulection Radio 5.5

- **Smoother big player.** Opening and closing the big player is now run by the phone's own animation engine (same look and speed), which stops the flicker some openings had: the cover floating over the page every other frame for a few seconds.
- **Closing fixed.** Closing no longer freezes for a moment and then skips ahead, and the covers behind the player no longer flash in while it shrinks.
- **No more Liquid Glass.** The top bar, mini player, panels, messages, Up Next and Songs search are solid now, in the show's color, so the covers behind no longer flash through them when the big player closes.
- **No outline on the mini player.** The thin line around the mini player is gone.
- **Show page scrolling fixed.** A swipe on the songs now always moves the page smoothly (the tracklist box no longer wiggles on its own), and the last song (and the bottom of every page) scrolls up above the mini player without the page snapping back. The tracklist looks the same.
- **Only the time plays a song.** In a show's tracklist, tap the time to play that song; tapping the artist or song title no longer does anything, so stray taps while scrolling don't jump the music. The heart and the Play next swipe work as before.
- **Tidier inside.** The leftover code from the old iCloud connection is gone (backup works as in 5.4: automatic on this iPhone, Save a copy for iCloud).

## Soulection Radio 5.4 (stable)

Everything since 5.2.2, tested and settled.

**New**
- **Play next.** Swipe a song right in Up Next, a show's song list or Songs search (or tap ••• on a song in Likes or History, then Play next), and it plays when the current song ends (newest first). Queued songs wait in Up Next under Playing next; swipe one left to take it out. Afterwards the show (or Likes, History or Mixtape) picks up where it was.
- **Repeat.** The button right of Next in the big player: Repeat all (a show starts over at its end; Likes and History after the last song), Repeat one (the song loops), or off. Remembered.
- **Smart Mixtape.** Press and hold the cassette to choose Random (songs from any show) or Smart (songs related to your Likes). Smart plays random songs until it knows about 20 shows and 10 Likes.
- **Songs search.** In Likes, tap Songs to search the tracklists of every show you've opened or played. Small typos still find the song.
- **Show colors and Liquid Glass.** The app takes its colors from the playing show's cover, read the way your eye sees it, and the top bar, mini player, panels and Up Next are glass. Reduce Transparency makes them solid.

**Better**
- **Simpler backup.** Your Likes and History are backed up on this iPhone after every change (Files → On My iPhone → Soulection), nothing to set up. For a copy in iCloud Drive, tap **Save a copy** in Likes now and then (the app reminds you). No more Reconnect: iOS on this phone won't let the app keep a link to a file in iCloud, so it doesn't try. Restore: tap Pick my backup, then your backup file.
- **Calls.** The music carries on after a phone call, also one you make; after a long call, when you come back to the app (within half an hour).
- **Every message that waits for an answer has a close X** (like the Mixtape choice).
- **The welcome page and "?" list explain every feature.**

**Fixed**
- The big player no longer flickers after it opens, Up Next no longer flickers while music plays, and closing the player from Up Next no longer shows the cover through the list.
- Pressing back right after a queued song starts no longer leaves the music stopped.
- No white box around Up Next's arrow after a tap; Up Next names the show.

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
