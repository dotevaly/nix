#!/usr/bin/env python3
"""Surgical editor for NixOS host configuration files (hosts/<name>/default.nix).

Preserves formatting, comments, secrets, bootloader, LUKS, and any custom Nix
expressions outside the modified attributes.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any


SIMPLE_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_'-]*$")


@dataclass
class Binding:
    segments: list[str] | None  # None for `inherit ...;`
    stmt_start: int
    stmt_end: int
    rhs_start: int
    rhs_end: int
    rhs_brace: tuple[int, int] | None  # (open_idx, close_idx_exclusive) if plain attrset


def skip_ws_and_comments(src: str, i: int) -> int:
    n = len(src)
    while i < n:
        ch = src[i]
        if ch in " \t\r\n":
            i += 1
        elif ch == "#":
            nl = src.find("\n", i)
            i = n if nl == -1 else nl + 1
        elif src[i : i + 2] == "/*":
            end = src.find("*/", i + 2)
            if end == -1:
                raise ValueError("Unterminated block comment in Nix file")
            i = end + 2
        else:
            break
    return i


def scan_string(src: str, i: int) -> int:
    assert src[i] == '"'
    i += 1
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == "\\":
            i += 2
        elif ch == '"':
            return i + 1
        elif src[i : i + 2] == "${":
            i = scan_delimited(src, i + 1, "{", "}")
        else:
            i += 1
    raise ValueError("Unterminated string literal in Nix file")


def scan_indented_string(src: str, i: int) -> int:
    assert src[i : i + 2] == "''"
    i += 2
    n = len(src)
    while i < n:
        if src[i : i + 3] in ("'''", "''$"):
            i += 3
        elif src[i : i + 3] == "''\\":
            i += 4
        elif src[i : i + 2] == "''":
            return i + 2
        elif src[i : i + 2] == "${":
            i = scan_delimited(src, i + 1, "{", "}")
        else:
            i += 1
    raise ValueError("Unterminated multiline string literal in Nix file")


def scan_delimited(src: str, i: int, open_ch: str, close_ch: str) -> int:
    assert src[i] == open_ch
    depth = 1
    i += 1
    n = len(src)
    while i < n and depth > 0:
        ch = src[i]
        if ch == "#":
            nl = src.find("\n", i)
            i = n if nl == -1 else nl + 1
        elif src[i : i + 2] == "/*":
            end = src.find("*/", i + 2)
            if end == -1:
                raise ValueError("Unterminated block comment in Nix file")
            i = end + 2
        elif ch == '"':
            i = scan_string(src, i)
        elif src[i : i + 2] == "''":
            i = scan_indented_string(src, i)
        elif ch == open_ch:
            depth += 1
            i += 1
        elif ch == close_ch:
            depth -= 1
            i += 1
        else:
            i += 1
    if depth != 0:
        raise ValueError(f"Unbalanced {open_ch}...{close_ch} in Nix file")
    return i


def match_word(src: str, i: int) -> tuple[str, int] | None:
    n = len(src)
    if i >= n or not (src[i].isalpha() or src[i] == "_"):
        return None
    j = i + 1
    while j < n and (src[j].isalnum() or src[j] in "_'-"):
        j += 1
    return src[i:j], j


def skip_let_block(src: str, i: int) -> int:
    """Given i pointing right after 'let', advance past the matching 'in'."""
    n = len(src)
    depth = 1
    while i < n:
        i = skip_ws_and_comments(src, i)
        if i >= n:
            break
        ch = src[i]
        if ch == '"':
            i = scan_string(src, i)
        elif src[i : i + 2] == "''":
            i = scan_indented_string(src, i)
        elif ch == "{":
            i = scan_delimited(src, i, "{", "}")
        elif ch == "[":
            i = scan_delimited(src, i, "[", "]")
        elif ch == "(":
            i = scan_delimited(src, i, "(", ")")
        else:
            w = match_word(src, i)
            if w:
                word, j = w
                if word == "let":
                    depth += 1
                elif word == "in":
                    depth -= 1
                    if depth == 0:
                        return j
                i = j
            else:
                i += 1
    raise ValueError("Unterminated let...in expression in Nix file")


def find_module_body(src: str) -> tuple[int, int]:
    """Return (open_brace_idx, close_brace_exclusive_idx) of the top-level module attrset."""
    i = skip_ws_and_comments(src, 0)
    n = len(src)

    while i < n:
        i = skip_ws_and_comments(src, i)
        if i >= n:
            break

        if src[i] == "{":
            j = scan_delimited(src, i, "{", "}")
            k = skip_ws_and_comments(src, j)
            if k < n and src[k] == "@":
                k = skip_ws_and_comments(src, k + 1)
                w = match_word(src, k)
                if w:
                    k = skip_ws_and_comments(src, w[1])
            if k < n and src[k] == ":":
                i = k + 1
                continue
            return (i, j)

        w = match_word(src, i)
        if w:
            word, j = w
            if word == "let":
                i = skip_let_block(src, j)
                continue
            k = skip_ws_and_comments(src, j)
            if k < n and src[k] == ":":
                i = k + 1
                continue
            if k < n and src[k] == "@":
                k = skip_ws_and_comments(src, k + 1)
                if k < n and src[k] == "{":
                    m = scan_delimited(src, k, "{", "}")
                    m = skip_ws_and_comments(src, m)
                    if m < n and src[m] == ":":
                        i = m + 1
                        continue

        raise ValueError(f"Could not locate top-level attrset at offset {i}")

    raise ValueError("Empty or invalid Nix module file")


def parse_attrpath(raw: str) -> list[str]:
    """Parse a Nix attrpath like `a.b."c-d".${x}` into segment strings."""
    segments: list[str] = []
    i = 0
    n = len(raw)
    while i < n:
        i = skip_ws_and_comments(raw, i)
        if i >= n:
            break
        if raw[i] == '"':
            j = scan_string(raw, i)
            seg = raw[i + 1 : j - 1]
            segments.append(seg)
            i = j
        elif raw[i : i + 2] == "${":
            j = scan_delimited(raw, i + 1, "{", "}")
            segments.append(raw[i:j])
            i = j
        else:
            start = i
            while i < n and raw[i] not in ". \t\r\n#":
                if raw[i : i + 2] == "/*":
                    break
                i += 1
            segments.append(raw[start:i])
        i = skip_ws_and_comments(raw, i)
        if i < n and raw[i] == ".":
            i += 1
    return segments


def scan_until_char(src: str, i: int, end: int, target: str) -> int:
    """Scan forward at nesting depth 0 until `target` char is found."""
    depth_brace = 0
    depth_bracket = 0
    depth_paren = 0

    while i < end:
        ch = src[i]
        if ch == "#":
            nl = src.find("\n", i)
            i = end if nl == -1 else nl + 1
        elif src[i : i + 2] == "/*":
            c_end = src.find("*/", i + 2)
            if c_end == -1:
                raise ValueError("Unterminated block comment in Nix file")
            i = c_end + 2
        elif ch == '"':
            i = scan_string(src, i)
        elif src[i : i + 2] == "''":
            i = scan_indented_string(src, i)
        elif ch == "{":
            depth_brace += 1
            i += 1
        elif ch == "}":
            depth_brace -= 1
            i += 1
        elif ch == "[":
            depth_bracket += 1
            i += 1
        elif ch == "]":
            depth_bracket -= 1
            i += 1
        elif ch == "(":
            depth_paren += 1
            i += 1
        elif ch == ")":
            depth_paren -= 1
            i += 1
        elif ch == target and depth_brace == 0 and depth_bracket == 0 and depth_paren == 0:
            return i
        else:
            i += 1

    raise ValueError(f"Expected '{target}' before end of attrset")


def parse_bindings(src: str, span: tuple[int, int]) -> list[Binding]:
    open_idx, close_excl = span
    i = open_idx + 1
    end = close_excl - 1
    bindings: list[Binding] = []

    while True:
        i = skip_ws_and_comments(src, i)
        if i >= end:
            break

        stmt_start = i
        w = match_word(src, i)
        if w and w[0] == "inherit":
            after = w[1]
            if after < end and src[after] in " \t\r\n(;":
                semi = scan_until_char(src, after, end, ";")
                bindings.append(
                    Binding(
                        segments=None,
                        stmt_start=stmt_start,
                        stmt_end=semi + 1,
                        rhs_start=stmt_start,
                        rhs_end=semi,
                        rhs_brace=None,
                    )
                )
                i = semi + 1
                continue

        eq = scan_until_char(src, i, end, "=")
        segments = parse_attrpath(src[stmt_start:eq])
        rhs_start = skip_ws_and_comments(src, eq + 1)
        semi = scan_until_char(src, rhs_start, end, ";")

        # Trim trailing whitespace from RHS
        rhs_end = semi
        while rhs_end > rhs_start and src[rhs_end - 1] in " \t\r\n":
            rhs_end -= 1

        rhs_brace = None
        if rhs_start < rhs_end and src[rhs_start] == "{":
            b_end = scan_delimited(src, rhs_start, "{", "}")
            if b_end == rhs_end:
                rhs_brace = (rhs_start, rhs_end)

        bindings.append(
            Binding(
                segments=segments,
                stmt_start=stmt_start,
                stmt_end=semi + 1,
                rhs_start=rhs_start,
                rhs_end=rhs_end,
                rhs_brace=rhs_brace,
            )
        )
        i = semi + 1

    return bindings


def format_nix_key(seg: str) -> str:
    if SIMPLE_IDENT_RE.match(seg):
        return seg
    return format_nix_str(seg)


def format_nix_str(val: str) -> str:
    escaped = json.dumps(val, ensure_ascii=False)
    return escaped.replace("${", "\\${")


def format_nix_value(val: Any, indent: str = "") -> str:
    if isinstance(val, bool):
        return "true" if val else "false"
    if isinstance(val, (int, float)):
        return str(val)
    if isinstance(val, str):
        return format_nix_str(val)
    if isinstance(val, list):
        if not val:
            return "[ ]"
        inner = indent + "  "
        items = "\n".join(f"{inner}{format_nix_value(v, inner)}" for v in val)
        return f"[\n{items}\n{indent}]"
    if isinstance(val, dict):
        if not val:
            return "{ }"
        inner = indent + "  "
        lines = "\n".join(
            f"{inner}{format_nix_key(k)} = {format_nix_value(v, inner)};"
            for k, v in val.items()
        )
        return f"{{\n{lines}\n{indent}}}"
    raise ValueError(f"Unsupported Nix value type: {type(val).__name__}")


def line_indent_at(src: str, pos: int) -> str:
    line_start = src.rfind("\n", 0, pos) + 1
    j = line_start
    while j < len(src) and src[j] in " \t":
        j += 1
    return src[line_start:j]


def insert_binding(
    src: str, span: tuple[int, int], path: list[str], value: Any
) -> str:
    open_idx, close_excl = span
    close_idx = close_excl - 1
    bindings = parse_bindings(src, span)

    if bindings:
        indent = line_indent_at(src, bindings[-1].stmt_start)
    else:
        indent = line_indent_at(src, open_idx) + "  "

    attr = ".".join(format_nix_key(s) for s in path)
    rhs = format_nix_value(value, indent)
    new_stmt = f"{indent}{attr} = {rhs};\n"

    # Insert just before the closing brace's line indentation
    close_line_start = src.rfind("\n", 0, close_idx) + 1
    if src[close_line_start:close_idx].strip() == "":
        insert_pos = close_line_start
        prefix = "" if insert_pos == 0 or src[insert_pos - 1] == "\n" else "\n"
        return src[:insert_pos] + prefix + new_stmt + src[insert_pos:]

    # Single-line attrset like `{ }` -> expand cleanly
    parent_indent = line_indent_at(src, open_idx)
    return (
        src[: open_idx + 1]
        + "\n"
        + new_stmt
        + parent_indent
        + src[close_idx:]
    )


def remove_statement(src: str, stmt_start: int, stmt_end: int) -> str:
    line_start = src.rfind("\n", 0, stmt_start) + 1
    line_end = src.find("\n", stmt_end)
    if line_end == -1:
        line_end = len(src)
    else:
        line_end += 1

    before_on_line = src[line_start:stmt_start]
    after_on_line = src[stmt_end:line_end]

    if before_on_line.strip() == "" and after_on_line.strip() == "":
        return src[:line_start] + src[line_end:]
    return src[:stmt_start] + src[stmt_end:]


def set_path(
    src: str,
    span: tuple[int, int],
    path: list[str],
    value: Any,
    create: bool = True,
) -> str:
    bindings = parse_bindings(src, span)

    # 1. Exact match
    for b in bindings:
        if b.segments == path:
            indent = line_indent_at(src, b.stmt_start)
            rhs = format_nix_value(value, indent)
            return src[: b.rhs_start] + rhs + src[b.rhs_end :]

    # 2. Longest prefix match into a nested attrset
    best: Binding | None = None
    for b in bindings:
        if (
            b.segments
            and b.rhs_brace is not None
            and len(b.segments) < len(path)
            and path[: len(b.segments)] == b.segments
        ):
            if best is None or len(b.segments) > len(best.segments):
                best = b

    if best is not None:
        return set_path(
            src,
            best.rhs_brace,
            path[len(best.segments) :],
            value,
            create=create,
        )

    if not create:
        return src

    return insert_binding(src, span, path, value)


def unset_path(
    src: str,
    span: tuple[int, int],
    path: list[str],
    prefix: list[str] | None = None,
) -> str:
    prefix = prefix or []
    bindings = parse_bindings(src, span)

    for b in bindings:
        if b.segments == path:
            return remove_statement(src, b.stmt_start, b.stmt_end)

    for b in bindings:
        if (
            b.segments
            and b.rhs_brace is not None
            and len(b.segments) < len(path)
            and path[: len(b.segments)] == b.segments
        ):
            full_branch = prefix + b.segments
            updated = unset_path(
                src,
                b.rhs_brace,
                path[len(b.segments) :],
                prefix=full_branch,
            )
            if updated == src:
                return src
            if full_branch != ["my"]:
                new_body = find_module_body(updated)
                return prune_empty_attrset(updated, new_body, full_branch)
            return updated

    return src


def prune_empty_attrset(src: str, span: tuple[int, int], path: list[str]) -> str:
    bindings = parse_bindings(src, span)
    for b in bindings:
        if b.segments == path and b.rhs_brace is not None:
            inner = src[b.rhs_brace[0] + 1 : b.rhs_brace[1] - 1]
            if inner.strip() == "":
                return remove_statement(src, b.stmt_start, b.stmt_end)
            return src
        if (
            b.segments
            and b.rhs_brace is not None
            and len(b.segments) < len(path)
            and path[: len(b.segments)] == b.segments
        ):
            return prune_empty_attrset(src, b.rhs_brace, path[len(b.segments) :])
    return src


def find_my_brace(src: str) -> tuple[int, int] | None:
    body = find_module_body(src)
    for b in parse_bindings(src, body):
        if b.segments == ["my"] and b.rhs_brace is not None:
            return b.rhs_brace
    return None


def module_has_other_suboptions(src: str, module: str) -> bool:
    my_brace = find_my_brace(src)
    if my_brace is None:
        return False
    for b in parse_bindings(src, my_brace):
        if not b.segments or b.segments[0] != module:
            continue
        if b.segments == [module, "enable"]:
            continue
        if b.segments == [module] and b.rhs_brace is not None:
            for inner in parse_bindings(src, b.rhs_brace):
                if inner.segments != ["enable"]:
                    return True
        else:
            return True
    return False


def apply_ops(src: str, ops: list[dict[str, Any]]) -> str:
    for op in ops:
        kind = op["op"]
        body = find_module_body(src)
        if kind == "set":
            src = set_path(src, body, op["path"], op["value"], create=True)
        elif kind == "set_if_present":
            src = set_path(src, body, op["path"], op["value"], create=False)
        elif kind == "unset":
            src = unset_path(src, body, op["path"])
        elif kind == "disable_module":
            module = op["module"]
            force_false = bool(op.get("force_false", False))
            if force_false or module_has_other_suboptions(src, module):
                src = set_path(src, body, ["my", module, "enable"], False, create=True)
            else:
                src = unset_path(src, body, ["my", module, "enable"])
        else:
            raise ValueError(f"Unknown operation: {kind}")
    return src


def main() -> int:
    parser = argparse.ArgumentParser(description="Surgically update a NixOS host file.")
    parser.add_argument("file", type=Path, help="Path to hosts/<name>/default.nix")
    parser.add_argument("--ops-json", help="JSON array of operations")
    parser.add_argument("--ops-stdin", action="store_true", help="Read JSON operations from stdin")
    args = parser.parse_args()

    if args.ops_stdin:
        raw_ops = sys.stdin.read()
    elif args.ops_json is not None:
        raw_ops = args.ops_json
    else:
        parser.error("Provide --ops-json or --ops-stdin")

    ops = json.loads(raw_ops)
    original = args.file.read_text(encoding="utf-8")
    updated = apply_ops(original, ops)
    args.file.write_text(updated, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
