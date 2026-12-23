"""Draw the NAS health icon and export every size the app needs.

The front of the NAS with its four bays, all lights green.

    python3 tool/make_icons.py
"""
from pathlib import Path

import gi
from PIL import Image

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
ICON = ROOT / "assets/icon"
RES = ROOT / "android/app/src/main/res"
TILE = "#DDE3E6"


def nas(mono: bool = False) -> str:
    """The machine, drawn in a 1024 box centred on (512, 512)."""
    body, tray, slot = ("#000", "#fff", "#000") if mono else ("url(#body)", "url(#tray)", "#101315")
    out = [f'<rect x="152" y="232" width="720" height="560" rx="64" fill="{body}"/>']
    for i in range(4):
        x = 200 + i * 160
        led = "#000" if mono else ("#46E28C")
        out.append(f'<rect x="{x}" y="280" width="144" height="400" rx="20" fill="{tray}"/>')
        out.append(f'<circle cx="{x + 72}" cy="352" r="30" fill="{led}"/>')
        for k in range(3):
            out.append(f'<rect x="{x + 33 + k * 32}" y="440" width="14" height="180" rx="7" fill="{slot}"/>')
    led = "#fff" if mono else "#46E28C"
    out.append(f'<circle cx="240" cy="736" r="20" fill="{led}"/>')
    return "\n".join(out)


def svg(body: str, scale: float, tile: bool) -> str:
    back = f'<rect width="1024" height="1024" rx="230" fill="{TILE}"/>' if tile else ""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>
<linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4A5258"/><stop offset="1" stop-color="#2B3034"/></linearGradient>
<linearGradient id="tray" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#30363A"/><stop offset="1" stop-color="#1A1E20"/></linearGradient>
</defs>
{back}<g transform="translate(512 512) scale({scale}) translate(-512 -512)">
{body}
</g></svg>
"""


def export(src: Path, out: Path, px: int) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    GdkPixbuf.Pixbuf.new_from_file_at_size(str(src), px, px).savev(str(out), "png", [], [])


def main() -> None:
    full, fg, mono = (ICON / f"nas-health{s}.svg" for s in ("", "-foreground", "-monochrome"))
    full.write_text(svg(nas(), 1.05, True))
    # Launchers keep the central 72 of 108 dp and may cut it to a circle.
    fg.write_text(svg(nas(), 0.74, False))
    # Themed icons use only the opacity: the white parts are cut out.
    cut = f'<mask id="cut"><rect width="1024" height="1024" fill="#000"/>{nas(True).replace("#000", "#T").replace("#fff", "#000").replace("#T", "#fff")}</mask>'
    mono.write_text(svg(cut + '<rect width="1024" height="1024" mask="url(#cut)"/>', 0.74, False))

    export(full, ICON / "nas-health.png", 512)
    Image.open(ICON / "nas-health.png").save(
        ROOT / "windows/runner/resources/app_icon.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        export(full, RES / f"mipmap-{name}/ic_launcher.png", px)
        export(fg, RES / f"mipmap-{name}/ic_launcher_foreground.png", round(px * 108 / 48))
        export(mono, RES / f"mipmap-{name}/ic_launcher_monochrome.png", round(px * 108 / 48))
    (RES / "mipmap-anydpi-v26").mkdir(exist_ok=True)
    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
""")
    (RES / "values/colors.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{TILE}</color>
</resources>
""")


if __name__ == "__main__":
    main()
