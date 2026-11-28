"""Generates data/levels/tower.json — 12 levels of "Пушистый штурм".

Run:  python art/generate_levels.py
Field is 168x240 art pixels: tower at the top, launcher at y=226. Gates and walls are
placed between y=80 and y=200. Waves are generated from a few knobs per level.
After changing knobs, check balance with:  godot --headless --path . -s tests/balance_tower.gd
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def mul(x, y, v, w=40, **mv):
    return dict(op="mul", value=v, x=x, y=y, w=w, **mv)


def add(x, y, v, w=40, **mv):
    return dict(op="add", value=v, x=x, y=y, w=w, **mv)


def wall(x, y, w, h=6, **mv):
    return dict(x=x, y=y, w=w, h=h, **mv)


def waves(duration, start=4.0, every=7.0, n0=3, grow=0.25, big_from=None, big_every=3, big_n=1):
    out, t, i = [], start, 0
    while t < duration:
        n = int(n0 + grow * i)
        big = big_n if big_from is not None and t >= big_from and i % big_every == 0 else 0
        out.append({"t": round(t, 1), "n": n, "big": big})
        t += every
        i += 1
    return out


LEVELS = [
    dict(name="Первый залп", tower=230, base=12, time=80,
         gates=[mul(84, 150, 2, w=56)],
         waves=waves(80, every=5, n0=4, grow=0.3),
         items=["sailor_top", "cat_ears"]),
    dict(name="Две дорожки", tower=490, base=12, time=85,
         gates=[mul(44, 160, 2), add(124, 160, 3)],
         waves=waves(85, every=5, n0=5, grow=0.35),
         items=["tutu", "sneakers"]),
    dict(name="Лесенка", tower=460, base=12, time=90,
         gates=[mul(66, 178, 2, w=44), mul(100, 120, 2, w=44)],
         waves=waves(90, every=5, n0=5, grow=0.4),
         items=["bunny_slippers", "denim_shorts"]),
    dict(name="Качели", tower=740, base=11, time=90,
         gates=[mul(84, 140, 3, w=34, range=52, speed=1.1), add(84, 190, 2, w=60)],
         waves=waves(90, every=4.5, n0=6, grow=0.4),
         items=["crown", "hoodie"]),
    dict(name="Стена клякс", tower=380, base=11, time=95,
         gates=[mul(36, 172, 2, w=40), mul(132, 172, 2, w=40), add(84, 160, 4, w=30)],
         walls=[wall(84, 112, 70)],
         waves=waves(95, every=5, n0=5, grow=0.4, big_from=20, big_every=4),
         items=["pleated_skirt", "rain_boots"]),
    dict(name="Маятник", tower=440, base=10, time=95,
         gates=[mul(84, 178, 2, w=36, range=50, speed=1.3), mul(84, 112, 2, w=36, range=50, speed=1.3, phase=3.14)],
         waves=waves(95, every=4.5, n0=6, grow=0.5, big_from=12, big_every=3),
         items=["wizard_hat", "sailor_top"]),
    dict(name="Узкий проход", tower=600, base=10, time=100,
         gates=[mul(84, 150, 3, w=26), add(30, 185, 3, w=40), add(138, 185, 3, w=40)],
         walls=[wall(38, 130, 62), wall(130, 130, 62)],
         waves=waves(100, every=4.5, n0=7, grow=0.5, big_from=12, big_every=3),
         items=["puffer_jacket", "tutu"]),
    dict(name="Ловушка", tower=610, base=10, time=100,
         gates=[mul(84, 175, 4, w=26), mul(40, 120, 2, w=40), mul(128, 120, 2, w=40)],
         walls=[wall(84, 135, 34, range=46, speed=1.4)],
         waves=waves(100, every=4.5, n0=7, grow=0.55, big_from=10, big_every=2),
         items=["roller_skates", "bunny_slippers"]),
    dict(name="Тройной выбор", tower=1700, base=10, time=105,
         gates=[add(32, 165, 6, w=40), mul(84, 165, 2, w=40), mul(136, 165, 3, w=36), mul(84, 105, 2, w=50, range=30, speed=0.9)],
         walls=[wall(136, 130, 44, range=10, speed=2.0)],
         waves=waves(105, every=4, n0=8, grow=0.55, big_from=10, big_every=2),
         items=["knight_helmet", "crown"]),
    dict(name="Конвейер", tower=1100, base=9, time=110,
         gates=[mul(84, 190, 2, w=34, range=44, speed=1.0), mul(84, 150, 2, w=34, range=44, speed=1.0),
                mul(84, 110, 2, w=34, range=44, speed=1.0)],
         waves=waves(110, every=4, n0=8, grow=0.6, big_from=8, big_every=2),
         items=["knight_tunic", "long_skirt"]),
    dict(name="Осада", tower=1600, base=9, time=110,
         gates=[mul(48, 175, 2, w=48), add(124, 175, 8, w=40), mul(84, 110, 3, w=30, range=40, speed=1.5)],
         walls=[wall(60, 140, 40, range=30, speed=1.2), wall(108, 140, 40, range=30, speed=1.2, phase=3.14)],
         waves=waves(110, start=3, every=4, n0=9, grow=0.65, big_from=8, big_every=2, big_n=2),
         items=["crown", "sailor_top", "tutu", "bunny_slippers"]),
    dict(name="Чернильный король", tower=4000, base=9, time=120,
         gates=[mul(84, 192, 2, w=64), mul(42, 150, 3, w=32, range=20, speed=1.7), mul(126, 150, 3, w=32, range=20, speed=1.7, phase=3.14),
                add(84, 100, 10, w=28, range=56, speed=0.8)],
         walls=[wall(84, 128, 50, range=50, speed=1.1)],
         waves=waves(120, start=3, every=4, n0=9, grow=0.7, big_from=6, big_every=2, big_n=2),
         items=["cat_ears", "sneakers", "denim_shorts", "hoodie", "pleated_skirt", "rain_boots", "wizard_hat",
                "puffer_jacket", "roller_skates", "knight_helmet", "knight_tunic", "long_skirt",
                "crown", "sailor_top", "tutu", "bunny_slippers"]),
]


def main():
    out = []
    for i, L in enumerate(LEVELS):
        out.append({
            "id": f"tw_{i + 1}",
            "name": f"Уровень {i + 1}",
            "title": L["name"],
            "subtitle": f"«{L['name']}» · башня {L['tower']} · {L['time']} с",
            "goal": {"type": "destroy", "target": L["tower"]},
            "base_hp": L["base"],
            "time_limit": L["time"],
            "gates": L["gates"],
            "walls": L.get("walls", []),
            "waves": L["waves"],
            "reward": {"xp": 40 + 8 * i, "drop_chance": 0.6 if i == len(LEVELS) - 1 else 0.5, "items": L["items"]},
        })
    path = os.path.join(ROOT, "data", "levels", "tower.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"levels": out}, f, ensure_ascii=False, indent=1)
    print(f"{len(out)} levels -> {path}")


if __name__ == "__main__":
    main()
