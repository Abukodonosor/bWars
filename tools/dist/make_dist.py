#!/usr/bin/env python3
"""Package the release builds into dist/ and write dist/SHA256SUMS.

Python instead of tar/zip in the Makefile because `zip` is not on every dev box,
and so the archive layout (one top folder, fixed names) lives in one place.

usage: make_dist.py <version> <linux-binary> <windows-exe>
"""
import hashlib
import io
import os
import sys
import tarfile
import time
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DIST = os.path.join(ROOT, "dist")


def _extras(version):
    with open(os.path.join(HERE, "README.txt"), encoding="utf-8") as f:
        readme = f.read().replace("@VERSION@", version)
    with open(os.path.join(HERE, "LICENSE.txt"), encoding="utf-8") as f:
        license_text = f.read()
    return {"README.txt": readme, "LICENSE.txt": license_text}


def _add_text_tar(tar, name, text):
    data = text.encode("utf-8")
    info = tarfile.TarInfo(name)
    info.size = len(data)
    info.mode = 0o644
    info.mtime = int(time.time())
    tar.addfile(info, io.BytesIO(data))


def make_linux(version, binary):
    top = f"BAG_WARS-{version}-linux-x86_64"
    out = os.path.join(DIST, top + ".tar.gz")
    with tarfile.open(out, "w:gz") as tar:
        info = tar.gettarinfo(binary, arcname=f"{top}/BAG_WARS")
        info.mode = 0o755
        info.uid = info.gid = 0
        info.uname = info.gname = ""
        with open(binary, "rb") as f:
            tar.addfile(info, f)
        for name, text in _extras(version).items():
            _add_text_tar(tar, f"{top}/{name}", text)
    return out


def make_windows(version, exe):
    top = f"BAG_WARS-{version}-windows-x86_64"
    out = os.path.join(DIST, top + ".zip")
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        z.write(exe, f"{top}/BAG_WARS.exe")
        for name, text in _extras(version).items():
            z.writestr(f"{top}/{name}", text.replace("\n", "\r\n"))
    return out


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main(argv):
    if len(argv) != 4:
        sys.exit(__doc__)
    version, linux_bin, win_exe = argv[1:]
    for p in (linux_bin, win_exe):
        if not os.path.isfile(p):
            sys.exit(f"missing build: {p} (run make build-linux build-windows)")
    os.makedirs(DIST, exist_ok=True)
    outs = [make_linux(version, linux_bin), make_windows(version, win_exe)]
    lines = [f"{sha256(p)}  {os.path.basename(p)}" for p in outs]
    with open(os.path.join(DIST, "SHA256SUMS"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    for p, line in zip(outs, lines):
        print(f"{os.path.getsize(p):>12,}  {line}")


if __name__ == "__main__":
    main(sys.argv)
