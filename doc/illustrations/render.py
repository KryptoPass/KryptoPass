"""Renders the handbook illustrations: render.py <Chromium executable>. Needs Pillow."""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
MARGIN = 28

for page in sorted(HERE.glob("import-*.html")):
    with tempfile.TemporaryDirectory() as scratch:
        shot = Path(scratch) / "shot.png"
        subprocess.run(
            [
                sys.argv[1],
                "--headless",
                f"--user-data-dir={scratch}/profile",
                "--hide-scrollbars",
                "--default-background-color=00000000",
                "--force-device-scale-factor=2",
                "--window-size=860,1400",
                f"--screenshot={shot}",
                page.as_uri(),
            ],
            check=True,
            capture_output=True,
            timeout=30,
        )
        with Image.open(shot) as image:
            bottom = image.convert("RGBA").getbbox()[3] + MARGIN
            image.crop((0, 0, image.width, bottom)).save(
                HERE.parent / f"{page.stem}.png", optimize=True
            )
    print(page.stem)
