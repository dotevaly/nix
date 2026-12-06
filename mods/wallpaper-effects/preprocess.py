#!/usr/bin/env python3

import argparse
import hashlib
import json
import os
import sys
import tempfile
from pathlib import Path

CACHE = Path(
    os.environ.get(
        "XDG_CACHE_HOME",
        Path.home() / ".cache"
    )
) / "wallpaper-effects"

CONFIG = Path(
    os.environ.get(
        "XDG_CONFIG_HOME",
        Path.home() / ".config"
    )
) / "wallass/config.toml"

MODEL = os.environ.get(
    "WALLPAPER_SEGMENTATION_MODEL", "isnet-anime"
)

METHOD = os.environ.get(
    "WALLPAPER_INPAINT_METHOD", "opencv"
)

MAX_SIZE = int(
    os.environ.get("WALLPAPER_INPAINT_RESOLUTION", "1024")
)

EXTENSIONS = {
    ".png", ".jpg", ".jpeg", ".webp", ".gif"
}

PIPELINE_VERSION = "1"


def wallpaper_root():
    import tomllib

    if os.environ.get("WALL_DIR"):
        return Path(os.environ["WALL_DIR"]).expanduser().resolve()

    if CONFIG.is_file():
        with CONFIG.open("rb") as f:
            config = tomllib.load(f)

        if "wallpaper_dir" in config:
            return Path(
                config["wallpaper_dir"]
            ).expanduser().resolve()

    return Path.home() / "Nextcloud/Images/Wallpapers"


def cache_path(source):
    source = source.resolve()
    stat = source.stat()

    identity = [
        str(source),
        stat.st_size,
        stat.st_mtime_ns,
        MODEL,
        METHOD,
        MAX_SIZE,
        PIPELINE_VERSION,
    ]

    key = hashlib.sha256(
        json.dumps(identity).encode()
    ).hexdigest()

    return CACHE / "layers" / key


def ready(destination):
    return all(
        (destination / name).is_file()
        for name in [
            "foreground.png",
            "background.png",
            "mask.png",
            "metadata.json",
        ]
    )


def preprocess(source, session, inpainter):
    import cv2
    import numpy as np
    from PIL import Image, ImageOps, ImageFilter
    from rembg import remove

    source = source.resolve()
    destination = cache_path(source)

    if ready(destination):
        print(f"Cached: {source.name}")
        return destination

    print(f"Processing: {source.name}", flush=True)

    with Image.open(source) as image:
        original = ImageOps.exif_transpose(image).convert("RGB")

    # Generate the foreground mask.
    mask = remove(
        original,
        session=session,
        only_mask=True,
    ).convert("L")

    mask = mask.resize(
        original.size,
        Image.Resampling.BILINEAR,
    )

    mask_array = np.array(mask)
    coverage = np.count_nonzero(mask_array > 128) / mask_array.size

    # Reject obviously unsuitable segmentation results.
    if coverage > 0.85:
        raise ValueError(
            f"Unsuitable subject coverage: {coverage:.1%}"
        )

    if coverage < 0.02:
        print("No distinct subject; using background-only mode")
        mask = Image.new("L", original.size, 0)

    # Transparent foreground at original resolution.
    foreground = original.convert("RGBA")
    foreground.putalpha(mask)

    # Inpaint at a smaller resolution for efficiency.
    working = original.copy()
    working.thumbnail(
        (MAX_SIZE, MAX_SIZE),
        Image.Resampling.LANCZOS,
    )

    small_mask = mask.resize(
        working.size,
        Image.Resampling.BILINEAR,
    )

    # Expand the mask to remove outlines and edge remnants.
    binary = small_mask.point(
        lambda value: 255 if value > 32 else 0
    ).filter(ImageFilter.MaxFilter(15))

    if coverage < 0.02:
        reconstructed = working.copy()

    elif METHOD == "lama":
        reconstructed = inpainter(working, binary)

    else:
        reconstructed = Image.fromarray(
            cv2.inpaint(
                np.array(working),
                np.array(binary),
                5,
                cv2.INPAINT_TELEA,
            )
        )

    reconstructed = reconstructed.convert("RGB").resize(
        original.size,
        Image.Resampling.LANCZOS,
    )

    # Preserve the original background outside the subject.
    full_mask = binary.resize(
        original.size,
        Image.Resampling.BILINEAR,
    ).filter(ImageFilter.GaussianBlur(2))

    background = Image.composite(
        reconstructed,
        original,
        full_mask,
    )

    destination.parent.mkdir(
        parents=True,
        exist_ok=True,
    )

    # Publish only complete results.
    with tempfile.TemporaryDirectory(
        dir=destination.parent
    ) as temporary:
        temporary = Path(temporary)

        foreground.save(temporary / "foreground.png")
        background.save(temporary / "background.png")
        mask.save(temporary / "mask.png")

        metadata = {
            "source": str(source),
            "model": MODEL,
            "inpaint": METHOD,
            "coverage": float(coverage),
            "width": original.width,
            "height": original.height,
        }

        (temporary / "metadata.json").write_text(
            json.dumps(metadata, indent=2)
        )

        destination.mkdir(exist_ok=True)

        for file in temporary.iterdir():
            if file.name != "metadata.json":
                os.replace(file, destination / file.name)

        os.replace(
            temporary / "metadata.json",
            destination / "metadata.json",
        )

    print(f"Finished: {destination}")

    return destination


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument("files", nargs="*")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--lookup", type=Path)
    parser.add_argument("--status", action="store_true")

    args = parser.parse_args()

    # Cache lookup must not import or load any AI models.
    if args.lookup:
        try:
            destination = cache_path(args.lookup)

            if ready(destination):
                print(destination)
                return 0
        except OSError:
            pass

        return 1

    if args.status:
        layers = CACHE / "layers"

        entries = [
            p for p in layers.iterdir() if ready(p)
        ] if layers.exists() else []

        size = sum(
            f.stat().st_size
            for entry in entries
            for f in entry.iterdir()
            if f.is_file()
        )

        print(f"Processed wallpapers: {len(entries)}")
        print(f"Cache size: {size / 1024**2:.1f} MiB")
        print(f"Cache directory: {CACHE}")
        return 0

    files = [Path(p).expanduser() for p in args.files]

    if args.all:
        files.extend(
            p for p in wallpaper_root().rglob("*")
            if p.is_file()
            and p.suffix.lower() in EXTENSIONS
        )

    files = sorted(set(p.resolve() for p in files))

    if not files:
        parser.error("Provide wallpapers or use --all")

    pending = [
        p for p in files
        if not ready(cache_path(p))
    ]

    if not pending:
        print("All requested wallpapers are already cached")
        return 0

    # Only load models when actual preprocessing is required.
    os.environ.setdefault(
        "U2NET_HOME",
        str(CACHE / "models"),
    )

    from rembg import new_session

    session = new_session(
        MODEL,
        providers=["CPUExecutionProvider"],
    )

    inpainter = None

    if METHOD == "lama":
        from simple_lama_inpainting import SimpleLama

        inpainter = SimpleLama(device="cpu")

    failed = 0

    for source in pending:
        try:
            preprocess(source, session, inpainter)
        except Exception as error:
            failed += 1
            print(
                f"Failed: {source}: {error}",
                file=sys.stderr,
            )

    return int(failed > 0)


if __name__ == "__main__":
    sys.exit(main())
