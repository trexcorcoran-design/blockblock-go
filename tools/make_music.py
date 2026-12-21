#!/usr/bin/env python3
"""Generates the original background music loops for blockblockgo.

Everything is synthesised from scratch with numpy (oscillators, drums, filters,
delay, reverb) and encoded to OGG Vorbis with ffmpeg. No samples or third-party
melodies are used.

Usage:  python tools/make_music.py
Output: assets/music/menu_theme.ogg, menu_theme_2.ogg, menu_theme_3.ogg
        assets/music/champions_theme.ogg, champions_theme_2.ogg, champions_theme_3.ogg
        assets/music/classic_theme.ogg, classic_theme_2.ogg, classic_theme_3.ogg
        assets/music/impossible_theme.ogg, impossible_theme_2.ogg, impossible_theme_3.ogg
"""

import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "music")


# ----------------------------------------------------------------- synthesis

def mtof(midi):
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def _blep(t, dt):
    out = np.zeros_like(t)
    m = t < dt
    if np.any(m):
        x = t[m] / dt[m]
        out[m] = 2.0 * x - x * x - 1.0
    m = t > 1.0 - dt
    if np.any(m):
        x = (t[m] - 1.0) / dt[m]
        out[m] = x * x + 2.0 * x + 1.0
    return out


def _phase(freq, n):
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, dtype=float)
    dt = f / SR
    return (np.cumsum(dt) - dt[0]) % 1.0, dt


def saw(freq, n):
    t, dt = _phase(freq, n)
    return 2.0 * t - 1.0 - _blep(t, dt)


def pulse(freq, n, duty=0.5):
    t, dt = _phase(freq, n)
    val = np.where(t < duty, 1.0, -1.0)
    val = val + _blep(t, dt) - _blep((t - duty) % 1.0, dt)
    # Centre the wave so narrow pulses do not carry a DC offset into the mix.
    return val - (2.0 * duty - 1.0)


def sine(freq, n):
    t, _ = _phase(freq, n)
    return np.sin(2.0 * np.pi * t)


def triangle(freq, n):
    t, _ = _phase(freq, n)
    return 1.0 - 4.0 * np.abs(t - 0.5)


def lp(x, cutoff, order=2):
    n = len(x)
    if n == 0:
        return x
    pad = 4096
    xx = np.concatenate([x, np.zeros(pad)])
    spec = np.fft.rfft(xx)
    f = np.fft.rfftfreq(len(xx), 1.0 / SR)
    h = 1.0 / np.sqrt(1.0 + (f / cutoff) ** (2 * order))
    return np.fft.irfft(spec * h, len(xx))[:n]


def hp(x, cutoff, order=2):
    n = len(x)
    if n == 0:
        return x
    pad = 4096
    xx = np.concatenate([x, np.zeros(pad)])
    spec = np.fft.rfft(xx)
    f = np.fft.rfftfreq(len(xx), 1.0 / SR)
    r = (f / cutoff) ** order
    h = r / np.sqrt(1.0 + r * r)
    return np.fft.irfft(spec * h, len(xx))[:n]


def bp(x, low, high, order=2):
    return lp(hp(x, low, order), high, order)


def envelope(n, attack, decay, sustain, release, hold=None):
    """Linear attack, decay to sustain, then release over the last `release` s."""
    e = np.ones(n)
    a = min(n, max(1, int(attack * SR)))
    e[:a] = np.linspace(0.0, 1.0, a)
    d_end = min(n, a + int(decay * SR))
    if d_end > a:
        e[a:d_end] = np.linspace(1.0, sustain, d_end - a)
    if d_end < n:
        e[d_end:] = sustain
    r = min(n, max(1, int(release * SR)))
    e[n - r:] *= np.linspace(1.0, 0.0, r) ** 1.3
    return e


def layer(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def synth_note(midi, dur, wave_type="saw", cutoff=2800.0, attack=0.006,
               decay=0.12, sustain=0.65, release=0.08, detune=0.0,
               vibrato=0.0, vib_rate=5.2, duty=0.5, pluck=None, sub=0.0,
               drive=0.0):
    """One note, returned as mono float array (duration + release)."""
    freq = mtof(midi) if isinstance(midi, (int, float)) else midi
    hold_n = int(dur * SR)
    rel_n = int(release * SR)
    n = hold_n + rel_n
    t = np.arange(n) / SR
    f = np.full(n, float(freq))
    if vibrato > 0.0:
        ramp = np.clip((t - 0.09) / 0.16, 0.0, 1.0)
        f = f * (1.0 + vibrato * np.sin(2.0 * np.pi * vib_rate * t) * ramp)
    if detune != 0.0:
        f2 = f * (2.0 ** (detune / 1200.0))
        f = 0.5 * (f + f2)
        sig = 0.5 * (saw(f, n) + saw(f2, n)) if wave_type == "saw" else saw(f, n)
    elif wave_type == "saw":
        sig = saw(f, n)
    elif wave_type == "square":
        sig = pulse(f, n, 0.5)
    elif wave_type == "pulse":
        sig = pulse(f, n, duty)
    elif wave_type == "triangle":
        sig = triangle(f, n)
    elif wave_type == "sine":
        sig = sine(f, n)
    else:
        sig = saw(f, n)
    if sub > 0.0:
        sig = sig + sine(f * 0.5, n) * sub
    if drive > 0.0:
        sig = np.tanh(sig * (1.0 + drive)) / (1.0 + drive * 0.5)
    if cutoff is not None:
        sig = lp(sig, cutoff, 2)
    if pluck is not None:
        env = (1.0 - np.exp(-t * 380.0)) * np.exp(-t * pluck)
        env[hold_n:] *= np.linspace(1.0, 0.0, rel_n) ** 1.2
    else:
        env = envelope(n, attack, decay, sustain, release)
        env[hold_n:] *= np.linspace(1.0, 0.0, rel_n) ** 1.2
    return sig * env


class Mix:
    """Stereo loop buffer. Additions wrap around the loop boundary so every
    delay, reverb and note tail stays seamless when the track repeats."""

    def __init__(self, seconds):
        self.n = int(round(seconds * SR))
        self.buf = np.zeros((2, self.n))

    def add(self, start_s, sig, gain=1.0, pan=0.0):
        if len(sig) == 0 or gain == 0.0:
            return
        idx = (int(round(start_s * SR)) + np.arange(len(sig))) % self.n
        ang = (pan + 1.0) * 0.25 * np.pi
        self.buf[0, idx] += sig * gain * np.cos(ang)
        self.buf[1, idx] += sig * gain * np.sin(ang)

    def add_stereo(self, start_s, left, right, gain=1.0):
        idx = (int(round(start_s * SR)) + np.arange(len(left))) % self.n
        self.buf[0, idx] += left * gain
        self.buf[1, idx] += right * gain

    def apply_env(self, env):
        self.buf[0] *= env
        self.buf[1] *= env

    def normalize_peak(self):
        peak = np.max(np.abs(self.buf))
        if peak > 0.0:
            self.buf /= peak
        return self


# --------------------------------------------------------------- drum voices

def make_kick(punch=1.0, length=0.34, f_start=150.0, f_end=44.0, decay=11.0):
    n = int(length * SR)
    t = np.arange(n) / SR
    f = f_end + (f_start - f_end) * np.exp(-t * 36.0)
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t * decay)
    click = np.sin(2.0 * np.pi * 2100.0 * t) * np.exp(-t * 260.0) * 0.22
    sig = np.tanh((body + click) * (1.4 + punch))
    fade = int(0.02 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_snare(seed=1, length=0.23, tone=188.0, noise_gain=0.9, decay=19.0):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = hp(rng.standard_normal(n), 1300.0, 2)
    body = np.sin(2.0 * np.pi * (tone - 26.0 * t / length) * t) * 0.55
    env = np.exp(-t * decay)
    sig = (noise * noise_gain + body) * env
    fade = int(0.012 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_clap(seed=2, length=0.26):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = bp(rng.standard_normal(n), 900.0, 4200.0, 2)
    env = np.zeros(n)
    for offset in (0.0, 0.011, 0.023):
        s = int(offset * SR)
        m = n - s
        env[s:] += np.exp(-np.arange(m) / SR * 26.0) * (0.75 if offset < 0.02 else 1.0)
    env *= np.exp(-t * 9.0)
    sig = noise * env * 0.8
    fade = int(0.02 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_hat(seed=3, length=0.055, decay=95.0, cutoff=7200.0):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = hp(rng.standard_normal(n), cutoff, 2)
    sig = noise * np.exp(-t * decay)
    fade = int(0.006 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_open_hat(seed=4, length=0.24, decay=18.0, cutoff=6500.0):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = hp(rng.standard_normal(n), cutoff, 2)
    sig = noise * np.exp(-t * decay)
    fade = int(0.02 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_crash(seed=5, length=1.6):
    rng = np.random.default_rng(seed)
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = hp(rng.standard_normal(n), 4200.0, 2)
    sig = noise * (np.exp(-t * 3.6) * 0.8 + np.exp(-t * 18.0) * 0.4)
    fade = int(0.08 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def make_riser(seconds, seed=6):
    rng = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    noise = hp(rng.standard_normal(n), 1800.0, 2)
    env = (t / seconds) ** 2.6
    return noise * env


# ------------------------------------------------------------ mix processing

def sidechain_env(n, kick_times, depth=0.55, release=0.14):
    env = np.ones(n)
    length = int(release * 3.5 * SR)
    shape = 1.0 - depth * np.exp(-np.arange(length) / (release * SR))
    for kt in kick_times:
        s = int(round(kt * SR))
        idx = (s + np.arange(length)) % n
        env[idx] = np.minimum(env[idx], shape)
    return env


def add_pingpong_delay(buf, delay_s, feedback=0.38, mix=0.24, taps=7):
    d = int(round(delay_s * SR))
    src = buf.copy()
    wet = np.zeros_like(buf)
    for k in range(1, taps + 1):
        g = mix * (feedback ** (k - 1))
        if g < 0.008:
            break
        shift = k * d
        if k % 2 == 1:
            wet[0] += np.roll(src[1], shift) * g
            wet[1] += np.roll(src[0], shift) * g
        else:
            wet[0] += np.roll(src[0], shift) * g
            wet[1] += np.roll(src[1], shift) * g
    return buf + wet


def add_reverb(buf, decay=1.9, mix=0.16, predelay=0.018, lowpass=5200.0, seed=7):
    rng = np.random.default_rng(seed)
    n = buf.shape[1]
    n_ir = int(decay * SR)
    t = np.arange(n_ir) / SR
    env = np.exp(-t * (6.9 / decay))
    out = buf.copy()
    for ch in range(2):
        noise = rng.standard_normal(n_ir)
        ir = lp(noise, lowpass, 1) * env
        pre = int(predelay * SR)
        ir[:pre] = 0.0
        ir /= np.sqrt(np.sum(ir * ir)) + 1e-9
        spec = np.fft.rfft(buf[ch])
        resp = np.fft.rfft(ir, n=n)
        wet = np.fft.irfft(spec * resp, n=n)
        out[ch] += wet * mix
    return out


def master(buf, drive=1.1, peak=0.89):
    buf = np.tanh(buf * drive)
    m = np.max(np.abs(buf))
    if m > 0.0:
        buf *= peak / m
    return buf


def write_ogg(buf, name, quality=5):
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, name)
    # Soft fade at the very first/last 2 ms removes any codec edge click.
    data = buf.T  # (n, 2)
    pcm = np.clip(data, -1.0, 1.0)
    pcm = (pcm * 32767.0).astype(np.int16)
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, name.replace(".ogg", ".wav"))
        with wave.open(wav_path, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(
            ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
             "-i", wav_path, "-c:a", "libvorbis", "-q:a", str(quality),
             out_path],
            check=True,
        )
    print(f"wrote {out_path} ({os.path.getsize(out_path) / 1024:.0f} KB, "
          f"{len(data) / SR:.2f} s)")


# ------------------------------------------------------------------- helpers

def add_chord_pad(mix, start_s, dur_s, notes, gain=0.16, cutoff=1400.0,
                  attack=0.35, release=0.5, wave_type="saw", detune=7.0):
    for i, midi in enumerate(notes):
        pan = -0.45 + 0.9 * (i / max(1, len(notes) - 1))
        for side, det in ((0, -detune), (1, detune)):
            sig = synth_note(midi, dur_s, wave_type=wave_type, cutoff=cutoff,
                             attack=attack, decay=0.3, sustain=0.78,
                             release=release, detune=det, drive=0.15)
            pan_i = pan + (-0.18 if side == 0 else 0.18)
            mix.add(start_s, sig, gain=gain * 0.5, pan=float(np.clip(pan_i, -1, 1)))


# ============================================================== MENU THEME
# "Afterglow Arcade" — laid-back synthwave lounge, 88 BPM, 16 bars.
# Am7 | Fmaj7 | Cmaj7 | G6 | Am7 | Fmaj7 | Dm7 | Em7  (x2)

def build_menu_theme():
    bpm = 88.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ("Am7",   [57, 60, 64, 67, 71], 45),   # A C E G B, bass A2
        ("Fmaj7", [53, 57, 60, 64, 67], 41),   # F A C E G, bass F2
        ("Cmaj7", [48, 52, 55, 59, 62], 36),   # C E G B D, bass C2
        ("G6",    [55, 59, 62, 64, 67], 43),   # G B D E G, bass G2
        ("Am7",   [57, 60, 64, 67, 71], 45),
        ("Fmaj7", [53, 57, 60, 64, 67], 41),
        ("Dm7",   [50, 53, 57, 60, 64], 38),   # D F A C E, bass D2
        ("Em7",   [52, 55, 59, 62, 67], 40),   # E G B D G, bass E2
    ]

    pad = Mix(bars * bar)
    bass = Mix(bars * bar)
    arp = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    for b in range(bars):
        name, notes, root = chords[b % 8]
        t0 = b * bar
        # Warm pad.
        add_chord_pad(pad, t0, bar * 0.98, notes, gain=0.20, cutoff=1150.0,
                      attack=0.45, release=0.55, wave_type="saw", detune=6.0)
        # Soft sub/bass: root on beat 1, fifth-ish pickup on beat 3.5.
        b1 = synth_note(root, beat * 1.6, wave_type="triangle", cutoff=420.0,
                        attack=0.02, decay=0.4, sustain=0.65, release=0.25, sub=0.35)
        b2 = synth_note(root + 7, beat * 0.9, wave_type="triangle", cutoff=420.0,
                        attack=0.02, decay=0.35, sustain=0.55, release=0.2, sub=0.25)
        b3 = synth_note(root, beat * 1.1, wave_type="triangle", cutoff=380.0,
                        attack=0.02, decay=0.3, sustain=0.6, release=0.22, sub=0.3)
        bass.add(t0, b1, gain=0.26, pan=0.0)
        bass.add(t0 + beat * 2.0, b2, gain=0.18, pan=0.0)
        bass.add(t0 + beat * 3.0, b3, gain=0.20, pan=0.0)

        # Mellow bell arpeggio, 8th notes, lightly syncopated.
        arp_notes = [notes[0] + 12, notes[2] + 12, notes[4] + 12, notes[1] + 12,
                     notes[3] + 12, notes[2] + 12, notes[4] + 12, notes[1] + 12]
        for i in range(8):
            if b < 2 and i % 2 == 1:
                continue  # sparse intro
            if i == 7 and b % 4 == 3:
                continue  # breathing space
            note = arp_notes[i]
            sig = layer(
                synth_note(note, beat * 0.48, wave_type="triangle", cutoff=3600.0,
                           pluck=6.5, release=0.35),
                synth_note(note + 12, beat * 0.35, wave_type="sine",
                           cutoff=5000.0, pluck=11.0, release=0.3) * 0.22,
            )
            pan = 0.35 if i % 2 == 0 else -0.35
            arp.add(t0 + i * beat * 0.5, sig, gain=0.13, pan=pan)

        # Light drums from bar 3 onward.
        if b >= 2:
            for beat_i in range(4):
                if beat_i in (0, 2):
                    drums.add(t0 + beat_i * beat, make_kick(punch=0.1, length=0.3,
                              f_start=110.0, f_end=45.0, decay=15.0), gain=0.32)
                if beat_i in (1, 3):
                    rim = synth_note(76, 0.04, wave_type="sine", cutoff=4000.0,
                                     pluck=55.0, release=0.06)
                    drums.add(t0 + beat_i * beat, rim, gain=0.12, pan=0.15)
                # Soft closed hats on off-beats.
                drums.add(t0 + beat_i * beat + beat * 0.5, make_hat(seed=10 + beat_i,
                          length=0.045, decay=110.0, cutoff=7800.0), gain=0.07, pan=-0.25)

    # Sparse lead melody in bars 5-8 and 13-16.
    # (bar offset within phrase, beat start, midi, length in beats)
    melody = [
        (0, 0.0, 76, 1.5), (0, 1.5, 74, 0.5), (0, 2.0, 72, 1.0), (0, 3.0, 71, 1.0),
        (1, 0.0, 72, 1.5), (1, 1.5, 69, 0.5), (1, 2.0, 72, 1.0), (1, 3.0, 76, 1.0),
        (2, 0.0, 79, 1.5), (2, 1.5, 76, 0.5), (2, 2.0, 74, 1.0), (2, 3.0, 72, 1.0),
        (3, 0.0, 74, 2.0), (3, 2.0, 71, 1.0), (3, 3.0, 67, 1.0),
        (4, 0.0, 72, 1.5), (4, 1.5, 71, 0.5), (4, 2.0, 69, 1.0), (4, 3.0, 67, 1.0),
        (5, 0.0, 69, 1.5), (5, 1.5, 72, 0.5), (5, 2.0, 76, 1.0), (5, 3.0, 72, 1.0),
        (6, 0.0, 74, 1.5), (6, 1.5, 77, 0.5), (6, 2.0, 76, 1.0), (6, 3.0, 72, 1.0),
        (7, 0.0, 71, 2.0), (7, 2.0, 67, 1.0), (7, 3.0, 64, 1.0),
    ]
    for phrase_start in (4, 12):
        for (bo, beat_start, midi, beats) in melody:
            t0 = (phrase_start + bo) * bar + beat_start * beat
            sig = synth_note(midi, beats * beat * 0.92, wave_type="triangle",
                             cutoff=2800.0, attack=0.03, decay=0.25, sustain=0.72,
                             release=0.22, vibrato=0.0045, vib_rate=4.8)
            sig = sig + synth_note(midi, beats * beat * 0.92, wave_type="sine",
                                   cutoff=3200.0, attack=0.04, decay=0.3, sustain=0.7,
                                   release=0.22) * 0.5
            lead.add(t0, sig, gain=0.17, pan=0.05)

    # Sidechain the pad and bass very lightly for a gentle pulse.
    kick_times = []
    for b in range(2, bars):
        kick_times += [b * bar, b * bar + 2.0 * beat]
    sc = sidechain_env(mix.n, kick_times, depth=0.16, release=0.2)
    pad.apply_env(sc)
    bass.apply_env(sc)

    arp_buf = add_pingpong_delay(arp.buf, beat * 0.75, feedback=0.4, mix=0.3)
    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.34, mix=0.22)

    out = pad.buf + bass.buf + arp_buf + lead_buf + drums.buf
    out = add_reverb(out, decay=2.6, mix=0.22, predelay=0.03, lowpass=4600.0, seed=11)
    return master(out, drive=1.0, peak=0.86)


# ========================================================= CHAMPIONS THEME
# "Afterglow Overdrive" — the home-menu theme turned up: the same
# Am7/Fmaj7/Cmaj7/G6 progression and melody as "Afterglow Arcade", but at
# 132 BPM with a four-on-the-floor pulse, driven bass and wide pads.

def build_champions_theme():
    bpm = 132.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ("Am7",   [57, 60, 64, 67, 71], 45),
        ("Fmaj7", [53, 57, 60, 64, 67], 41),
        ("Cmaj7", [48, 52, 55, 59, 62], 36),
        ("G6",    [55, 59, 62, 64, 67], 43),
        ("Am7",   [57, 60, 64, 67, 71], 45),
        ("Fmaj7", [53, 57, 60, 64, 67], 41),
        ("Dm7",   [50, 53, 57, 60, 64], 38),
        ("Em7",   [52, 55, 59, 62, 67], 40),
    ]

    # Same melody as the menu theme (bar offset, beat, midi, beats).
    melody = [
        (0, 0.0, 76, 1.5), (0, 1.5, 74, 0.5), (0, 2.0, 72, 1.0), (0, 3.0, 71, 1.0),
        (1, 0.0, 72, 1.5), (1, 1.5, 69, 0.5), (1, 2.0, 72, 1.0), (1, 3.0, 76, 1.0),
        (2, 0.0, 79, 1.5), (2, 1.5, 76, 0.5), (2, 2.0, 74, 1.0), (2, 3.0, 72, 1.0),
        (3, 0.0, 74, 2.0), (3, 2.0, 71, 1.0), (3, 3.0, 67, 1.0),
        (4, 0.0, 72, 1.5), (4, 1.5, 71, 0.5), (4, 2.0, 69, 1.0), (4, 3.0, 67, 1.0),
        (5, 0.0, 69, 1.5), (5, 1.5, 72, 0.5), (5, 2.0, 76, 1.0), (5, 3.0, 72, 1.0),
        (6, 0.0, 74, 1.5), (6, 1.5, 77, 0.5), (6, 2.0, 76, 1.0), (6, 3.0, 72, 1.0),
        (7, 0.0, 71, 2.0), (7, 2.0, 67, 1.0), (7, 3.0, 64, 1.0),
    ]

    pad = Mix(bars * bar)
    bass = Mix(bars * bar)
    arp = Mix(bars * bar)
    lead = Mix(bars * bar)
    stabs = Mix(bars * bar)
    drums = Mix(bars * bar)

    kick = make_kick(punch=1.0, length=0.3, f_start=160.0, f_end=46.0, decay=13.0)
    snare = make_snare(seed=71, length=0.22, tone=196.0, noise_gain=0.9, decay=21.0)
    clap = make_clap(seed=72, length=0.24)
    hat = make_hat(seed=73, length=0.05, decay=110.0, cutoff=7600.0)
    open_hat = make_open_hat(seed=74, length=0.22, decay=20.0, cutoff=6800.0)
    crash = make_crash(seed=75, length=1.4)

    kick_times = []
    for b in range(bars):
        name, notes, root = chords[b % 8]
        t0 = b * bar

        add_chord_pad(pad, t0, bar * 0.96, notes, gain=0.16, cutoff=1900.0,
                      attack=0.08, release=0.18, wave_type="saw", detune=10.0)

        # Four-on-the-floor, offbeat open hats, 16th shaker and fills.
        for beat_i in range(4):
            kt = t0 + beat_i * beat
            drums.add(kt, kick, gain=0.62)
            kick_times.append(kt)
            drums.add(kt + beat * 0.5, open_hat, gain=0.10, pan=0.18)
        for beat_i in (1, 3):
            drums.add(t0 + beat_i * beat, snare, gain=0.34)
            drums.add(t0 + beat_i * beat, clap, gain=0.18, pan=0.1)
        for i in range(16):
            accent = 1.0 if i % 4 == 2 else (0.72 if i % 2 == 0 else 0.45)
            drums.add(t0 + i * beat * 0.25, hat, gain=0.13 * accent,
                      pan=-0.3 if i % 2 == 0 else 0.3)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.24)
        if b in (7, 15):
            for j in range(4):
                drums.add(t0 + 3.0 * beat + j * beat * 0.25, snare,
                          gain=0.16 + 0.06 * j, pan=-0.15 + 0.1 * j)

        # Eighth-note bass with octave pops, built on the menu chord root.
        bass_pattern = [(0.0, 0, 1.0), (0.5, 0, 0.7), (1.0, 12, 0.9), (1.5, 0, 0.7),
                        (2.0, 0, 1.0), (2.5, 0, 0.7), (3.0, 12, 0.9), (3.5, 7, 0.75)]
        for (bs, semis, vel) in bass_pattern:
            dur = beat * 0.42
            sig = synth_note(root + semis, dur, wave_type="saw", cutoff=700.0,
                             attack=0.004, decay=0.08, sustain=0.72, release=0.04,
                             sub=0.5, drive=0.5)
            sig = layer(sig, synth_note(root + semis, dur, wave_type="square",
                                        cutoff=520.0, attack=0.004, decay=0.07,
                                        sustain=0.6, release=0.04) * 0.35)
            bass.add(t0 + bs * beat, sig, gain=0.32 * vel, pan=0.0)

        # The menu arpeggio, now in bright 16ths.
        arp_notes = [notes[0] + 12, notes[2] + 12, notes[4] + 12, notes[1] + 12,
                     notes[3] + 12, notes[2] + 12, notes[4] + 12, notes[1] + 12]
        for i in range(16):
            note = arp_notes[i % 8]
            sig = synth_note(note, beat * 0.19, wave_type="pulse", duty=0.3,
                             cutoff=4200.0, pluck=14.0, release=0.06, drive=0.15)
            arp.add(t0 + i * beat * 0.25, sig, gain=0.10,
                    pan=0.45 if i % 2 == 0 else -0.45)

        # Offbeat chord stabs for extra lift.
        for beat_i in (1, 2, 3):
            for note in notes:
                sig = synth_note(note + 12, beat * 0.2, wave_type="saw",
                                 cutoff=2600.0, pluck=15.0, release=0.07, drive=0.3)
                stabs.add(t0 + beat_i * beat + beat * 0.5, sig, gain=0.045,
                          pan=0.28 if beat_i % 2 else -0.28)

    # The menu melody, doubled up and down, driven harder.
    for phrase_start in (0, 8):
        for (bo, beat_start, midi, beats) in melody:
            t0 = (phrase_start + bo) * bar + beat_start * beat
            dur = beats * beat * 0.9
            sig = synth_note(midi, dur, wave_type="square", cutoff=4200.0,
                             attack=0.005, decay=0.09, sustain=0.74, release=0.06,
                             vibrato=0.0035, drive=0.35)
            sig = layer(
                sig,
                synth_note(midi + 12, dur, wave_type="saw", cutoff=4800.0,
                           attack=0.005, decay=0.08, sustain=0.55, release=0.06,
                           vibrato=0.0035) * 0.35,
                synth_note(midi - 12, dur, wave_type="triangle", cutoff=2200.0,
                           attack=0.01, decay=0.12, sustain=0.6, release=0.06) * 0.18,
            )
            lead.add(t0, sig, gain=0.19, pan=0.0)

    sc = sidechain_env(mix.n, kick_times, depth=0.48, release=0.12)
    bass.apply_env(sc)
    pad.apply_env(sc)
    stabs.apply_env(sc)
    arp.apply_env(0.35 + 0.65 * sc)

    arp_buf = add_pingpong_delay(arp.buf, beat * 0.5, feedback=0.3, mix=0.18)
    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.28, mix=0.18)

    out = pad.buf + bass.buf * 1.05 + arp_buf + lead_buf + stabs.buf + drums.buf
    out = add_reverb(out, decay=1.6, mix=0.15, predelay=0.015, lowpass=5200.0, seed=81)
    return master(out, drive=1.3, peak=0.88)


# =========================================================== CLASSIC THEME
# "Pixel Circuit" — pure 8-bit chiptune: two pulse channels, a triangle bass
# and noise percussion, mixed dry like a home-console sound chip.

def build_classic_theme():
    bpm = 150.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        (36, [48, 52, 55]),   # C
        (33, [45, 48, 52]),   # Am
        (41, [53, 57, 60]),   # F
        (43, [55, 59, 62]),   # G
    ]

    # Original 8-bar phrase, repeated with a harmony line in the second half.
    melody = [
        [(0.0, 72, 0.5), (0.5, 76, 0.5), (1.0, 79, 0.5), (1.5, 76, 0.5), (2.0, 84, 1.0), (3.0, 79, 0.5), (3.5, 76, 0.5)],
        [(0.0, 81, 0.5), (0.5, 79, 0.5), (1.0, 76, 0.5), (1.5, 72, 0.5), (2.0, 76, 1.0), (3.0, 81, 0.5), (3.5, 79, 0.5)],
        [(0.0, 77, 0.5), (0.5, 81, 0.5), (1.0, 84, 0.5), (1.5, 81, 0.5), (2.0, 77, 1.0), (3.0, 74, 0.5), (3.5, 77, 0.5)],
        [(0.0, 79, 0.5), (0.5, 83, 0.5), (1.0, 86, 0.5), (1.5, 83, 0.5), (2.0, 79, 1.0), (3.0, 74, 0.5), (3.5, 71, 0.5)],
        [(0.0, 72, 0.5), (0.5, 76, 0.5), (1.0, 79, 0.5), (1.5, 84, 0.5), (2.0, 83, 0.5), (2.5, 79, 0.5), (3.0, 76, 1.0)],
        [(0.0, 81, 0.5), (0.5, 84, 0.5), (1.0, 81, 0.5), (1.5, 76, 0.5), (2.0, 72, 1.0), (3.0, 76, 0.5), (3.5, 81, 0.5)],
        [(0.0, 77, 0.5), (0.5, 81, 0.5), (1.0, 84, 0.5), (1.5, 89, 0.5), (2.0, 88, 0.5), (2.5, 84, 0.5), (3.0, 81, 1.0)],
        [(0.0, 83, 0.5), (0.5, 86, 0.5), (1.0, 83, 0.5), (1.5, 79, 0.5), (2.0, 74, 0.5), (2.5, 79, 0.5), (3.0, 83, 1.0)],
    ]

    bass = Mix(bars * bar)
    arp = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    for b in range(bars):
        root, notes = chords[b % 4]
        t0 = b * bar

        # Triangle bass: root / octave / fifth walk on eighth notes.
        bass_seq = [0, 12, 0, 7, 0, 12, 7, 0]
        for i in range(8):
            note = root + bass_seq[i]
            sig = synth_note(note, beat * 0.42, wave_type="triangle", cutoff=1800.0,
                             attack=0.002, decay=0.05, sustain=0.9, release=0.02)
            bass.add(t0 + i * beat * 0.5, sig, gain=0.30, pan=0.0)

        # 12.5% pulse arpeggio, 16th notes.
        arp_seq = [notes[0] + 12, notes[1] + 12, notes[2] + 12, notes[0] + 24,
                   notes[2] + 12, notes[1] + 12, notes[2] + 12, notes[0] + 24]
        for i in range(16):
            note = arp_seq[i % 8]
            sig = synth_note(note, beat * 0.16, wave_type="pulse", duty=0.125,
                             cutoff=9000.0, pluck=20.0, release=0.03)
            arp.add(t0 + i * beat * 0.25, sig, gain=0.075,
                    pan=0.3 if i % 2 == 0 else -0.3)

        # Noise-chip drums: tight kick on 1/3, snare on 2/4, offbeat hats.
        for beat_i in range(4):
            if beat_i in (0, 2):
                drums.add(t0 + beat_i * beat, make_kick(punch=0.2, length=0.12,
                          f_start=190.0, f_end=60.0, decay=30.0), gain=0.34)
            if beat_i in (1, 3):
                drums.add(t0 + beat_i * beat, make_snare(seed=91 + beat_i, length=0.12,
                          tone=220.0, noise_gain=0.7, decay=40.0), gain=0.18)
            drums.add(t0 + beat_i * beat + beat * 0.5, make_hat(seed=93 + beat_i,
                      length=0.03, decay=160.0, cutoff=9000.0), gain=0.055, pan=-0.2)

    # 25% pulse lead, dry and staccato; harmony an octave down in the repeat.
    for phrase_start in (0, 8):
        for bar_i, phrase in enumerate(melody):
            t0 = (phrase_start + bar_i) * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.85
                sig = synth_note(midi, dur, wave_type="pulse", duty=0.25,
                                 cutoff=9000.0, attack=0.002, decay=0.06,
                                 sustain=0.85, release=0.03, drive=0.1)
                if phrase_start == 8:
                    sig = layer(sig, synth_note(midi - 12, dur, wave_type="pulse",
                                                duty=0.5, cutoff=7000.0, attack=0.002,
                                                decay=0.05, sustain=0.7,
                                                release=0.03) * 0.3)
                lead.add(t0 + bs * beat, sig, gain=0.20, pan=0.0)

    out = bass.buf + arp.buf + lead.buf + drums.buf
    return master(out, drive=1.0, peak=0.82)


# ========================================================= IMPOSSIBLE THEME
# "Overdrive" — aggressive darksynth, 168 BPM, 16 bars, D Phrygian.
# Dm | Dm | Bb | C | Dm | Dm | Eb | A  (x2)

def build_impossible_theme():
    bpm = 168.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        (50, [62, 65, 69]),   # Dm
        (50, [62, 65, 69]),   # Dm
        (46, [58, 62, 65]),   # Bb
        (48, [60, 64, 67]),   # C
        (50, [62, 65, 69]),   # Dm
        (50, [62, 65, 69]),   # Dm
        (51, [63, 67, 70]),   # Eb
        (45, [61, 64, 69]),   # A major
        (50, [62, 65, 69]),   # Dm
        (50, [62, 65, 69]),   # Dm
        (46, [58, 62, 65]),   # Bb
        (48, [60, 64, 67]),   # C
        (50, [62, 65, 69]),   # Dm
        (50, [62, 65, 69]),   # Dm
        (51, [63, 67, 70]),   # Eb
        (45, [61, 64, 69]),   # A major
    ]

    bass = Mix(bars * bar)
    arp = Mix(bars * bar)
    stabs = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    kick = make_kick(punch=1.3, length=0.3, f_start=170.0, f_end=46.0, decay=13.0)
    snare = make_snare(seed=41, length=0.2, tone=200.0, noise_gain=1.0, decay=24.0)
    clap = make_clap(seed=42, length=0.2)
    hat = make_hat(seed=43, length=0.04, decay=130.0, cutoff=7800.0)
    open_hat = make_open_hat(seed=44, length=0.18, decay=24.0, cutoff=6800.0)
    crash = make_crash(seed=45, length=1.2)

    kick_times = []
    for b in range(bars):
        root, triad = chords[b]
        t0 = b * bar

        # Drums: pounding kick with 16th double-kick pickups, heavy snare.
        for beat_i in range(4):
            kt = t0 + beat_i * beat
            drums.add(kt, kick, gain=0.68)
            kick_times.append(kt)
            # 16th ghost kick before beats 2 and 4.
            if beat_i in (1, 3):
                gk = kt - beat * 0.25
                drums.add(gk, kick, gain=0.28)
                kick_times.append(gk)
        # Extra 16th kick rolls at the end of every second bar.
        if b % 2 == 1:
            for j in range(4):
                gk = t0 + 3.0 * beat + j * beat * 0.25
                drums.add(gk, kick, gain=0.26 + 0.05 * j)
                kick_times.append(gk)
        for beat_i in (1, 3):
            drums.add(t0 + beat_i * beat, snare, gain=0.42)
            drums.add(t0 + beat_i * beat, clap, gain=0.25, pan=-0.1)
        for i in range(16):
            accent = 1.0 if i % 4 == 2 else (0.8 if i % 2 == 0 else 0.55)
            drums.add(t0 + i * beat * 0.25, hat, gain=0.15 * accent,
                      pan=0.32 if i % 2 == 0 else -0.32)
        for beat_i in range(4):
            drums.add(t0 + beat_i * beat + beat * 0.5, open_hat, gain=0.13, pan=-0.25)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.32)
        if b in (7, 15):
            for j in range(6):
                drums.add(t0 + 2.5 * beat + j * beat * 0.25, snare,
                          gain=0.18 + 0.06 * j, pan=-0.2 + 0.08 * j)

        # Relentless 16th-note distorted bass ostinato.
        bass_seq = [0, 0, 12, 0, 0, 0, 12, 0, 0, 0, 12, 0, 7, 0, 12, 10]
        for i in range(16):
            note = root + bass_seq[i]
            sig = synth_note(note, beat * 0.2, wave_type="saw", cutoff=820.0,
                             attack=0.003, decay=0.055, sustain=0.72, release=0.025,
                             sub=0.35, drive=0.9)
            sig += synth_note(note, beat * 0.2, wave_type="square", cutoff=600.0,
                              attack=0.003, decay=0.05, sustain=0.65, release=0.025,
                              drive=0.6) * 0.5
            bass.add(t0 + i * beat * 0.25, sig, gain=0.30 * (1.0 if i % 4 == 0 else 0.82),
                     pan=0.0)

        # Fast minor arpeggio, 16ths.
        arp_seq = [triad[0] + 12, triad[1] + 12, triad[2] + 12, triad[0] + 24,
                   triad[2] + 12, triad[1] + 12, triad[0] + 12, triad[1] + 12]
        for i in range(16):
            note = arp_seq[i % len(arp_seq)]
            sig = synth_note(note, beat * 0.18, wave_type="pulse", duty=0.2,
                             cutoff=4200.0, pluck=15.0, release=0.05, drive=0.25)
            arp.add(t0 + i * beat * 0.25, sig, gain=0.105,
                    pan=0.5 if i % 2 == 0 else -0.5)

        # Aggressive chord stabs on beats 2 and 4.
        for beat_i in (0, 1, 2, 3):
            if beat_i in (1, 3):
                for note in triad:
                    sig = synth_note(note + 12, beat * 0.22, wave_type="saw",
                                     cutoff=2600.0, pluck=15.0, release=0.06,
                                     drive=0.6)
                    stabs.add(t0 + beat_i * beat, sig, gain=0.07,
                              pan=-0.3 if beat_i == 1 else 0.3)

    # Aggressive lead riff in the second half and a short motif in the first.
    riff = [
        [(0.0, 74, 0.5), (0.5, 74, 0.25), (0.75, 77, 0.25), (1.0, 74, 0.5), (1.5, 75, 0.5), (2.0, 74, 0.5), (2.5, 69, 0.5), (3.0, 74, 1.0)],
        [(0.0, 74, 0.5), (0.5, 74, 0.25), (0.75, 77, 0.25), (1.0, 79, 0.5), (1.5, 81, 0.5), (2.0, 82, 0.5), (2.5, 81, 0.5), (3.0, 79, 0.5), (3.5, 77, 0.5)],
        [(0.0, 77, 0.5), (0.5, 77, 0.25), (0.75, 82, 0.25), (1.0, 81, 0.5), (1.5, 77, 0.5), (2.0, 74, 0.5), (2.5, 77, 0.5), (3.0, 82, 1.0)],
        [(0.0, 84, 0.5), (0.5, 82, 0.25), (0.75, 79, 0.25), (1.0, 76, 0.5), (1.5, 79, 0.5), (2.0, 84, 0.5), (2.5, 79, 0.5), (3.0, 76, 1.0)],
        [(0.0, 74, 0.5), (0.5, 74, 0.25), (0.75, 77, 0.25), (1.0, 74, 0.5), (1.5, 75, 0.5), (2.0, 74, 0.5), (2.5, 69, 0.5), (3.0, 74, 1.0)],
        [(0.0, 74, 0.5), (0.5, 74, 0.25), (0.75, 77, 0.25), (1.0, 79, 0.5), (1.5, 81, 0.5), (2.0, 82, 0.5), (2.5, 81, 0.5), (3.0, 79, 0.5), (3.5, 77, 0.5)],
        [(0.0, 79, 0.5), (0.5, 82, 0.5), (1.0, 79, 0.5), (1.5, 75, 0.5), (2.0, 79, 0.5), (2.5, 82, 0.5), (3.0, 87, 1.0)],
        [(0.0, 85, 0.5), (0.5, 81, 0.5), (1.0, 76, 0.5), (1.5, 73, 0.5), (2.0, 76, 0.5), (2.5, 81, 0.5), (3.0, 85, 1.0)],
    ]
    for half in (0, 1):
        for bi, phrase in enumerate(riff):
            b = half * 8 + bi
            if half == 0 and bi not in (0, 2, 4, 6):
                continue  # leave room in the first half
            t0 = b * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.86
                sig = synth_note(midi, dur, wave_type="saw", cutoff=3800.0,
                                 attack=0.006, decay=0.09, sustain=0.75, release=0.05,
                                 vibrato=0.005, drive=0.65)
                sig += synth_note(midi, dur, wave_type="square", cutoff=3200.0,
                                  attack=0.006, decay=0.08, sustain=0.65, release=0.05,
                                  vibrato=0.005) * 0.45
                lead.add(t0 + bs * beat, sig, gain=0.21, pan=0.0)

    # Noise risers into bars 9 and the loop start, plus a downlifter on bar 1.
    mix.add(8 * bar - bar * 0.9, make_riser(bar * 0.9, seed=51), gain=0.15, pan=-0.15)
    mix.add(16 * bar - bar * 0.9, make_riser(bar * 0.9, seed=52), gain=0.17, pan=0.15)

    sc = sidechain_env(mix.n, kick_times, depth=0.62, release=0.085)
    bass.apply_env(sc)
    arp.apply_env(0.3 + 0.7 * sc)
    stabs.apply_env(sc)

    arp_buf = add_pingpong_delay(arp.buf, beat * 0.5, feedback=0.3, mix=0.16)
    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.26, mix=0.15)

    out = bass.buf * 1.05 + arp_buf * 0.9 + stabs.buf + lead_buf + drums.buf + mix.buf
    out = add_reverb(out, decay=1.25, mix=0.11, predelay=0.012, lowpass=5400.0, seed=61)
    return master(out, drive=1.45, peak=0.85)


# ==================================================== EXTRA MENU TRACKS
# Every track in a place has its own groove, instrument palette and form:
#   1 "Afterglow Arcade"  — laid-back 4/4 synthwave lounge, bell arpeggio
#   2 "Neon Dusk"         — swung mellow electro-funk, electric-piano comping
#   3 "Midnight Drive"    — 6/8 night-cruise pulse, strings and a glassy lead


def _sw(bs, swing=0.07):
    """Delays the off-beat eighth notes (0.5, 1.5, ...) by `swing` beats."""
    if abs(bs * 2.0 - round(bs * 2.0)) < 1e-9 and round(bs * 2.0) % 2 == 1:
        return bs + swing
    return bs


def fm_epiano(midi, dur, bright=1.0, release=0.09):
    """Mellow FM electric-piano note: 1:1 body, 14:1 tine attack, soft tail."""
    f = mtof(midi)
    n = int(dur * SR)
    t = np.arange(n) / SR
    body_mod = (1.15 * np.exp(-t * 5.5) + 0.12) * (0.75 + 0.25 * bright)
    body = np.sin(2.0 * np.pi * f * t + body_mod * np.sin(2.0 * np.pi * f * t)) * np.exp(-t * 2.3)
    tine = np.sin(2.0 * np.pi * f * 14.0 * t) * np.exp(-t * 40.0) * 0.20 * bright
    sustain = np.sin(2.0 * np.pi * f * t) * np.exp(-t * 1.1) * 0.16
    sig = body + tine + sustain
    sig *= np.minimum(1.0, t / 0.004)
    r = min(n // 2, max(1, int(release * SR)))
    sig[-r:] *= np.linspace(1.0, 0.0, r) ** 1.4
    return sig


def add_chip_echo(buf, delay_s, gain=0.42, taps=3):
    """Hardware-style chiptune echo: quieter repeats at a fixed delay, no reverb."""
    d = int(round(delay_s * SR))
    out = buf.copy()
    for k in range(1, taps + 1):
        g = gain ** k
        if g < 0.01:
            break
        out += np.roll(buf, k * d, axis=1) * g
    return out


def make_gated_snare(seed=500, gate=0.20, tail=0.62):
    """80s backbeat: dry snare plus a noise wash slammed shut by a gate."""
    rng = np.random.default_rng(seed)
    dry = make_snare(seed=seed, length=0.22, tone=196.0, noise_gain=0.95, decay=22.0)
    n = int((gate + 0.015) * SR)
    t = np.arange(n) / SR
    wet = bp(rng.standard_normal(n), 500.0, 6500.0, 1) * (0.42 + 0.5 * np.exp(-t * 10.0))
    wet *= 1.0 - np.clip((t - gate) / 0.012, 0.0, 1.0)
    out = dry.copy()
    if len(out) < n:
        out = np.pad(out, (0, n - len(out)))
    out[:n] += wet * tail
    return out


def make_tom(freq=96.0, length=0.26, drop=0.55):
    """Pitched electronic tom for drum fills."""
    n = int(length * SR)
    t = np.arange(n) / SR
    f = freq * (1.0 + drop * np.exp(-t * 22.0))
    body = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11.0)
    click = np.sin(2.0 * np.pi * freq * 3.1 * t) * np.exp(-t * 90.0) * 0.22
    sig = np.tanh((body + click) * 1.5)
    fade = int(0.02 * SR)
    sig[-fade:] *= np.linspace(1.0, 0.0, fade)
    return sig


def _svf_lp(x, cutoff, q, sr=SR):
    """Resonant TPT state-variable low-pass with a per-sample cutoff curve."""
    n = len(x)
    fc = np.clip(np.broadcast_to(np.asarray(cutoff, dtype=float), (n,)),
                 20.0, sr * 0.42)
    gs = np.tan(np.pi * fc / sr).tolist()
    xs = np.asarray(x, dtype=float).tolist()
    k = 1.0 / q
    out = np.empty(n)
    ic1 = 0.0
    ic2 = 0.0
    for i in range(n):
        gi = gs[i]
        a1 = 1.0 / (1.0 + gi * (gi + k))
        a2 = gi * a1
        a3 = gi * a2
        v3 = xs[i] - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2.0 * v1 - ic1
        ic2 = 2.0 * v2 - ic2
        out[i] = v2
    return out


def acid_note(midi_to, dur, midi_from=None, glide=0.0, accent=False,
              base=240.0, env_amt=2300.0, env_decay=0.05, q=6.0,
              drive=2.4, release=0.045):
    """303-style acid bass note: saw/square into a resonant low-pass whose
    cut-off snaps open with the envelope, with optional slide from the
    previous note's pitch."""
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    if midi_from is not None and glide > 0.0:
        m = midi_from + (midi_to - midi_from) * np.clip(t / glide, 0.0, 1.0)
    else:
        m = np.full(n, float(midi_to))
    f = 440.0 * 2.0 ** ((m - 69.0) / 12.0)
    sig = 0.78 * saw(f, n) + 0.22 * pulse(f, n, 0.5)
    amount = 1.25 if accent else 0.75
    cutoff = (base + env_amt * amount * np.exp(-t / (env_decay * (1.15 if accent else 0.9)))
              + 220.0 * np.exp(-t / 0.18))
    sig = _svf_lp(sig, cutoff, q)
    sig = _svf_lp(sig, cutoff * 1.35, 1.15)
    sig = np.tanh(sig * (drive * (1.15 if accent else 0.85))) / np.tanh(drive)
    env = np.minimum(1.0, t / 0.002) * (0.84 + 0.16 * np.exp(-t * 13.0))
    r = min(n, int(release * SR))
    if r > 0:
        env[-r:] *= np.linspace(1.0, 0.0, r)
    return sig * env * (1.0 if accent else 0.55)


def sweep_lowpass(sig, cutoff_curve, bands=5, order=2):
    """Sweeping low-pass built by crossfading static zero-phase filters along
    a log-spaced cut-off grid, so the phase stays coherent."""
    cut = np.clip(np.asarray(cutoff_curve, dtype=float), 30.0, 12000.0)
    lo = float(np.min(cut))
    hi = float(np.max(cut))
    if hi <= lo * 1.001:
        return lp(sig, lo, order)
    grid = np.geomspace(lo, hi, bands)
    logc = np.log(cut)
    logg = np.log(grid)
    out = np.zeros(len(sig))
    for j, c in enumerate(grid):
        filt = lp(sig, float(c), order)
        if j == 0:
            w = np.clip((logg[1] - logc) / (logg[1] - logg[0]), 0.0, 1.0)
        elif j == bands - 1:
            w = np.clip((logc - logg[j - 1]) / (logg[j] - logg[j - 1]), 0.0, 1.0)
        else:
            gap = np.where(logc < logg[j], logg[j] - logg[j - 1], logg[j + 1] - logg[j])
            w = np.clip(1.0 - np.abs(logc - logg[j]) / gap, 0.0, 1.0)
        out += filt * w
    return out


def reese_note(midi, dur, lfo_rate, phase0=0.0, low=230.0, span=1900.0,
               drive=1.7, release=0.04):
    """Detuned saw + sub 'reese' bass with a wobbling low-pass sweep."""
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    f = mtof(midi)
    sig = (saw(f * 2.0 ** (-14.0 / 1200.0), n) + saw(f, n) +
           saw(f * 2.0 ** (14.0 / 1200.0), n)) / 3.0
    sig = sig + 0.5 * sine(f, n)
    lfo = 0.5 + 0.5 * np.sin(2.0 * np.pi * lfo_rate * t + phase0)
    cut = low + span * lfo ** 2.2
    sig = sweep_lowpass(sig, cut, bands=5, order=2)
    sig = np.tanh(sig * drive * 1.8) / np.tanh(drive)
    env = np.minimum(1.0, t / 0.004) * (0.82 + 0.18 * np.exp(-t * 9.0))
    r = min(n, int(release * SR))
    if r > 0:
        env[-r:] *= np.linspace(1.0, 0.0, r)
    return sig * env


def _build_menu_theme_2():
    # "Neon Dusk" — 104 BPM mellow electro-funk groove in D Dorian.
    # Swung off-beats, FM electric-piano comping, syncopated finger bass and a
    # lazy hollow pulse lead. No pad wash and no bell arpeggio.
    bpm = 104.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ([53, 57, 60, 64], 38),   # Dm9     F A C E  / D2
        ([53, 57, 59, 64], 43),   # G13     F A B E  / G2
        ([52, 55, 59, 62], 36),   # Cmaj9   E G B D  / C2
        ([52, 55, 57, 62], 33),   # Am11    E G A D  / A1
        ([53, 57, 60, 64], 38),   # Dm9
        ([53, 57, 59, 64], 43),   # G13
        ([50, 53, 57, 60], 34),   # Bbmaj9  D F A C  / Bb1
        ([52, 57, 59, 62], 33),   # A7sus4  E A B D  / A1
    ]
    comp_patterns = [
        [(0.0, 0.70, 1.0), (1.5, 0.42, 0.68), (2.0, 0.80, 0.92), (3.25, 0.34, 0.56)],
        [(0.0, 0.58, 0.96), (0.5, 0.34, 0.58), (1.5, 0.58, 0.78), (2.5, 0.40, 0.66), (3.0, 0.72, 0.88)],
    ]
    bass_pattern = [
        (0.0, 0, 0.44, 1.0), (0.75, 0, 0.20, 0.60), (1.5, 12, 0.28, 0.82),
        (2.0, 0, 0.40, 0.95), (2.75, 7, 0.20, 0.66), (3.0, 12, 0.28, 0.84),
        (3.5, 7, 0.30, 0.72),
    ]
    melody = [
        [(0.0, 74, 1.0), (1.0, 72, 0.5), (1.5, 69, 1.0), (2.5, 72, 0.5), (3.0, 69, 0.75)],
        [(0.0, 71, 1.5), (1.5, 74, 0.5), (2.0, 72, 1.0), (3.0, 71, 0.5), (3.5, 69, 0.5)],
        [(0.0, 67, 1.0), (1.0, 72, 1.0), (2.0, 76, 1.5), (3.5, 74, 0.5)],
        [(0.0, 72, 2.0), (2.5, 69, 0.5), (3.0, 67, 0.5), (3.5, 64, 0.5)],
        [(0.0, 74, 1.0), (1.0, 77, 0.5), (1.5, 74, 1.0), (2.5, 72, 0.5), (3.0, 69, 0.75)],
        [(0.0, 71, 1.0), (1.0, 74, 0.5), (1.5, 76, 0.5), (2.0, 74, 1.0), (3.0, 71, 0.5), (3.5, 69, 0.5)],
        [(0.0, 70, 1.5), (1.5, 74, 0.5), (2.0, 77, 1.5), (3.5, 76, 0.5)],
        [(0.0, 74, 1.0), (1.0, 71, 1.0), (2.0, 69, 1.0), (3.0, 67, 0.5), (3.5, 64, 0.5)],
    ]

    pad = Mix(bars * bar)
    ep = Mix(bars * bar)
    bass = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    kick = make_kick(punch=0.35, length=0.28, f_start=125.0, f_end=48.0, decay=16.0)
    snare = make_snare(seed=121, length=0.17, tone=205.0, noise_gain=0.65, decay=30.0)
    clap = make_clap(seed=122, length=0.2)
    hat = make_hat(seed=123, length=0.045, decay=120.0, cutoff=7600.0)
    shaker = make_hat(seed=124, length=0.028, decay=170.0, cutoff=8600.0)
    open_hat = make_open_hat(seed=125, length=0.17, decay=27.0, cutoff=6600.0)

    kick_times = []
    for b in range(bars):
        notes, root = chords[b % 8]
        t0 = b * bar

        # Subtle warm bed under the e-piano.
        add_chord_pad(pad, t0, bar * 0.98, notes, gain=0.07, cutoff=900.0,
                      attack=0.45, release=0.55, wave_type="triangle", detune=4.0)

        # Swung electric-piano comping, two alternating patterns.
        for (bs, length, vel) in comp_patterns[b % 2]:
            start = t0 + _sw(bs, 0.075) * beat
            dur = length * beat + 0.42
            for i, note in enumerate(notes):
                note_gain = 0.062 * vel * (0.85 if i == 0 else 1.0)
                bright = 0.85 + 0.15 * vel
                ep.add(start, fm_epiano(note, dur, bright=bright), gain=note_gain, pan=-0.4)
                ep.add(start, fm_epiano(note + 0.04, dur, bright=bright), gain=note_gain, pan=0.4)

        # Syncopated finger bass: triangle body with a little filtered saw bite.
        for (bs, semis, dur_beats, vel) in bass_pattern:
            note = root + semis
            dur = beat * dur_beats * 0.95
            sig = layer(
                synth_note(note, dur, wave_type="triangle", cutoff=950.0, attack=0.004,
                           decay=0.11, sustain=0.62, release=0.05, sub=0.3),
                synth_note(note, dur, wave_type="saw", cutoff=620.0, attack=0.004,
                           decay=0.10, sustain=0.45, release=0.05, drive=0.2) * 0.34,
            )
            bass.add(t0 + _sw(bs, 0.075) * beat, sig, gain=0.34 * vel, pan=0.0)

        # Laid-back half-time funk beat: kick on 1 and the and-of-3, snare on 3.
        kick_beats = [0.0, 2.5] if b % 2 == 0 else [0.0, 1.75, 2.5]
        for kb in kick_beats:
            kt = t0 + _sw(kb, 0.05) * beat
            drums.add(kt, kick, gain=0.44 if kb == 0.0 else 0.34)
            kick_times.append(kt)
        st = t0 + 2.0 * beat
        drums.add(st, snare, gain=0.30)
        if b >= 2:
            drums.add(st, clap, gain=0.11, pan=0.12)
        if b % 2 == 1:
            drums.add(t0 + 3.75 * beat, snare, gain=0.07, pan=-0.15)   # ghost note
            drums.add(t0 + 1.75 * beat, snare, gain=0.055, pan=0.2)
        for i in range(8):
            ht = t0 + _sw(i * 0.5, 0.075) * beat
            accent = 1.0 if i % 2 == 0 else 0.68
            drums.add(ht, hat, gain=0.058 * accent, pan=-0.22 if i % 2 == 0 else 0.28)
            if i % 2 == 1:
                drums.add(ht + 0.175 * beat, shaker, gain=0.026, pan=0.35)
        if b % 4 == 3:
            drums.add(t0 + _sw(3.5, 0.075) * beat, open_hat, gain=0.055, pan=0.2)

    for phrase_start in (0, 8):
        for bar_i, phrase in enumerate(melody):
            t0 = (phrase_start + bar_i) * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.9
                sig = layer(
                    synth_note(midi, dur, wave_type="pulse", duty=0.5, cutoff=1500.0,
                               attack=0.025, decay=0.20, sustain=0.72, release=0.16,
                               vibrato=0.004, vib_rate=4.6, drive=0.1),
                    synth_note(midi, dur, wave_type="triangle", cutoff=2400.0,
                               attack=0.03, decay=0.22, sustain=0.70, release=0.16,
                               vibrato=0.004, vib_rate=4.6) * 0.5,
                )
                gain = 0.178 if phrase_start == 0 else 0.190
                if phrase_start == 8:
                    sig = layer(sig, synth_note(midi - 12, dur, wave_type="triangle",
                                                cutoff=1500.0, attack=0.03, decay=0.25,
                                                sustain=0.68, release=0.16) * 0.42)
                lead.add(t0 + _sw(bs, 0.075) * beat, sig, gain=gain, pan=0.05)

    sc = sidechain_env(mix.n, kick_times, depth=0.14, release=0.18)
    pad.apply_env(sc)
    bass.apply_env(sc)

    ep_buf = add_pingpong_delay(ep.buf, beat * 0.75, feedback=0.25, mix=0.10)
    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.26, mix=0.16)
    out = pad.buf + ep_buf + bass.buf + lead_buf + drums.buf
    out = add_reverb(out, decay=1.5, mix=0.12, predelay=0.02, lowpass=4200.0, seed=111)
    return master(out, drive=1.05, peak=0.86)


def _build_menu_theme_3():
    # "Midnight Drive" — 108 BPM 6/8 night-cruise in D major.
    # Strings pad, pulsing eighth-note bass, dotted-quarter sequencer and a
    # glassy lead; two soft 3+3 kicks per bar instead of a four-on-the-floor.
    bpm = 108.0
    beat = 60.0 / bpm
    eighth = beat * 0.5
    bar = beat * 3.0
    bars = 20
    mix = Mix(bars * bar)

    chords = [
        ([50, 54, 57, 61, 64], 38),   # Dmaj9  / D2
        ([50, 54, 57, 61, 64], 38),
        ([47, 50, 54, 57, 61], 35),   # Bm9    / B1
        ([47, 50, 54, 57, 61], 35),
        ([55, 59, 62, 66, 69], 43),   # Gmaj9  / G2
        ([55, 59, 62, 66, 69], 43),
        ([57, 61, 64, 71], 33),       # Aadd9  / A1
        ([57, 61, 64, 71], 33),
        ([50, 54, 57, 61, 64], 38),   # Dmaj9
        ([50, 54, 57, 61, 64], 38),
        ([54, 57, 61, 64], 42),       # F#m7   / F#2
        ([47, 50, 54, 57], 35),       # Bm7    / B1
        ([55, 59, 62, 66, 69], 43),   # Gmaj9
        ([55, 59, 62, 66, 69], 43),
        ([52, 55, 59, 62, 66], 40),   # Em9    / E2
        ([57, 62, 64, 67], 33),       # A9sus  / A1
        ([50, 54, 57, 61, 64], 38),   # Dmaj9  (tag)
        ([47, 50, 54, 57], 35),       # Bm7    / B1
        ([55, 59, 62, 66, 69], 43),   # Gmaj9
        ([57, 62, 64, 67], 33),       # A9sus  / A1
    ]
    # (eighth position in the 6/8 bar, midi, length in eighths)
    melody = [
        [(0.0, 78, 2.0), (2.0, 81, 1.0), (3.0, 83, 1.0), (4.0, 81, 2.0)],
        [(0.0, 78, 4.0), (4.0, 76, 2.0)],
        [(0.0, 74, 2.0), (2.0, 78, 1.0), (3.0, 81, 1.0), (4.0, 83, 2.0)],
        [(0.0, 81, 3.0), (3.0, 78, 1.0), (4.0, 74, 2.0)],
        [(0.0, 71, 2.0), (2.0, 74, 1.0), (3.0, 76, 1.0), (4.0, 78, 2.0)],
        [(0.0, 79, 4.0), (4.0, 78, 2.0)],
        [(0.0, 76, 2.0), (2.0, 73, 2.0), (4.0, 74, 2.0)],
        [(0.0, 73, 3.0), (3.0, 76, 1.0), (4.0, 81, 2.0)],
        [(0.0, 81, 2.0), (2.0, 83, 1.0), (3.0, 86, 1.0), (4.0, 85, 2.0)],
        [(0.0, 81, 3.0), (3.0, 78, 1.0), (4.0, 81, 2.0)],
        [(0.0, 76, 2.0), (2.0, 73, 1.0), (3.0, 76, 1.0), (4.0, 78, 2.0)],
        [(0.0, 74, 3.0), (3.0, 71, 1.0), (4.0, 74, 2.0)],
        [(0.0, 71, 2.0), (2.0, 74, 1.0), (3.0, 79, 1.0), (4.0, 83, 2.0)],
        [(0.0, 81, 3.0), (3.0, 78, 1.0), (4.0, 74, 2.0)],
        [(0.0, 76, 2.0), (2.0, 79, 1.0), (3.0, 78, 1.0), (4.0, 76, 2.0)],
        [(0.0, 74, 2.0), (2.0, 73, 2.0), (4.0, 76, 2.0)],
        [(0.0, 78, 2.0), (2.0, 81, 1.0), (3.0, 83, 1.0), (4.0, 81, 2.0)],
        [(0.0, 78, 2.0), (2.0, 74, 1.0), (3.0, 76, 1.0), (4.0, 78, 2.0)],
        [(0.0, 83, 2.0), (2.0, 86, 1.0), (3.0, 83, 1.0), (4.0, 79, 2.0)],
        [(0.0, 74, 2.0), (2.0, 76, 2.0), (4.0, 74, 2.0)],
    ]

    strings = Mix(bars * bar)
    seq = Mix(bars * bar)
    bass = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)
    fx = Mix(bars * bar)

    kick = make_kick(punch=0.2, length=0.28, f_start=115.0, f_end=45.0, decay=15.0)
    brush = make_snare(seed=141, length=0.16, tone=210.0, noise_gain=0.5, decay=34.0)
    rim = synth_note(76, 0.045, wave_type="sine", cutoff=4000.0, pluck=55.0, release=0.06)
    hat = make_hat(seed=142, length=0.045, decay=115.0, cutoff=7800.0)
    open_hat = make_open_hat(seed=143, length=0.2, decay=22.0, cutoff=6800.0)
    crash = make_crash(seed=144, length=1.5)
    tom_hi = make_tom(132.0, 0.24)
    tom_lo = make_tom(98.0, 0.28)

    bass_pat = [(0, 0, 1.0), (1, 0, 0.60), (2, 0, 0.74), (3, 12, 0.90),
                (4, 0, 0.66), (5, 0, 0.78)]
    arp_idx = [0, 2, 4, 3, 2, 1]
    kick_times = []
    for b in range(bars):
        notes, root = chords[b]
        t0 = b * bar

        # Slow-attack detuned saw strings.
        add_chord_pad(strings, t0, bar * 0.97, notes, gain=0.13, cutoff=1450.0,
                      attack=0.6, release=0.7, wave_type="saw", detune=7.0)

        # Pulsing eighth-note bass: root, root ... octave lift on the second half.
        for (ei, semis, vel) in bass_pat:
            dur = eighth * 0.82
            sig = layer(
                synth_note(root + semis, dur, wave_type="triangle", cutoff=520.0,
                           attack=0.008, decay=0.09, sustain=0.66, release=0.06, sub=0.35),
                synth_note(root + semis, dur, wave_type="saw", cutoff=420.0,
                           attack=0.008, decay=0.08, sustain=0.45, release=0.06) * 0.30,
            )
            bass.add(t0 + ei * eighth, sig, gain=0.28 * vel, pan=0.0)

        # Dreamy sequencer cycling chord tones in sixths, accented on 1 and 4.
        for ei in range(6):
            note = notes[arp_idx[ei] % len(notes)] + 12
            sig = layer(
                synth_note(note, eighth * 0.62, wave_type="triangle", cutoff=3200.0,
                           pluck=8.0, release=0.25),
                synth_note(note, eighth * 0.55, wave_type="saw", cutoff=2100.0,
                           pluck=10.0, release=0.22, drive=0.1) * 0.32,
            )
            acc = 1.0 if ei in (0, 3) else 0.72
            seq.add(t0 + ei * eighth, sig, gain=0.19 * acc, pan=0.3 if ei % 2 == 0 else -0.3)

        # Soft 3+3 pulse: kick on eighths 1 and 4, rim/brush on 3 and 6.
        for ei in (0, 3):
            kt = t0 + ei * eighth
            drums.add(kt, kick, gain=0.36 if ei == 0 else 0.29)
            kick_times.append(kt)
        for ei in (2, 5):
            hit_t = t0 + ei * eighth
            drums.add(hit_t, brush, gain=0.17)
            drums.add(hit_t, rim, gain=0.09, pan=0.18)
        for ei in range(6):
            acc = 1.0 if ei in (0, 3) else 0.7
            drums.add(t0 + ei * eighth, hat, gain=0.05 * acc, pan=-0.24 if ei % 2 == 0 else 0.24)
        drums.add(t0 + 3 * eighth, open_hat, gain=0.04, pan=0.2)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.11)
        if b in (7, 15):
            drums.add(t0 + 4 * eighth, tom_hi, gain=0.16, pan=-0.2)
            drums.add(t0 + 5 * eighth, tom_lo, gain=0.19, pan=0.2)

    for bar_i, phrase in enumerate(melody):
        t0 = bar_i * bar
        for (ei, midi, eighths) in phrase:
            dur = eighths * eighth * 0.94
            sig = layer(
                synth_note(midi, dur, wave_type="triangle", cutoff=2600.0, attack=0.04,
                           decay=0.30, sustain=0.74, release=0.40, vibrato=0.0045, vib_rate=4.5),
                synth_note(midi, dur, wave_type="sine", cutoff=3200.0, attack=0.05,
                           decay=0.35, sustain=0.72, release=0.40, vibrato=0.0045, vib_rate=4.5) * 0.6,
                synth_note(midi + 12, dur, wave_type="sine", cutoff=5000.0, attack=0.08,
                           decay=0.40, sustain=0.55, release=0.40) * 0.16,
            )
            lead.add(t0 + ei * eighth, sig, gain=0.19, pan=0.06)

    # Soft noise swells leading into bar 9 and the loop point.
    swell = bar * 2.0
    fx.add(8 * bar - swell, make_riser(swell, seed=151), gain=0.08, pan=-0.2)
    fx.add(16 * bar - swell, make_riser(swell, seed=152), gain=0.09, pan=0.2)

    sc = sidechain_env(mix.n, kick_times, depth=0.14, release=0.20)
    strings.apply_env(sc)
    bass.apply_env(sc)
    seq.apply_env(0.55 + 0.45 * sc)

    seq_buf = add_pingpong_delay(seq.buf, eighth * 3.0, feedback=0.38, mix=0.30)
    lead_buf = add_pingpong_delay(lead.buf, eighth * 3.0, feedback=0.36, mix=0.26)
    out = strings.buf + bass.buf + seq_buf + lead_buf + drums.buf + fx.buf
    out = add_reverb(out, decay=3.0, mix=0.24, predelay=0.03, lowpass=4300.0, seed=153)
    return master(out, drive=0.98, peak=0.85)


# ================================================ EXTRA CHAMPIONS TRACKS
# Three different kinds of pumped-up arcade energy:
#   1 "Afterglow Overdrive" — 132 BPM four-on-the-floor remix of the menu theme
#   2 "Turbo Stack"         — 140 BPM heroic synth-brass racer, galloping bass
#   3 "Hyper Current"       — 144 BPM chiptune-pulse lead over broken synth-funk


def _build_champions_theme_2():
    # "Turbo Stack" — 140 BPM heroic arcade-racer anthem in A major.
    # Galloping saw bass, gated-reverb backbeat, synth-brass chord stabs,
    # tom fills and a dotted-rhythm fanfare lead.
    bpm = 140.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ([57, 61, 64, 69], 45),   # A   / A2
        ([56, 59, 64, 68], 40),   # E   / E2
        ([54, 57, 61, 66], 42),   # F#m / F#2
        ([57, 62, 66], 38),       # D   / D2
        ([57, 61, 64, 69], 45),   # A
        ([56, 59, 64, 68], 40),   # E
        ([57, 62, 66], 38),       # D
        ([56, 59, 64, 68], 40),   # E
    ]
    melody = [
        [(0.0, 81, 0.5), (0.5, 83, 0.5), (1.0, 85, 1.0), (2.0, 81, 0.5), (2.5, 83, 0.5), (3.0, 85, 0.5), (3.5, 88, 0.5)],
        [(0.0, 83, 1.5), (1.5, 80, 0.5), (2.0, 83, 0.5), (2.5, 85, 0.5), (3.0, 83, 1.0)],
        [(0.0, 78, 0.5), (0.5, 81, 0.5), (1.0, 85, 1.0), (2.0, 83, 0.5), (2.5, 81, 0.5), (3.0, 78, 0.5), (3.5, 81, 0.5)],
        [(0.0, 78, 1.5), (1.5, 81, 0.5), (2.0, 86, 0.5), (2.5, 85, 0.5), (3.0, 83, 0.5), (3.5, 81, 0.5)],
        [(0.0, 81, 0.5), (0.5, 83, 0.5), (1.0, 85, 1.0), (2.0, 88, 1.0), (3.0, 85, 0.5), (3.5, 83, 0.5)],
        [(0.0, 80, 0.5), (0.5, 83, 0.5), (1.0, 85, 1.0), (2.0, 88, 1.0), (3.0, 86, 0.5), (3.5, 85, 0.5)],
        [(0.0, 86, 1.0), (1.0, 85, 0.5), (1.5, 83, 0.5), (2.0, 81, 1.0), (3.0, 83, 0.5), (3.5, 85, 0.5)],
        [(0.0, 83, 2.0), (2.0, 80, 1.0), (3.0, 83, 0.5), (3.5, 88, 0.5)],
    ]
    brass_patterns = [
        [(0.0, 1.15, 1.0), (1.5, 0.38, 0.72), (2.0, 0.38, 0.80), (2.5, 0.85, 0.92)],
        [(0.0, 0.55, 0.95), (0.75, 0.34, 0.68), (1.5, 0.55, 0.85), (2.25, 0.34, 0.70), (3.0, 0.80, 0.95)],
    ]

    brass = Mix(bars * bar)
    bass = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    kick = make_kick(punch=0.75, length=0.29, f_start=150.0, f_end=48.0, decay=13.0)
    gated = make_gated_snare(seed=221, gate=0.19, tail=0.55)
    clap = make_clap(seed=222, length=0.21)
    hat = make_hat(seed=223, length=0.045, decay=120.0, cutoff=7700.0)
    open_hat = make_open_hat(seed=224, length=0.2, decay=21.0, cutoff=6900.0)
    crash = make_crash(seed=225, length=1.4)
    tom_hi = make_tom(148.0, 0.24)
    tom_mid = make_tom(118.0, 0.26)
    tom_lo = make_tom(92.0, 0.3)

    kick_times = []
    for b in range(bars):
        notes, root = chords[b % 8]
        t0 = b * bar

        # Synth-brass chord stabs: two detuned saw stacks per note.
        for (bs, length, vel) in brass_patterns[b % 2]:
            start = t0 + bs * beat
            dur = length * beat
            for note in notes:
                for det, pan in ((-6.0, -0.42), (6.0, 0.42)):
                    sig = synth_note(note, dur, wave_type="saw", cutoff=2350.0,
                                     attack=0.012, decay=0.16, sustain=0.66,
                                     release=0.09, detune=det, drive=0.28)
                    brass.add(start, sig, gain=0.10 * vel, pan=pan)

        # Galloping bass: eighth + two sixteenths on every beat.
        cutoff = 700.0 if b < 8 else 1000.0
        for beat_i in range(4):
            for j, (off, semis, dur_b, vel) in enumerate(
                    ((0.0, 0, 0.42, 1.0), (0.5, 0, 0.17, 0.68), (0.75, 12, 0.20, 0.78))):
                dur = dur_b * beat
                sig = layer(
                    synth_note(root + semis, dur, wave_type="saw", cutoff=cutoff,
                               attack=0.004, decay=0.075, sustain=0.72, release=0.035,
                               sub=0.4, drive=0.45),
                    synth_note(root + semis, dur, wave_type="square", cutoff=520.0,
                               attack=0.004, decay=0.07, sustain=0.58, release=0.035) * 0.35,
                )
                bass.add(t0 + (beat_i + off) * beat, sig, gain=0.48 * vel, pan=0.0)

        # Drums: syncopated kick, big gated-reverb backbeat, 8th hats.
        for kb, kg in ((0.0, 0.34), (2.0, 0.28), (2.5, 0.24)):
            drums.add(t0 + kb * beat, kick, gain=kg)
            kick_times.append(t0 + kb * beat)
        for sb in (1.0, 3.0):
            drums.add(t0 + sb * beat, gated, gain=0.215)
            drums.add(t0 + sb * beat, clap, gain=0.08, pan=0.1)
        for i in range(8):
            if i % 2 == 0:
                drums.add(t0 + i * 0.5 * beat, hat, gain=0.05, pan=-0.25)
            else:
                drums.add(t0 + i * 0.5 * beat, hat, gain=0.038, pan=0.25)
        for hb in (1.5, 3.5):
            drums.add(t0 + hb * beat, open_hat, gain=0.058, pan=0.2 if hb == 1.5 else -0.2)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.15)
        if b in (7, 15):
            drums.add(t0 + 3.25 * beat, tom_hi, gain=0.13, pan=-0.25)
            drums.add(t0 + 3.5 * beat, tom_mid, gain=0.15, pan=0.0)
            drums.add(t0 + 3.75 * beat, tom_lo, gain=0.17, pan=0.25)

    for phrase_start in (0, 8):
        for bar_i, phrase in enumerate(melody):
            t0 = (phrase_start + bar_i) * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.9
                sig = layer(
                    synth_note(midi, dur, wave_type="saw", cutoff=4100.0, attack=0.006,
                               decay=0.09, sustain=0.74, release=0.07, vibrato=0.0035,
                               drive=0.34),
                    synth_note(midi, dur, wave_type="square", cutoff=3500.0, attack=0.006,
                               decay=0.08, sustain=0.66, release=0.07, vibrato=0.0035) * 0.5,
                    synth_note(midi + 12, dur, wave_type="saw", cutoff=4600.0, attack=0.006,
                               decay=0.08, sustain=0.55, release=0.07, vibrato=0.0035) * 0.26,
                )
                if phrase_start == 8:
                    sig = layer(sig, synth_note(midi - 12, dur, wave_type="saw", cutoff=2900.0,
                                                attack=0.01, decay=0.1, sustain=0.72,
                                                release=0.07, vibrato=0.0035, drive=0.25) * 0.42)
                lead.add(t0 + bs * beat, sig, gain=0.32, pan=0.0)

    sc = sidechain_env(mix.n, kick_times, depth=0.30, release=0.11)
    bass.apply_env(sc)
    brass.apply_env(sc)
    lead.apply_env(0.55 + 0.45 * sc)

    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.26, mix=0.17)
    out = brass.buf + bass.buf * 1.05 + lead_buf + drums.buf
    out = add_reverb(out, decay=1.25, mix=0.12, predelay=0.012, lowpass=5200.0, seed=226)
    return master(out, drive=1.22, peak=0.87)


def _build_champions_theme_3():
    # "Hyper Current" — 144 BPM chiptune-synthfunk hybrid in E minor.
    # Crisp pulse lead with a hardware echo, off-beat pulse "skank" stabs,
    # bouncing 16th square bass and a broken-beat kick pattern.
    bpm = 144.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ([64, 67, 71], 40),   # Em  / E2
        ([64, 67, 71], 40),   # Em
        ([60, 64, 67], 36),   # C   / C2
        ([62, 66, 69], 38),   # D   / D2
        ([64, 67, 71], 40),   # Em
        ([62, 67, 71], 43),   # G   / G2
        ([60, 64, 69], 45),   # Am  / A2
        ([59, 63, 66], 35),   # B7  / B1
    ]
    melody = [
        [(0.0, 76, 0.5), (0.5, 79, 0.5), (1.0, 83, 0.75), (1.75, 81, 0.25), (2.0, 79, 0.5), (2.5, 76, 0.5), (3.0, 79, 0.25), (3.25, 81, 0.25), (3.5, 83, 0.5)],
        [(0.0, 88, 0.75), (0.75, 86, 0.25), (1.0, 83, 0.5), (1.5, 81, 0.5), (2.0, 79, 0.5), (2.5, 83, 0.5), (3.0, 86, 0.5), (3.5, 83, 0.5)],
        [(0.0, 84, 0.5), (0.5, 79, 0.5), (1.0, 76, 0.5), (1.5, 79, 0.5), (2.0, 84, 1.0), (3.0, 83, 0.5), (3.5, 81, 0.5)],
        [(0.0, 81, 0.5), (0.5, 78, 0.5), (1.0, 74, 0.5), (1.5, 78, 0.5), (2.0, 81, 0.5), (2.5, 83, 0.5), (3.0, 86, 1.0)],
        [(0.0, 88, 0.5), (0.5, 86, 0.25), (0.75, 83, 0.25), (1.0, 79, 0.5), (1.5, 83, 0.5), (2.0, 86, 0.5), (2.5, 83, 0.5), (3.0, 79, 0.5), (3.5, 76, 0.5)],
        [(0.0, 79, 0.5), (0.5, 83, 0.5), (1.0, 86, 0.5), (1.5, 91, 0.75), (2.25, 88, 0.25), (2.5, 86, 0.5), (3.0, 83, 1.0)],
        [(0.0, 81, 0.5), (0.5, 84, 0.5), (1.0, 88, 0.5), (1.5, 84, 0.5), (2.0, 81, 0.5), (2.5, 79, 0.5), (3.0, 76, 0.5), (3.5, 79, 0.5)],
        [(0.0, 78, 0.5), (0.5, 75, 0.5), (1.0, 71, 0.5), (1.5, 75, 0.5), (2.0, 78, 0.5), (2.5, 81, 0.5), (3.0, 83, 0.5), (3.5, 87, 0.5)],
    ]
    bass_steps = [0, None, 0, 12, None, 0, 12, 7, 0, None, 0, 12, None, 7, 12, 0]

    skank = Mix(bars * bar)
    sparkle = Mix(bars * bar)
    bass = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    kick = make_kick(punch=0.95, length=0.28, f_start=160.0, f_end=46.0, decay=13.5)
    snare = make_snare(seed=311, length=0.19, tone=205.0, noise_gain=0.9, decay=24.0)
    clap = make_clap(seed=312, length=0.21)
    hat = make_hat(seed=313, length=0.042, decay=130.0, cutoff=7800.0)
    open_hat = make_open_hat(seed=314, length=0.18, decay=24.0, cutoff=6900.0)
    crash = make_crash(seed=315, length=1.2)

    kick_times = []
    for b in range(bars):
        notes, root = chords[b % 8]
        t0 = b * bar

        # Off-beat pulse "skank" stabs.
        for i, bs in enumerate((0.5, 1.5, 2.5, 3.5)):
            vel = 1.0 if i in (1, 3) else 0.82
            for note in notes:
                sig = synth_note(note + 12, beat * 0.23, wave_type="pulse", duty=0.125,
                                 cutoff=5200.0, attack=0.002, decay=0.09, sustain=0.80,
                                 pluck=9.0, release=0.06, drive=0.15)
                skank.add(t0 + bs * beat, sig, gain=0.22 * vel,
                          pan=0.34 if i % 2 == 0 else -0.34)

        # Bouncing 16th-note pulse bass with rests.
        for i, semis in enumerate(bass_steps):
            if semis is None:
                continue
            note = root + semis
            dur = beat * 0.21
            sig = layer(
                synth_note(note, dur, wave_type="square", cutoff=900.0, attack=0.003,
                           decay=0.06, sustain=0.66, release=0.03, drive=0.3),
                synth_note(note, dur, wave_type="triangle", cutoff=1600.0, attack=0.003,
                           decay=0.06, sustain=0.70, release=0.03, sub=0.3) * 0.65,
            )
            acc = 1.0 if i in (0, 3, 6, 8, 11, 14) else 0.76
            bass.add(t0 + i * beat * 0.25, sig, gain=0.27 * acc, pan=0.0)

        # Second-half high sparkle arpeggio.
        if b >= 8:
            for i in range(16):
                note = notes[i % len(notes)] + 24 + (12 if (i // len(notes)) % 2 else 0)
                sig = layer(
                    synth_note(note, beat * 0.16, wave_type="triangle", cutoff=5200.0,
                               pluck=15.0, release=0.08),
                    synth_note(note, beat * 0.14, wave_type="sine", cutoff=6000.0,
                               pluck=22.0, release=0.07) * 0.35,
                )
                sparkle.add(t0 + i * beat * 0.25, sig, gain=0.13,
                            pan=0.42 if i % 2 == 0 else -0.42)

        # Drums: broken kick, snappy backbeat, 16th hats, phrase fills.
        kicks = (0.0, 1.75, 2.5) if b % 2 == 0 else (0.0, 0.75, 1.75, 2.5)
        for kb in kicks:
            drums.add(t0 + kb * beat, kick, gain=0.39 if kb == 0.0 else 0.32)
            kick_times.append(t0 + kb * beat)
        for sb in (1.0, 3.0):
            drums.add(t0 + sb * beat, snare, gain=0.26)
            drums.add(t0 + sb * beat, clap, gain=0.10, pan=0.1)
        for gb, gg in ((2.25, 0.06), (3.75, 0.07)):
            drums.add(t0 + gb * beat, snare, gain=gg, pan=-0.18 if gb > 3 else 0.18)
        for i in range(16):
            if i % 4 == 0:
                drums.add(t0 + i * beat * 0.25, hat, gain=0.041, pan=-0.26)
            elif i % 2 == 0:
                drums.add(t0 + i * beat * 0.25, hat, gain=0.028, pan=0.26)
            else:
                drums.add(t0 + i * beat * 0.25, hat, gain=0.020, pan=-0.14 if i % 4 == 1 else 0.14)
        for hb in (0.5, 3.5):
            drums.add(t0 + hb * beat, open_hat, gain=0.056, pan=0.2)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.165)
        if b in (7, 15):
            for j in range(4):
                drums.add(t0 + (3.0 + j * 0.25) * beat, snare, gain=0.10 + 0.034 * j,
                          pan=-0.15 + 0.1 * j)

    for phrase_start in (0, 8):
        for bar_i, phrase in enumerate(melody):
            t0 = (phrase_start + bar_i) * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.84
                sig = synth_note(midi, dur, wave_type="pulse", duty=0.25, cutoff=7000.0,
                                 attack=0.002, decay=0.05, sustain=0.80, release=0.03,
                                 vibrato=0.003, drive=0.15)
                if phrase_start == 8:
                    sig = layer(
                        sig,
                        synth_note(midi - 12, dur, wave_type="pulse", duty=0.5,
                                   cutoff=6500.0, attack=0.002, decay=0.05, sustain=0.72,
                                   release=0.03) * 0.36,
                        synth_note(midi + 7, dur, wave_type="pulse", duty=0.25,
                                   cutoff=6800.0, attack=0.002, decay=0.05, sustain=0.62,
                                   release=0.03) * 0.16,
                    )
                lead.add(t0 + bs * beat, sig, gain=0.23, pan=0.0)

    sc = sidechain_env(mix.n, kick_times, depth=0.42, release=0.10)
    bass.apply_env(sc)
    skank.apply_env(sc)
    sparkle.apply_env(0.5 + 0.5 * sc)

    lead_buf = add_pingpong_delay(lead.buf, beat * 0.75, feedback=0.3, mix=0.2)
    skank_buf = add_pingpong_delay(skank.buf, beat * 0.75, feedback=0.25, mix=0.18)
    out = bass.buf * 1.05 + skank_buf + sparkle.buf + lead_buf + drums.buf
    out = add_reverb(out, decay=1.1, mix=0.10, predelay=0.012, lowpass=5600.0, seed=325)
    return master(out, drive=1.22, peak=0.87)


# =================================================== EXTRA CLASSIC TRACKS
# Pure 8-bit hardware palette only (pulse, triangle, noise; no reverb):
#   1 "Pixel Circuit"  — 150 BPM bright C major platformer run
#   2 "Cartridge Quest" — 126 BPM 3/4 castle waltz in F major, with chip echo
#   3 "Bit Runner"      — 172 BPM D minor sprint with chord-roll arpeggios


def _build_classic_theme_2():
    # "Cartridge Quest" — 126 BPM 3/4 8-bit waltz in F major.
    # Triangle "oom" bass, pulse "pah-pah" chords on beats 2 and 3, a lyrical
    # 50% pulse melody with grace notes and a hardware echo. No drums except
    # brushed noise ticks and snare rolls.
    bpm = 126.0
    beat = 60.0 / bpm
    bar = beat * 3.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        ([53, 57, 60], 41),   # F
        ([52, 55, 60], 40),   # C/E
        ([50, 53, 57], 38),   # Dm
        ([50, 53, 58], 46),   # Bb
        ([53, 57, 60], 41),   # F
        ([50, 53, 58], 46),   # Bb
        ([50, 55, 58], 43),   # Gm
        ([52, 55, 58], 36),   # C7
        ([50, 53, 57], 38),   # Dm
        ([52, 57, 60], 45),   # Am
        ([50, 53, 58], 46),   # Bb
        ([53, 57, 60], 41),   # F
        ([50, 55, 58], 43),   # Gm
        ([50, 53, 57], 38),   # Dm
        ([50, 53, 58], 46),   # Bb
        ([52, 55, 58], 36),   # C7
    ]
    melody = [
        [(0.0, 72, 2.0), (2.0, 69, 0.5), (2.5, 72, 0.5)],
        [(0.0, 76, 2.0), (2.0, 74, 0.5), (2.5, 76, 0.5)],
        [(0.0, 77, 1.5), (1.5, 74, 0.5), (2.0, 72, 1.0)],
        [(0.0, 70, 2.0), (2.0, 74, 1.0)],
        [(0.0, 72, 1.0), (1.0, 69, 0.5), (1.5, 72, 0.5), (2.0, 77, 1.0)],
        [(0.0, 74, 1.5), (1.5, 77, 0.5), (2.0, 79, 1.0)],
        [(0.0, 77, 1.0), (1.0, 74, 1.0), (2.0, 70, 1.0)],
        [(0.0, 67, 1.0), (1.0, 70, 1.0), (2.0, 72, 1.0)],
        [(0.0, 77, 2.0), (2.0, 81, 1.0)],
        [(0.0, 79, 1.5), (1.5, 76, 0.5), (2.0, 72, 1.0)],
        [(0.0, 77, 1.0), (1.0, 74, 1.0), (2.0, 70, 1.0)],
        [(0.0, 72, 2.0), (2.0, 77, 1.0)],
        [(0.0, 74, 1.0), (1.0, 79, 1.0), (2.0, 82, 1.0)],
        [(0.0, 81, 1.5), (1.5, 77, 0.5), (2.0, 74, 1.0)],
        [(0.0, 77, 1.0), (1.0, 74, 1.0), (2.0, 70, 1.0)],
        [(0.0, 72, 1.5), (1.5, 70, 1.0), (2.5, 67, 0.5)],
    ]
    # (bar index, beat position) -> grace semitone above the main note
    graces = {(1, 0.0): 1, (4, 0.0): 2, (4, 2.0): 2, (8, 0.0): 2,
              (11, 0.0): 2, (12, 2.0): 2, (15, 0.0): 2}

    bass = Mix(bars * bar)
    comp = Mix(bars * bar)
    lead = Mix(bars * bar)
    harmony = Mix(bars * bar)
    drums = Mix(bars * bar)

    for b in range(bars):
        notes, root = chords[b]
        t0 = b * bar

        # Triangle waltz bass: root on 1, fifth on 2, octave on 3.
        for (bs, semis, dur_b, gain) in ((0.0, 0, 0.85, 0.24), (1.0, 7, 0.45, 0.135),
                                         (2.0, 12, 0.50, 0.15)):
            sig = synth_note(root + semis, beat * dur_b, wave_type="triangle",
                             cutoff=1800.0, attack=0.002, decay=0.05, sustain=0.9,
                             release=0.025)
            bass.add(t0 + bs * beat, sig, gain=gain, pan=0.0)

        # Pulse chords on beats 2 and 3 ("pah-pah").
        for bs, vel, pan in ((1.0, 1.0, -0.22), (2.0, 0.84, 0.22)):
            for note in notes:
                sig = synth_note(note + 12, beat * 0.30, wave_type="pulse", duty=0.25,
                                 cutoff=6500.0, attack=0.002, decay=0.07, sustain=0.55,
                                 pluck=9.0, release=0.04, drive=0.05)
                comp.add(t0 + bs * beat, sig, gain=0.16 * vel, pan=pan)

        # Brushed noise ticks.
        drums.add(t0, make_kick(punch=0.0, length=0.09, f_start=120.0, f_end=65.0,
                                decay=34.0), gain=0.26)
        for bs, gain in ((1.0, 0.08), (2.0, 0.062)):
            drums.add(t0 + bs * beat, make_hat(seed=410 + b, length=0.07, decay=42.0,
                                               cutoff=5600.0), gain=gain, pan=0.16)
        if b in (0, 8):
            drums.add(t0, make_crash(seed=420 + b, length=0.5), gain=0.075)

    # Soft snare rolls closing each half.
    for b, start_b, steps in ((7, 2.0, 4), (15, 1.5, 6)):
        for j in range(steps):
            pos = start_b + j * 0.25
            drums.add(b * bar + pos * beat, make_hat(seed=430 + j, length=0.05, decay=70.0,
                                                     cutoff=6200.0), gain=0.05 + 0.018 * j,
                      pan=-0.1 + 0.04 * j)

    # 50% pulse melody with grace notes.
    for bar_i, phrase in enumerate(melody):
        t0 = bar_i * bar
        for (bs, midi, beats) in phrase:
            start = t0 + bs * beat
            main_start = start
            dur = beats * beat * 0.9
            gsemis = graces.get((bar_i, bs))
            if gsemis is not None:
                grace = synth_note(midi + gsemis, 0.044, wave_type="pulse", duty=0.25,
                                   cutoff=8200.0, attack=0.002, decay=0.02, sustain=0.9,
                                   release=0.008)
                lead.add(start, grace, gain=0.09, pan=0.0)
                main_start = start + 0.046
                dur -= 0.046
            sig = synth_note(midi, dur, wave_type="pulse", duty=0.5, cutoff=8200.0,
                             attack=0.002, decay=0.05, sustain=0.86, release=0.03,
                             vibrato=0.003, vib_rate=6.0, drive=0.08)
            lead.add(main_start, sig, gain=0.15, pan=0.0)

    # Second-half pulse 25% arpeggio counter-line.
    eighth = beat * 0.5
    for b in range(8, bars):
        notes, _root = chords[b]
        t0 = b * bar
        arp_notes = [notes[0] + 12, notes[1] + 12, notes[2] + 12, notes[0] + 24,
                     notes[2] + 12, notes[1] + 12]
        for i, note in enumerate(arp_notes):
            sig = synth_note(note, eighth * 0.55, wave_type="pulse", duty=0.25,
                             cutoff=7500.0, attack=0.002, decay=0.05, sustain=0.75,
                             pluck=9.0, release=0.04)
            harmony.add(t0 + i * eighth, sig, gain=0.105, pan=0.3 if i % 2 == 0 else -0.3)

    lead_buf = add_chip_echo(lead.buf, beat * 0.75, gain=0.40, taps=3)
    harm_buf = add_chip_echo(harmony.buf, beat * 0.75, gain=0.35, taps=2)
    out = bass.buf + comp.buf + lead_buf + harm_buf + drums.buf
    return master(out, drive=1.0, peak=0.82)


def _build_classic_theme_3():
    # "Bit Runner" — 172 BPM 8-bit sprint in D minor.
    # Thin 12.5% pulse lead with a dotted echo, rapid chord-roll arpeggios,
    # 16th-note triangle octave pump and a busy noise-drum backbeat.
    bpm = 172.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        (38, [62, 65, 69]),   # Dm
        (34, [58, 62, 65]),   # Bb
        (41, [60, 65, 69]),   # F
        (36, [60, 64, 67]),   # C
        (38, [62, 65, 69]),   # Dm
        (34, [58, 62, 65]),   # Bb
        (43, [58, 62, 67]),   # Gm
        (45, [61, 64, 69]),   # A
    ]
    melody = [
        [(0.0, 74, 0.5), (0.5, 77, 0.25), (0.75, 81, 0.25), (1.0, 79, 0.5), (1.5, 77, 0.5), (2.0, 74, 0.5), (2.5, 77, 0.5), (3.0, 81, 0.5), (3.5, 84, 0.5)],
        [(0.0, 82, 0.75), (0.75, 81, 0.25), (1.0, 77, 0.5), (1.5, 79, 0.5), (2.0, 77, 0.5), (2.5, 74, 0.5), (3.0, 77, 0.5), (3.5, 79, 0.5)],
        [(0.0, 81, 0.5), (0.5, 84, 0.5), (1.0, 81, 0.5), (1.5, 77, 0.5), (2.0, 79, 0.5), (2.5, 81, 0.5), (3.0, 84, 1.0)],
        [(0.0, 79, 0.5), (0.5, 76, 0.5), (1.0, 72, 0.5), (1.5, 76, 0.5), (2.0, 79, 0.5), (2.5, 84, 0.5), (3.0, 81, 0.5), (3.5, 79, 0.5)],
        [(0.0, 86, 0.5), (0.5, 84, 0.25), (0.75, 81, 0.25), (1.0, 77, 0.5), (1.5, 81, 0.5), (2.0, 86, 0.5), (2.5, 84, 0.25), (2.75, 81, 0.25), (3.0, 77, 0.5), (3.5, 74, 0.5)],
        [(0.0, 77, 0.5), (0.5, 82, 0.5), (1.0, 86, 0.5), (1.5, 82, 0.5), (2.0, 81, 0.5), (2.5, 77, 0.5), (3.0, 79, 1.0)],
        [(0.0, 82, 0.5), (0.5, 79, 0.5), (1.0, 74, 0.5), (1.5, 79, 0.5), (2.0, 82, 0.5), (2.5, 84, 0.5), (3.0, 86, 0.5), (3.5, 84, 0.5)],
        [(0.0, 81, 0.5), (0.5, 85, 0.5), (1.0, 81, 0.5), (1.5, 76, 0.5), (2.0, 73, 0.5), (2.5, 76, 0.5), (3.0, 81, 0.5), (3.5, 85, 0.5)],
    ]
    bass_steps = [0, 0, 12, 0, 0, 12, 0, 0, 0, 0, 12, 0, 7, 12, 0, 12]

    arp = Mix(bars * bar)
    bass = Mix(bars * bar)
    lead = Mix(bars * bar)
    drums = Mix(bars * bar)

    for b in range(bars):
        root, triad = chords[b % 8]
        t0 = b * bar

        # Rapid 12.5% pulse chord-rolls: three notes every eighth.
        second_half = b >= 8
        for e in range(8):
            for k in range(3):
                note = triad[k] + 12
                sig = synth_note(note, beat * 0.083, wave_type="pulse", duty=0.125,
                                 cutoff=8500.0, attack=0.002, decay=0.03, sustain=0.55,
                                 pluck=26.0, release=0.02)
                gain = 0.17 if second_half else 0.14
                arp.add(t0 + (e * 0.5 + k * 0.083) * beat, sig, gain=gain,
                        pan=0.34 if (e + k) % 2 == 0 else -0.34)

        # 16th-note triangle octave pump.
        for i, semis in enumerate(bass_steps):
            sig = synth_note(root + semis, beat * 0.2, wave_type="triangle",
                             cutoff=2200.0, attack=0.002, decay=0.035, sustain=0.86,
                             release=0.02)
            acc = 1.0 if i in (0, 4, 8, 12) else 0.66
            bass.add(t0 + i * beat * 0.25, sig, gain=0.29 * acc, pan=0.0)

        # Noise drums: rock-ish kick/snare with 16th hats.
        kicks = (0.0, 2.0) if b % 2 == 0 else (0.0, 2.0, 3.5)
        for kb in kicks:
            drums.add(t0 + kb * beat, make_kick(punch=0.25, length=0.11, f_start=195.0,
                                                f_end=62.0, decay=32.0), gain=0.29)
        for sb in (1.0, 3.0):
            drums.add(t0 + sb * beat, make_snare(seed=510 + b, length=0.11, tone=222.0,
                                                 noise_gain=0.75, decay=42.0), gain=0.155)
        for i in range(16):
            if i % 4 == 0:
                g, pan = 0.031, -0.22
            elif i % 2 == 0:
                g, pan = 0.026, 0.22
            else:
                g, pan = 0.017, -0.1 if i % 4 == 1 else 0.1
            drums.add(t0 + i * beat * 0.25, make_hat(seed=520 + i, length=0.022, decay=200.0,
                                                     cutoff=9000.0), gain=g, pan=pan)
        if b in (0, 8):
            drums.add(t0, make_crash(seed=530 + b, length=0.6), gain=0.075)
        if b in (7, 15):
            for j in range(4):
                drums.add(t0 + (3.0 + j * 0.25) * beat, make_snare(seed=540 + j, length=0.09,
                                                                   tone=230.0, noise_gain=0.8,
                                                                   decay=48.0),
                          gain=0.062 + 0.029 * j, pan=-0.12 + 0.08 * j)

    for phrase_start in (0, 8):
        for bar_i, phrase in enumerate(melody):
            t0 = (phrase_start + bar_i) * bar
            for (bs, midi, beats) in phrase:
                dur = beats * beat * 0.82
                sig = synth_note(midi, dur, wave_type="pulse", duty=0.125, cutoff=9000.0,
                                 attack=0.002, decay=0.04, sustain=0.82, release=0.02,
                                 drive=0.1)
                if phrase_start == 8:
                    sig = layer(
                        sig,
                        synth_note(midi - 12, dur, wave_type="pulse", duty=0.5,
                                   cutoff=7500.0, attack=0.002, decay=0.04, sustain=0.75,
                                   release=0.02) * 0.36,
                        synth_note(midi + 7, dur, wave_type="pulse", duty=0.25,
                                   cutoff=7800.0, attack=0.002, decay=0.04, sustain=0.68,
                                   release=0.02) * 0.17,
                    )
                lead.add(t0 + bs * beat, sig, gain=0.26, pan=0.0)

    lead_buf = add_chip_echo(lead.buf, beat * 0.5, gain=0.38, taps=3)
    out = arp.buf + bass.buf + lead_buf + drums.buf
    return master(out, drive=1.02, peak=0.84)


# ================================================ EXTRA IMPOSSIBLE TRACKS
# Fast, distorted darksynth only — each with a different engine:
#   1 "Overdrive"         — 168 BPM four-on-the-floor D Phrygian darksynth
#   2 "Meltdown"          — 176 BPM acid electro: resonant 303 bass, siren glide
#   3 "Terminal Velocity" — 186 BPM breakbeat drum-and-bass: wobbling reese bass


def _build_impossible_theme_2():
    # "Meltdown" — 176 BPM acid electro / darksynth in G Phrygian.
    # A resonant 303-style acid bassline with slides and accents is the lead
    # voice, over a syncopated electro beat, short chord stabs and a wailing
    # pulse siren. No rolling saw-lead riff, no pad.
    bpm = 176.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        (43, [55, 58, 62]),   # Gm
        (43, [55, 58, 62]),
        (44, [56, 60, 63]),   # Ab
        (43, [55, 58, 62]),   # Gm
        (43, [55, 58, 62]),
        (43, [55, 58, 62]),
        (46, [58, 62, 65]),   # Bb
        (44, [56, 60, 63]),   # Ab
    ]
    # (16th step, semitones above G2, gate in 16ths, accent, slide to next)
    acid_patterns = [
        [(0, 0, 1.5, True, False), (1, 0, 0.6, False, False), (2, 12, 0.8, True, True),
         (3, 0, 0.8, False, False), (5, 0, 0.6, False, True), (6, 12, 0.7, True, False),
         (7, 0, 0.6, False, False), (8, 0, 1.3, True, False), (9, 0, 0.6, False, False),
         (10, 15, 0.7, True, True), (11, 12, 0.7, False, False), (13, 0, 0.6, True, True),
         (14, 13, 0.6, True, True), (15, 7, 0.8, False, False)],
        [(0, 0, 1.5, True, False), (1, 0, 0.6, False, False), (2, 12, 0.8, True, True),
         (3, 0, 0.8, False, False), (5, 0, 0.6, False, True), (6, 12, 0.7, True, False),
         (7, 0, 0.6, False, False), (8, 0, 1.3, True, False), (9, 0, 0.6, False, False),
         (10, 15, 0.7, True, True), (11, 12, 0.7, False, False), (13, 0, 0.6, True, True),
         (14, 15, 0.6, True, False), (15, 12, 0.8, False, False)],
    ]
    siren_motif = [(0.0, 74, 1.6), (1.75, 75, 0.6), (2.5, 74, 1.5)]

    acid = Mix(bars * bar)
    sub = Mix(bars * bar)
    stabs = Mix(bars * bar)
    siren = Mix(bars * bar)
    drums = Mix(bars * bar)
    fx = Mix(bars * bar)

    kick = make_kick(punch=1.3, length=0.28, f_start=172.0, f_end=47.0, decay=13.5)
    snare = make_snare(seed=431, length=0.19, tone=204.0, noise_gain=1.0, decay=25.0)
    clap = make_clap(seed=432, length=0.2)
    hat = make_hat(seed=433, length=0.038, decay=140.0, cutoff=8000.0)
    open_hat = make_open_hat(seed=434, length=0.16, decay=27.0, cutoff=7000.0)
    crash = make_crash(seed=435, length=1.2)

    kick_times = []
    for b in range(bars):
        root, triad = chords[b % 8]
        t0 = b * bar

        # Acid line with slides from the previous note.
        pattern = acid_patterns[1 if b % 4 == 3 else 0]
        prev_midi = None
        prev_slides = False
        for (step, semis, gate, accent, slide_on) in pattern:
            midi = 43 + semis
            dur = gate * 0.25 * beat * (1.12 if slide_on else 1.0)
            midi_from = prev_midi if prev_slides else None
            sig = acid_note(midi, dur, midi_from=midi_from, glide=0.055,
                            accent=accent, base=235.0, env_amt=2300.0,
                            env_decay=0.05, q=6.2, drive=2.4)
            acid.add(t0 + step * 0.25 * beat, sig, gain=0.36, pan=0.0)
            prev_midi = midi
            prev_slides = slide_on

        # Clean sub under the acid line on the two main pulses.
        for step, gate in ((0, 1.5), (8, 1.4)):
            sig = synth_note(root - 12, gate * 0.25 * beat, wave_type="sine",
                             cutoff=None, attack=0.01, decay=0.1, sustain=0.86, release=0.07)
            sub.add(t0 + step * 0.25 * beat, sig, gain=0.30, pan=0.0)

        # Short syncopated saw stabs.
        for hi, hb in enumerate((0.75, 2.25, 3.5)):
            vel = 1.0 if hi == 1 else 0.8
            for note in triad:
                sig = synth_note(note + 12, beat * 0.24, wave_type="saw", cutoff=2500.0,
                                 attack=0.004, decay=0.10, sustain=0.75, pluck=10.0,
                                 release=0.06, drive=0.65)
                stabs.add(t0 + hb * beat, sig, gain=0.17 * vel,
                          pan=0.32 if hi % 2 == 0 else -0.32)

        # Wailing pulse siren every fourth bar.
        if b % 4 == 3:
            for (bs, midi, beats) in siren_motif:
                sig = synth_note(midi, beats * beat, wave_type="pulse", duty=0.35,
                                 cutoff=3200.0, attack=0.04, decay=0.2, sustain=0.8,
                                 release=0.25, vibrato=0.012, vib_rate=6.3, drive=0.5)
                siren.add(t0 + bs * beat, sig, gain=0.20, pan=0.05)

        # Electro-acid beat: syncopated kick, off-beat open hats, ghost snares.
        kicks = (0.0, 0.75, 1.5, 2.5, 3.25) if b % 2 == 0 else (0.0, 0.75, 1.5, 2.0, 2.75, 3.25)
        for kb in kicks:
            drums.add(t0 + kb * beat, kick, gain=0.32 if kb == 0.0 else 0.27)
            kick_times.append(t0 + kb * beat)
        for sb in (1.0, 3.0):
            drums.add(t0 + sb * beat, snare, gain=0.22)
            drums.add(t0 + sb * beat, clap, gain=0.105, pan=-0.08)
        if b % 8 != 7:
            for gb, gg in ((2.25, 0.040), (3.75, 0.046)):
                drums.add(t0 + gb * beat, snare, gain=gg, pan=-0.16 if gb > 3 else 0.16)
        for i in range(16):
            pos = i * 0.25
            if i % 4 == 2:
                drums.add(t0 + pos * beat, open_hat, gain=0.048, pan=0.2 if i % 8 == 2 else -0.2)
            elif i % 4 == 0:
                drums.add(t0 + pos * beat, hat, gain=0.027, pan=-0.24)
            else:
                drums.add(t0 + pos * beat, hat, gain=0.016, pan=0.24 if i % 4 == 1 else -0.1)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.15)
        if b in (7, 15):
            for j in range(4):
                drums.add(t0 + (3.0 + j * 0.25) * beat, snare, gain=0.07 + 0.032 * j,
                          pan=-0.12 + 0.08 * j)

    swell = bar * 1.25
    fx.add(8 * bar - swell, make_riser(swell, seed=441), gain=0.11, pan=-0.15)
    fx.add(16 * bar - swell, make_riser(swell, seed=442), gain=0.12, pan=0.15)

    sc = sidechain_env(mix.n, kick_times, depth=0.42, release=0.085)
    acid.apply_env(0.28 + 0.72 * sc)
    sub.apply_env(sc)
    stabs.apply_env(sc)

    acid_buf = add_pingpong_delay(acid.buf, beat * 0.75, feedback=0.22, mix=0.10)
    siren_buf = add_pingpong_delay(siren.buf, beat * 0.75, feedback=0.38, mix=0.30)
    out = acid_buf + sub.buf + stabs.buf + siren_buf + drums.buf + fx.buf
    out = add_reverb(out, decay=0.9, mix=0.07, predelay=0.01, lowpass=5200.0, seed=443)
    return master(out, drive=1.5, peak=0.86)


def _build_impossible_theme_3():
    # "Terminal Velocity" — 186 BPM breakbeat drum-and-bass darksynth in
    # C minor. Wobbling detuned reese bass, chopped breakbeat with ghost
    # snares, a 3+3+2 distorted saw/square hook and dark chord swells.
    bpm = 186.0
    beat = 60.0 / bpm
    bar = beat * 4.0
    bars = 16
    mix = Mix(bars * bar)

    chords = [
        (36, [60, 63, 67]),   # Cm
        (36, [60, 63, 67]),
        (37, [61, 65, 68]),   # Db
        (36, [60, 63, 67]),
        (36, [60, 63, 67]),
        (36, [60, 63, 67]),
        (44, [56, 60, 63]),   # Ab
        (43, [55, 59, 62]),   # G
    ]
    bass_pat = [
        (0.0, 0, 1.15, True), (1.5, 0, 0.6, False), (2.0, 12, 0.42, True),
        (2.5, 0, 0.42, False), (3.0, 7, 0.42, False), (3.5, 0, 0.42, False),
    ]
    # 3+3+2 syncopated distorted hook: (beat, midi, beats, accent)
    hook_pat = [(0.0, 72, 0.42, True), (0.75, 72, 0.22, False), (1.5, 75, 0.22, True),
                (2.0, 72, 0.42, True), (2.75, 79, 0.22, False), (3.5, 75, 0.42, True)]
    lfo_rate = bpm / 60.0

    reese = Mix(bars * bar)
    hook = Mix(bars * bar)
    swell = Mix(bars * bar)
    drums = Mix(bars * bar)
    fx = Mix(bars * bar)

    kick = make_kick(punch=1.35, length=0.27, f_start=175.0, f_end=47.0, decay=13.8)
    snare = make_snare(seed=531, length=0.2, tone=206.0, noise_gain=1.0, decay=24.0)
    ghost = make_snare(seed=533, length=0.13, tone=215.0, noise_gain=0.85, decay=36.0)
    clap = make_clap(seed=532, length=0.2)
    hat = make_hat(seed=534, length=0.036, decay=150.0, cutoff=8000.0)
    open_hat = make_open_hat(seed=535, length=0.15, decay=28.0, cutoff=7000.0)
    crash = make_crash(seed=536, length=1.2)

    kick_times = []
    for b in range(bars):
        root, triad = chords[b % 8]
        t0 = b * bar

        # Reese bassline.
        for (bs, semis, dur_b, accent) in bass_pat:
            sig = reese_note(root + semis, dur_b * beat, lfo_rate, phase0=0.3,
                             low=230.0, span=1900.0, drive=1.7)
            reese.add(t0 + bs * beat, sig, gain=0.40 if accent else 0.34, pan=0.0)

        # Dark sustained chord swells on the first bar of each 4-bar phrase.
        if b % 4 == 0:
            for note in triad:
                for det, pan in ((-8.0, -0.42), (8.0, 0.42)):
                    sig = synth_note(note + 12, beat * 1.6, wave_type="saw", cutoff=1700.0,
                                     attack=0.03, decay=0.3, sustain=0.7, release=0.25,
                                     detune=det, drive=0.5)
                    swell.add(t0, sig, gain=0.16, pan=pan)

        # Distorted hook riff.
        for (bs, midi, dur_b, accent) in hook_pat:
            dur = dur_b * beat
            sig = layer(
                synth_note(midi, dur, wave_type="saw", cutoff=3600.0, attack=0.004,
                           decay=0.07, sustain=0.72, release=0.04, drive=0.72),
                synth_note(midi, dur, wave_type="square", cutoff=3000.0, attack=0.004,
                           decay=0.07, sustain=0.65, release=0.04, drive=0.5) * 0.45,
                synth_note(midi - 12, dur, wave_type="saw", cutoff=2200.0, attack=0.004,
                           decay=0.08, sustain=0.70, release=0.04, drive=0.4) * 0.28,
            )
            if b >= 8:
                sig = layer(sig, synth_note(midi + 12, dur * 0.8, wave_type="square",
                                            cutoff=4200.0, attack=0.004, decay=0.06,
                                            sustain=0.6, release=0.04, drive=0.4) * 0.30)
            hook.add(t0 + bs * beat, sig, gain=0.50 * (1.0 if accent else 0.82), pan=0.0)

        # Breakbeat: chopping kick, backbeat snare, ghost notes, 16th hats.
        kicks = (0.0, 0.75, 2.5) if b % 2 == 0 else (0.0, 0.75, 1.5, 2.5)
        if b % 4 == 3:
            kicks = kicks + (3.5,)
        for kb in kicks:
            drums.add(t0 + kb * beat, kick, gain=0.36 if kb == 0.0 else 0.31)
            kick_times.append(t0 + kb * beat)
        fill_bar = b in (7, 15)
        drums.add(t0 + 1.0 * beat, snare, gain=0.26)
        drums.add(t0 + 1.0 * beat, clap, gain=0.11, pan=-0.08)
        if fill_bar:
            for j in range(4):
                drums.add(t0 + (3.0 + j * 0.25) * beat, snare, gain=0.093 + 0.037 * j,
                          pan=-0.14 + 0.09 * j)
        else:
            drums.add(t0 + 3.0 * beat, snare, gain=0.26)
            drums.add(t0 + 3.0 * beat, clap, gain=0.11, pan=-0.08)
            for gb, gg in ((1.75, 0.046), (2.75, 0.037), (3.75, 0.052)):
                drums.add(t0 + gb * beat, ghost, gain=gg, pan=0.2 if gb < 2.0 else -0.2)
        for i in range(16):
            pos = i * 0.25
            if pos in (0.5, 3.5):
                drums.add(t0 + pos * beat, open_hat, gain=0.051, pan=0.2 if pos < 1 else -0.2)
            elif i % 4 == 0:
                drums.add(t0 + pos * beat, hat, gain=0.034, pan=-0.24)
            elif i % 2 == 0:
                drums.add(t0 + pos * beat, hat, gain=0.022, pan=0.24)
            else:
                drums.add(t0 + pos * beat, hat, gain=0.015, pan=-0.1 if i % 4 == 1 else 0.1)
        if b in (0, 8):
            drums.add(t0, crash, gain=0.16)

    # Noise risers into bar 9 and the loop restart.
    fx.add(8 * bar - bar, make_riser(bar, seed=541), gain=0.11, pan=-0.15)
    fx.add(16 * bar - bar, make_riser(bar, seed=542), gain=0.12, pan=0.15)

    sc = sidechain_env(mix.n, kick_times, depth=0.55, release=0.075)
    reese.apply_env(sc)
    hook.apply_env(0.55 + 0.45 * sc)
    swell.apply_env(0.4 + 0.6 * sc)

    hook_buf = add_pingpong_delay(hook.buf, beat * 0.75, feedback=0.22, mix=0.12)
    out = reese.buf * 1.05 + hook_buf + swell.buf + drums.buf + fx.buf
    out = add_reverb(out, decay=0.9, mix=0.12, predelay=0.008, lowpass=5600.0, seed=537)
    return master(out, drive=1.42, peak=0.87)


def main():
    write_ogg(build_menu_theme(), "menu_theme.ogg", quality=5)
    write_ogg(_build_menu_theme_2(), "menu_theme_2.ogg", quality=5)
    write_ogg(_build_menu_theme_3(), "menu_theme_3.ogg", quality=5)
    write_ogg(build_champions_theme(), "champions_theme.ogg", quality=5)
    write_ogg(_build_champions_theme_2(), "champions_theme_2.ogg", quality=5)
    write_ogg(_build_champions_theme_3(), "champions_theme_3.ogg", quality=5)
    write_ogg(build_classic_theme(), "classic_theme.ogg", quality=5)
    write_ogg(_build_classic_theme_2(), "classic_theme_2.ogg", quality=5)
    write_ogg(_build_classic_theme_3(), "classic_theme_3.ogg", quality=5)
    write_ogg(build_impossible_theme(), "impossible_theme.ogg", quality=5)
    write_ogg(_build_impossible_theme_2(), "impossible_theme_2.ogg", quality=5)
    write_ogg(_build_impossible_theme_3(), "impossible_theme_3.ogg", quality=5)


if __name__ == "__main__":
    main()
