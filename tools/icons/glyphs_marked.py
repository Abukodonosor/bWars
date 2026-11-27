"""`marked`: a family glyph plus a small dot code along the bottom edge. Default icons
(defaults.py) for data ids with no hand-made catalog entry use it, so every id still gets
a distinct picture until someone designs its own glyph."""

from __future__ import annotations

import ast

from glyphs_common import GLYPHS, glyph

## Dots in the code; defaults.py allocates codes below 2 ** BITS per base glyph.
BITS = 10


@glyph
def marked(p, base="", base_params="", code=0, of=""):
    """`base` drawn with `base_params` (a repr of sorted pairs), then `code` as a row of
    filled / hollow dots. `of` is the id the icon stands for (keeps signatures unique)."""
    params = dict(ast.literal_eval(base_params)) if base_params else {}
    GLYPHS[base](p, **params)
    x0, y, step = 64 - (BITS - 1) * 4.5, 116, 9.0
    p.rect(x0 - 7, y - 6, (BITS - 1) * step + 14, 12, "~#101010", None, 0, rx=6, opacity=0.45)
    for i in range(BITS):
        on = (code >> i) & 1
        p.circle(x0 + i * step, y, 3.0, "accent" if on else "none", "~#ffffff", 1.2, opacity=0.95 if on else 0.6)
