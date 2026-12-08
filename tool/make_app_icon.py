# Generate app_icon.ico from the SVG source in one step (UI-SHELL-19).
#
# Each of the seven sizes (16, 24, 32, 48, 64, 128, 256) is rendered
# directly from the SVG at that size by a headless browser (vector laid
# out at the target size, not downscaled from the 1024 render), then all
# frames are packed into the .ico with Pillow.
#
# Usage:
#   python tool/make_app_icon.py
# Requires: Pillow, Edge or Chrome installed at a standard path.

import os
import struct
import subprocess
import sys
import tempfile

from PIL import Image

SIZES = [16, 24, 32, 48, 64, 128, 256]

APP_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO_ROOT = os.path.dirname(os.path.dirname(APP_DIR))
SVG_PATH = os.path.join(REPO_ROOT, "docs", "ui", "design", "monotask-app-icon.svg")
ICO_PATH = os.path.join(
    APP_DIR, "windows", "runner", "resources", "app_icon.ico"
)

BROWSERS = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
]

WRAPPER_TEMPLATE = (
    "<!doctype html><html><head><style>"
    "*{margin:0;padding:0}img{display:block;width:%dpx;height:%dpx}"
    "</style></head><body><img src=\"%s\"></body></html>"
)


def find_browser():
    for path in BROWSERS:
        if os.path.exists(path):
            return path
    sys.exit("no Edge or Chrome found, looked at:\n" + "\n".join(BROWSERS))


def shoot(browser, url, size, out_png, profile):
    cmd = [
        browser,
        "--headless",
        "--disable-gpu",
        "--hide-scrollbars",
        "--no-first-run",
        "--no-default-browser-check",
        "--user-data-dir=" + profile,
        "--force-device-scale-factor=1",
        "--window-size=%d,%d" % (size, size),
        "--screenshot=" + out_png,
        url,
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if r.returncode != 0 or not os.path.exists(out_png):
        sys.exit("browser screenshot failed for size %d:\n%s\n%s" % (size, r.stdout, r.stderr))


def render_size(browser, size, workdir, profile):
    png = os.path.join(workdir, "icon_%d.png" % size)
    svg_url = "file:///" + SVG_PATH.replace("\\", "/")
    wrapper = os.path.join(workdir, "wrap_%d.html" % size)
    with open(wrapper, "w", encoding="ascii") as f:
        f.write(WRAPPER_TEMPLATE % (size, size, svg_url))
    shoot(browser, "file:///" + wrapper.replace("\\", "/"), size, png, profile)
    img = Image.open(png).convert("RGBA")
    if img.size != (size, size):
        sys.exit("render at %d produced %s, expected (%d, %d)" % (size, img.size, size, size))
    # The icon must not be a blank/cropped corner: the ring (light) and the
    # center dot (orange) must both be present.
    px = img.convert("RGB").load()
    has_ring = False
    has_dot = False
    for y in range(size):
        for x in range(size):
            r, g, b = px[x, y]
            if r > 200 and g > 200:
                has_ring = True
            if r > 140 and g < 110 and b < 90:
                has_dot = True
    if not (has_ring and has_dot):
        sys.exit("render at %d lost the ring or the center dot" % size)
    print("rendered %2d px  ok" % size)
    return img


def main():
    if not os.path.exists(SVG_PATH):
        sys.exit("svg source not found: " + SVG_PATH)
    browser = find_browser()
    with tempfile.TemporaryDirectory(prefix="make_app_icon_") as workdir:
        profile = os.path.join(workdir, "profile")
        os.mkdir(profile)
        frames = {s: render_size(browser, s, workdir, profile) for s in SIZES}
    base = frames[256]
    others = [frames[s] for s in SIZES[:-1]]
    base.save(
        ICO_PATH,
        format="ICO",
        sizes=[(s, s) for s in SIZES],
        append_images=others,
    )
    check = open(ICO_PATH, "rb").read()
    count = struct.unpack("<H", check[4:6])[0]
    if count != len(SIZES):
        sys.exit("ico has %d frames, expected %d" % (count, len(SIZES)))
    print("wrote %s (%d frames, %d bytes)" % (ICO_PATH, count, len(check)))


if __name__ == "__main__":
    main()
