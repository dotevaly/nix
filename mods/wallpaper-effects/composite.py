#!/usr/bin/env python3

import sys
from PIL import Image, ImageOps

foreground_path, background_path, output_path = sys.argv[1:4]

with Image.open(foreground_path) as image:
    foreground = image.convert("RGBA")

with Image.open(background_path) as image:
    background = image.convert("RGBA")

background = ImageOps.fit(
    background,
    foreground.size,
    method=Image.Resampling.LANCZOS,
)

composite = Image.alpha_composite(
    background,
    foreground,
)

composite.convert("RGB").save(
    output_path,
    format="PNG",
    compress_level=1,
)
