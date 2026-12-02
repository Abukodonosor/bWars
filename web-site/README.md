# BAG WARS website

Static site: plain HTML, one CSS file per area, a little vanilla JS. No framework, no CDN,
no external fonts, no trackers, no cookies. It works offline and from any static host.

## Build and preview

How the binaries are built and published: [docs/BUILD.md](../docs/BUILD.md).


    make dist        # Linux and Windows builds -> dist/ (+ SHA256SUMS)
    make site        # generated parts of web-site/ (below)
    python3 -m http.server 8780 --directory web-site
    python3 tools/site_check.py    # every link, image, data file and download must return 200

`make site` runs:

- `tools/export_site_data.py`: `data/` -> `web-site/data/<race>.json` + `index.json`, and copies
  the game icons the site uses into `web-site/img/icons/`. Same species rules and role tags as the
  game, so the Evolve explorer never drifts from the data.
- `tools/site_fill.py`: copies `dist/` into `web-site/downloads/` and writes version, size and
  SHA256 into `index.html`; renders `docs/ROADMAP.md` into `roadmap.html`; builds
  `changelog.html` from the git tags and `docs/log/`. Generated HTML sits between
  `<!--name:begin-->` / `<!--name:end-->` markers; edit around them, not inside.

Generated and not in git: `web-site/downloads/`, `web-site/data/`, `web-site/img/icons/`.
A fresh checkout needs `make site` before the site is complete.

## Model renders (optional)

`tools/render_models.sh` renders every unit, hero and building with Godot to
`web-site/img/models/<race>/<id>.webp` (512 px, transparent). It needs `xvfb-run` so no window
ever appears (Manjaro/Arch: `xorg-server-xvfb`, Debian/Ubuntu: `xvfb`) and refuses to run
without it. Run `make site` afterwards: the data then points at the renders instead of the
icons, and the race art on `races.html` switches over too. `SMOKE=1 tools/render_models.sh`
only builds every model headless, as a check.

## Pages

| Page | Content | Source |
|---|---|---|
| `index.html` | Title, pitch, story teaser, downloads, requirements, screenshots | hand-written + release block |
| `story.html` | The lore: the Mutagen crystal, the chambers, the seven broods | hand-written |
| `races.html` | One section per race, style not power | hand-written, art swapped by `site_fill.py` |
| `evolve.html` | Evolution trees, unit/hero/building browsers, combos | `web-site/data/*.json` |
| `how-to-play.html` | Loop, first game, tags, combos, surround, hotkeys | hand-written from `docs/BUILD_SLOTS.md` |
| `roadmap.html` | Stage 1 and parked features | `docs/ROADMAP.md` |
| `changelog.html` | Tags, features and fixes, integration log | git tags, `docs/log/` |

Screenshots in `img/shots/` are WebP crops of `docs/screenshots/` (development builds).

## Deploy (not done; hosting is not decided)

The site is the `web-site/` folder after `make dist && make site`. The two archives are about
145 MB together, so check the host's file size limits.

### GitHub Pages
- A Pages site is limited to about 1 GB, and a git push rejects files over 100 MB (both archives
  are under that, but they do not belong in git history). Do not commit the archives: attach them to a **GitHub Release** for the tag and point
  the download buttons there (change the `href` in `tools/site_fill.py`), or publish with an
  Actions workflow that uploads the built folder (`actions/upload-pages-artifact`,
  `actions/deploy-pages`) instead of committing it.
- Relative links everywhere, so a project page under `/<repo>/` works without changes.

### Netlify
- Drag-and-drop the folder or `netlify deploy --dir web-site --prod` with the CLI.
- Check the plan's file size and bandwidth limits first; large binaries may fit better on a
  release page or object storage, with the buttons pointing there.

### Own server (rsync)
    rsync -avz --delete web-site/ user@host:/var/www/bagwars/
- Any web server works (nginx, Caddy). Serve `.webp` as `image/webp` and allow `.tar.gz`/`.zip`
  downloads with `Content-Disposition: attachment` if you like.
- Cheapest for large downloads and no third-party limits; you handle TLS (Caddy does it
  automatically) and bandwidth.

Whatever the host: publish `SHA256SUMS` next to the archives (it is), and keep `make site`
as the only way the downloads and checksums get into the pages.
