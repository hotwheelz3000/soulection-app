import Foundation

/// Glass, show colors and tracklist collection for the page (5.3).
///
/// - Glass: the app's top bar, the mini players, the Likes sheet and notes get a Liquid
///   Glass look (a tinted, blurred, see-through material with a light edge). It's drawn by
///   the page, so it's CSS glass in Apple's style; it turns solid when "Reduce
///   Transparency" is on (the app tells the page, `setGlass`).
/// - Show colors: `--sr-art` (a dark color from the playing show's cover) is the whole app's
///   background: the page, its cards and tracklist, the glass, the full player and its Songs
///   list, so the player shrinks into a page of the same color. `--sr-accent` colors the
///   progress bars; `--sr-link` is the site's blue (tracklist times), lightened for this
///   background so it reads at 4.5:1. All change smoothly between shows (instantly with
///   Reduce Motion). The app finds the colors (Enhance, with the Rust core) and sends them
///   with `setColors`. The page's own dark backgrounds and blue text are found by their
///   computed colors (marked `data-sr-art` / `data-sr-link`), each element once.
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
            '@property --sr-link{syntax:"<color>";inherits:true;initial-value:\#(Theme.CSS.link)}',
            // --sr-line: outlines, a lighter shade of the show's color so they stand out the same
            // on every color (the site's fixed grey vanished on some).
            ':root{--sr-art:\#(Theme.CSS.bg);--sr-accent:\#(Theme.CSS.progress);--sr-link:\#(Theme.CSS.link);' +
              '--sr-line:color-mix(in srgb,var(--sr-art) 80%,white);' +
              'transition:--sr-art .9s ease,--sr-accent .9s ease,--sr-link .9s ease}',

            // The site's own parts in the show's colors: the page and its dark backgrounds, the
            // site's blue lightened for it, and its outlines. (The app's own parts use these
            // colors directly: FavoritesScript's BG and BORDER.)
            'html,body,[data-sr-art]{background-color:var(--sr-art) !important}',
            '[data-sr-link]{color:var(--sr-link) !important}',
            '[data-sr-line]{border-color:var(--sr-line) !important}',
            '@media (prefers-reduced-motion: reduce){:root{transition:none}}',

            // Surfaces: the show's color, solid (Reduce Transparency) or as glass. The site's
            // mini player needs it set; the app's own surfaces already have it.
            '.sr-glass-mini{background:var(--sr-art) !important}',
            'html.sr-glass .sr-appbar:not(.sr-appbar-hold),html.sr-glass .sr-ready,html.sr-glass .sr-sheet,html.sr-glass .sr-note,html.sr-glass .sr-glass-mini{' +
              'background:' + GLASS + ' !important;' +
              '-webkit-backdrop-filter:blur(24px) saturate(180%);backdrop-filter:blur(24px) saturate(180%);' +
              'border-color:rgba(255,255,255,.12) !important}',
            // The light edge: a bright line along the top, like light catching the rim of glass.
            'html.sr-glass .sr-note{box-shadow:inset 0 1px 0 rgba(255,255,255,.18),0 10px 30px rgba(0,0,0,.35) !important}',
            // The mini players: the light top edge only, no shadow around them.
            'html.sr-glass .sr-ready,html.sr-glass .sr-glass-mini{box-shadow:inset 0 1px 0 rgba(255,255,255,.18) !important}',
            // The mini players sit on the bottom of the screen: no line there, so they run
            // flush into the screen's edge.
            '.sr-ready,.sr-glass-mini{border-bottom-color:transparent !important}',
            'html.sr-glass .sr-sheet{box-shadow:inset 0 1px 0 rgba(255,255,255,.18),0 -10px 30px rgba(0,0,0,.35) !important;border-radius:\#(Theme.CSS.glassRadius) \#(Theme.CSS.glassRadius) 0 0 !important}',
            'html.sr-glass .sr-appbar:not(.sr-appbar-hold){box-shadow:inset 0 -1px 0 rgba(255,255,255,.08) !important;border-bottom-color:transparent !important}',
            'html.sr-glass .sr-note{border-radius:\#(Theme.CSS.glassRadius) !important}',
            // Buttons and the search box on glass: a lighter glass of their own.
            'html.sr-glass .sr-sheet .sr-btn,html.sr-glass .sr-note .sr-btn,html.sr-glass .sr-sheet .sr-search{background:rgba(255,255,255,.08) !important;border-color:rgba(255,255,255,.12) !important}',

            // Full player: Up Next as glass.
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
          // (Never the copy inside the app's big player.)
          function siteMini() {
            var sliders = document.querySelectorAll('[role="slider"][aria-valuenow]');
            for (var i = 0; i < sliders.length; i++) {
              if (sliders[i].closest('.sr-np, .sr-fav-root')) continue;
              for (var e = sliders[i]; e && e !== document.body; e = e.parentElement) {
                if (e.querySelector('img') && /\bfixed\b/.test(e.className || '')) return e;
              }
            }
            return null;
          }

          // The page's own dark backgrounds (the site's grey) and blue text (tracklist times),
          // marked once each so the show's colors replace them. Only after the page changed.
          var SITE_BG = '\#(Theme.CSS.bg)'.replace(/\s/g, '');
          var SITE_LINK = '\#(Theme.CSS.siteLink)'.split(',').map(Number);
          var dirty = true;
          function nearLink(c) {
            var m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(c);
            if (!m) return false;
            // The site's blue, or any strong blue like it (its exact shade can vary).
            var r = +m[1], g = +m[2], b = +m[3];
            var near = Math.abs(r - SITE_LINK[0]) < 30 && Math.abs(g - SITE_LINK[1]) < 30 && Math.abs(b - SITE_LINK[2]) < 30;
            return near || (b >= 150 && b - r >= 90 && b - g >= 60);
          }
          // A visible border in a dark grey (the site's outline color).
          function darkLine(cs) {
            if (!(parseFloat(cs.borderTopWidth) || parseFloat(cs.borderBottomWidth) ||
                  parseFloat(cs.borderLeftWidth) || parseFloat(cs.borderRightWidth))) return false;
            var m = /rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?/.exec(cs.borderTopColor) ||
                    /rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?/.exec(cs.borderBottomColor);
            if (!m || (m[4] !== undefined && +m[4] < 0.5)) return false;
            var r = +m[1], g = +m[2], b = +m[3];
            return Math.max(r, g, b) < 90 && Math.max(r, g, b) - Math.min(r, g, b) < 14;
          }
          function markOne(e) {
            if (e.hasAttribute('data-sr-seen')) return;
            // The app's own parts already use the show's colors.
            if (typeof e.className === 'string' && e.className.lastIndexOf('sr-', 0) === 0) return;
            var tag = e.tagName;
            if (tag === 'IMG' || tag === 'IFRAME' || tag === 'SVG' || tag === 'svg' || tag === 'SCRIPT' || tag === 'STYLE' || tag === 'path') return;
            var cs = getComputedStyle(e);
            if (cs.backgroundColor.replace(/\s/g, '') === SITE_BG) e.setAttribute('data-sr-art', '');
            if (nearLink(cs.color) && e.textContent.trim()) e.setAttribute('data-sr-link', '');
            if (darkLine(cs)) e.setAttribute('data-sr-line', '');
            e.setAttribute('data-sr-seen', '');
          }
          // The whole page once at load; after that new parts are marked as they appear.
          function markPage() {
            if (!dirty || !document.body) return;
            dirty = false;
            var all = document.body.getElementsByTagName('*');
            for (var i = 0; i < all.length; i++) markOne(all[i]);
          }
          // New parts take the show's colors the moment they appear (the site's mini player
          // too), not at the next check: otherwise they'd flash the old grey first.
          var APP_PARTS = '.sr-np, .sr-fav-root, .sr-appbar, .sr-ready, .sr-note, .sr-welcome, .sr-tip, .sr-mini-over';
          var pending = [];
          var queued = false;
          function markNow() {
            queued = false;
            var nodes = pending;
            pending = [];
            for (var i = 0; i < nodes.length; i++) {
              var n = nodes[i];
              if (!n.isConnected) continue;
              // The app's own player, panels and bars already use the show's colors; the player
              // redraws parts of itself several times a second, so checking them would cost
              // frames while it opens and closes.
              if (n.closest && n.closest(APP_PARTS)) continue;
              markOne(n);
              var inner = n.getElementsByTagName('*');
              for (var j = 0; j < inner.length; j++) markOne(inner[j]);
            }
            var mini = siteMini();
            if (mini && !mini.classList.contains('sr-glass-mini')) mini.classList.add('sr-glass-mini');
          }
          try {
            new MutationObserver(function (records) {
              for (var i = 0; i < records.length; i++) {
                var added = records[i].addedNodes;
                for (var j = 0; j < added.length; j++) if (added[j].nodeType === 1) pending.push(added[j]);
              }
              if (pending.length && !queued) {
                queued = true;
                // Before the next frame is drawn.
                requestAnimationFrame(markNow);
              }
            }).observe(document, { childList: true, subtree: true }); // the document: its root may not exist yet
          } catch (e) {}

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
              root.style.setProperty('--sr-link', 'rgb(' + art[2] + ')');
            }
          }

          function tick() {
            addStyle();
            applyRoot();
            if (document.hidden) return;
            markPage();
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
            setColors: function (bg, accent, link) {
              var ok = /^\d{1,3},\d{1,3},\d{1,3}$/;
              if (!ok.test(bg) || !ok.test(accent) || !ok.test(link)) return;
              art = [bg, accent, link];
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
