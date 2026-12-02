#!/usr/bin/env python3
"""Check that every link, image, script and download of the served site returns 200.

Serve first:  python3 -m http.server 8780 --directory web-site
Then:         python3 tools/site_check.py [http://127.0.0.1:8780/]

Crawls the HTML pages, the image paths inside web-site/data/*.json and the
files the pages link to. External links fail the check on purpose: the site
must work offline and send no requests elsewhere.
"""
import json
import re
import sys
import urllib.error
import urllib.request
from urllib.parse import urljoin, urlparse

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8780/"
ATTR = re.compile(r'(?:href|src)="([^"]+)"')


def status(url, method="GET"):
    req = urllib.request.Request(url, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, (r.read() if method == "GET" else b"")
    except urllib.error.HTTPError as e:
        return e.code, b""


def main():
    host = urlparse(BASE).netloc
    # The explorer loads its data from JS, so its index is seeded with the home page.
    todo, seen, bad = [BASE, urljoin(BASE, "data/index.json")], set(), []
    while todo:
        url = todo.pop()
        if url in seen:
            continue
        seen.add(url)
        path = urlparse(url).path
        if urlparse(url).netloc != host:
            bad.append((url, "external"))
            continue
        big = path.startswith("/downloads/") and not path.endswith("SHA256SUMS")
        code, body = status(url, "HEAD" if big else "GET")
        if code != 200:
            bad.append((url, code))
        elif path.endswith((".html", "/")):
            for ref in ATTR.findall(body.decode("utf-8", "replace")):
                if not ref.startswith(("mailto:", "#")):
                    todo.append(urljoin(url, ref).split("#")[0])
        elif path.endswith(".json") and "/data/" in path:
            data = json.loads(body)
            for race in data if isinstance(data, list) else [data]:
                if path.endswith("index.json"):  # index rows hold counts, not lists
                    todo.append(urljoin(url, f"{race['id']}.json"))
                    continue
                for kind in ("units", "heroes", "buildings"):
                    todo.extend(urljoin(BASE, i["img"]) for i in race.get(kind, []) if i.get("img"))
    for url, why in sorted(bad, key=str):
        print(f"FAIL {why}  {url}")
    print(f"{len(seen)} urls checked, {len(bad)} failed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
