#!/usr/bin/env python3
#
# audiocontrol — rofi menu to pick the default audio output/input.
#
#   rofi -show audio   the rofi mode: pick an output or input device
#   audiocontrol       the same menu
#
# Doubles as rofi's script-mode backend (man 5 rofi-script). Uses pactl
# (pipewire's pulse layer) and falls back to wpctl.
import sys
import os
import json
import subprocess
import shutil

ROFI_RETV = os.environ.get('ROFI_RETV')
ROFI_DATA = os.environ.get('ROFI_DATA', '')


def run_cmd(cmd):
    try:
        res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return res.stdout.decode('utf-8', errors='replace'), res.returncode
    except Exception:
        return '', 1


def have(cmd):
    return shutil.which(cmd) is not None


def pactl_devices(kind):
    "kind: sinks | sources -> [(name, description)]"
    if not have('pactl'):
        return []
    out, rc = run_cmd(['pactl', '--format=json', 'list', kind])
    if rc != 0:
        return []
    try:
        data = json.loads(out)
    except Exception:
        return []
    return [(d.get('name', ''), d.get('description') or d.get('name', ''))
            for d in data]


def wpctl_defaults():
    "parse `wpctl status` for default sink/source ids -> (sink_id, source_id)"
    if not have('wpctl'):
        return None, None
    out, rc = run_cmd(['wpctl', 'status'])
    if rc != 0:
        return None, None
    sink = source = None
    section = None
    for line in out.splitlines():
        stripped = line.strip()
        if stripped.endswith(':'):
            section = stripped[:-1].lower()
            continue
        if stripped.startswith('*') and 'id' in stripped:
            # e.g. " * 56. Built-in Audio Analog Stereo"
            m = None
            import re
            m = re.search(r'\*\s*(\d+)\.', stripped)
            if m:
                if section == 'sinks':
                    sink = m.group(1)
                elif section == 'sources':
                    source = m.group(1)
    return sink, source


def set_default_sink(name):
    if have('pactl'):
        run_cmd(['pactl', 'set-default-sink', name])
        # move playing streams so audio follows the new default
        out, rc = run_cmd(['pactl', 'list', 'short', 'sink-inputs'])
        if rc == 0:
            for line in out.splitlines():
                parts = line.split()
                if parts:
                    run_cmd(['pactl', 'move-sink-input', parts[0], name])
    elif have('wpctl') and name.isdigit():
        run_cmd(['wpctl', 'set-default', name])


def set_default_source(name):
    if have('pactl'):
        run_cmd(['pactl', 'set-default-source', name])
    elif have('wpctl') and name.isdigit():
        run_cmd(['wpctl', 'set-default', name])


def row_main():
    print('\x00prompt\x1faudio')
    print('\x00message\x1fselect default output / input')
    print('\x00no-custom\x1ftrue')
    print('\x00data\x1fmain')
    print('output devices')
    print('input devices')


def row_sinks():
    print('\x00prompt\x1foutputs')
    print('\x00message\x1fselect default output')
    print('\x00no-custom\x1ftrue')
    print('\x00data\x1fsinks')
    for name, desc in pactl_devices('sinks'):
        print(desc)
    print('.. go back')


def row_sources():
    print('\x00prompt\x1finputs')
    print('\x00message\x1fselect default input')
    print('\x00no-custom\x1ftrue')
    print('\x00data\x1fsources')
    for name, desc in pactl_devices('sources'):
        print(desc)
    print('.. go back')


def main():
    retv = ROFI_RETV or '0'
    if retv == '0':
        row_main()
        return
    arg = sys.argv[1] if len(sys.argv) > 1 else ''
    if retv in ('1', '2'):
        if arg == 'output devices':
            row_sinks()
        elif arg == 'input devices':
            row_sources()
        elif arg == '.. go back' or arg == '':
            row_main()
        elif ROFI_DATA == 'sinks':
            for name, desc in pactl_devices('sinks'):
                if arg == desc or arg == name:
                    set_default_sink(name)
                    row_sinks()
                    return
            row_sinks()
        elif ROFI_DATA == 'sources':
            for name, desc in pactl_devices('sources'):
                if arg == desc or arg == name:
                    set_default_source(name)
                    row_sources()
                    return
            row_sources()
        else:
            row_main()


if __name__ == '__main__':
    main()
