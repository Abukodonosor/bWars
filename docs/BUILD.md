# Building BAG WARS (Linux and Windows)

How the release binaries are made, from a clean Linux x86_64 machine. Both builds are exported
on Linux; Windows is a cross-export (no Windows machine involved).

## 1. Prerequisites

| Need | Where | Notes |
|---|---|---|
| Godot 4.7.2 (standard, not .NET) | `.tools/godot/Godot_v4.7.2-stable_linux.x86_64` | ~140 MB, not in git. Other path: `GODOT=/path/to/godot make ...` |
| Export templates 4.7.2.stable | `~/.local/share/godot/export_templates/4.7.2.stable/` | ~2 GB unpacked (all platforms), not in git |
| git, make, python3 | system | `make dist` uses Python's `tarfile`/`zipfile` (no `zip` needed) |

Get both from the official Godot release page only:
<https://github.com/godotengine/godot/releases/tag/4.7.2-stable> (or godotengine.org/download/archive).
Assets: `Godot_v4.7.2-stable_linux.x86_64.zip` and `Godot_v4.7.2-stable_export_templates.tpz`.
Compare each download with the release's `SHA512-SUMS.txt` before using it.

```sh
cd bug-wars                                  # repo root
mkdir -p .tools/godot && cd .tools/godot
# download the two assets and SHA512-SUMS.txt from the release page into this folder, then:
sha512sum --ignore-missing -c SHA512-SUMS.txt
unzip Godot_v4.7.2-stable_linux.x86_64.zip && chmod +x Godot_v4.7.2-stable_linux.x86_64
mkdir -p ~/.local/share/godot/export_templates/4.7.2.stable
unzip -j Godot_v4.7.2-stable_export_templates.tpz 'templates/*' \
      -d ~/.local/share/godot/export_templates/4.7.2.stable
cat ~/.local/share/godot/export_templates/4.7.2.stable/version.txt   # must print 4.7.2.stable
cd ../..
```

The templates folder must contain at least `linux_release.x86_64` and
`windows_release_x86_64.exe` (Godot also checks for the matching `_debug` files).
In a git worktree the Makefile falls back to the main checkout's `.tools/godot`.

## 2. Export presets (`client/export_presets.cfg`)

Two presets, `Linux` and `Windows` (platform `Windows Desktop`), set up the same way:

| Setting | Value | Meaning |
|---|---|---|
| `export_filter` | `all_resources` | everything Godot can load from `client/` |
| `include_filter` | `data/*.json, maps/*.json, schema/*.json, tools/demo_script.json` | the game data; JSON is not a Godot resource, so it must be listed |
| `exclude_filter` | `tests/*, sim/tests/*, editor/tests/*, ...` | test code stays out of the release |
| `binary_format/embed_pck` | `true` | data packed inside the binary: one file, nothing beside it |
| `binary_format/architecture` | `x86_64` | 64-bit Intel/AMD only |
| `debug/export_console_wrapper` | `0` | no extra console exe on Windows (`BAG_WARS.exe` only) |
| `texture_format/s3tc_bptc` | `true` | desktop GPU texture compression; `etc2_astc` off (mobile) |
| `script_export_mode` | `2` | GDScript exported as compiled binary tokens |
| `codesign/enable` (Windows) | `false` | not signed (see caveats) |
| `application/modify_resources` (Windows) | `false` | default icon and version info; would need `rcedit` |
| `export_path` | `../build/bugwars`, `../build/BAG_WARS.exe` | relative to `client/` |

`data/`, `maps/`, `schema/` and `tools/demo_script.json` live outside `client/`. They reach the
.pck through symlinks in `client/` (`client/data -> ../data` etc.); `sim/repo_paths.gd` reads them
from `res://` in an exported build and from the repo when run from source. Export on a filesystem
that keeps symlinks (a git checkout on Linux does).

## 3. Make targets

```sh
make build           # Linux x86_64      -> build/bugwars       (alias: make build-linux)
make build-windows   # Windows x86_64    -> build/BAG_WARS.exe
make dist            # both builds, packed -> dist/ (see below)
make install         # build, then install for you: ~/.local/share/bugwars/bugwars,
                     #   ~/.local/bin/bugwars command, app menu entry
make site            # web-site/: data, icons, downloads copied from dist/, roadmap, changelog
make check           # validate data and maps + python tests
```

Every build runs `godot --headless --path client --import` first, so a fresh checkout without
`client/.godot/` exports complete. No window opens. A build takes a few minutes, most of it the
first import.

## 4. Outputs

```
build/bugwars                                     Linux ELF, ~120 MB
build/BAG_WARS.exe                                Windows PE32+ GUI, ~155 MB
dist/BAG_WARS-<version>-linux-x86_64.tar.gz       BAG_WARS + README.txt + LICENSE.txt, ~67 MB
dist/BAG_WARS-<version>-windows-x86_64.zip        BAG_WARS.exe + README.txt + LICENSE.txt, ~77 MB
dist/SHA256SUMS                                   sha256 of both archives
```

`<version>` is the latest git tag without the `v` (`v0.3.1-alpha` -> `0.3.1-alpha`), from
`git describe --tags --abbrev=0`. Commits after the tag still get the tag's version, so **tag
first, then `make dist`** for a real release. Override: `make dist VERSION=0.4.0-alpha`.
The archive README and LICENSE come from `tools/dist/` (the license is a placeholder).
`build/` and `dist/` are gitignored: binaries never go into git.

## 5. Test the build

```sh
file build/bugwars build/BAG_WARS.exe       # ELF 64-bit x86-64 / PE32+ ... (GUI), x86-64
ls -l build/                                # ~120 MB and ~155 MB; a few MB means data is missing
build/bugwars --headless --quit-after 300   # starts, loads data, quits; exit 0, no ERROR lines
build/bugwars                               # play (needs a desktop and a Vulkan GPU)
cd dist && sha256sum -c SHA256SUMS && cd ..
tar tzf dist/*linux*.tar.gz; python3 -m zipfile -l dist/*windows*.zip
```

## 6. Caveats

- **Windows is untested.** The exe is cross-exported and checked with `file` only. Run it on a
  real Windows 10/11 machine before announcing it.
- **Unsigned.** SmartScreen shows "Windows protected your PC" (More info -> Run anyway). Signing
  needs a code-signing certificate and `codesign/enable` in the preset.
- **`.import` / `.uid` files.** `--import` creates them for assets that have none in git; they show
  up as untracked. They are machine output: do not commit them in a build commit.
- **GPU.** The game needs a Vulkan-capable GPU with current drivers (Forward+ renderer).
- **Size.** About 120 MB because the data and every imported asset are embedded.

## 7. Publish the downloads

GitHub Releases hold the archives (git and Pages are the wrong place for 145 MB of binaries):

```sh
git tag -a v0.4.0-alpha -m "Alpha 0.4.0" && git push origin v0.4.0-alpha
make dist
gh release create v0.4.0-alpha dist/BAG_WARS-0.4.0-alpha-*.{tar.gz,zip} dist/SHA256SUMS \
   --title "BAG WARS 0.4.0-alpha" --notes "Alpha build. Windows build untested." --prerelease
```

Then the website: `make site` copies `dist/` into `web-site/downloads/` and writes version, size
and SHA256 into `web-site/index.html`. To serve the files from the release instead, point the
`href` in `tools/site_fill.py` at
`https://github.com/<owner>/<repo>/releases/download/<tag>/<file>`. Deploy options:
`web-site/README.md`.

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| `No export template found at the expected path: .../export_templates/4.7.2.stable/windows_debug_x86_64.exe` | Templates missing or wrong version folder. Unpack the 4.7.2 `.tpz` as in step 1; `version.txt` must say `4.7.2.stable`. |
| `make: .tools/godot/Godot_v4.7.2-stable_linux.x86_64: No such file` | Put Godot there or `GODOT=/path/to/godot make build`. |
| Build is a few MB, or the game starts with no units / errors loading `res://data/...` | The JSON was not packed: check the symlinks in `client/` exist (`ls -l client/data`) and `include_filter` lists the folder. |
| Export prints script parse errors | Run `make check` and `godot --headless --path client --check-only -s <script>`; fix the script, export again. |
| `Invalid export preset name` | Preset names are case-sensitive: `Linux`, `Windows`. |
| Different Godot version | Editor, templates and project must all be 4.7.2; templates are matched by version folder. |
