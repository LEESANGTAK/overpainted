# Cut the 2x2 soulstone sprite sheets from tools/soul-art.mjs into single sprites for the mockup.
#   python tools/soul-slice.py <out-dir> <sheet.png>=<name,name,name,name> [...] [backdrop=<image.png>]
# Each quarter is trimmed to its visible pixels, padded square and scaled to 256 px
# (a name ending in ! is only trimmed, kept at its natural size).
import sys
from pathlib import Path
from PIL import Image

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
for arg in sys.argv[2:]:
    src, names = arg.split('=', 1)
    if src == 'backdrop':
        im = Image.open(names).convert('RGB'); im.thumbnail((1536, 1024))
        im.save(out / 'backdrop.jpg', quality=88); print('backdrop.jpg'); continue
    sheet = Image.open(src).convert('RGBA'); w, h = sheet.size
    for i, name in enumerate(names.split(',')):
        q = sheet.crop(((i % 2) * w // 2, (i // 2) * h // 2, (i % 2 + 1) * w // 2, (i // 2 + 1) * h // 2))
        alpha = q.getchannel('A').point(lambda a: 255 if a > 24 else 0)
        q = q.crop(alpha.getbbox())
        if name.endswith('!'):  # pieces fitted together in code (crystal in its cradle): trimmed, natural size
            q.save(out / f'{name[:-1]}.png'); print(name[:-1], q.size); continue
        if name == 'cell':  # the ground cell fills its board cell: keep its own shape, no padding
            q.resize((256, round(256 * q.height / q.width)), Image.LANCZOS).save(out / 'cell.png'); print(name, q.size); continue
        s = max(q.size) + 8
        sq = Image.new('RGBA', (s, s)); sq.alpha_composite(q, ((s - q.width) // 2, (s - q.height) // 2))
        sq.resize((256, 256), Image.LANCZOS).save(out / f'{name}.png'); print(name, q.size)
