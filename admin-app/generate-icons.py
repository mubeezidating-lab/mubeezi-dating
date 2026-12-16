from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent
source = root / "assets" / "icon.jpg"
if not source.exists():
    raise SystemExit("Missing uploaded Mubeezi Admin icon.")

image = Image.open(source).convert("RGBA")
side = min(image.size)
left = (image.width - side) // 2
top = (image.height - side) // 2
image = image.crop((left, top, left + side, top + side))

res = root / "android" / "app" / "src" / "main" / "res"
sizes = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}
for folder, size in sizes.items():
    target = res / folder
    target.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(target / "ic_launcher.png")

adaptive = res / "mipmap-xxxhdpi"
adaptive.mkdir(parents=True, exist_ok=True)
canvas = Image.new("RGBA", (432, 432), (201, 0, 32, 255))
foreground = image.resize((324, 324), Image.Resampling.LANCZOS)
canvas.alpha_composite(foreground, ((432 - 324) // 2, (432 - 324) // 2))
canvas.save(adaptive / "ic_launcher_foreground.png")

anydpi = res / "mipmap-anydpi-v26"
anydpi.mkdir(parents=True, exist_ok=True)
xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
'''
(anydpi / "ic_launcher.xml").write_text(xml, encoding="utf-8")
(anydpi / "ic_launcher_round.xml").write_text(xml, encoding="utf-8")
values = res / "values"
values.mkdir(parents=True, exist_ok=True)
(values / "ic_launcher_background.xml").write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources><color name="ic_launcher_background">#C90020</color></resources>\n',
    encoding="utf-8",
)
print("Mubeezi Admin launcher icons generated.")
