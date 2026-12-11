import Foundation

/// Glass, show colors and tracklist collection for the page (5.3).
///
/// - Glass: the app's top bar, the mini players, the Likes sheet and notes get a Liquid
///   Glass look (a tinted, blurred, see-through material with a light edge). It's drawn by
///   the page, so it's CSS glass in Apple's style; it turns solid when "Reduce
///   Transparency" is on (the app tells the page, `setGlass`).
/// - Show colors: `--sr-art` (a dark color from the playing show's cover) tints the glass,
///   the full player and its Songs list; `--sr-accent` colors the progress bars. Both
///   change smoothly between shows (instantly with Reduce Motion). The app finds the colors
///   (Enhance, with the Rust core) and sends them with `setColors`.
/// - Tracklists: every couple of seconds, the tracklist on screen (an episode page) and the
///   one playing are sent to the app for the Songs search, each only when it changed; so is
///   the playing show's cover.
enum EnhanceScript {
    static let source = #"""
        (function () {
          if (window.__srEnhance) return;
          if (window !== window.top || !/^https:\/\/([a-z0-9-]+\.)*soulection\.com$/i.test(location.origin)) return;

          function post(msg) {
            try { window.webkit.messageHandlers.soulectionEnhance.postMessage(msg); } catch (e) {}
          }

          var GLASS = 'color-mix(in srgb, var(--sr-art) 72%, transparent)';
          var CSS = [
            '@property --sr-art{syntax:"<color>";inherits:true;initial-value:\#(Theme.CSS.bg)}',
            '@property --sr-accent{syntax:"<color>";inherits:true;initial-value:\#(Theme.CSS.progress)}',
            ':root{--sr-art:\#(Theme.CSS.bg);--sr-accent:\#(Theme.CSS.progress);transition:--sr-art .9s ease,--sr-accent .9s ease}',
            '@media (prefers-reduced-motion: reduce){:root{transition:none}}',

            // Surfaces: the show's color, solid (Reduce Transparency) or as glass.
            '.sr-appbar:not(.sr-appbar-hold),.sr-ready,.sr-sheet,.sr-note,.sr-glass-mini{background:var(--sr-art) !important;transition:background-color .9s ease}',
            'html.sr-glass .sr-appbar:not(.sr-appbar-hold),html.sr-glass .sr-ready,html.sr-glass .sr-sheet,html.sr-glass .sr-note,html.sr-glass .sr-glass-mini{' +
              'background:' + GLASS + ' !important;' +
              '-webkit-backdrop-filter:blur(24px) saturate(180%);backdrop-filter:blur(24px) saturate(180%);' +
              'border-color:rgba(255,255,255,.12) !important}',
            // The light edge: a bright line along the top, like light catching the rim of glass.
            'html.sr-glass .sr-ready,html.sr-glass .sr-note,html.sr-glass .sr-glass-mini{box-shadow:inset 0 1px 0 rgba(255,255,255,.18),0 10px 30px rgba(0,0,0,.35) !important}',
            // The mini players sit on the bottom of the screen: no line there, so they run
            // flush into the screen's edge.
            '.sr-ready,.sr-glass-mini{border-bottom-color:transparent !important}',
            'html.sr-glass .sr-sheet{box-shadow:inset 0 1px 0 rgba(255,255,255,.18),0 -10px 30px rgba(0,0,0,.35) !important;border-radius:\#(Theme.CSS.glassRadius) \#(Theme.CSS.glassRadius) 0 0 !important}',
            'html.sr-glass .sr-appbar:not(.sr-appbar-hold){box-shadow:inset 0 -1px 0 rgba(255,255,255,.08) !important;border-bottom-color:transparent !important}',
            'html.sr-glass .sr-note{border-radius:\#(Theme.CSS.glassRadius) !important}',
            // Buttons and the search box on glass: a lighter glass of their own.
            'html.sr-glass .sr-sheet .sr-btn,html.sr-glass .sr-note .sr-btn,html.sr-glass .sr-sheet .sr-search{background:rgba(255,255,255,.08) !important;border-color:rgba(255,255,255,.12) !important}',

            // Full player: the show's color behind the blurred cover.
            '.sr-np{background:var(--sr-art) !important;transition:background-color .9s ease}',
            '.sr-np-bg::after{background:linear-gradient(180deg,color-mix(in srgb,var(--sr-art) 20%,transparent) 0%,color-mix(in srgb,var(--sr-art) 85%,transparent) 55%,var(--sr-art) 100%) !important}',
            '.sr-np-songs{background:var(--sr-art) !important}',
            'html.sr-glass .sr-np-songs{background:' + GLASS + ' !important;-webkit-backdrop-filter:blur(30px) saturate(180%);backdrop-filter:blur(30px) saturate(180%)}',

            // Progress: the show's accent.
            '.sr-np-fill,.sr-np-knob,.sr-ready-knob,.sr-mo-fill,.sr-mo-knob{background:var(--sr-accent) !important}'
          ].join('\n');

          function addStyle() {
            if (document.getElementById('sr-enhance-style')) return true;
            var parent = document.head || document.documentElement;
            if (!parent) return false;
            var s = document.createElement('style');
            s.id = 'sr-enhance-style';
            s.textContent = CSS;
            parent.appendChild(s);
            return true;
          }
          addStyle();

          // The site's own mini player: the fixed card around the playback slider.
          function siteMini() {
            var slider = document.querySelector('[role="slider"][aria-valuenow]');
            for (var e = slider; e && e !== document.body; e = e.parentElement) {
              if (e.querySelector('img') && /\bfixed\b/.test(e.className || '')) return e;
            }
            return null;
          }

          function same(a, b) { return JSON.stringify(a) === JSON.stringify(b); }
          var sentShows = {};
          var sentCover = '';

          // `from` keeps the page's and the player's copies apart, so the two (which can word a
          // song slightly differently) don't keep replacing each other.
          function sendShow(show, from) {
            if (!show || !show.path || !show.tracks || !show.tracks.length) return;
            show.path = show.path.replace(/\/$/, '');
            var key = from + show.path;
            if (same(sentShows[key], show)) return;
            sentShows[key] = show;
            post({ op: 'show', path: show.path, title: show.title || '', cover: show.cover || '', tracks: show.tracks });
          }

          var glassOn = true; // until the app says otherwise (Reduce Transparency)
          var art = null;     // [art, accent] from the app
          // Applied again on each tick, in case the page swapped its root element.
          function applyRoot() {
            var root = document.documentElement;
            if (!root) return;
            if (root.classList.contains('sr-glass') !== glassOn) root.classList.toggle('sr-glass', glassOn);
            if (art && root.style.getPropertyValue('--sr-art') !== 'rgb(' + art[0] + ')') {
              root.style.setProperty('--sr-art', 'rgb(' + art[0] + ')');
              root.style.setProperty('--sr-accent', 'rgb(' + art[1] + ')');
            }
          }

          function tick() {
            addStyle();
            applyRoot();
            if (document.hidden) return;
            var mini = siteMini();
            if (mini && !mini.classList.contains('sr-glass-mini')) mini.classList.add('sr-glass-mini');

            var fav = window.__soulectionFavorites;
            if (fav && fav.pageTracklist) {
              try { sendShow(fav.pageTracklist(), 'page:'); } catch (e) {}
            }
            var np = window.__soulectionNowPlaying;
            var st = null;
            try { st = np && np.state ? np.state() : null; } catch (e) {}
            if (st && st.episodeURL && st.tracks && st.tracks.length) {
              sendShow({
                path: st.episodeURL,
                title: (st.show || (st.number ? 'Show #' + st.number : '')).split(' | ')[0],
                cover: st.cover || '',
                tracks: st.tracks
                  .filter(function (t) { return t.title && !/^\s*VO\b/i.test(t.artist || ''); })
                  .map(function (t) { return { start: t.start, artist: t.artist || '', song: t.title }; })
              }, 'player:');
            }
            var cover = st && st.cover ? st.cover : '';
            if (cover && cover !== sentCover && /^https:/.test(cover)) {
              sentCover = cover;
              post({ op: 'cover', url: cover });
            }
          }

          window.__srEnhance = {
            setColors: function (bg, accent) {
              var ok = /^\d{1,3},\d{1,3},\d{1,3}$/;
              if (!ok.test(bg) || !ok.test(accent)) return;
              art = [bg, accent];
              applyRoot();
            },
            setGlass: function (on) {
              glassOn = !!on;
              applyRoot();
            }
          };
          applyRoot();

          setInterval(tick, 2000);
          document.addEventListener('visibilitychange', function () { if (!document.hidden) tick(); });
          if (document.readyState === 'loading') {
            document.addEventListener('DOMContentLoaded', function () { tick(); post({ op: 'ready' }); });
          } else {
            tick();
            post({ op: 'ready' });
          }
        })();
        """#
}
