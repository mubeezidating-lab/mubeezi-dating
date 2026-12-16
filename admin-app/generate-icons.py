from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent
source = root / "assets" / "icon.png"
if not source.exists():
    raise SystemExit("Missing admin-app/assets/icon.png. Add the Mubeezi Admin logo there first.")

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
    image.resize((size, size), Image.Resampling.LANCZOS).save(target / "ic_launcher_round.png")

# Adaptive icon foreground: inset the complete logo so Android's icon mask
# does not cut off the wording or the gold frame.
adaptive = res / "mipmap-xxxhdpi"
adaptive.mkdir(parents=True, exist_ok=True)
canvas = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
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
    '''<?xml version="1.0" encoding="utf-8"?>
<resources><color name="ic_launcher_background">#C90020</color></resources>
''',
    encoding="utf-8",
)
print("Mubeezi Admin launcher icons generated.")
