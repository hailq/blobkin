"""Writes the lists of pictures that both apps draw: make-pictures.py <folder>.
The first line is the size of the sheet. Then, for each picture:
x y width height friend mood coat hat tiny time hop blink aloft build workout flex pastime dizzy mouth lean clothes ("-" leaves it to Pip)
or: x y width height scene night time kind felt cover humidity wind aqi strength
or: x y width height sticker name friend coat got"""
import sys
FRIENDS, MOODS = ["blob", "cat", "robot"], ["happy", "focus", "wave", "cheer", "hungry", "nap"]
COATS, HATS = ["mint", "pink", "lilac", "butter", "sky"], ["none", "flower", "beanie", "party", "crown", "wizard"]
W, H = 150, 143

def save(name, columns, pictures, w=W, h=H):
    with open(f"{sys.argv[1]}/{name}.txt", "w", encoding="utf-8", newline="\n") as f:
        print(columns * w, -(-len(pictures) // columns) * h, file=f)
        for i, p in enumerate(pictures):
            if isinstance(p, tuple):
                print(i % columns * w, i // columns * h, w, h, *p, file=f)
                continue
            p = dict(friend="blob", mood="happy", coat="mint", hat="none", tiny=0, time="-", hop=0, blink="-", aloft=0, build="soft", workout="-", flex=0, pastime="-", dizzy=0, mouth="-", lean=0, clothes="-") | p
            print(i % columns * w, i // columns * h, w, h, *(p[k] for k in ("friend", "mood", "coat", "hat", "tiny", "time", "hop", "blink", "aloft", "build", "workout", "flex", "pastime", "dizzy", "mouth", "lean", "clothes")), file=f)

# To look at: each friend's moods, hats and colors.
for f in FRIENDS:
    save("look-" + f, 6, [dict(friend=f, mood=m) for m in MOODS] + [dict(friend=f, hat=h, coat="pink") for h in HATS] + [dict(friend=f, coat=c, mood="wave") for c in COATS] + [dict(friend=f, aloft=1, coat="mint", hop=0.5)])
# To check: every friend in every mood, hat and color, still and moving.
everyone = [dict(friend=f, mood=m, hat=h, coat=c) for f in FRIENDS for m in MOODS for h in HATS for c in COATS]
save("all", 30, everyone)
save("all-moving", 30, [p | dict(time=round(0.2 + i * 0.37, 2)) for i, p in enumerate(everyone)])
# One movement in small steps, blinks and jumps.
save("motion", 24, [dict(friend=f, mood=m, time=round(t * 0.15, 2)) for f in FRIENDS for m in MOODS for t in range(24)]
     + [dict(friend=f, mood=m, hop=round(t / 8, 3), blink=t % 2, aloft=int(t > 3)) for f in FRIENDS for m in MOODS for t in range(8)])
# The tray icon in the sizes Windows uses, and the Mac's.
for w, h in [(16, 16), (20, 20), (24, 24), (32, 32), (48, 48), (48, 38)]:
    save(f"tray-{w}x{h}", 30, [dict(friend=f, mood=m, coat=c, tiny=1) for c in COATS for f in FRIENDS for m in MOODS], w, h)

# The gym: every machine, build and friend in small steps, and showing off.
BUILDS, WORKOUTS, PASTIMES = ["soft", "toned", "strong", "mighty"], ["run", "lift", "bike"], ["read", "water", "yoyo", "dance", "doze", "rest"]
SPECIAL = ["santa", "topper", "blossom", "hearts", "witch"]
ROUND = dict(run=0.7, lift=2.6, bike=1.2, read=5, water=3.2, yoyo=1.5, dance=1.1, doze=4, rest=4)
save("gym", 24, [dict(friend=f, mood="focus", workout=w, build=b, time=round(10 + ROUND[w] * t / 24, 4)) for w in WORKOUTS for f in FRIENDS for b in BUILDS for t in range(24)])
save("builds", 24, [dict(friend=f, mood=m, build=b, flex=x, coat=c, hat=h) for f in FRIENDS for b in BUILDS for m in MOODS for x in (0, 1) for c, h in (("mint", "none"), ("pink", "crown"))])
save("free", 24, [dict(friend=f, pastime=p, time=round(20 + ROUND[p] * t / 24, 4)) for p in PASTIMES for f in FRIENDS for t in range(24)] + [dict(friend=f, pastime=p, mood=m, hat=h, build="strong") for f in FRIENDS for p in PASTIMES for m in ("cheer", "wave") for h in ("none", "beanie")])
# Too many clicks, a cookie, peeking in from the edge, costumes and clothes.
save("moments", 24, [dict(friend=f, dizzy=1, time=round(t * 0.13, 2), clothes=c) for f in FRIENDS for t in range(12) for c in ("-", "u")]
     + [dict(friend=f, mouth="munch", time=round(t * 0.0913, 4), blink=0) for f in FRIENDS for t in range(24)] + [dict(friend=f, mouth="open", mood=m) for f in FRIENDS for m in MOODS]
     + [dict(friend=f, lean=l, mood=m, aloft=a) for f in FRIENDS for l in (-60, -35, 35, 60) for m in ("happy", "wave") for a in (0, 1)])
CLOTHES = ["s", "u", "g", "m", "su", "sg", "um", "sum", "gm"]
save("clothes", 27, [dict(friend=f, mood=m, clothes=c, hat=h) for f in FRIENDS for m in MOODS for c in CLOTHES for h in ("none", "wizard", "santa")]
     + [dict(friend=f, mood="focus", workout=w, clothes=c) for f in FRIENDS for w in WORKOUTS for c in CLOTHES] + [dict(friend=f, pastime=p, clothes=c, mouth=o) for f in FRIENDS for p, o in (("read", "-"), ("rest", "-"), ("doze", "-"), ("-", "munch")) for c in CLOTHES])
save("costumes", 30, [dict(friend=f, mood=m, hat=h, workout=w) for f in FRIENDS for h in SPECIAL for m in MOODS for w in ("-", "run")])
# To look at.
save("look-new", 6, [dict(mood="focus", workout=w, build=b, coat=c) for w, b, c in (("run", "soft", "mint"), ("lift", "strong", "pink"), ("bike", "toned", "sky"))] + [dict(friend=f, flex=1, build=b, coat="butter") for f, b in (("blob", "toned"), ("cat", "strong"), ("robot", "mighty"))]
     + [dict(pastime=p, friend=FRIENDS[i % 3], coat=COATS[i % 5]) for i, p in enumerate(PASTIMES)] + [dict(hat=h, friend=FRIENDS[i % 3], coat=COATS[i % 5]) for i, h in enumerate(SPECIAL)] + [dict(dizzy=1, coat="lilac")]
     + [dict(mouth="open"), dict(mouth="munch", friend="cat", coat="pink")] + [dict(clothes=c, friend=FRIENDS[i % 3]) for i, c in enumerate(("s", "u", "g", "m"))])
# The hills in every weather: night time kind felt cover humidity wind aqi strength.
SKIES = [("-", 0, "-", 0, 0, 0, 0), ("sun", 20, 0, 50, 5, 20, 0.6), ("sun", 38, 0, 40, 5, 20, 0.6), ("sun", -8, 10, 40, 5, 20, 0.6), ("sun", 22, 10, 40, 5, 260, 0.6), ("cloud", 18, 50, 50, 15, 20, 0.6), ("cloud", 18, 100, 95, 5, 20, 0.6), ("cloud", 14, 90, 60, 55, 20, 0.6),
         ("fog", 9, 100, 99, 3, 20, 0.6), ("rain", 12, 90, 90, 10, 20, 0.3), ("rain", 12, 100, 95, 50, 20, 1), ("storm", 16, 100, 90, 30, 20, 1), ("snow", -2, 100, 90, 5, 20, 0.6), ("snow", -9, 100, 90, 45, 20, 1)]
save("skies", 7, [("scene", n, t, *k) for n in (0, 1) for t in ("-", 3.3, 17.21) for k in SKIES], 340, 152)
import re
NAMES = [n for l in re.findall(r"^    case (\w+(?:, \w+){7})$", open("../Sources/BlobkinCore/Stickers.swift", encoding="utf-8").read(), re.M) for n in l.split(", ")]
assert len(NAMES) == 32, NAMES
WRITTEN = ["three", "week", "month", "hundred"] # these have numbers on them, and every system has its own letters
save("look-stickers", 8, [("sticker", n, "blob", "mint", 1) for n in NAMES] + [("sticker", n, "cat", "pink", 0) for n in NAMES[:8]], 150, 150)
save("stickers", 28, [("sticker", n, f, c, 1) for f, c in (("blob", "mint"), ("cat", "pink"), ("robot", "sky")) for n in NAMES if n not in WRITTEN], 108, 108)
