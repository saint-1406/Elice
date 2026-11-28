"""Generates all pixel-art sprites for Elice.

Run:  python art/generate_sprites.py
Every character layer is a 48x64 canvas sharing the same anchor (feet centre at x=24, y=61),
so layers can be stacked in any combination. Shapes are painted with material keys; shading
and the 1px outline are derived automatically, then a few details are placed by hand.
"""
import json
import math
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets")
W, H = 48, 64

# material -> (light, base, dark, outline)
MATS = {}


def mat(name, light, base, dark, outline):
    MATS[name] = (light, base, dark, outline)


SKINS = [
    ((255, 232, 214), (250, 212, 186), (226, 170, 146), (122, 72, 66)),
    ((252, 220, 186), (240, 192, 150), (212, 150, 116), (112, 64, 52)),
    ((236, 190, 146), (214, 158, 110), (178, 118, 80), (96, 52, 36)),
    ((186, 132, 94), (158, 104, 70), (122, 74, 48), (66, 36, 26)),
    ((132, 90, 66), (106, 68, 48), (78, 48, 34), (40, 22, 18)),
]
HAIR_COLORS = [
    ("black", (88, 88, 116), (54, 52, 74), (34, 32, 48), (18, 16, 26)),
    ("brown", (168, 114, 78), (124, 80, 52), (90, 56, 38), (46, 28, 20)),
    ("blonde", (255, 238, 166), (240, 202, 104), (206, 154, 66), (118, 80, 34)),
    ("ginger", (252, 156, 86), (222, 104, 50), (170, 68, 36), (88, 34, 20)),
    ("pink", (255, 188, 218), (238, 132, 182), (194, 86, 142), (108, 40, 80)),
    ("blue", (146, 204, 255), (82, 142, 230), (54, 92, 182), (26, 40, 100)),
]
HAIR_STYLES = ["bob", "long", "spiky", "buns"]

mat("tee", (255, 255, 255), (238, 238, 234), (200, 200, 204), (92, 90, 104))
mat("shorts", (170, 176, 196), (136, 142, 166), (104, 108, 132), (50, 52, 70))
mat("sock", (255, 255, 255), (236, 236, 240), (196, 196, 210), (88, 88, 104))


class Layer:
    def __init__(self, outline=True, w=None, h=None):
        self.px = {}  # (x,y) -> [mat, shade or None]
        self.outline = outline
        self.w = w or W
        self.h = h or H

    def _mask(self, draw_fn):
        img = Image.new("L", (self.w, self.h), 0)
        draw_fn(ImageDraw.Draw(img))
        return [(x, y) for y in range(self.h) for x in range(self.w) if img.getpixel((x, y)) > 0]

    def paint(self, pts, m, shade=None):
        for p in pts:
            if 0 <= p[0] < self.w and 0 <= p[1] < self.h:
                self.px[p] = [m, shade]

    def erase(self, pts):
        for p in pts:
            self.px.pop(p, None)

    def rect(self, x0, y0, x1, y1, m, shade=None):
        self.paint([(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)], m, shade)

    def rrect(self, x0, y0, x1, y1, r, m, shade=None):
        self.paint(self._mask(lambda d: d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=255)), m, shade)

    def ellipse(self, x0, y0, x1, y1, m, shade=None):
        self.paint(self._mask(lambda d: d.ellipse([x0, y0, x1, y1], fill=255)), m, shade)

    def poly(self, pts, m, shade=None):
        self.paint(self._mask(lambda d: d.polygon(pts, fill=255)), m, shade)

    def dot(self, x, y, m, shade=None):
        self.paint([(x, y)], m, shade)

    def shade_where(self, pred, shade):
        for (x, y), v in self.px.items():
            if pred(x, y, v[0]):
                v[1] = shade

    def mirror_copy(self):
        """Mirror the left half onto the right half (symmetry about x=23.5)."""
        for (x, y), v in list(self.px.items()):
            if x <= 23:
                self.px[(47 - x, y)] = list(v)

    def render(self):
        img = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        same = lambda x, y, m: (x, y) in self.px and self.px[(x, y)][0] == m
        for (x, y), (m, shade) in self.px.items():
            light, base, dark, outline = MATS[m]
            if shade is None:
                if not same(x + 1, y, m) or not same(x, y + 1, m):
                    shade = "d"
                elif not same(x - 1, y, m) and not same(x, y - 1, m):
                    shade = "l"
                elif not same(x, y - 1, m) and same(x, y + 2, m):
                    shade = "l"
                else:
                    shade = "b"
            col = {"l": light, "b": base, "d": dark, "o": outline}.get(shade, shade)
            img.putpixel((x, y), tuple(col) + (255,))
        if self.outline:
            for y in range(self.h):
                for x in range(self.w):
                    if (x, y) in self.px:
                        continue
                    for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                        n = (x + dx, y + dy)
                        if n in self.px:
                            img.putpixel((x, y), MATS[self.px[n][0]][3] + (255,))
                            break
        return img


# ---------------------------------------------------------------- body & face
def body(skin_idx):
    mat("skin", *SKINS[skin_idx])
    L = Layer()
    L.rrect(12, 8, 35, 31, 8, "skin")           # big chibi head
    L.rrect(10, 18, 12, 24, 1, "skin")          # ears
    L.rrect(35, 18, 37, 24, 1, "skin")
    L.rect(21, 31, 26, 33, "skin", "d")         # neck in jaw shadow
    L.rrect(16, 33, 31, 45, 2, "tee")           # torso: base tee
    L.rrect(12, 34, 15, 38, 1, "tee")           # short sleeves
    L.rrect(32, 34, 35, 38, 1, "tee")
    L.rect(12, 39, 14, 43, "skin")              # arms
    L.rect(33, 39, 35, 43, "skin")
    L.rrect(12, 43, 14, 46, 1, "skin")          # hands
    L.rrect(33, 43, 35, 46, 1, "skin")
    L.rect(16, 45, 31, 49, "shorts")
    L.rect(18, 50, 22, 57, "skin")              # legs
    L.rect(25, 50, 29, 57, "skin")
    L.rrect(16, 56, 22, 61, 2, "sock")          # socks / feet
    L.rrect(25, 56, 31, 61, 2, "sock")
    # cheek & chin soft shadow
    L.shade_where(lambda x, y, m: m == "skin" and y == 31 and 16 <= x <= 31, "d")
    return L.render()


def face(kind="open"):
    mat("eye", (110, 96, 150), (54, 44, 78), (30, 24, 44), (20, 16, 30))
    mat("lash", (40, 30, 50), (40, 30, 50), (40, 30, 50), (40, 30, 50))
    mat("white", (255, 255, 255), (255, 255, 255), (255, 255, 255), (255, 255, 255))
    mat("mouth", (196, 90, 96), (150, 56, 66), (120, 40, 50), (90, 30, 40))
    mat("blush", (246, 150, 150), (240, 136, 140), (240, 136, 140), (240, 136, 140))
    L = Layer(outline=False)
    if kind == "open":
        for ex in (16, 29):
            L.rect(ex - (1 if ex == 16 else 0), 20, ex + 2 + (1 if ex == 29 else 0), 20, "lash", "b")
            L.rect(ex, 21, ex + 2, 23, "eye", "b")
            L.rect(ex, 23, ex + 2, 23, "eye", "l")
            L.dot(ex, 21, "white", "b")
        L.rect(23, 27, 24, 27, "mouth", "b")
    elif kind == "blink":
        for ex in (16, 29):
            L.rect(ex - (1 if ex == 16 else 0), 22, ex + 2 + (1 if ex == 29 else 0), 22, "lash", "b")
        L.rect(23, 27, 24, 27, "mouth", "b")
    else:  # happy ^ ^
        for x0 in (15, 28):
            for dx, y in ((0, 22), (1, 21), (2, 20), (3, 21), (4, 22)):
                L.dot(x0 + dx, y, "lash", "b")
        L.rect(22, 27, 25, 27, "mouth", "d")
        L.rect(23, 28, 24, 28, "mouth", "l")
    L.rect(14, 25, 15, 25, "blush", "b")
    L.rect(32, 25, 33, 25, "blush", "b")
    return L.render()


# ---------------------------------------------------------------- hair
def hair(style, part):
    """part: back | front | top. Uses material 'hair' (and 'hairB' for buns)."""
    L = Layer()
    if style == "bob":
        if part == "back":
            L.rrect(9, 8, 38, 33, 7, "hair")
        elif part == "top":
            L.rrect(10, 4, 37, 15, 8, "hair")
            L.rect(15, 6, 20, 6, "hair", "l"); L.rect(14, 7, 17, 7, "hair", "l")
        else:
            L.rect(12, 12, 35, 16, "hair")
            for x0 in (13, 19, 26, 31):
                L.rect(x0, 17, x0 + 3, 17, "hair")
            L.rrect(10, 12, 13, 29, 1, "hair")
            L.rrect(34, 12, 37, 29, 1, "hair")
    elif style == "long":
        if part == "back":
            L.rrect(9, 7, 38, 47, 7, "hair")
        elif part == "top":
            L.rrect(10, 4, 37, 15, 8, "hair")
            L.rect(15, 6, 20, 6, "hair", "l"); L.rect(14, 7, 17, 7, "hair", "l")
        else:
            L.rect(12, 12, 35, 15, "hair")
            L.rect(12, 16, 22, 16, "hair"); L.rect(12, 17, 18, 17, "hair"); L.rect(12, 18, 14, 18, "hair")
            L.rect(31, 16, 35, 16, "hair"); L.rect(33, 17, 35, 17, "hair")
            L.rrect(10, 12, 13, 41, 1, "hair")
            L.rrect(34, 12, 37, 41, 1, "hair")
            for y in (24, 31, 37):
                L.dot(11, y, "hair", "d"); L.dot(36, y, "hair", "d")
    elif style == "spiky":
        if part == "back":
            L.rrect(10, 8, 37, 26, 6, "hair")
        elif part == "top":
            L.rrect(10, 5, 37, 15, 7, "hair")
            for tri in ([(10, 10), (16, 6), (8, 1)], [(15, 7), (22, 5), (16, 0)],
                        [(21, 5), (27, 5), (24, -1)], [(26, 5), (33, 7), (31, 0)],
                        [(32, 6), (38, 10), (40, 2)]):
                L.poly(tri, "hair")
            L.rect(16, 7, 19, 7, "hair", "l")
        else:
            L.rect(12, 12, 35, 14, "hair")
            for tri in ([(12, 14), (18, 14), (14, 19)], [(17, 14), (24, 14), (20, 18)],
                        [(23, 14), (30, 14), (27, 19)], [(29, 14), (35, 14), (34, 18)]):
                L.poly(tri, "hair")
            L.rrect(10, 12, 12, 22, 1, "hair")
            L.rrect(35, 12, 37, 22, 1, "hair")
    elif style == "buns":
        if part == "back":
            L.rrect(10, 8, 37, 28, 6, "hair")
        elif part == "top":
            L.ellipse(6, 0, 17, 11, "hairB")
            L.ellipse(30, 0, 41, 11, "hairB")
            L.rrect(10, 5, 37, 15, 8, "hair")
            L.rect(15, 7, 20, 7, "hair", "l")
            L.rect(9, 3, 11, 3, "hairB", "l"); L.rect(33, 3, 35, 3, "hairB", "l")
        else:
            L.rect(12, 12, 35, 16, "hair")
            L.rect(14, 17, 33, 17, "hair")
            L.rrect(10, 12, 12, 26, 1, "hair")
            L.rrect(35, 12, 37, 26, 1, "hair")
    return L


# ---------------------------------------------------------------- clothes
mat("knit", (238, 134, 100), (208, 94, 72), (160, 62, 52), (82, 30, 30))
mat("knitcuff", (246, 170, 130), (226, 128, 96), (180, 86, 66), (82, 30, 30))
mat("cream", (255, 250, 236), (246, 236, 214), (214, 198, 170), (100, 86, 70))
mat("jacket", (116, 178, 198), (72, 134, 164), (46, 94, 126), (22, 44, 66))
mat("khaki", (226, 206, 156), (198, 172, 118), (158, 132, 86), (78, 60, 36))
mat("leather", (176, 114, 74), (134, 82, 52), (98, 58, 38), (48, 26, 16))
mat("sole", (90, 70, 64), (64, 48, 44), (44, 32, 30), (28, 20, 18))
mat("band", (70, 66, 86), (52, 48, 66), (36, 32, 48), (20, 18, 28))
mat("pinkin", (255, 196, 214), (246, 160, 190), (220, 120, 160), (110, 50, 80))
mat("wizard", (160, 112, 236), (114, 74, 204), (78, 48, 152), (36, 20, 80))
mat("gold", (255, 236, 140), (240, 196, 64), (196, 140, 36), (100, 64, 14))
mat("steel", (230, 236, 246), (180, 190, 206), (126, 134, 154), (50, 54, 72))
mat("plume", (255, 120, 110), (226, 64, 64), (170, 34, 44), (80, 14, 20))
mat("hoodie", (240, 180, 218), (214, 136, 192), (166, 94, 154), (82, 40, 82))
mat("hood", (214, 140, 190), (186, 108, 166), (140, 74, 130), (82, 40, 82))
mat("string", (255, 255, 255), (250, 246, 250), (220, 210, 220), (82, 40, 82))
mat("puffer", (255, 178, 90), (242, 132, 42), (198, 90, 30), (98, 40, 14))
mat("pufferS", (255, 178, 90), (242, 132, 42), (198, 90, 30), (98, 40, 14))
mat("pufferC", (255, 200, 130), (250, 160, 74), (210, 110, 40), (98, 40, 14))
mat("tabard", (226, 76, 76), (186, 44, 54), (134, 26, 40), (62, 10, 20))
mat("cape", (190, 52, 62), (150, 32, 46), (108, 20, 34), (54, 8, 18))
mat("belt", (150, 100, 60), (114, 72, 42), (84, 52, 30), (42, 24, 12))
mat("navy", (116, 126, 206), (74, 84, 174), (48, 54, 130), (22, 24, 66))
mat("denim", (128, 168, 226), (84, 124, 204), (56, 86, 152), (24, 36, 80))
mat("green", (146, 206, 134), (98, 170, 102), (64, 126, 74), (28, 60, 34))
mat("white", (255, 255, 255), (232, 232, 238), (186, 186, 202), (70, 70, 92))
mat("red", (255, 110, 110), (230, 64, 70), (176, 36, 50), (80, 14, 24))
mat("yellow", (255, 236, 120), (248, 204, 52), (206, 152, 30), (102, 66, 10))
mat("teal", (150, 230, 220), (80, 196, 190), (44, 146, 146), (20, 70, 72))
mat("wheel", (255, 160, 200), (236, 100, 160), (180, 60, 120), (86, 24, 60))
mat("metal", (200, 204, 214), (150, 156, 170), (110, 114, 130), (50, 52, 64))


def item_beanie():
    L = Layer()
    L.rrect(10, 2, 37, 14, 9, "knit")
    L.shade_where(lambda x, y, m: m == "knit" and x % 3 == 0 and 5 <= y <= 11, "d")
    L.rrect(9, 11, 38, 15, 2, "knitcuff")
    L.shade_where(lambda x, y, m: m == "knitcuff" and x % 2 == 0 and 12 <= y <= 14, "d")
    L.ellipse(20, 0, 27, 6, "cream")
    return L, None


def item_cat_ears():
    L = Layer()
    L.poly([(10, 9), (18, 5), (10, 0)], "band")
    L.poly([(29, 5), (37, 9), (37, 0)], "band")
    L.poly([(12, 7), (16, 5), (12, 2)], "pinkin", "b")
    L.poly([(31, 5), (35, 7), (35, 2)], "pinkin", "b")
    return L, None


def item_wizard_hat():
    L = Layer()
    L.poly([(13, 13), (34, 13), (29, 5), (36, 0), (24, 2), (19, 6)], "wizard")
    L.rect(13, 10, 34, 12, "gold")
    L.ellipse(5, 11, 42, 17, "wizard")
    for (x, y) in ((22, 6), (27, 4), (18, 9)):
        L.dot(x, y, "gold", "l")
    L.dot(36, 0, "gold", "l")
    return L, None


def item_knight_helmet():
    L = Layer()
    L.rrect(9, 3, 38, 32, 10, "steel")
    L.erase(L._mask(lambda d: d.rounded_rectangle([15, 16, 32, 29], radius=3, fill=255)))
    L.rect(14, 14, 33, 15, "steel", "d")
    L.rect(23, 14, 24, 21, "steel", "b")
    for (x, y) in ((11, 20), (36, 20), (11, 26), (36, 26), (18, 8), (29, 8)):
        L.dot(x, y, "steel", "l")
    L.ellipse(18, -3, 30, 5, "plume")
    L.poly([(26, 1), (34, 0), (38, 6), (30, 4)], "plume")
    return L, None


def item_short_jacket():
    L = Layer()
    L.rect(16, 33, 31, 43, "jacket")
    L.erase([(x, y) for y in range(35, 44) for x in range(22, 26)])
    L.rrect(11, 33, 14, 43, 1, "jacket")
    L.rrect(33, 33, 36, 43, 1, "jacket")
    L.rect(15, 33, 15, 37, "jacket"); L.rect(32, 33, 32, 37, "jacket")
    L.rect(17, 33, 30, 34, "jacket", "l")             # collar
    L.dot(21, 35, "jacket", "l"); L.dot(26, 35, "jacket", "l")
    L.rect(11, 42, 14, 43, "jacket", "d"); L.rect(33, 42, 36, 43, "jacket", "d")
    L.rect(16, 43, 21, 43, "jacket", "d"); L.rect(26, 43, 31, 43, "jacket", "d")
    L.dot(19, 38, "gold", "l"); L.dot(28, 38, "gold", "l")      # buttons / pocket rivets
    return L, None


def item_hoodie():
    L = Layer()
    L.rrect(15, 32, 32, 46, 3, "hoodie")
    L.rrect(10, 33, 13, 44, 1, "hoodie")
    L.rrect(34, 33, 37, 44, 1, "hoodie")
    L.rect(14, 33, 14, 37, "hoodie"); L.rect(33, 33, 33, 37, "hoodie")
    L.rect(10, 43, 13, 44, "hoodie", "d"); L.rect(34, 43, 37, 44, "hoodie", "d")
    L.rrect(16, 31, 31, 35, 2, "hood")
    L.rect(18, 39, 29, 39, "hoodie", "d"); L.rect(18, 40, 18, 43, "hoodie", "d"); L.rect(29, 40, 29, 43, "hoodie", "d")
    L.rect(21, 35, 21, 38, "string", "b"); L.rect(26, 35, 26, 38, "string", "b")
    B = Layer()
    B.rrect(11, 20, 36, 37, 7, "hood")
    return L, B


def item_puffer():
    L = Layer()
    L.rrect(15, 32, 32, 47, 4, "puffer")
    L.rrect(9, 33, 14, 44, 2, "pufferS")
    L.rrect(33, 33, 38, 44, 2, "pufferS")
    L.rrect(17, 31, 30, 34, 2, "pufferC")
    L.shade_where(lambda x, y, m: m == "puffer" and y in (36, 40, 44), "d")
    L.shade_where(lambda x, y, m: m == "pufferS" and y in (37, 41), "d")
    L.rect(23, 35, 23, 46, "metal", "b")
    return L, None


def item_knight_tunic():
    L = Layer()
    L.rect(16, 33, 31, 45, "steel")
    L.rrect(11, 33, 14, 43, 1, "steel")
    L.rrect(33, 33, 36, 43, 1, "steel")
    L.rect(15, 33, 15, 37, "steel"); L.rect(32, 33, 32, 37, "steel")
    L.shade_where(lambda x, y, m: m == "steel" and (x + y) % 2 == 0, "d")
    L.rect(18, 33, 29, 48, "tabard")
    L.rect(20, 49, 27, 49, "tabard")
    L.rect(16, 44, 31, 45, "belt")
    L.dot(23, 44, "gold", "l"); L.dot(24, 44, "gold", "b")
    for (x, y) in ((23, 36), (24, 36), (22, 37), (25, 37), (23, 38), (24, 38), (23, 39), (24, 39), (22, 38), (25, 38)):
        L.dot(x, y, "gold", "b")
    L.dot(23, 37, "gold", "l"); L.dot(24, 37, "gold", "l")
    B = Layer()
    B.rrect(11, 32, 36, 58, 3, "cape")
    B.shade_where(lambda x, y, m: x in (13, 34) and y > 40, "d")
    return L, B


def item_wide_trousers():
    L = Layer()
    L.poly([(16, 44), (31, 44), (33, 58), (25, 58), (24, 50), (23, 50), (22, 58), (14, 58)], "khaki")
    L.rect(16, 44, 31, 45, "khaki", "d")
    L.dot(19, 44, "khaki", "l"); L.dot(28, 44, "khaki", "l")
    L.shade_where(lambda x, y, m: x in (18, 29) and 49 <= y <= 56, "d")
    L.shade_where(lambda x, y, m: y == 57, "l")
    return L, None


def item_pleated_skirt():
    L = Layer()
    L.poly([(16, 44), (31, 44), (35, 53), (12, 53)], "navy")
    L.rect(16, 44, 31, 45, "navy", "l")
    L.shade_where(lambda x, y, m: y >= 47 and (x % 3 == 1), "d")
    L.rect(12, 53, 35, 53, "white", "b")
    return L, None


def item_denim_shorts():
    L = Layer()
    L.poly([(16, 44), (31, 44), (32, 51), (25, 51), (24, 47), (23, 47), (22, 51), (15, 51)], "denim")
    L.rect(16, 44, 31, 44, "denim", "d")
    L.shade_where(lambda x, y, m: y >= 50, "l")
    L.dot(21, 46, "gold", "b")
    return L, None


def item_long_skirt():
    L = Layer()
    L.poly([(16, 44), (31, 44), (36, 59), (11, 59)], "green")
    L.rect(16, 44, 31, 45, "green", "d")
    L.shade_where(lambda x, y, m: y >= 49 and x in (17, 23, 30), "d")
    L.rect(11, 58, 36, 59, "gold")
    return L, None


def _pair(L, fn):
    fn(L, 0)
    fn(L, 9)


def item_boots():
    L = Layer()
    def one(L, o):
        L.rrect(15 + o, 53, 22 + o, 61, 2, "leather")
        L.rect(15 + o, 61, 22 + o, 61, "sole", "b")
        L.rect(15 + o, 53, 22 + o, 54, "leather", "l")
        L.dot(18 + o, 56, "cream", "b"); L.dot(19 + o, 57, "cream", "b"); L.dot(18 + o, 58, "cream", "b")
    _pair(L, one)
    return L, None


def item_sneakers():
    L = Layer()
    def one(L, o):
        L.rrect(15 + o, 56, 22 + o, 61, 2, "white")
        L.rect(14 + o, 61, 22 + o, 61, "sole", "l")
        L.rect(16 + o, 58, 20 + o, 59, "red", "b")
        L.rect(15 + o, 56, 22 + o, 56, "white", "l")
    _pair(L, one)
    return L, None


def item_rain_boots():
    L = Layer()
    def one(L, o):
        L.rrect(16 + o, 48, 22 + o, 61, 1, "yellow")
        L.rect(15 + o, 48, 23 + o, 50, "yellow", "l")
        L.rect(15 + o, 51, 23 + o, 51, "yellow", "d")
        L.rect(16 + o, 61, 22 + o, 61, "sole", "b")
    _pair(L, one)
    return L, None


def item_roller_skates():
    L = Layer()
    def one(L, o):
        L.rrect(15 + o, 53, 22 + o, 60, 2, "teal")
        L.rect(15 + o, 53, 22 + o, 54, "white", "b")
        L.rect(15 + o, 61, 22 + o, 61, "metal", "b")
        L.rect(16 + o, 62, 17 + o, 63, "wheel")
        L.rect(20 + o, 62, 21 + o, 63, "wheel")
    _pair(L, one)
    return L, None


mat("navy2", (90, 104, 180), (52, 62, 140), (36, 42, 104), (18, 20, 56))
mat("tulle", (255, 214, 232), (250, 176, 210), (226, 136, 180), (120, 56, 92))
mat("plush", (255, 255, 255), (240, 238, 246), (206, 200, 220), (84, 80, 100))


def item_crown():
    L = Layer()
    L.poly([(17, 8), (30, 8), (31, 2), (27, 5), (23.5, 0), (20, 5), (16, 2)], "gold")
    L.rect(17, 7, 30, 8, "gold", "d")
    L.dot(23, 4, "red", "l"); L.dot(24, 4, "red", "b")
    L.dot(19, 6, "denim", "l"); L.dot(28, 6, "denim", "l")
    return L, None


def item_sailor_top():
    L = Layer()
    L.rect(16, 33, 31, 44, "white")
    L.rrect(11, 33, 14, 41, 1, "white")
    L.rrect(33, 33, 36, 41, 1, "white")
    L.rect(15, 33, 15, 37, "white"); L.rect(32, 33, 32, 37, "white")
    L.rect(11, 40, 14, 41, "navy2", "b"); L.rect(33, 40, 36, 41, "navy2", "b")
    L.poly([(15, 33), (32, 33), (32, 36), (23.5, 41), (15, 36)], "navy2")
    L.erase(L._mask(lambda d: d.polygon([(19, 33), (28, 33), (23.5, 38)], fill=255)))
    L.rect(20, 33, 27, 33, "white", "b")
    L.rect(22, 39, 25, 40, "red", "b"); L.dot(21, 41, "red", "d"); L.dot(26, 41, "red", "d")
    L.rect(16, 44, 31, 44, "white", "d")
    return L, None


def item_tutu():
    L = Layer()
    L.ellipse(9, 44, 38, 54, "tulle")
    for x in range(10, 38, 3):
        L.dot(x, 53, "tulle", "l")
    L.shade_where(lambda x, y, m: y >= 47 and x % 4 == 0, "d")
    L.rect(16, 44, 31, 45, "pinkin", "b")
    return L, None


def item_bunny_slippers():
    L = Layer()
    def one(L, o):
        L.rrect(14 + o, 55, 23 + o, 61, 3, "plush")
        L.rrect(15 + o, 50, 16 + o, 56, 1, "plush")
        L.rrect(20 + o, 50, 21 + o, 56, 1, "plush")
        L.rect(15 + o, 51, 15 + o, 54, "pinkin", "b"); L.rect(21 + o, 51, 21 + o, 54, "pinkin", "b")
        L.dot(17 + o, 57, "band", "b"); L.dot(20 + o, 57, "band", "b")
        L.dot(18 + o, 58, "pinkin", "d"); L.dot(19 + o, 58, "pinkin", "d")
        L.rect(14 + o, 61, 23 + o, 61, "plush", "d")
    _pair(L, one)
    return L, None


ITEMS = [
    ("beanie", "head", "Вязаная шапка", item_beanie, ["top"], True),
    ("cat_ears", "head", "Кошачьи ушки", item_cat_ears, [], False),
    ("wizard_hat", "head", "Шляпа волшебника", item_wizard_hat, ["top"], False),
    ("knight_helmet", "head", "Рыцарский шлем", item_knight_helmet, ["top", "front", "back"], False),
    ("short_jacket", "top", "Короткая куртка", item_short_jacket, [], True),
    ("hoodie", "top", "Худи с капюшоном", item_hoodie, [], False),
    ("puffer_jacket", "top", "Дутая куртка", item_puffer, [], False),
    ("knight_tunic", "top", "Туника с плащом", item_knight_tunic, [], False),
    ("wide_trousers", "bottom", "Широкие брюки", item_wide_trousers, [], True),
    ("pleated_skirt", "bottom", "Юбка в складку", item_pleated_skirt, [], False),
    ("denim_shorts", "bottom", "Джинсовые шорты", item_denim_shorts, [], False),
    ("long_skirt", "bottom", "Длинная юбка", item_long_skirt, [], False),
    ("boots", "shoes", "Ботинки", item_boots, [], True),
    ("sneakers", "shoes", "Кеды", item_sneakers, [], False),
    ("rain_boots", "shoes", "Резиновые сапоги", item_rain_boots, [], False),
    ("roller_skates", "shoes", "Ролики", item_roller_skates, [], False),
    ("crown", "head", "Корона", item_crown, [], False),
    ("sailor_top", "top", "Матроска", item_sailor_top, [], False),
    ("tutu", "bottom", "Юбка-пачка", item_tutu, [], False),
    ("bunny_slippers", "shoes", "Тапки-зайцы", item_bunny_slippers, [], False),
]
RARITY = {"beanie": "base", "short_jacket": "base", "wide_trousers": "base", "boots": "base",
          "knight_helmet": "rare", "knight_tunic": "rare", "wizard_hat": "rare", "roller_skates": "rare",
          "puffer_jacket": "rare", "crown": "rare"}


def icon_from(img, size=24):
    """Crop to content and centre on a square canvas (kept pixel-exact)."""
    bbox = img.getbbox()
    crop = img.crop(bbox)
    side = max(size, crop.width + 2, crop.height + 2)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(crop, ((side - crop.width) // 2, (side - crop.height) // 2), crop)
    return canvas


# ---------------------------------------------------------------- match-3 tiles
def tile(kind):
    S = 18
    mask_img = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(mask_img)
    colors = {
        "heart": ((255, 140, 150), (234, 70, 92), (180, 36, 64), (86, 14, 34)),
        "drop": ((150, 214, 255), (64, 150, 238), (36, 96, 190), (16, 40, 96)),
        "leaf": ((170, 236, 130), (92, 190, 84), (52, 134, 60), (20, 66, 30)),
        "star": ((255, 244, 150), (250, 204, 50), (214, 148, 26), (110, 64, 8)),
        "gem": ((222, 170, 255), (164, 96, 236), (112, 56, 184), (54, 20, 100)),
    }[kind]
    if kind == "heart":
        d.ellipse([1, 2, 9, 10], fill=255); d.ellipse([8, 2, 16, 10], fill=255)
        d.polygon([(1.5, 7), (15.5, 7), (8.5, 15.5)], fill=255)
    elif kind == "drop":
        d.ellipse([3, 6, 14, 16], fill=255); d.polygon([(8.5, 0.5), (3.4, 10), (13.6, 10)], fill=255)
    elif kind == "leaf":
        d.polygon([(2, 15), (2.5, 8), (6, 4), (11, 2), (16, 1), (15.5, 6), (13, 11), (8, 14.5)], fill=255)
    elif kind == "star":
        pts = []
        for i in range(10):
            r = 8.2 if i % 2 == 0 else 3.6
            a = -math.pi / 2 + i * math.pi / 5
            pts.append((8.5 + r * math.cos(a), 9.2 + r * math.sin(a)))
        d.polygon(pts, fill=255)
    elif kind == "gem":
        d.polygon([(4, 2), (13, 2), (16.5, 6.5), (8.5, 16.5), (0.5, 6.5)], fill=255)
    inside = lambda x, y: 0 <= x < S and 0 <= y < S and mask_img.getpixel((x, y)) > 0
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    light, base, dark, outline = colors
    for y in range(S):
        for x in range(S):
            if inside(x, y):
                if not inside(x + 1, y) or not inside(x, y + 1) or not inside(x + 1, y + 1):
                    c = dark
                elif not inside(x - 1, y) or not inside(x, y - 1):
                    c = light
                else:
                    c = base
                img.putpixel((x, y), c + (255,))
            elif any(inside(x + dx, y + dy) for dx, dy in ((0, 1), (0, -1), (1, 0), (-1, 0))):
                img.putpixel((x, y), outline + (255,))
    shine = {"heart": [(4, 5), (5, 4), (4, 6)], "drop": [(6, 9), (6, 10), (7, 8)],
             "leaf": [(7, 6), (8, 5), (9, 5)], "star": [(8, 5), (8, 6), (7, 8)],
             "gem": [(5, 4), (6, 4), (4, 5)]}[kind]
    for p in shine:
        img.putpixel(p, (255, 255, 255, 255))
    if kind == "leaf":
        for i in range(4, 12):
            img.putpixel((i + 1, 15 - i), dark + (255,))
    if kind == "gem":
        for x in range(2, 16):
            if inside(x, 6):
                img.putpixel((x, 6), light + (255,))
    return img


def pedestal():
    w, h = 40, 9
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 2, w - 1, h - 1], fill=(150, 132, 176, 255))
    d.ellipse([0, 0, w - 1, h - 3], fill=(206, 192, 228, 255))
    d.ellipse([4, 1, w - 5, h - 4], fill=(222, 210, 240, 255))
    return img


# ---------------------------------------------------------------- "Пушистый штурм"
mat("fluff", (255, 236, 160), (252, 196, 84), (220, 140, 50), (110, 60, 20))
mat("ink", (178, 128, 226), (126, 76, 186), (90, 48, 140), (40, 18, 66))
mat("inkbig", (150, 100, 206), (100, 56, 160), (70, 34, 118), (34, 12, 56))
mat("stone", (176, 160, 206), (132, 114, 168), (98, 82, 130), (40, 30, 60))
mat("stone2", (150, 134, 184), (112, 96, 148), (84, 70, 116), (40, 30, 60))
mat("wood", (196, 140, 90), (160, 104, 62), (120, 74, 42), (60, 34, 18))
mat("barrel", (255, 170, 200), (236, 118, 164), (190, 78, 128), (96, 30, 64))
mat("dark", (40, 30, 50), (40, 30, 50), (40, 30, 50), (20, 14, 26))


def tw_fluff(big=False):
    n = 15 if big else 9
    L = Layer(w=n, h=n)
    L.ellipse(0, 0, n - 1, n - 1, "fluff")
    # fur tufts
    L.dot(n // 2, 0, "fluff", "l")
    if big:
        L.poly([(4, 2), (7, -3), (10, 2)], "gold")
        L.dot(7, -1 + 1, "red", "l")
        for x in (4, 9):
            L.rect(x, 6, x + 1, 8, "dark", "b")
            L.dot(x, 6, "white", "b")
        L.rect(6, 10, 8, 10, "mouth", "b")
        L.dot(3, 10, "blush", "b"); L.dot(11, 10, "blush", "b")
    else:
        L.dot(3, 4, "dark", "b"); L.dot(5, 4, "dark", "b")
        L.dot(2, 6, "blush", "b"); L.dot(6, 6, "blush", "b")
    return L.render()


def tw_blob(big=False):
    n = 15 if big else 9
    m = "inkbig" if big else "ink"
    L = Layer(w=n, h=n)
    L.ellipse(0, 1, n - 1, n - 2, m)
    L.rect(1, n // 2, n - 2, n - 2, m)
    for x in range(1, n - 1, 3):
        L.dot(x, n - 1, m, "d")
    if big:
        L.poly([(1, 4), (2, -1), (5, 2)], m); L.poly([(13, 4), (12, -1), (9, 2)], m)
        for x in (4, 9):
            L.rect(x, 6, x + 1, 7, "white", "b"); L.dot(x + 1, 7, "dark", "b")
        L.rect(4, 5, 5, 5, "dark", "b"); L.rect(9, 5, 10, 5, "dark", "b")
        L.rect(5, 10, 9, 10, "dark", "b")
    else:
        L.dot(2, 4, "white", "b"); L.dot(6, 4, "white", "b")
        L.dot(3, 4, "dark", "b"); L.dot(5, 4, "dark", "b")
        L.dot(2, 3, "dark", "b"); L.dot(6, 3, "dark", "b")
    return L.render()


def tw_tower():
    L = Layer(w=48, h=40)
    L.rect(6, 10, 41, 38, "stone")
    for x in range(4, 44, 6):
        L.rect(x, 6, x + 3, 10, "stone2")
    L.rect(2, 14, 9, 38, "stone2"); L.rect(38, 14, 45, 38, "stone2")
    L.rect(1, 10, 10, 14, "stone"); L.rect(37, 10, 46, 14, "stone")
    L.shade_where(lambda x, y, m: m == "stone" and (y % 6 == 3 or (x + (y // 6) * 3) % 8 == 0) and y > 15, "d")
    L.rrect(18, 24, 29, 39, 5, "dark")
    L.rect(19, 30, 28, 39, "dark")
    L.rect(22, 1, 22, 9, "wood")
    L.poly([(23, 1), (31, 3), (23, 6)], "ink")
    L.rect(14, 17, 16, 20, "dark"); L.rect(31, 17, 33, 20, "dark")
    L.dot(15, 18, "gold", "l"); L.dot(32, 18, "gold", "l")
    return L.render()


def tw_launcher():
    L = Layer(w=22, h=18)
    L.rrect(7, 0, 14, 11, 2, "barrel")
    L.rect(6, 0, 15, 2, "barrel", "l")
    L.shade_where(lambda x, y, m: m == "barrel" and y in (5, 6), "d")
    L.rrect(2, 9, 19, 14, 2, "wood")
    L.ellipse(1, 11, 7, 17, "dark"); L.ellipse(14, 11, 20, 17, "dark")
    L.dot(4, 14, "metal", "b"); L.dot(17, 14, "metal", "b")
    return L.render()


def tower_sprites():
    d = os.path.join(OUT, "tower")
    os.makedirs(d, exist_ok=True)
    tw_fluff().save(os.path.join(d, "fluff.png"))
    tw_fluff(True).save(os.path.join(d, "fluff_big.png"))
    tw_blob().save(os.path.join(d, "blob.png"))
    tw_blob(True).save(os.path.join(d, "blob_big.png"))
    tw_tower().save(os.path.join(d, "tower.png"))
    tw_launcher().save(os.path.join(d, "launcher.png"))
    icon = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    icon.alpha_composite(tw_fluff(True), (1, 7))
    icon.alpha_composite(tw_fluff(), (14, 2))
    icon.alpha_composite(tw_fluff(), (14, 13))
    icon.save(os.path.join(d, "icon.png"))


def main():
    for sub in ("char", "items", "icons", "tiles"):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    for i in range(len(SKINS)):
        body(i).save(os.path.join(OUT, "char", f"body_{i}.png"))
    for kind in ("open", "blink", "happy"):
        face(kind).save(os.path.join(OUT, "char", f"face_{kind}.png"))
    for ci, (cname, *cols) in enumerate(HAIR_COLORS):
        mat("hair", *cols)
        l, b, dk, o = cols
        mat("hairB", l, b, dk, o)
        for style in HAIR_STYLES:
            for part in ("back", "front", "top"):
                hair(style, part).render().save(os.path.join(OUT, "char", f"hair_{style}_{part}_{cname}.png"))
    catalog = []
    for (iid, slot, name, fn, hides, starter) in ITEMS:
        front, back = fn()
        fimg = front.render()
        fimg.save(os.path.join(OUT, "items", f"{iid}.png"))
        entry = {"id": iid, "slot": slot, "name": name, "sprite": f"res://assets/items/{iid}.png",
                 "hides_hair": hides, "starter": starter, "rarity": RARITY.get(iid, "common"),
                 "icon": f"res://assets/icons/{iid}.png"}
        comp = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        if back is not None:
            bimg = back.render()
            bimg.save(os.path.join(OUT, "items", f"{iid}_back.png"))
            entry["sprite_back"] = f"res://assets/items/{iid}_back.png"
            comp.alpha_composite(bimg)
        comp.alpha_composite(fimg)
        icon_from(comp).save(os.path.join(OUT, "icons", f"{iid}.png"))
        catalog.append(entry)
    for i, kind in enumerate(("heart", "drop", "leaf", "star", "gem")):
        tile(kind).save(os.path.join(OUT, "tiles", f"tile_{i}.png"))
    pedestal().save(os.path.join(OUT, "char", "pedestal.png"))
    tower_sprites()

    appearance = {
        "skins": [{"id": i, "color": "#%02x%02x%02x" % SKINS[i][1]} for i in range(len(SKINS))],
        "hair_styles": [{"id": s, "name": n} for s, n in zip(HAIR_STYLES, ["Каре", "Длинные", "Ёжик", "Пучки"])],
        "hair_colors": [{"id": c[0], "color": "#%02x%02x%02x" % c[2]} for c in HAIR_COLORS],
    }
    with open(os.path.join(ROOT, "data", "items.json"), "w", encoding="utf-8") as f:
        json.dump({"items": catalog}, f, ensure_ascii=False, indent=2)
    with open(os.path.join(ROOT, "data", "appearance.json"), "w", encoding="utf-8") as f:
        json.dump(appearance, f, ensure_ascii=False, indent=2)

    # preview sheet for quick visual review (not used by the game)
    preview_outfit(os.path.join(ROOT, "art", "preview.png"))


def preview_outfit(path):
    def comp(skin, style, color, items):
        img = Image.new("RGBA", (W, H), (236, 230, 244, 255))
        hides = set()
        for iid in items:
            hides |= set(next(e for e in ITEMS if e[0] == iid)[4])
        def add(p):
            if os.path.exists(p):
                img.alpha_composite(Image.open(p))
        for iid in items:
            add(os.path.join(OUT, "items", f"{iid}_back.png"))
        if "back" not in hides: add(os.path.join(OUT, "char", f"hair_{style}_back_{color}.png"))
        add(os.path.join(OUT, "char", f"body_{skin}.png"))
        add(os.path.join(OUT, "char", "face_open.png"))
        order = {"shoes": 0, "bottom": 1, "top": 2}
        for iid in sorted([i for i in items if next(e for e in ITEMS if e[0] == i)[1] in order],
                          key=lambda i: order[next(e for e in ITEMS if e[0] == i)[1]]):
            add(os.path.join(OUT, "items", f"{iid}.png"))
        if "front" not in hides: add(os.path.join(OUT, "char", f"hair_{style}_front_{color}.png"))
        if "top" not in hides: add(os.path.join(OUT, "char", f"hair_{style}_top_{color}.png"))
        for iid in items:
            if next(e for e in ITEMS if e[0] == iid)[1] == "head":
                add(os.path.join(OUT, "items", f"{iid}.png"))
        return img
    looks = [
        (1, "bob", "brown", ["beanie", "short_jacket", "wide_trousers", "boots"]),
        (0, "long", "blonde", []),
        (2, "spiky", "black", ["cat_ears", "hoodie", "denim_shorts", "sneakers"]),
        (3, "buns", "pink", ["wizard_hat", "puffer_jacket", "pleated_skirt", "rain_boots"]),
        (4, "long", "ginger", ["knight_helmet", "knight_tunic", "long_skirt", "roller_skates"]),
        (1, "buns", "blue", ["short_jacket", "long_skirt", "roller_skates"]),
        (2, "bob", "blonde", ["crown", "sailor_top", "tutu", "bunny_slippers"]),
    ]
    sheet = Image.new("RGBA", (W * len(looks), H), (0, 0, 0, 0))
    for i, l in enumerate(looks):
        sheet.paste(comp(*l), (i * W, 0))
    sheet.resize((sheet.width * 5, sheet.height * 5), Image.NEAREST).save(path)


if __name__ == "__main__":
    main()
