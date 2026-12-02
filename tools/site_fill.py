#!/usr/bin/env python3
"""Fill the generated parts of web-site/ (run by `make site`).

- copies dist/ (make dist) into web-site/downloads/ and writes the download
  buttons with version, size and SHA256 into index.html;
- renders docs/ROADMAP.md into roadmap.html;
- builds changelog.html from the git tags and the integration log (docs/log);
- points race art at a Godot render when tools/render_models.sh made one.

Each page keeps its generated part between <!--name:begin--> and <!--name:end-->,
so the hand-written HTML around it is never touched.
"""
import glob
import html
import os
import re
import shutil
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SITE = os.path.join(ROOT, "web-site")
DIST = os.path.join(ROOT, "dist")
MAX_ITEMS = 14


def esc(s):
    return html.escape(s, quote=True)


def put(page, name, content):
    path = os.path.join(SITE, page)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    begin, end = f"<!--{name}:begin-->", f"<!--{name}:end-->"
    if begin not in text or end not in text:
        raise SystemExit(f"{page}: markers {begin} / {end} missing")
    head, rest = text.split(begin, 1)
    _, tail = rest.split(end, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(f"{head}{begin}\n{content}\n    {end}{tail}")


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout.strip()


# --- downloads ---------------------------------------------------------------

def downloads():
    out = os.path.join(SITE, "downloads")
    sums = os.path.join(DIST, "SHA256SUMS")
    if not os.path.isfile(sums):
        print("no dist/SHA256SUMS: run `make dist` for downloads; leaving the release block as is")
        return
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    files = {}
    with open(sums, encoding="utf-8") as f:
        for line in f:
            sha, name = line.split()
            files[name] = sha
            shutil.copyfile(os.path.join(DIST, name), os.path.join(out, name))
    shutil.copyfile(sums, os.path.join(out, "SHA256SUMS"))
    cards = []
    for os_name, label, hint in (("linux", "Linux", "Unpack, then run ./BAG_WARS"),
                                 ("windows", "Windows", "Unzip, then run BAG_WARS.exe. Untested on Windows.")):
        name = next((n for n in files if f"-{os_name}-" in n), None)
        if name is None:
            continue
        version = re.match(r"BAG_WARS-(.+)-%s-" % os_name, name).group(1)
        size = os.path.getsize(os.path.join(out, name)) / 1e6
        cards.append(f"""    <div class="panel dl">
      <h3>{label} <span class="muted">x86_64</span></h3>
      <p><a class="btn" href="downloads/{esc(name)}" download>Download for {label}</a></p>
      <p>{esc(hint)}</p>
      <p class="meta">Version <strong>{esc(version)}</strong> &middot; {size:.1f} MB &middot; <code>{esc(name)}</code><br>
        SHA256 <code>{esc(files[name])}</code></p>
    </div>""")
    put("index.html", "release", '    <div class="downloads">\n' + "\n".join(cards) + "\n    </div>")
    print(f"downloads: {len(files)} files -> web-site/downloads")


# --- roadmap -----------------------------------------------------------------

def inline(s):
    s = esc(s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    return re.sub(r"`(.+?)`", r"<code>\1</code>", s)


def markdown(md, drop_cols=()):
    """The small Markdown subset the docs use: headings, paragraphs, tables, lists."""
    out, para, table = [], [], []

    def flush():
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para.clear()
        if table:
            rows = [[c.strip() for c in r.strip().strip("|").split("|")] for r in table
                    if not re.match(r"^\|?[\s|:-]+\|?$", r)]
            keep = [i for i, c in enumerate(rows[0]) if c not in drop_cols]
            body = "".join("<tr>" + "".join(f"<td>{inline(r[i])}</td>" for i in keep if i < len(r)) + "</tr>"
                           for r in rows[1:])
            out.append('<div class="table-scroll"><table><thead><tr>'
                       + "".join(f'<th scope="col">{inline(rows[0][i])}</th>' for i in keep)
                       + f"</tr></thead><tbody>{body}</tbody></table></div>")
            table.clear()

    for line in md.splitlines():
        if line.startswith("|"):
            if para:
                flush()
            table.append(line)
            continue
        if table:
            flush()
        if not line.strip():
            flush()
        elif line.startswith("# "):
            flush()
        elif line.startswith("## "):
            flush()
            out.append(f"<h2>{inline(line[3:])}</h2>")
        else:
            para.append(line.strip())
    flush()
    return "\n".join("  " + x for x in out)


def roadmap():
    with open(os.path.join(ROOT, "docs", "ROADMAP.md"), encoding="utf-8") as f:
        md = f.read()
    # "Where" names internal branches; players need what and its state.
    put("roadmap.html", "roadmap", markdown(md, drop_cols=("Where",)))
    print("roadmap: docs/ROADMAP.md -> roadmap.html")


# --- changelog ---------------------------------------------------------------

def clean_subject(s):
    s = re.sub(r"^(feat|fix)(\([^)]*\))?!?:\s*", "", s)
    return s[:1].upper() + s[1:]


def changes(rev_range):
    subjects = git("log", "--no-merges", "--format=%s", rev_range).splitlines()
    picked = [clean_subject(s) for s in subjects if re.match(r"^(feat|fix)\b", s)]
    return picked


def entry(title, date, note, items):
    shown = "".join(f"<li>{esc(i)}</li>" for i in items[:MAX_ITEMS])
    more = f'<li class="muted">and {len(items) - MAX_ITEMS} more</li>' if len(items) > MAX_ITEMS else ""
    lst = f"<ul>{shown}{more}</ul>" if items else '<p class="muted">Maintenance and fixes only.</p>'
    note = f"<p>{esc(note)}</p>" if note else ""
    return f'    <li><h3>{esc(title)} <span class="muted">{esc(date)}</span></h3>{note}{lst}</li>'


def integration_log():
    """Branches merged per day, from the tables in docs/log/<date>.md."""
    days = []
    for path in sorted(glob.glob(os.path.join(ROOT, "docs", "log", "*.md")), reverse=True):
        merged = []
        with open(path, encoding="utf-8") as f:
            for line in f:
                cells = [c.strip() for c in line.strip().strip("|").split("|")]
                if len(cells) > 3 and re.match(r"\d{4}-\d\d-\d\d", cells[0]) and "parked" not in line[:200]:
                    name = re.sub(r"\s*\(.*?\)", "", cells[1]).strip()
                    if re.fullmatch(r"[a-z]+/[\w./-]+", name) and name not in merged:
                        merged.append(name)
        if merged:
            days.append((os.path.basename(path)[:-3], merged))
    return days


def changelog():
    tags = git("tag", "--sort=-creatordate", "--format=%(refname:short)|%(creatordate:short)|%(contents:subject)")
    tags = [t.split("|", 2) for t in tags.splitlines() if t]
    parts = ['  <ol class="timeline">']
    latest = tags[0][0] if tags else None
    if latest:
        unreleased = changes(f"{latest}..HEAD")
        if unreleased:
            parts.append(entry("Unreleased", "in development", "", unreleased))
    for i, (tag, date, subject) in enumerate(tags):
        prev = tags[i + 1][0] if i + 1 < len(tags) else None
        items = changes(f"{prev}..{tag}" if prev else tag)
        # Tag notes are for players; a trailing "(...)" is a note to the team.
        note = "" if subject.lower().startswith("merge") else re.sub(r"\s*\([^)]*\)\s*$", "", subject)
        parts.append(entry(tag, date, note, items))
    parts.append("  </ol>")
    days = integration_log()
    if days:
        parts.append('  <h2>Integration log</h2>\n  <div class="panel"><ul>')
        for day, merged in days:
            parts.append(f"    <li><strong>{esc(day)}</strong>: merged {esc(', '.join(merged))}</li>")
        parts.append("  </ul></div>")
    put("changelog.html", "changelog", "\n".join(parts))
    print(f"changelog: {len(tags)} tags, {len(days)} integration days -> changelog.html")


# --- race art ----------------------------------------------------------------

def race_art():
    """<img data-model="race/id"> shows the render when there is one, else the icon."""
    for page in glob.glob(os.path.join(SITE, "*.html")):
        with open(page, encoding="utf-8") as f:
            text = f.read()

        def swap(m):
            race, uid = m.group(1).split("/")
            render = f"img/models/{race}/{uid}.webp"
            src = render if os.path.isfile(os.path.join(SITE, render)) else f"img/icons/units/{uid}.svg"
            return f'data-model="{m.group(1)}" src="{src}"'

        new = re.sub(r'data-model="([^"]+)" src="[^"]*"', swap, text)
        if new != text:
            with open(page, "w", encoding="utf-8") as f:
                f.write(new)


def main():
    downloads()
    roadmap()
    changelog()
    race_art()


if __name__ == "__main__":
    main()
