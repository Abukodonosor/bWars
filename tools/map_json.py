"""The map editor's JSON layout (editor/core/json_io.gd STYLE_MAP) for map
generators: saving a generated map in the editor without changes reproduces
it byte for byte (editor/tests/test_map_io.gd)."""

from __future__ import annotations


MAP_LINE_WIDTH = 160


def dumps(doc: dict) -> str:
    """The map editor's layout (editor/core/json_io.gd STYLE_MAP), so saving the map in the editor
    without changes reproduces this file byte for byte."""
    return _write(doc, 0) + "\n"


def _write(v, depth: int) -> str:
    pad = "  " * depth
    if isinstance(v, list):
        if not v:
            return "[]"
        line = _one_line(v)
        if all(isinstance(i, (int, float)) and not isinstance(i, bool) for i in v) or len(pad) + len(line) <= MAP_LINE_WIDTH:
            return line
        return "[\n" + ",\n".join(pad + "  " + _write(i, depth + 1) for i in v) + "\n" + pad + "]"
    if isinstance(v, dict):
        if not v:
            return "{}"
        if depth > 0:
            line = _one_line(v)
            if len(pad) + len(line) <= MAP_LINE_WIDTH:
                return line
        return "{\n" + ",\n".join(f"{pad}  {_quote(str(k))}: {_write(x, depth + 1)}" for k, x in v.items()) + "\n" + pad + "}"
    return _scalar(v)


def _one_line(v) -> str:
    if isinstance(v, list):
        return "[" + ", ".join(_one_line(i) for i in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join(f"{_quote(str(k))}: {_one_line(x)}" for k, x in v.items()) + "}" if v else "{}"
    return _scalar(v)


def _scalar(v) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(v)
    return _quote(str(v))


def _quote(s: str) -> str:
    out = ['"']
    for c in s:
        out.append({'"': '\\"', "\\": "\\\\", "\n": "\\n", "\r": "\\r", "\t": "\\t"}.get(c)
                   or (f"\\u{ord(c):04x}" if ord(c) < 0x20 else c))
    out.append('"')
    return "".join(out)
