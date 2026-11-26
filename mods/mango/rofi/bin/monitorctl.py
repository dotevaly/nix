#!/usr/bin/env python3
from __future__ import annotations

import argparse
import html
import json
import math
import os
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time


CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", "~/.config")).expanduser()
MANGO_DIR = CONFIG_HOME / "mango"
MAIN_CONFIG = MANGO_DIR / "config.conf"
SAVED_CONFIG = MANGO_DIR / "monitors.conf"
SOURCE_LINE = f"source_optional={SAVED_CONFIG}"
CONFIRM_SECONDS = 15
TRANSFORMS = (
    "normal", "90", "180", "270",
    "flipped", "flipped-90", "flipped-180", "flipped-270",
)
SCRIPT_PATH = Path(__file__).resolve()
PREVIEW_DIR = (
    Path(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir())
    / "monitorctl"
)

SAVE_ROW = "Save current layout permanently"
EXIT_ROW = "Exit"
BACK_ROW = "Back"


class MonitorError(Exception):
    """A problem that should be shown to the user."""


@dataclass(frozen=True)
class Mode:
    width: int
    height: int
    hz: float
    current: bool = False
    preferred: bool = False

    @property
    def label(self) -> str:
        return f"{self.width}x{self.height} @ {self.hz:.3f} Hz"

    @property
    def argument(self) -> str:
        return f"{self.width}x{self.height}@{self.hz:.3f}Hz"


@dataclass
class Output:
    name: str
    description: str
    enabled: bool
    modes: list[Mode]
    x: int
    y: int
    transform: str
    scale: float

    @property
    def mode(self) -> Mode | None:
        return next((m for m in self.modes if m.current), None)

    @property
    def size(self) -> tuple[int, int]:
        """Logical output dimensions in compositor coordinates."""
        mode = self.mode
        if mode is None:
            raise MonitorError(f"{self.name} has no current display mode.")
        width, height = mode.width, mode.height
        if self.transform in ("90", "270", "flipped-90", "flipped-270"):
            width, height = height, width
        return round(width / self.scale), round(height / self.scale)

    @property
    def summary(self) -> str:
        if not self.enabled:
            return f"{self.name} - disabled"
        mode = self.mode
        resolution = mode.label if mode else "unknown mode"
        model = f" [{self.description[:28]}]" if self.description else ""
        return (
            f"{self.name}{model} - {resolution} - "
            f"({self.x}, {self.y}) - {self.transform}"
        )


def run_command(command: list[str]) -> str:
    try:
        result = subprocess.run(
            command, capture_output=True, text=True, check=False,
            timeout=12,
        )
    except FileNotFoundError as exc:
        raise MonitorError(f"Missing command: {command[0]}") from exc
    except subprocess.TimeoutExpired as exc:
        raise MonitorError(f"Timed out: {command[0]}") from exc
    if result.returncode:
        detail = (result.stderr or result.stdout).strip()
        raise MonitorError(detail or f"{command[0]} failed.")
    return result.stdout


def parse_outputs(text: str) -> list[Output]:
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise MonitorError("wlr-randr did not return valid JSON.") from exc
    if isinstance(data, dict):
        data = data.get("outputs", data.get("heads"))
    if not isinstance(data, list):
        raise MonitorError("Unexpected wlr-randr JSON layout.")

    outputs = []
    for raw in data:
        modes = []
        for item in raw.get("modes", []):
            hz = float(item.get("refresh", 0))
            if hz > 1000:
                hz /= 1000  # Accept tools that report millihertz.
            if hz <= 0:
                continue
            modes.append(Mode(
                int(item["width"]), int(item["height"]), hz,
                bool(item.get("current", False)),
                bool(item.get("preferred", False)),
            ))

        # Older/mixed JSON producers may provide current_mode separately.
        current_mode = raw.get("current_mode")
        if current_mode and not any(mode.current for mode in modes):
            width = int(current_mode["width"])
            height = int(current_mode["height"])
            refresh = float(current_mode.get("refresh", 0))
            if refresh > 1000:
                refresh /= 1000
            modes = [
                Mode(m.width, m.height, m.hz,
                     (m.width, m.height) == (width, height)
                     and abs(m.hz - refresh) < 0.002,
                     m.preferred)
                for m in modes
            ]

        position = raw.get("position") or {}
        enabled = bool(raw.get("enabled", False))
        transform = str(raw.get("transform", "normal"))
        scale = float(raw.get("scale", 1))
        if transform not in TRANSFORMS or not math.isfinite(scale) or scale <= 0:
            raise MonitorError("Invalid output transform or scale reported.")

        outputs.append(Output(
            name=str(raw["name"]),
            description=str(raw.get("description", "")),
            enabled=enabled,
            modes=modes,
            x=int(position.get("x", 0)),
            y=int(position.get("y", 0)),
            transform=transform,
            scale=scale,
        ))

    if not outputs:
        raise MonitorError("No outputs reported by wlr-randr.")
    return outputs


def get_outputs() -> list[Output]:
    return parse_outputs(run_command(["wlr-randr", "--json"]))


def apply(arguments: list[str]) -> None:
    command = ["wlr-randr", *arguments]
    run_command(["wlr-randr", "--dryrun", *arguments])
    run_command(command)


def snapshot_arguments(outputs: list[Output]) -> list[str]:
    """Build one atomic wlr-randr command to restore the given state."""
    arguments = []
    for output in outputs:
        arguments.extend(["--output", output.name])
        if not output.enabled:
            arguments.append("--off")
            continue
        arguments.append("--on")
        if output.mode is not None:
            arguments.extend(["--mode", output.mode.argument])
        arguments.extend([
            "--transform", output.transform,
            "--scale", f"{output.scale:g}",
            "--pos", f"{output.x},{output.y}",
        ])
    return arguments


def preview_files(path: Path) -> tuple[Path, Path, Path, Path]:
    return (
        path,
        Path(f"{path}.ok"),
        Path(f"{path}.reverted"),
        Path(f"{path}.reverting"),
    )


def cancel_pending_previews() -> None:
    """Revert previews that were never confirmed (e.g. rofi was closed)."""
    if not PREVIEW_DIR.exists():
        return
    for path in PREVIEW_DIR.glob("preview-*.json"):
        accepted = Path(f"{path}.ok")
        if accepted.exists():
            continue  # Already kept or reverted; the watchdog cleans it up.
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            path.unlink(missing_ok=True)
            continue
        # Claim it first so the watchdog does not revert a second time.
        accepted.write_text("superseded", encoding="utf-8")
        try:
            apply(data["revert"])
        except (MonitorError, KeyError, TypeError):
            pass
        path.unlink(missing_ok=True)


def start_preview(arguments: list[str]) -> Path:
    """Apply a risky change and start a process that reverts it later."""
    cancel_pending_previews()
    before = get_outputs()
    apply(arguments)
    PREVIEW_DIR.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = PREVIEW_DIR / f"preview-{os.getpid()}-{time.time_ns()}.json"
    path.write_text(
        json.dumps({"revert": snapshot_arguments(before)}),
        encoding="utf-8",
    )
    subprocess.Popen(
        [sys.executable, str(SCRIPT_PATH), "--watchdog", str(path)],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    return path


def watchdog(path_str: str) -> int:
    path, accepted, reverted, reverting = preview_files(Path(path_str))
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return 1
    time.sleep(CONFIRM_SECONDS)
    if not accepted.exists():
        try:
            handle = os.open(
                reverting, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600,
            )
            os.close(handle)
        except FileExistsError:
            pass
        else:
            # Re-check after claiming so a simultaneous "Keep" always wins.
            if not accepted.exists():
                try:
                    apply(data["revert"])
                except (MonitorError, KeyError, TypeError):
                    pass
                else:
                    reverted.write_text("reverted", encoding="utf-8")
            reverting.unlink(missing_ok=True)
    path.unlink(missing_ok=True)
    accepted.unlink(missing_ok=True)
    return 0


def revert_preview(path: Path) -> None:
    path, accepted, reverted, reverting = preview_files(path)
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise MonitorError("The saved display state is unavailable.") from exc
    apply(data["revert"])
    accepted.write_text("reverted", encoding="utf-8")
    reverted.unlink(missing_ok=True)
    reverting.unlink(missing_ok=True)
    path.unlink(missing_ok=True)


def cleanup_previews() -> None:
    if not PREVIEW_DIR.exists():
        return
    cutoff = time.time() - 3600
    for path in PREVIEW_DIR.glob("preview-*"):
        try:
            if path.stat().st_mtime < cutoff:
                path.unlink(missing_ok=True)
        except OSError:
            pass


def normalized(positions: dict[str, tuple[int, int]]) -> dict[str, tuple[int, int]]:
    if not positions:
        return {}
    dx = -min(0, min(x for x, _ in positions.values()))
    dy = -min(0, min(y for _, y in positions.values()))
    return {name: (x + dx, y + dy) for name, (x, y) in positions.items()}


def move_arguments(positions: dict[str, tuple[int, int]]) -> list[str]:
    arguments = []
    for name, (x, y) in normalized(positions).items():
        arguments.extend(["--output", name, "--pos", f"{x},{y}"])
    return arguments


def positions_of(outputs: list[Output]) -> dict[str, tuple[int, int]]:
    return {o.name: (o.x, o.y) for o in outputs if o.enabled}


def relative_point(
    moving: Output, anchor: Output, side: str, align: str,
) -> tuple[int, int]:
    width, height = moving.size
    anchor_width, anchor_height = anchor.size

    if side in ("left", "right"):
        x = anchor.x - width if side == "left" else anchor.x + anchor_width
        alignments = {
            "start": anchor.y,
            "center": anchor.y + round((anchor_height - height) / 2),
            "end": anchor.y + anchor_height - height,
        }
        return x, alignments[align]

    y = anchor.y - height if side == "above" else anchor.y + anchor_height
    alignments = {
        "start": anchor.x,
        "center": anchor.x + round((anchor_width - width) / 2),
        "end": anchor.x + anchor_width - width,
    }
    return alignments[align], y


def nudge(name: str, step: int, dx: int, dy: int) -> None:
    cancel_pending_previews()
    positions = positions_of(get_outputs())
    x, y = positions[name]
    positions[name] = x + step * dx, y + step * dy
    apply(move_arguments(positions))


def backup(path: Path) -> Path | None:
    if not path.exists():
        return None
    suffix = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    destination = path.with_name(f"{path.name}.bak-{suffix}")
    shutil.copy2(path, destination)
    return destination


def atomic_write(path: Path, content: str) -> None:
    if path.is_symlink():
        raise MonitorError(f"Refusing to replace symlink: {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    permissions = path.stat().st_mode & 0o777 if path.exists() else 0o644
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=path.parent,
            prefix=f".{path.name}.", delete=False,
        ) as handle:
            temporary = Path(handle.name)
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        temporary.chmod(permissions)
        os.replace(temporary, path)
    finally:
        if temporary and temporary.exists():
            temporary.unlink()


def generate_rules(outputs: list[Output]) -> str:
    rules = [
        "# Managed by mango-monitor-menu.py. Changes here may be overwritten.",
        "# Saved from the live Wayland layout; reload MangoWM to apply.",
    ]
    for output in outputs:
        if not re.fullmatch(r"[a-zA-Z0-9_.-]+", output.name):
            raise MonitorError(f"Unsafe output name for config: {output.name!r}")
        escaped_name = re.escape(output.name).replace(r"\-", "-")
        exact_name = f"name:^{escaped_name}$"
        if not output.enabled:
            rules.append(f"monitor_rule={exact_name},disable:1")
            continue
        mode = output.mode
        if mode is None:
            raise MonitorError(f"No current mode reported for {output.name}.")
        parts = [
            exact_name, f"width:{mode.width}", f"height:{mode.height}",
            f"refresh:{mode.hz:.3f}", f"x:{output.x}",
            f"y:{output.y}", f"scale:{output.scale:g}",
            f"rr:{TRANSFORMS.index(output.transform)}",
        ]
        rules.append("monitor_rule=" + ",".join(parts))
    return "\n".join(rules) + "\n"


def has_include(text: str) -> bool:
    return any(line.strip() == SOURCE_LINE for line in text.splitlines())


def save_layout() -> str:
    if not MAIN_CONFIG.exists():
        raise MonitorError("Run --install first: MangoWM config.conf is missing.")
    if not has_include(MAIN_CONFIG.read_text(encoding="utf-8")):
        raise MonitorError("Run --install first to enable saved monitor rules.")
    cancel_pending_previews()
    outputs = get_outputs()
    if any(o.enabled and (o.x < 0 or o.y < 0) for o in outputs):
        raise MonitorError(
            "Negative monitor coordinates found. Reposition the outputs "
            "with this menu before saving."
        )
    text = generate_rules(outputs)
    previous = backup(SAVED_CONFIG)
    atomic_write(SAVED_CONFIG, text)

    # Validate the result if MangoWM's parser is available.
    if shutil.which("mango"):
        try:
            run_command(["mango", "-c", str(MAIN_CONFIG), "-p"])
        except MonitorError as exc:
            if previous is not None:
                shutil.copy2(previous, SAVED_CONFIG)
            else:
                SAVED_CONFIG.unlink(missing_ok=True)
            raise MonitorError(f"MangoWM rejected the new config: {exc}") from exc
    return f"Saved {len(outputs)} displays to {SAVED_CONFIG}"


def install() -> None:
    if not MAIN_CONFIG.exists():
        raise MonitorError(
            f"Cannot find {MAIN_CONFIG}. Copy /etc/mango/config.conf "
            "there first, or use your normal MangoWM config."
        )
    current = MAIN_CONFIG.read_text(encoding="utf-8")
    lines = current.splitlines(keepends=True)
    already_included = has_include(current)
    first_rule = next(
        (i for i, line in enumerate(lines)
         if line.lstrip().startswith("monitor_rule=")),
        len(lines),
    )
    include_index = next(
        (i for i, line in enumerate(lines)
         if line.strip() == SOURCE_LINE),
        len(lines),
    )
    if already_included and include_index < first_rule:
        print(f"Already installed: {SOURCE_LINE}")
        return
    existing = sum(
        line.lstrip().startswith("monitor_rule=") for line in lines
    )
    # Always put the include before other monitor rules (first match wins).
    cleaned = "".join(line for line in lines if line.strip() != SOURCE_LINE)
    saved_copy = backup(MAIN_CONFIG)
    atomic_write(MAIN_CONFIG, SOURCE_LINE + "\n" + cleaned)
    print(f"Installed monitor include in {MAIN_CONFIG}")
    print(f"Backup: {saved_copy}")
    if existing:
        print(
            f"WARNING: {existing} existing monitor_rule lines follow the include.\n"
            "The generated rules take precedence for matching outputs, so "
            "move any extra HDR/VRR/primary settings to monitors.conf if needed."
        )
    if shutil.which("mango"):
        try:
            run_command(["mango", "-c", str(MAIN_CONFIG), "-p"])
        except MonitorError as exc:
            if saved_copy:
                shutil.copy2(saved_copy, MAIN_CONFIG)
            raise MonitorError(f"Mango config validation failed: {exc}") from exc


def emit(
    prompt: str, rows: list[str], message: str = "",
    data: str = "", keep: str | None = None,
) -> None:
    """Write one rofi script-mode screen to stdout."""
    print("\x00prompt\x1f" + prompt.replace("\n", " "))
    if message:
        print("\x00message\x1f" + html.escape(
            message.replace("\n", " "), quote=False,
        ))
    print("\x00no-custom\x1ftrue")
    if keep is not None:
        print("\x00keep-selection\x1ftrue")
        if keep in rows:
            print(f"\x00new-selection\x1f{rows.index(keep)}")
    if data:
        print("\x00data\x1f" + data.replace("\n", " "))
    for row in rows:
        print(row.replace("\x00", "").replace("\n", " "))


def find_output(outputs: list[Output], name: str) -> Output:
    output = next((o for o in outputs if o.name == name), None)
    if output is None:
        raise MonitorError(f"{name} was disconnected.")
    return output


def resolution_rows(output: Output) -> list[tuple[int, int]]:
    return sorted(
        {(m.width, m.height) for m in output.modes},
        key=lambda dimensions: (dimensions[0] * dimensions[1], dimensions),
        reverse=True,
    )


def refresh_modes(output: Output) -> list[Mode]:
    if output.mode is None:
        raise MonitorError("Cannot detect current resolution.")
    matching = [
        m for m in output.modes
        if (m.width, m.height) == (output.mode.width, output.mode.height)
    ]
    matching.sort(key=lambda m: m.hz, reverse=True)
    return matching


def render(state: str, message: str = "", keep: str | None = None) -> None:
    parts = state.split("|")
    kind = parts[0]

    if kind == "main":
        outputs = [o for o in get_outputs() if o.enabled]
        rows = [o.summary for o in outputs] + [SAVE_ROW, EXIT_ROW]
        emit("Displays", rows, message or "Esc closes the menu", state, keep)
        return

    if kind == "output":
        name = parts[1]
        output = find_output(get_outputs(), name)
        if not output.enabled:
            raise MonitorError(
                f"{name} is disabled. Enable it with wlr-randr first."
            )
        rows = [
            "Move by 1 / 10 / 100 pixels",
            "Place beside another monitor",
            "Resolution",
            "Refresh rate",
            "Orientation / rotation",
            "Scale",
            BACK_ROW,
        ]
        emit(name, rows, message or output.summary, state, keep)
        return

    if kind == "nudge":
        name = parts[1]
        step = int(parts[2])
        output = find_output(get_outputs(), name)
        rows = [
            f"Step: {step} px (switch 1 / 10 / 100)",
            f"Left  -{step}", f"Right +{step}",
            f"Up    -{step}", f"Down  +{step}",
            BACK_ROW,
        ]
        emit(
            f"Move {name}", rows,
            message or f"Position: {output.x}, {output.y}", state, keep,
        )
        return

    if kind == "relative":
        name = parts[1]
        outputs = [
            o for o in get_outputs() if o.enabled and o.name != name
        ]
        if not outputs:
            raise MonitorError("Connect and enable a second output first.")
        rows = [o.summary for o in outputs] + [BACK_ROW]
        emit(
            f"Place {name}", rows,
            message or "Choose the monitor to place it beside", state, keep,
        )
        return

    if kind == "side":
        name, anchor = parts[1], parts[2]
        sides = ("left", "right", "above", "below")
        rows = [f"{side} of {anchor}" for side in sides] + [BACK_ROW]
        emit(f"Place {name}", rows, message, state, keep)
        return

    if kind == "align":
        name, side = parts[1], parts[3]
        labels = (
            ("Top", "Center", "Bottom") if side in ("left", "right")
            else ("Left edges", "Center", "Right edges")
        )
        rows = list(labels) + [BACK_ROW]
        emit("Alignment", rows, message, state, keep)
        return

    if kind == "resolution":
        name = parts[1]
        output = find_output(get_outputs(), name)
        rows = [f"{w}x{h}" for w, h in resolution_rows(output)] + [BACK_ROW]
        emit("Resolution", rows, message, state, keep)
        return

    if kind == "refresh":
        name = parts[1]
        output = find_output(get_outputs(), name)
        rows = [f"{m.hz:.3f} Hz" for m in refresh_modes(output)] + [BACK_ROW]
        emit("Refresh rate", rows, message, state, keep)
        return

    if kind == "transform":
        name = parts[1]
        rows = [
            "Normal (landscape)", "90 degrees", "180 degrees", "270 degrees",
            "Flipped", "Flipped 90", "Flipped 180", "Flipped 270",
        ] + [BACK_ROW]
        emit("Orientation", rows, message, state, keep)
        return

    if kind == "scale":
        name = parts[1]
        rows = [f"{scale:g}x" for scale in (1.0, 1.25, 1.5, 1.75, 2.0)]
        rows.append(BACK_ROW)
        emit("Scale", rows, message, state, keep)
        return

    if kind == "confirm":
        emit(
            "Keep display setting?", ["Keep change", "Revert now"],
            message or (
                f"Auto-reverts after {CONFIRM_SECONDS} seconds if unconfirmed."
            ),
            state, keep,
        )
        return

    raise MonitorError("Unknown menu state.")


def handle(state: str, arg: str) -> tuple[str | None, str]:
    parts = state.split("|")
    kind = parts[0]

    if kind == "main":
        if arg == EXIT_ROW:
            return None, ""
        if arg == SAVE_ROW:
            return "main", save_layout()
        outputs = [o for o in get_outputs() if o.enabled]
        for output in outputs:
            if arg == output.summary:
                return f"output|{output.name}", ""
        return "main", ""

    if kind == "output":
        name = parts[1]
        if arg == BACK_ROW:
            return "main", ""
        if arg == "Move by 1 / 10 / 100 pixels":
            return f"nudge|{name}|10", ""
        if arg == "Place beside another monitor":
            return f"relative|{name}", ""
        if arg == "Resolution":
            return f"resolution|{name}", ""
        if arg == "Refresh rate":
            return f"refresh|{name}", ""
        if arg == "Orientation / rotation":
            return f"transform|{name}", ""
        if arg == "Scale":
            return f"scale|{name}", ""
        return state, ""

    if kind == "nudge":
        name = parts[1]
        step = int(parts[2])
        if arg == BACK_ROW:
            return f"output|{name}", ""
        if arg.startswith("Step:"):
            step = {1: 10, 10: 100, 100: 1}[step]
            return f"nudge|{name}|{step}", ""
        deltas = {
            f"Left  -{step}": (-1, 0),
            f"Right +{step}": (1, 0),
            f"Up    -{step}": (0, -1),
            f"Down  +{step}": (0, 1),
        }
        if arg in deltas:
            dx, dy = deltas[arg]
            nudge(name, step, dx, dy)
            return f"nudge|{name}|{step}", ""
        return state, ""

    if kind == "relative":
        name = parts[1]
        if arg == BACK_ROW:
            return f"output|{name}", ""
        outputs = [
            o for o in get_outputs() if o.enabled and o.name != name
        ]
        for output in outputs:
            if arg == output.summary:
                return f"side|{name}|{output.name}", ""
        return state, ""

    if kind == "side":
        name, anchor = parts[1], parts[2]
        if arg == BACK_ROW:
            return f"relative|{name}", ""
        for side in ("left", "right", "above", "below"):
            if arg == f"{side} of {anchor}":
                return f"align|{name}|{anchor}|{side}", ""
        return state, ""

    if kind == "align":
        name, anchor, side = parts[1], parts[2], parts[3]
        if arg == BACK_ROW:
            return f"side|{name}|{anchor}", ""
        labels = (
            ("Top", "Center", "Bottom") if side in ("left", "right")
            else ("Left edges", "Center", "Right edges")
        )
        if arg in labels:
            align = ("start", "center", "end")[labels.index(arg)]
            cancel_pending_previews()
            current = {o.name: o for o in get_outputs()}
            x, y = relative_point(
                current[name], current[anchor], side, align,
            )
            positions = positions_of(list(current.values()))
            positions[name] = x, y
            apply(move_arguments(positions))
            return f"output|{name}", "Monitor moved."
        return state, ""

    if kind == "resolution":
        name = parts[1]
        if arg == BACK_ROW:
            return f"output|{name}", ""
        output = find_output(get_outputs(), name)
        for width, height in resolution_rows(output):
            if arg == f"{width}x{height}":
                matching = [
                    m for m in output.modes
                    if (m.width, m.height) == (width, height)
                ]
                current_hz = output.mode.hz if output.mode else 60
                selected = min(
                    matching, key=lambda m: abs(m.hz - current_hz),
                )
                path = start_preview(
                    ["--output", name, "--mode", selected.argument],
                )
                return f"confirm|{path}|{name}", ""
        return state, ""

    if kind == "refresh":
        name = parts[1]
        if arg == BACK_ROW:
            return f"output|{name}", ""
        output = find_output(get_outputs(), name)
        for mode in refresh_modes(output):
            if arg == f"{mode.hz:.3f} Hz":
                path = start_preview(
                    ["--output", name, "--mode", mode.argument],
                )
                return f"confirm|{path}|{name}", ""
        return state, ""

    if kind == "transform":
        name = parts[1]
        if arg == BACK_ROW:
            return f"output|{name}", ""
        labels = [
            "Normal (landscape)", "90 degrees", "180 degrees", "270 degrees",
            "Flipped", "Flipped 90", "Flipped 180", "Flipped 270",
        ]
        if arg in labels:
            path = start_preview(
                ["--output", name, "--transform", TRANSFORMS[labels.index(arg)]],
            )
            return f"confirm|{path}|{name}", ""
        return state, ""

    if kind == "scale":
        name = parts[1]
        if arg == BACK_ROW:
            return f"output|{name}", ""
        values = (1.0, 1.25, 1.5, 1.75, 2.0)
        labels = [f"{scale:g}x" for scale in values]
        if arg in labels:
            path = start_preview(
                ["--output", name, "--scale", f"{values[labels.index(arg)]:g}"],
            )
            return f"confirm|{path}|{name}", ""
        return state, ""

    if kind == "confirm":
        path, accepted, reverted, reverting = preview_files(Path(parts[1]))
        name = parts[2]
        if arg == "Keep change":
            accepted.write_text("kept", encoding="utf-8")
            if reverting.exists():
                # The timeout won the race; wait for its revert to finish.
                for _ in range(20):
                    if reverted.exists():
                        break
                    time.sleep(0.1)
                if reverted.exists():
                    reverted.unlink(missing_ok=True)
                    return (
                        f"output|{name}",
                        "Time expired; previous display settings were restored.",
                    )
            return f"output|{name}", "Display setting kept."
        if arg == "Revert now":
            revert_preview(path)
            return f"output|{name}", "Previous display settings restored."
        return state, ""

    raise MonitorError("Unknown menu state.")


def script_mode(arg: str) -> None:
    retv = os.environ.get("ROFI_RETV", "0")
    state = os.environ.get("ROFI_DATA") or "main"
    if retv == "0":
        state = "main"
        cleanup_previews()
    keep = arg if retv != "0" else None
    try:
        next_state, message = handle(state, arg)
        if next_state is not None:
            render(next_state, message, keep)
    except (MonitorError, OSError, KeyError, ValueError, IndexError) as exc:
        # Keep the user in the menu and show the problem instead of closing.
        try:
            render(state, str(exc), keep)
        except (MonitorError, OSError, KeyError, ValueError, IndexError):
            emit("Displays", [EXIT_ROW], str(exc), "main")


def launch_rofi() -> None:
    try:
        os.execvp(
            "rofi",
            [
                "rofi", "-show", "monitors",
                "-modes", f"monitors:{SCRIPT_PATH}",
            ],
        )
    except FileNotFoundError as exc:
        raise MonitorError(
            "Rofi is missing. Install rofi or rofi-wayland."
        ) from exc


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--install", action="store_true",
                        help="Add monitor include to MangoWM config.conf")
    parser.add_argument("--save", action="store_true",
                        help="Save live layout without opening Rofi")
    parser.add_argument("--list", action="store_true",
                        help="Print connected displays")
    parser.add_argument("--watchdog", metavar="STATE",
                        help=argparse.SUPPRESS)
    parser.add_argument("row", nargs="?",
                        help=argparse.SUPPRESS)
    args = parser.parse_args()

    if args.watchdog:
        return watchdog(args.watchdog)

    try:
        if args.install:
            install()
        elif args.save:
            print(save_layout())
        elif args.list:
            for output in get_outputs():
                print(output.summary)
        elif os.environ.get("ROFI_RETV") is None:
            launch_rofi()
        else:
            script_mode(args.row or "")
    except (MonitorError, OSError, KeyError, ValueError) as exc:
        print(f"monitorctl: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
