#!/usr/bin/env python3
# Makes the sounds in mods/mcl_sounds_made from nothing but arithmetic (our own, CC0): run it from this
# folder, with ffmpeg on the path, to make them again or after changing one.
import math, os, random, struct, subprocess, tempfile, wave

RATE = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mods", "mcl_sounds_made", "sounds")

def silence(s): return [0.0] * int(s * RATE)

def tone(freq, length, decay=8.0, shape="sine", slide=0.0, vibrato=0.0, attack=0.003):
    out, phase = [], 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        f = freq * (1 + slide * t / length) * (1 + vibrato * math.sin(2 * math.pi * 6 * t))
        phase += f / RATE
        p = phase % 1.0
        v = math.sin(2 * math.pi * p) if shape == "sine" else (1 if p < 0.5 else -1) * 0.5 if shape == "square" else 2 * p - 1
        out.append(v * math.exp(-decay * t) * min(1.0, t / attack))
    return out

def noise(length, low=0.5, high=0.0, decay=10.0, attack=0.002, seed=1):
    r, out, a, b = random.Random(seed), [], 0.0, 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        a += (r.uniform(-1, 1) - a) * low       # low-pass
        b += (a - b) * high                     # what is taken away (high-pass)
        out.append((a - b) * math.exp(-decay * t) * min(1.0, t / attack))
    return out

def mix(*parts):
    """(start in seconds, gain, samples), ..."""
    n = max(int(s * RATE) + len(x) for s, _, x in parts)
    out = [0.0] * n
    for s, g, x in parts:
        k = int(s * RATE)
        for i, v in enumerate(x): out[k + i] += g * v
    return out

def echo(x, delay, gain, times):
    return mix(*[(delay * i, gain ** i, x) for i in range(times + 1)])

def save(name, x, peak=0.8):
    top = max(1e-6, max(abs(v) for v in x))
    fade = min(len(x), RATE // 100)
    for i in range(fade): x[-1 - i] *= i / fade
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp: path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in x))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", path, "-c:a", "libvorbis", "-q:a", "3",
                    "-fflags", "+bitexact", os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(path)

def wood(freq, seed=2, length=0.18):
    return mix((0, 1, noise(length, 0.35, 0.05, 35, seed=seed)), (0, 0.7, tone(freq, length, 28)),
               (0, 0.3, tone(freq * 2.7, length, 45)))
def clink(freq, length=0.35):
    return mix((0, 1, tone(freq, length, 14)), (0, 0.6, tone(freq * 2.76, length, 22)), (0, 0.3, tone(freq * 5.4, length, 35)))
def cloth(seed, length=0.25): return noise(length, 0.12, 0.02, 14, 0.02, seed)

def bubble(freq, length=0.09): return tone(freq, length, 30, slide=0.9, attack=0.008)
def bubbles(seed, n, span, low=250, high=800):
    r = random.Random(seed)
    return mix(*[(r.uniform(0, span), r.uniform(0.35, 1), bubble(r.uniform(low, high), r.uniform(0.05, 0.12))) for _ in range(n)])
def crackle(seed, n, span):
    r = random.Random(seed)
    return mix(*[(r.uniform(0, span), r.uniform(0.25, 1), noise(0.025, 0.85, 0.45, 150, seed=seed + i)) for i in range(n)])

def more():
    """1.12's sounds."""
    # the fishing rod: a swish with the line running off the reel; then the ratchet winding it back
    def click(f, seed): return mix((0, 1, noise(0.018, 0.8, 0.4, 180, seed=seed)), (0, 0.5, tone(f, 0.018, 160)))
    save("mcl_made_cast", mix((0, 1, noise(0.3, 0.3, 0.1, 9, 0.11, 60)),
                              *[(0.12 + 0.028 * i * (1 + i * 0.04), 0.35 - i * 0.022, click(2300, 61 + i)) for i in range(12)]), 0.55)
    save("mcl_made_reel", mix(*[(0.042 * i, 0.8 + 0.2 * (i % 2), click(1500 + 60 * (i % 3), 75 + i)) for i in range(11)]), 0.5)
    # the eye of ender: a rising shimmer as it leaves; glass when it breaks; a soft pop when it drops
    save("mcl_made_eye_throw", mix((0, 1, tone(330, 0.55, 5, slide=1.1, vibrato=0.04, attack=0.05)),
                                   (0.04, 0.5, tone(497, 0.5, 6, slide=1.1, vibrato=0.05, attack=0.06)),
                                   (0, 0.35, noise(0.4, 0.35, 0.2, 7, 0.1, 90))), 0.5)
    save("mcl_made_eye_break", mix((0, 1, noise(0.12, 0.9, 0.6, 40, seed=91)), (0.01, 0.8, clink(1250, 0.3)),
                                   (0.05, 0.5, clink(1780, 0.25)), (0, 0.6, tone(600, 0.3, 11, slide=-0.6))), 0.65)
    save("mcl_made_eye_pop", mix((0, 1, tone(260, 0.12, 22, slide=1.4)), (0.05, 0.35, clink(1400, 0.18))), 0.5)
    # oars in water
    for i in (1, 2):
        save("mcl_made_paddle." + str(i), mix((0, 1, noise(0.34, 0.16 + 0.04 * i, 0.02, 9, 0.07, 92 + i)),
                                              (0.08, 0.35, bubbles(94 + i, 6, 0.2))), 0.45)
    # drowning: a lungful of bubbles and a muffled gulp
    for i in (1, 2):
        save("mcl_made_drown." + str(i), mix((0, 0.9, bubbles(100 + i, 14, 0.3, 180, 620)), (0, 0.8, tone(150 - 20 * i, 0.3, 9, slide=-0.4, vibrato=0.08)),
                                             (0, 0.4, noise(0.4, 0.07, 0.01, 7, 0.03, 104 + i))), 0.7)
    # burning: a sizzle with sharp cracks
    for i in (1, 2):
        save("mcl_made_burn." + str(i), mix((0, 0.55, noise(0.4, 0.7, 0.35, 8, 0.02, 110 + i)), (0, 1, crackle(120 + 30 * i, 16, 0.3))), 0.65)
    # two more cave noises: a slow groan of stone, and a thin wind with drips
    def cave(x): return echo(x, 0.41, 0.45, 4)
    save("mcl_made_cave.5", cave(mix((0, 1, tone(58, 2.2, 1.1, "saw", 0.22, 0.05, 0.7)), (0.1, 0.35, noise(2.2, 0.03, 0.004, 1.1, 0.8, 130)),
                                     (1.1, 0.25, tone(116, 1.0, 2.5, slide=-0.2, attack=0.3)))), 0.45)
    save("mcl_made_cave.6", cave(mix((0, 1, noise(2.6, 0.06, 0.035, 0.7, 1.1, 131)), (0.6, 0.5, bubble(720, 0.14)),
                                     (1.5, 0.35, bubble(930, 0.12)), (2.1, 0.4, bubble(600, 0.16)))), 0.45)
    # the illusioner: a sly, hooded voice (a low hum through the nose, with a waver)
    def voice(freq, length, slide, seed, wave=0.03):
        return mix((0, 0.55, tone(freq, length, 3.5, "saw", slide, wave, 0.04)), (0, 1, tone(freq * 2.02, length, 4, slide=slide, vibrato=wave, attack=0.05)),
                   (0, 0.3, tone(freq * 3.9, length, 6, slide=slide, vibrato=wave, attack=0.05)), (0, 0.1, noise(length, 0.25, 0.1, 5, 0.05, seed)))
    save("mobs_mc_illusioner_random.1", mix((0, 1, voice(150, 0.3, 0.18, 140)), (0.27, 0.9, voice(178, 0.42, -0.25, 141))), 0.55)
    save("mobs_mc_illusioner_random.2", voice(165, 0.7, 0.3, 142, 0.07), 0.5)
    save("mobs_mc_illusioner_random.3", mix((0, 0.9, voice(196, 0.16, -0.1, 143)), (0.19, 1, voice(160, 0.16, -0.1, 144)), (0.38, 0.8, voice(132, 0.3, -0.2, 145))), 0.5)
    save("mobs_mc_illusioner_hurt.1", voice(235, 0.28, -0.4, 146), 0.65)
    save("mobs_mc_illusioner_hurt.2", voice(270, 0.22, -0.3, 147), 0.65)
    save("mobs_mc_illusioner_death", mix((0, 1, voice(230, 1.0, -0.65, 148, 0.1)), (0.55, 0.4, cloth(149, 0.4))), 0.65)
    # its two spells: darkness closing in, and the glassy chime of its copies
    save("mcl_made_illusion_blind", mix((0, 1, tone(420, 0.9, 2.5, slide=-0.75, vibrato=0.05, attack=0.25)),
                                        (0, 0.45, noise(0.9, 0.05, 0.008, 2.5, 0.35, 150))), 0.6)
    save("mcl_made_illusion_mirror", echo(mix(*[(0.07 * i, 0.9 - 0.1 * i, tone(f, 0.3, 11)) for i, f in enumerate((660, 880, 1109, 1318, 1760))]),
                                          0.16, 0.4, 2), 0.5)

def aquatic():
    """1.13: under the sea. All ours, from arithmetic, like the rest."""
    def bubble(seed, f, length=0.09):
        return tone(f, length, 30, slide=0.9, attack=0.008)
    r = random.Random(60)
    def bubbles(seed, n, span, lo, hi):
        q = random.Random(seed)
        return mix(*[(q.uniform(0, span), q.uniform(0.3, 1.0), bubble(seed + i, q.uniform(lo, hi))) for i in range(n)])
    # the deep's own noises
    for i in (1, 2, 3):
        save("mcl_made_water_ambient." + str(i),
             mix((0, 1, noise(5.0, 0.012, 0.002, 0.25, 1.8, 60 + i)), (0.6 * i, 0.5, bubbles(70 + i, 6 + 3 * i, 2.5, 220, 700)),
                 (1.2, 0.25, tone(58 + 9 * i, 3.2, 0.7, attack=1.4, vibrato=0.02))), 0.35)
    save("mcl_made_squid_ink", mix((0, 1, noise(0.4, 0.2, 0.03, 8, 0.03, 80)), (0.05, 0.7, bubbles(81, 9, 0.3, 250, 800))), 0.65)
    save("mcl_made_husk_convert", mix((0, 0.5, tone(110, 1.2, 2.2, "saw", -0.45, 0.09, 0.05)), (0.3, 0.8, bubbles(83, 14, 0.9, 150, 500)),
                                      (0.2, 0.5, noise(1.2, 0.06, 0.01, 2.0, 0.4, 84))), 0.7)
    for i in (1, 2, 3):
        # living coral: stony, with a wet squeak on top
        save("mcl_made_coral." + str(i), mix((0, 1, noise(0.14, 0.5, 0.12, 30, seed=85 + i)), (0, 0.5, tone(190 + 25 * i, 0.12, 35)),
                                             (0.02, 0.45, bubble(90 + i, 900 + 140 * i, 0.07))), 0.6)
        # kelp and seagrass
        save("mcl_made_wetgrass." + str(i), mix((0, 1, noise(0.18, 0.18, 0.04, 18, 0.02, 93 + i)),
                                                (0.03, 0.35, bubble(96 + i, 380 + 90 * i))), 0.55)
    # three slow pieces for under the water: held chords and a few high notes, in a long hall
    def pad(f, length): return mix((0, 0.5, tone(f, length, 0.28, attack=length * 0.35, vibrato=0.003)),
                                   (0, 0.3, tone(f * 1.004, length, 0.3, attack=length * 0.4)),
                                   (0, 0.08, tone(f * 2, length, 0.4, attack=length * 0.45)))
    def note(semi): return 220.0 * 2 ** (semi / 12)
    pieces = [([(0, 4, 7, 11), (-3, 0, 4, 7), (-7, -3, 0, 4), (-5, -1, 2, 7)], (16, 19, 23, 14)),
              ([(-4, 0, 3, 10), (-9, -4, 0, 7), (-2, 2, 5, 9), (-4, 0, 3, 7)], (15, 12, 17, 10)),
              ([(2, 5, 9, 12), (-2, 2, 5, 9), (0, 4, 7, 14), (-5, 2, 5, 12)], (21, 17, 19, 14))]
    for n, (chords, high) in enumerate(pieces):
        parts, q = [], random.Random(100 + n)
        for k in range(8):
            for semi in chords[k % 4]: parts.append((k * 6.0, 0.35, pad(note(semi - 12), 8.0)))
            for _ in range(q.randint(1, 3)):
                f = note(q.choice(high))
                parts.append((k * 6.0 + q.uniform(0.5, 5.0), 0.16, echo(tone(f, 1.6, 2.2, attack=0.02), 0.42, 0.45, 3)))
        parts.append((0, 0.12, noise(52.0, 0.006, 0.001, 0.0, 4.0, 110 + n)))
        save("mcl_music_water." + str(n + 1), mix(*parts), 0.55)

# 1.14: the bell, the crossbow, the raid horn
def village():
    def strike(f, long=2.2):
        return mix(*[(0, g, tone(f * m, long, d, attack=0.002)) for m, g, d in
                     ((1, 1, 1.6), (2.0, 0.55, 2.2), (2.4, 0.35, 2.8), (3.0, 0.25, 3.6), (4.5, 0.15, 6))])
    save("mcl_made_bell", mix((0, 0.3, noise(0.05, 0.8, 0.4, 80, seed=60)), (0, 1, strike(520))), 0.85)
    creak = tone(210, 0.55, 2.5, "saw", 0.5, 0.05, 0.08)
    save("mcl_made_crossbow_load", mix((0, 0.25, creak), (0.0, 0.5, wood(240, 61, 0.08)), (0.5, 1, wood(520, 62, 0.07))), 0.6)
    save("mcl_made_crossbow_shoot", mix((0, 1, tone(190, 0.22, 16, "saw", -0.5)), (0, 0.8, noise(0.12, 0.6, 0.2, 35, seed=63)),
                                        (0.01, 0.5, wood(380, 64, 0.08))), 0.8)
    horn = mix((0, 1, tone(147, 2.4, 0.7, "saw", 0.0, 0.012, 0.25)), (0, 0.6, tone(220, 2.4, 0.9, "saw", 0.0, 0.012, 0.35)),
               (0, 0.5, tone(73.5, 2.4, 0.6, attack=0.2)))
    save("mcl_made_raid_horn", echo(horn, 0.45, 0.3, 2), 0.75)
    # 1.14's animals and the ravager
    def cry(f, length, slide, seed, rough=0.15, shape="saw"):
        return mix((0, 1, tone(f, length, 4, shape, slide, 0.06, 0.02)), (0, rough, noise(length, 0.3, 0.08, 6, 0.02, seed)))
    for name, x in (("fox_random.1", mix((0, 1, cry(720, 0.16, 0.5, 70)), (0.2, 0.8, cry(690, 0.14, 0.4, 71)))),
                    ("fox_random.2", cry(540, 0.34, -0.35, 72)), ("fox_hurt", cry(900, 0.18, -0.4, 73)),
                    ("fox_death", cry(820, 0.55, -0.65, 74)),
                    ("panda_random.1", cry(230, 0.4, 0.25, 75, 0.3)), ("panda_random.2", mix((0, 1, cry(190, 0.18, 0.1, 76, 0.4)), (0.22, 0.8, cry(170, 0.2, -0.1, 77, 0.4)))),
                    ("panda_hurt", cry(330, 0.25, -0.3, 78, 0.3)), ("panda_death", cry(260, 0.8, -0.55, 79, 0.3)),
                    ("ravager_random.1", cry(75, 0.9, -0.15, 80, 0.8)), ("ravager_random.2", cry(92, 0.6, 0.2, 81, 0.9)),
                    ("ravager_hurt", cry(120, 0.45, -0.3, 82, 0.9)), ("ravager_death", cry(100, 1.5, -0.6, 83, 0.8)),
                    ("ravager_roar", cry(105, 1.3, 0.35, 84, 1.3))):
        save("mobs_mc_" + name, x, 0.7)


def main():
    os.makedirs(OUT, exist_ok=True)
    # item frames
    save("mcl_made_frame_place", mix((0, 1, wood(240)), (0.06, 0.4, wood(330, 3))), 0.7)
    save("mcl_made_frame_add", mix((0, 0.6, cloth(4, 0.14)), (0.07, 1, wood(420, 5, 0.1))), 0.6)
    save("mcl_made_frame_turn", wood(620, 6, 0.08), 0.45)
    save("mcl_made_frame_remove", mix((0, 0.8, wood(360, 7, 0.1)), (0.05, 0.6, cloth(8, 0.15))), 0.6)
    save("mcl_made_frame_break", mix((0, 1, wood(180, 9)), (0.05, 0.8, wood(260, 10)), (0.11, 0.5, wood(150, 11))), 0.8)
    # paintings
    save("mcl_made_painting_place", mix((0, 1, cloth(12, 0.3)), (0.12, 0.8, wood(200, 13))), 0.6)
    save("mcl_made_painting_break", mix((0, 1, noise(0.3, 0.5, 0.15, 10, seed=14)), (0.03, 0.8, wood(170, 15))), 0.7)
    # armor stand
    save("mcl_made_stand_place", mix((0, 1, wood(160, 16)), (0.09, 0.6, wood(230, 17))), 0.8)
    save("mcl_made_stand_hit", wood(310, 18, 0.14), 0.7)
    save("mcl_made_stand_break", mix(*[(0.05 * i, 1 - i * 0.14, wood(330 - 40 * i, 19 + i)) for i in range(5)]), 0.85)
    # leads
    creak = tone(150, 0.25, 6, "saw", 0.6, 0.08, 0.03)
    save("mcl_made_lead_tie", mix((0, 0.35, creak), (0.0, 1, cloth(25, 0.2)), (0.16, 0.7, wood(280, 26, 0.09))), 0.55)
    save("mcl_made_lead_break", mix((0, 1, noise(0.12, 0.7, 0.3, 30, seed=27)), (0.01, 0.6, tone(420, 0.18, 22, slide=-0.6))), 0.65)
    # a map drawn or copied: two strokes of a pen over paper
    save("mcl_made_map", mix((0, 1, noise(0.16, 0.8, 0.45, 9, 0.03, 28)), (0.2, 0.8, noise(0.22, 0.8, 0.45, 8, 0.04, 29))), 0.45)
    # combat
    save("mcl_made_knockback", mix((0, 1, tone(120, 0.28, 12, slide=-0.55)), (0, 0.8, noise(0.14, 0.3, 0.02, 28, seed=30))), 0.9)
    for i in (1, 2):
        save("mcl_made_thorns." + str(i), mix((0, 1, noise(0.09, 0.9, 0.5, 45, seed=30 + i)),
                                              (0.035, 0.7, clink(1500 + 250 * i, 0.12))), 0.6)
    save("mcl_made_sweep", noise(0.32, 0.45, 0.12, 9, 0.08, 34), 0.55)
    # witches: a high, cracked voice
    def cackle(seed, base, notes, gap):
        r = random.Random(seed)
        return mix(*[(gap * i, 1 - i * 0.08, mix((0, 1, tone(base * r.uniform(0.9, 1.15), gap * 1.3, 9, "saw", -0.25, 0.06, 0.02)),
                                                 (0, 0.25, noise(gap, 0.6, 0.3, 14, 0.02, seed + i)))) for i in range(notes)])
    save("mobs_mc_witch_random.1", cackle(40, 520, 4, 0.11), 0.55)
    save("mobs_mc_witch_random.2", cackle(41, 430, 2, 0.19), 0.5)
    save("mobs_mc_witch_random.3", cackle(42, 610, 6, 0.085), 0.55)
    save("mobs_mc_witch_hurt.1", cackle(43, 700, 1, 0.2), 0.65)
    save("mobs_mc_witch_hurt.2", cackle(44, 620, 2, 0.09), 0.65)
    save("mobs_mc_witch_death", mix((0, 1, tone(560, 0.8, 3.5, "saw", -0.7, 0.09, 0.03)), (0, 0.2, noise(0.8, 0.5, 0.25, 5, 0.05, 45))), 0.65)
    # horses fed, a chest hung on a donkey
    save("mcl_made_saddlebag", mix((0, 1, cloth(46, 0.3)), (0.14, 0.8, wood(300, 47, 0.12)), (0.24, 0.4, clink(900, 0.2))), 0.6)
    # caves: long low things with echoes (played to a player in the dark underground)
    def cave(x): return echo(x, 0.37, 0.45, 4)
    save("mcl_made_cave.1", cave(mix((0, 1, tone(73, 2.6, 1.1, attack=0.9, vibrato=0.015)), (0.2, 0.6, tone(77.5, 2.4, 1.2, attack=0.8)),
                                     (0, 0.5, noise(2.8, 0.015, 0.002, 0.8, 1.2, 50)))), 0.6)
    save("mcl_made_cave.2", cave(mix((0, 0.8, tone(410, 1.6, 2.2, slide=-0.45, attack=0.4, vibrato=0.02)),
                                     (0.1, 0.5, tone(207, 1.8, 2.0, slide=-0.3, attack=0.5)))), 0.45)
    save("mcl_made_cave.3", cave(mix((0, 1, noise(1.9, 0.08, 0.01, 1.4, 0.9, 51)), (0.5, 0.5, tone(95, 1.2, 2.5, slide=0.35, attack=0.4)))), 0.55)
    save("mcl_made_cave.4", cave(mix((0, 1, wood(130, 52, 0.3)), (0.55, 0.7, wood(110, 53, 0.3)), (1.3, 0.45, wood(150, 54, 0.25)),
                                     (0, 0.25, tone(52, 2.4, 1.0, attack=1.0)))), 0.55)
    more()
    aquatic()
    village()
    print("made", len(os.listdir(OUT)), "sounds in", OUT)

main()
