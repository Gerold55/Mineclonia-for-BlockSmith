#!/usr/bin/env python3
# Makes the sounds in mods/mcl_sounds_made from nothing but arithmetic (our own, CC0): run it from this
# folder, with ffmpeg on the path, to make them again or after changing one.
import math, os, random, struct, subprocess, sys, tempfile, wave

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

def save(name, x, peak=0.8, fade_out=True):
    top = max(1e-6, max(abs(v) for v in x))
    fade = min(len(x), RATE // 100) if fade_out else 0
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


def bees():
    """1.15's sounds: wings, stings, hives."""
    def buzz(f, length, seed, wobble=28.0, amp=0.35):
        out = tone(f, length, 0.6, shape="saw", vibrato=0.035, attack=0.12)
        r = random.Random(seed)
        phase = r.uniform(0, 6.28)
        low, soft = 0.0, []
        for i, v in enumerate(out):
            t = i / RATE
            low += (v - low) * amp                                  # (take the edge off the saw)
            fade = min(1.0, (length - t) / 0.15)
            soft.append(low * fade * (0.75 + 0.25 * math.sin(2 * math.pi * wobble * t + phase)))
        return soft
    save("mcl_made_bee.1", mix((0, 1, buzz(196, 1.1, 1)), (0, 0.4, buzz(393, 1.1, 2))), 0.4)
    save("mcl_made_bee.2", mix((0, 1, buzz(212, 0.9, 3)), (0, 0.4, buzz(420, 0.9, 4))), 0.4)
    save("mcl_made_bee_angry.1", mix((0, 1, buzz(285, 1.0, 5, 41, 0.6)), (0, 0.7, buzz(301, 1.0, 6, 37, 0.6))), 0.6)
    save("mcl_made_bee_hurt", mix((0, 1, buzz(330, 0.25, 7, 55, 0.7)), (0, 0.5, noise(0.12, 0.7, 0.3, 30, seed=7))), 0.6)
    save("mcl_made_bee_death", tone(300, 0.6, 3, shape="saw", slide=-0.6, vibrato=0.08, attack=0.01), 0.45)
    save("mcl_made_bee_sting", mix((0, 1, noise(0.05, 0.9, 0.5, 70, seed=8)), (0.01, 0.6, buzz(360, 0.2, 9, 60, 0.7))), 0.6)
    save("mcl_made_bee_work", mix((0, 0.6, buzz(160, 0.5, 10)), bubbles_part(11)), 0.45)
    save("mcl_made_bee_hive", mix((0, 0.8, wood(170, 12, 0.15)), (0.05, 0.5, buzz(175, 0.35, 13))), 0.45)
    save("mcl_made_hive_shear", mix((0, 1, noise(0.07, 0.85, 0.5, 45, seed=14)), (0.11, 0.9, noise(0.06, 0.85, 0.5, 50, seed=15)),
                                    (0.16, 0.6, wood(140, 16, 0.2))), 0.65)

    save("mcl_made_honey_slide", mix((0, 1, noise(0.3, 0.1, 0.02, 9, 0.05, 17)), (0.05, 0.6, bubbles(18, 4, 0.2, 130, 300))), 0.5)

    # 1.15: the golem cracking, and being mended
    save("mcl_made_golem_crack", mix((0, 1, noise(0.12, 0.6, 0.2, 30, seed=19)), (0.02, 0.8, clink(190, 0.3)), (0.09, 0.6, noise(0.1, 0.8, 0.4, 40, seed=20))), 0.7)
    save("mcl_made_golem_mend", mix((0, 1, clink(330, 0.4)), (0.12, 0.8, clink(440, 0.45))), 0.6)

def bubbles_part(seed):
    return (0.05, 0.8, bubbles(seed, 6, 0.35, 200, 500))

def nether():
    """1.16: piglins, hoglins, striders, the respawn anchor, the lodestone, the smithing table and the Nether's music.
    All ours, from arithmetic. (python make_sounds.py nether  makes only these.)"""
    def snort(f, length, seed, slide=-0.3, breath=0.5):
        return mix((0, 1, tone(f, length, 7, "saw", slide, 0.09, 0.02)), (0, 0.5, tone(f * 1.51, length, 9, "square", slide, 0.05, 0.02)),
                   (0, breath, noise(length, 0.22, 0.05, 9, 0.02, seed)))
    for i, f in enumerate((165, 140, 190), 1):
        save("mcl_made_piglin_idle." + str(i), mix((0, 1, snort(f, 0.22, 200 + i)), (0.2 + 0.04 * i, 0.7, snort(f * 0.85, 0.18, 210 + i))), 0.55)
    save("mcl_made_piglin_hurt", snort(330, 0.28, 220, -0.45), 0.7)
    save("mcl_made_piglin_death", mix((0, 1, snort(280, 0.35, 221, -0.5)), (0.28, 0.8, snort(150, 0.55, 222, -0.6, 0.7))), 0.7)
    save("mcl_made_piglin_admire", mix((0, 0.8, snort(150, 0.2, 223, 0.45, 0.2)), (0.24, 1, snort(205, 0.3, 224, 0.6, 0.2))), 0.55)
    for i, f in enumerate((82, 70), 1):
        save("mcl_made_hoglin_idle." + str(i), mix((0, 1, snort(f, 0.6, 230 + i, -0.2, 0.9)), (0.45, 0.6, snort(f * 0.9, 0.35, 232 + i, -0.25, 0.8))), 0.65)
    save("mcl_made_hoglin_attack", mix((0, 1, snort(110, 0.45, 235, 0.35, 1.1)), (0.1, 0.6, tone(55, 0.35, 8, slide=-0.3))), 0.85)
    save("mcl_made_hoglin_hurt", snort(160, 0.35, 236, -0.4, 0.8), 0.75)
    save("mcl_made_hoglin_death", mix((0, 1, snort(150, 0.5, 237, -0.5, 0.8)), (0.4, 0.8, snort(75, 0.8, 238, -0.5, 1.0))), 0.75)
    def chirp(f, length, slide, seed):
        return mix((0, 1, tone(f, length, 8, "sine", slide, 0.12, 0.03)), (0, 0.3, tone(f * 2.02, length, 12, "sine", slide, 0.12, 0.03)),
                   (0, 0.1, noise(length, 0.5, 0.2, 14, 0.02, seed)))
    for i, f in enumerate((420, 360, 480), 1):
        save("mcl_made_strider_idle." + str(i), mix((0, 1, chirp(f, 0.18, 0.35, 240 + i)), (0.17, 0.7, chirp(f * 1.2, 0.2, -0.3, 250 + i))), 0.45)
    save("mcl_made_strider_hurt", chirp(720, 0.25, -0.45, 260), 0.65)
    save("mcl_made_strider_death", mix((0, 1, chirp(600, 0.3, -0.4, 261)), (0.26, 0.8, chirp(400, 0.6, -0.6, 262))), 0.65)
    # the anchor: a rising hum as glowstone goes in; a heavy set; the same hum running out
    save("mcl_made_anchor_charge", mix((0, 1, tone(146, 0.7, 2.5, slide=0.55, vibrato=0.03, attack=0.08)),
                                       (0, 0.5, tone(219, 0.7, 3, slide=0.55, attack=0.12)), (0, 0.35, clink(880, 0.5))), 0.65)
    save("mcl_made_anchor_set", mix((0, 1, wood(95, 263, 0.4)), (0.02, 0.6, tone(196, 1.1, 2.4, attack=0.02)),
                                    (0.02, 0.4, tone(294, 1.1, 2.8, attack=0.04))), 0.75)
    save("mcl_made_anchor_deplete", mix((0, 1, tone(260, 0.8, 3, slide=-0.6, vibrato=0.04, attack=0.03)),
                                        (0, 0.4, noise(0.6, 0.1, 0.02, 4, 0.05, 264))), 0.6)
    save("mcl_made_lodestone", mix((0, 1, clink(520, 0.7)), (0.09, 0.7, clink(660, 0.6)), (0, 0.6, wood(140, 265, 0.2))), 0.65)
    save("mcl_made_smithing", mix((0, 1, clink(740, 0.3)), (0, 0.6, noise(0.05, 0.7, 0.3, 60, seed=266)),
                                  (0.22, 0.85, clink(980, 0.45)), (0.22, 0.5, noise(0.05, 0.7, 0.3, 60, seed=267))), 0.75)
    nether_air()

def seamless(x, over=1.5):
    """a loop with no join to hear: the end is folded into the beginning"""
    n = int(over * RATE)
    out = x[:-n]
    for i in range(n):
        a = i / n
        out[i] = out[i] * math.sqrt(a) + x[len(out) + i] * math.sqrt(1 - a)
    return out

def swell(x, period, depth, turn=0.0):
    """louder and softer, slowly"""
    return [v * (1 - depth * (0.5 + 0.5 * math.sin(2 * math.pi * (i / RATE / period + turn)))) for i, v in enumerate(x)]

def nether_air():
    """1.16: what each Nether biome sounds like: a bed that loops, things heard now and then, and the far-off
    "mood" sounds of the dark. (part of python make_sounds.py nether)"""
    L = 13.5
    def bed(f, seed, low, high=0.0): return noise(L, low, high, 0.0, 0.5, seed)
    def hum(f, v=0.0): return tone(f, L, 0.0, slide=0.0, vibrato=v, attack=0.5)
    def loop(name, *parts): save("mcl_made_nether_loop_" + name, seamless(mix(*parts)), 0.5, False)
    loop("nether_wastes", (0, 1, swell(bed(0, 300, 0.02), 4.0, 0.5)), (0, 0.25, swell(bed(0, 301, 0.12, 0.05), 6.0, 0.8)),
         (0, 0.05, hum(48)))
    loop("crimson_forest", (0, 1, swell(bed(0, 302, 0.015), 3.0, 0.4)), (0, 0.09, swell(hum(55), 2.0, 0.9)),
         (0, 0.05, swell(hum(82.5), 3.0, 0.9, 0.3)))
    loop("warped_forest", (0, 0.5, swell(bed(0, 303, 0.05, 0.02), 6.0, 0.6)), (0, 0.035, swell(hum(311, 0.004), 4.5, 1.0)),
         (0, 0.025, swell(hum(466, 0.006), 6.75, 1.0, 0.5)), (0, 0.08, swell(hum(77), 9.0, 0.5)))
    loop("soul_sand_valley", (0, 1, swell(bed(0, 304, 0.09, 0.04), 4.5, 0.85)), (0, 0.7, swell(bed(0, 305, 0.2, 0.09), 3.0, 0.95, 0.4)),
         (0, 0.5, bed(0, 306, 0.02)))
    loop("basalt_deltas", (0, 1, swell(bed(0, 307, 0.03), 2.25, 0.4)), (0, 0.3, swell(bed(0, 308, 0.5, 0.2), 1.5, 0.9)),
         *[(0.3 + (i * 0.731) % (L - 1), 0.5 + (i % 3) * 0.2, noise(0.03, 0.7, 0.3, 120, seed=330 + i)) for i in range(26)])

    def add(biome, i, x, peak=0.6): save("mcl_made_nether_add_%s.%d" % (biome, i), x, peak)
    for i in (1, 2, 3):
        r = random.Random(400 + i)
        add("nether_wastes", i, echo(mix(*[(r.uniform(0, 0.5), r.uniform(0.3, 1), noise(0.04, 0.6, 0.2, 80, seed=410 + i * 10 + k))
                                         for k in range(9)]), 0.23, 0.45, 3), 0.5)
        add("crimson_forest", i, echo(mix((0, 1, noise(0.35, 0.08 + 0.02 * i, 0.01, 9, 0.06, 420 + i)),
                                        (0.16, 0.7, tone(95 + 20 * i, 0.3, 10, slide=-0.5, attack=0.03))), 0.31, 0.3, 2), 0.55)
        add("warped_forest", i, echo(mix((0, 1, tone((622, 740, 554)[i - 1], 1.1, 3.5, vibrato=0.012, attack=0.06)),
                                        (0.12, 0.4, tone((933, 1108, 831)[i - 1], 0.9, 4.5, attack=0.08))), 0.37, 0.45, 3), 0.4)
        add("soul_sand_valley", i, echo(swell(noise(1.3, 0.35, 0.2, 1.6, 0.35, 430 + i), 0.23 + 0.05 * i, 0.95), 0.4, 0.4, 2), 0.45)
        add("basalt_deltas", i, mix(*[(0.07 * k + random.Random(440 + i * 10 + k).uniform(0, 0.05), 1 - k * 0.12,
                                     wood(110 + 25 * ((k + i) % 4), 450 + i * 10 + k, 0.14)) for k in range(6)]), 0.6)

    def mood(biome, i, x): save("mcl_made_nether_mood_%s.%d" % (biome, i), echo(x, 0.55, 0.42, 3), 0.65)
    def voice(f, length, slide, vib, seed, breath=0.5):
        return mix((0, 1, tone(f, length, 1.1, slide=slide, vibrato=vib, attack=length * 0.35)),
                   (0, 0.3, tone(f * 2.01, length, 1.6, slide=slide, vibrato=vib, attack=length * 0.4)),
                   (0, breath, noise(length, 0.12, 0.05, 1.3, length * 0.4, seed)))
    for i in (1, 2):
        mood("nether_wastes", i, voice(150 - 35 * i, 2.2, -0.3 * i + 0.25, 0.015, 460 + i))
        mood("crimson_forest", i, mix((0, 0.6, voice(70 + 14 * i, 1.8, 0.35, 0.03, 462 + i, 1.2)),
                                      (1.2, 1, tone(44, 0.7, 5, slide=-0.3)), (1.65, 0.7, tone(41, 0.7, 5, slide=-0.3))))
        mood("warped_forest", i, voice(196 * i, 2.4, 0.5 - 0.45 * i, 0.05, 464 + i, 0.25))
        mood("soul_sand_valley", i, mix((0, 1, voice(262 - 50 * i, 2.6, -0.25, 0.025, 466 + i, 0.8)),
                                        (0.5, 0.5, voice((262 - 50 * i) * 1.19, 2.0, -0.3, 0.03, 468 + i, 0.6))))
        mood("basalt_deltas", i, mix((0, 1, tone(58 - 8 * i, 1.6, 2.6, slide=-0.4)), (0, 1.1, noise(1.6, 0.03, 0.0, 2.6, 0.01, 470 + i)),
                                     (0.1, 0.4, noise(0.8, 0.4, 0.15, 6, 0.02, 472 + i))))

# ---- music ----
MUSIC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mods", "mcl_music", "sounds")

def hz(n): return 440.0 * 2 ** ((n - 69) / 12)            # (a MIDI note number)

def note(n, length, kind):
    f = hz(n)
    if kind == "pad":
        return mix((0, 0.5, tone(f, length, 0.25, attack=length * 0.3, vibrato=0.003)), (0, 0.35, tone(f * 1.005, length, 0.25, attack=length * 0.4)),
                   (0, 0.07, tone(f * 2, length, 0.5, attack=length * 0.4)))
    if kind == "bell":
        return mix((0, 1, tone(f, length, 2.2, attack=0.006)), (0, 0.3, tone(f * 2.76, length * 0.6, 6, attack=0.004)),
                   (0, 0.15, tone(f * 2, length, 3.5)))
    if kind == "bass":
        return mix((0, 1, tone(f, length, 3.5, attack=0.01)), (0, 0.25, tone(f, length, 6, "saw", attack=0.01)))
    return mix((0, 0.6, tone(f, length, 6, "saw")), (0, 0.6, tone(f * 2, length, 10)))       # "pluck"

def keep(folder, name, x, peak):
    global OUT
    before, OUT = OUT, folder
    save(name, x, peak)
    OUT = before

def piece(seed, chords, bar, scale, density, drone):
    """a slow piece: held chords, a low drone and a wandering line in a long hall"""
    q, parts = random.Random(seed), []
    last = len(scale) // 2
    for i, chord in enumerate(chords):
        at = i * bar
        for n in chord: parts.append((at, 0.4, note(n, bar * 1.25, "pad")))
        parts.append((at, 0.35, note(chord[0] - 12, bar * 1.1, "pad")))
        t = q.uniform(0.3, 1.2)
        while t < bar - 0.6:
            if q.random() < density:
                last = max(0, min(len(scale) - 1, last + q.choice((-2, -1, -1, 1, 1, 2, 3))))
                parts.append((at + t, q.uniform(0.18, 0.32), note(scale[last], q.uniform(2.0, 3.6), "bell")))
            t += q.choice((0.6, 0.9, 1.2, 1.8))
        if drone: parts.append((at + bar * 0.5, 0.5, noise(bar * 0.8, 0.01, 0.002, 0.5, bar * 0.3, seed + 500 + i)))
    x = mix(*parts)
    return mix((0, 1, x), (0.43, 0.3, x), (0.91, 0.17, x), (1.57, 0.09, x))

def music():
    os.makedirs(MUSIC, exist_ok=True)
    # three more pieces for the Nether (beside mcl_music_nether.1)
    keep(MUSIC, "mcl_music_nether.2", piece(301, [(50, 57, 65), (46, 53, 62), (48, 55, 64), (45, 52, 61)] * 3, 5.6,
                                            [62, 64, 65, 69, 70, 74, 76, 77, 81], 0.62, True), 0.55)     # warm, slow
    keep(MUSIC, "mcl_music_nether.3", piece(302, [(40, 52, 55), (41, 53, 56), (40, 52, 59), (38, 50, 53)] * 3, 6.2,
                                            [64, 65, 67, 71, 72, 76, 77, 79], 0.42, True), 0.5)          # dark, sparse
    keep(MUSIC, "mcl_music_nether.4", piece(303, [(53, 60, 64), (55, 62, 65), (52, 59, 67), (57, 60, 64)] * 3, 5.0,
                                            [67, 69, 72, 74, 76, 79, 81, 84], 0.75, False), 0.55)        # open, hopeful
    # "Gilded Stomp", the bastion's disc: a swaggering groove of our own
    beat = 60 / 108.0
    step = beat / 4
    parts, q = [], random.Random(310)
    kick = mix((0, 1, tone(95, 0.22, 16, slide=-0.6, attack=0.002)), (0, 0.3, noise(0.03, 0.4, 0.05, 90, seed=311)))
    snare = mix((0, 1, noise(0.18, 0.75, 0.3, 22, seed=312)), (0, 0.5, tone(190, 0.12, 30)))
    hat = noise(0.05, 0.95, 0.7, 80, seed=313)
    riff = [38, None, None, 38, None, 45, None, 43, 41, None, 38, None, None, 36, 37, None]
    lead = [[74, None, 77, 74, None, 72, None, 69], [69, 72, None, 74, None, None, 77, 76], [81, None, 77, None, 74, 72, 74, None]]
    for bar_no in range(44):
        at = bar_no * 16 * step
        full, breakdown = bar_no >= 4 and bar_no < 40, bar_no in range(20, 24)
        for i in range(16):
            t = at + i * step + (step * 0.18 if i % 2 else 0)       # (swung)
            if riff[i] is not None and bar_no >= 2:
                up = 5 if (bar_no % 8) in (4, 5) else 0
                parts.append((t, 0.55, note(riff[i] + up, step * 2.4, "bass")))
            if i in (0, 7, 10) and not breakdown: parts.append((t, 0.85, kick))
            if i in (4, 12) and full and not breakdown: parts.append((t, 0.45, snare))
            if i % 2 == 0 and bar_no >= 1: parts.append((t, 0.16 if i % 4 else 0.26, hat))
        if full:
            line = lead[(bar_no // 4) % 3]
            for i, n in enumerate(line):
                if n is not None and (bar_no % 2 == 0 or i < 4):
                    parts.append((at + i * step * 2, 0.22, note(n, step * 3.0, "bell" if breakdown else "pluck")))
            if bar_no % 4 == 0:
                for n in ((50, 57, 60) if (bar_no // 4) % 2 == 0 else (46, 53, 60)):
                    parts.append((at, 0.16, note(n, 16 * step * 3.6, "pad")))
    x = mix(*parts)
    keep(OUT, "mcl_jukebox_track_9", mix((0, 1, x), (step * 3, 0.18, x)), 0.75)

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
    bees()
    nether()
    music()
    print("made", len(os.listdir(OUT)), "sounds in", OUT)

if "nether" in sys.argv[1:]:      # (only 1.16's: the others are left as they are)
    nether()
    music()
else:
    main()
