#!/usr/bin/env python3
"""Genererer alle iOS app-ikoner (lys, mørk og tonet iOS 18+), opstartsglyf og farvesæt til EV Ledger.
Bruger Pillow hvis installeret, ellers ffmpeg (virker direkte på både Kiosk og macOS)."""
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CAT = os.path.join(ROOT, "EVLedger", "Assets.xcassets")
WCAT = os.path.join(ROOT, "Widgets", "Assets.xcassets")
MASTER_OUT = os.path.join(ROOT, "tools", "icon-master.png")

SIZES = [
    (20, [2, 3]), (29, [2, 3]), (38, [2, 3]), (40, [2, 3]),
    (60, [2, 3]), (64, [2, 3]), (68, [2]), (76, [2]), (83.5, [2]), (1024, [1]),
]

FFMPEG = shutil.which("ffmpeg") or os.path.expanduser("~/.local/bin/ffmpeg")


def run_ffmpeg(args: list[str]) -> None:
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", *args], check=True)


def generate_with_ffmpeg(src: str) -> None:
    os.makedirs(os.path.dirname(MASTER_OUT), exist_ok=True)
    # Fladgør på EV Ledger natblå baggrund (#0B111A) og skalér til 1024x1024 RGB
    run_ffmpeg([
        "-f", "lavfi", "-i", "color=c=0x0B111A:s=1024x1024",
        "-i", src,
        "-filter_complex", "[1:v]scale=1024:1024:flags=lanczos[fg];[0:v][fg]overlay=0:0,format=rgb24",
        "-frames:v", "1", MASTER_OUT,
    ])
    tinted_master = os.path.join(ROOT, "tools", ".icon-tinted-tmp.png")
    run_ffmpeg([
        "-i", MASTER_OUT,
        "-vf", "hue=s=0,eq=contrast=1.15,format=rgb24",
        "-frames:v", "1", tinted_master,
    ])

    appicon_dir = os.path.join(CAT, "AppIcon.appiconset")
    os.makedirs(appicon_dir, exist_ok=True)
    for f in os.listdir(appicon_dir):
        if f.endswith(".png"):
            os.remove(os.path.join(appicon_dir, f))

    images = []
    for size, scales in SIZES:
        for sc in scales:
            px = int(round(size * sc))
            for app, master_path in (("", MASTER_OUT), ("dark", MASTER_OUT), ("tinted", tinted_master)):
                name = f"AppIcon-{str(size).replace('.', '_')}@{sc}x{('-' + app) if app else ''}.png"
                run_ffmpeg([
                    "-i", master_path,
                    "-vf", f"scale={px}:{px}:flags=lanczos,format=rgb24",
                    "-frames:v", "1", os.path.join(appicon_dir, name),
                ])
                entry = {
                    "filename": name,
                    "idiom": "universal",
                    "platform": "ios",
                    "size": f"{size}x{size}",
                }
                if sc != 1 or size != 1024:
                    entry["scale"] = f"{sc}x"
                if app:
                    entry["appearances"] = [{"appearance": "luminosity", "value": app}]
                images.append(entry)

    with open(os.path.join(appicon_dir, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)

    if os.path.exists(tinted_master):
        os.remove(tinted_master)

    for set_name, sizes in (("LaunchGlyph", [(2, 192), (3, 288)]), ("AppGlyph", [(2, 96), (3, 144)])):
        d = os.path.join(CAT, f"{set_name}.imageset")
        os.makedirs(d, exist_ok=True)
        imgs = []
        for sc, px in sizes:
            fn = f"{set_name}@{sc}x.png"
            run_ffmpeg([
                "-i", MASTER_OUT,
                "-vf", f"scale={px}:{px}:flags=lanczos,format=rgba",
                "-frames:v", "1", os.path.join(d, fn),
            ])
            imgs.append({"filename": fn, "idiom": "universal", "scale": f"{sc}x"})
        with open(os.path.join(d, "Contents.json"), "w") as f:
            json.dump({"images": imgs, "info": {"author": "xcode", "version": 1}}, f, indent=2)


def write_colorset(name: str, light_hex: str, dark_hex: str, cat: str) -> None:
    d = os.path.join(cat, f"{name}.colorset")
    os.makedirs(d, exist_ok=True)

    def comp(h: str) -> dict:
        return {
            "color-space": "srgb",
            "components": {
                "red": f"0x{h[0:2]}",
                "green": f"0x{h[2:4]}",
                "blue": f"0x{h[4:6]}",
                "alpha": "1.000",
            },
        }

    colors = [
        {"idiom": "universal", "color": comp(light_hex)},
        {"idiom": "universal", "appearances": [{"appearance": "luminosity", "value": "dark"}], "color": comp(dark_hex)},
    ]
    with open(os.path.join(d, "Contents.json"), "w") as f:
        json.dump({"colors": colors, "info": {"author": "xcode", "version": 1}}, f, indent=2)


def main() -> None:
    os.makedirs(CAT, exist_ok=True)
    os.makedirs(WCAT, exist_ok=True)
    for cat in (CAT, WCAT):
        with open(os.path.join(cat, "Contents.json"), "w") as f:
            json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

    src = sys.argv[1] if len(sys.argv) > 1 else MASTER_OUT
    generate_with_ffmpeg(src)

    write_colorset("LaunchBackground", "F1F5F9", "0B111A", CAT)
    write_colorset("AccentColor", "10B981", "10B981", CAT)
    write_colorset("WidgetBackground", "0B111A", "0B111A", WCAT)
    write_colorset("AccentColor", "10B981", "10B981", WCAT)
    print("EV Ledger iOS assets genereret OK")


if __name__ == "__main__":
    main()
