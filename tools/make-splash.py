#!/usr/bin/env python3
"""Render the boot splash artwork (run on the Mac; needs Pillow).

Outputs into config/plymouth/myshell/:
  orb.png      the logo: a soft orb in the wallpaper palette
  bullet.png   one password dot (for an encrypted-disk prompt)
  field.png    password field background
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "config/plymouth/myshell"
OUT.mkdir(parents=True, exist_ok=True)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def orb(size=360):
    s = size * 2                                   # supersample
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()
    c = s / 2
    r = s * 0.30
    deep, violet, peach = (36, 40, 120), (122, 80, 214), (250, 160, 120)
    for y in range(s):
        for x in range(s):
            dx, dy = x - c, y - c
            d = math.hypot(dx, dy)
            if d > r:
                continue
            # Light from the lower left, like the wallpaper's warm highlights.
            t = d / r
            ang = (math.atan2(dy, dx) + math.pi) / (2 * math.pi)
            rim = max(0.0, (t - 0.55) / 0.45) ** 1.6
            base = lerp(deep, violet, min(1, t * 1.2))
            warm = max(0.0, math.cos((ang - 0.62) * 2 * math.pi)) * rim
            col = lerp(base, peach, warm * 0.9)
            edge = min(1.0, (r - d) / (s * 0.006))  # anti-aliased edge
            px[x, y] = (*col, int(255 * edge))
    # Glow: blurred copy underneath.
    glow = img.filter(ImageFilter.GaussianBlur(s * 0.05))
    glow = Image.eval(glow, lambda v: v)
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    gl = glow.copy()
    alpha = gl.getchannel("A").point(lambda a: int(a * 0.55))
    gl.putalpha(alpha)
    out.alpha_composite(gl)
    out.alpha_composite(img)
    return out.resize((size, size), Image.LANCZOS)


def bullet(size=16):
    s = size * 4
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(img).ellipse((s * 0.2, s * 0.2, s * 0.8, s * 0.8), fill=(242, 244, 255, 255))
    return img.resize((size, size), Image.LANCZOS)


def field(w=280, h=44):
    s = 4
    img = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    ImageDraw.Draw(img).rounded_rectangle(
        (0, 0, w * s - 1, h * s - 1), radius=h * s // 2,
        fill=(255, 255, 255, 22), outline=(255, 255, 255, 52), width=s)
    return img.resize((w, h), Image.LANCZOS)


if __name__ == "__main__":
    orb().save(OUT / "orb.png")
    bullet().save(OUT / "bullet.png")
    field().save(OUT / "field.png")
    print("wrote", ", ".join(p.name for p in sorted(OUT.glob("*.png"))), "to", OUT, file=sys.stderr)


def avatar(c1, c2, size=256):
    """Diagonal two-colour gradient disc (built-in avatar choices)."""
    s = size * 2
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()
    for y in range(s):
        for x in range(s):
            t = (x + y) / (2 * s)
            px[x, y] = (*lerp(c1, c2, t), 255)
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, s - 1, s - 1), fill=255)
    img.putalpha(mask)
    return img.resize((size, size), Image.LANCZOS)


AVATARS = {
    "dusk": ((98, 72, 200), (250, 160, 120)),
    "ocean": ((20, 90, 140), (140, 240, 215)),
    "ember": ((150, 30, 70), (255, 170, 90)),
    "forest": ((30, 100, 70), (235, 215, 130)),
    "graphite": ((60, 64, 80), (180, 195, 225)),
    "lilac": ((120, 90, 220), (240, 170, 230)),
}

if __name__ == "__main__":
    av = OUT.parent.parent / "avatars"
    av.mkdir(parents=True, exist_ok=True)
    for name, (a, b) in AVATARS.items():
        avatar(a, b).save(av / f"{name}.png")
    print("wrote avatars to", av, file=sys.stderr)
