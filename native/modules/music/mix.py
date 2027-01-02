#!/usr/bin/env python3
"""Mix Ironvale's music from freely licensed tracks.

    python3 mix.py CACHE [piece ...]

Needs NumPy, SciPy, pedalboard and pyloudnorm. Players and contributors who build the
game don't need any of it: the finished pieces are in tracks/. tracks.json names every
source with its author, license and checksum. They are downloaded once into CACHE.

Each piece is a list of sections cut on the bar from one or two tracks, and a few layers
on top: marching boots, anvils, a steam press and drums. Those are worked out below from
sines and noise, except for a real snare line and real voices, which are sources too.
A piece that loops carries the ring of its last bar over into its first.
"""
import hashlib
import io
import json
import math
import pathlib
import re
import sys
import tarfile
import urllib.request

import numpy as np
import pyloudnorm
from pedalboard import (Compressor, HighpassFilter, HighShelfFilter, LowShelfFilter, PeakFilter,
                        Pedalboard, Reverb, time_stretch)
from pedalboard.io import AudioFile
from scipy import ndimage, signal

SR = 44100
HERE = pathlib.Path(__file__).resolve().parent
BOOK = json.loads((HERE / "tracks.json").read_text())
LOUDNESS = -16.0  # LUFS of every piece. The module decides how loud each mood plays.
CEILING = -1.5  # dB. Vorbis adds a little on top.
QUALITY = "112 kbps"
LEAD = 0.018  # Seconds from the start of an MP3 to just before its first beat.
SEAM = int(0.012 * SR)
ADDRESS = re.compile(rb"[\w.%+-]+@[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,}")
cache = pathlib.Path()
_loaded = {}


# ---- Sources ---------------------------------------------------------------------------

def fetch(key):
    item = BOOK["sources"][key]
    path = cache / (key + pathlib.Path(item["file"]).suffix)
    if not path.exists():
        raw = urllib.request.urlopen(item["file"], timeout=300).read()
        # One site sends a line of HTML ahead of the music.
        path.write_bytes(raw[max(0, raw.find(b"ID3")):] if path.suffix == ".mp3" else raw)
    found = hashlib.sha256(path.read_bytes()).hexdigest()
    if found != item["sha256"]:
        raise SystemExit(f"{path} is not the file the mixes were made from: {found}")
    return path


def track(key, tempo=None, pitch=0.0):
    """A whole track in stereo, as (samples, 2), if asked at another tempo or pitch."""
    name = (key, tempo, pitch)
    if name not in _loaded:
        with AudioFile(str(fetch(key))).resampled_to(SR) as file:
            audio = file.read(file.frames)
        audio = np.repeat(audio, 2, 0) if len(audio) == 1 else audio[:2]
        if tempo or pitch:
            own = BOOK["sources"][key]["bpm"]
            rate = (tempo or own) / own
            # The tool's better quality runs a little fast, and is 70 ms ahead after a minute.
            drums = {} if pitch else dict(transient_detector="percussive", use_long_fft_window=False)
            other = time_stretch(np.pad(audio, ((0, 0), (0, SR))), SR, rate, pitch, high_quality=False, **drums)
            if lag(audio.T, other.T, rate) > 0.012:
                raise SystemExit(f"{key} is out of time at {tempo or own} bpm")
            audio = other
        _loaded[name] = audio.T.astype(np.float64)
    return _loaded[name]


# ---- Measuring -------------------------------------------------------------------------

def db(level):
    return 10.0 ** (level / 20.0)


def loudness(audio):
    return pyloudnorm.Meter(SR).integrated_loudness(audio)


def bands(audio):
    """Energy in third octaves, 46 ms at a time."""
    f, _, grid = signal.stft(audio.mean(1), SR, nperseg=2048, noverlap=0, boundary=None)
    power = np.abs(grid) ** 2
    edges = 50.0 * 2.0 ** (np.arange(25) / 3.0)
    return np.stack([power[(f >= a) & (f < b)].sum(0) for a, b in zip(edges, edges[1:])]) + 1e-12


def clear(layer, bed):
    """How far a layer stands out of what it is laid on, in dB, in the third octaves that
    make up its own sound. Where the music pauses, it is measured against its average."""
    over, under = bands(layer), bands(bed)
    busy = over.sum(0) > over.sum(0).max() * 0.08
    under = np.maximum(under, 0.03 * under.sum(0).mean() / len(under))
    over, under = over[:, busy], under[:, busy]
    own = over > over.max(0) * 0.1
    ratio = np.where(own, 10.0 * np.log10(over / under), -99.0)
    return float(np.median(np.sort(ratio, 0)[-3:].mean(0, where=np.sort(own, 0)[-3:])))


def presence(audio, when=None):
    """How loud it seems, in dB. Deep bass counts for less, as it does to the ear."""
    power = (signal.sosfilt(signal.butter(1, 180, "high", fs=SR, output="sos"), audio, axis=0) ** 2).sum(1)
    return 10 * math.log10((power if when is None else power[when]).mean() + 1e-12)


def lag(audio, other, rate):
    """How far a stretched copy is from where it should be, in seconds, at its worst."""
    def swell(sound):
        size = len(sound) // 44 * 44
        return np.convolve(np.sqrt((sound[:size].mean(1).reshape(-1, 44) ** 2).mean(1)), np.hanning(21), "same")
    here, there, tick = swell(audio), swell(other), 44 / SR
    worst = 0.0
    for start in np.arange(4.0, len(audio) / SR / rate - 16.0, 20.0):
        when = np.arange(start, start + 10.0, 0.001)
        want = np.interp(when * rate, np.arange(len(here)) * tick, here)
        found = [np.corrcoef(want, np.interp(when + late, np.arange(len(there)) * tick, there))[0, 1] for late in np.arange(-0.1, 0.1, 0.001)]
        worst = max(worst, abs(np.argmax(found) * 0.001 - 0.1))
    return worst


def hold(audio):
    """Keep peaks under the ceiling. The level is already down when the peak arrives."""
    reach = int(0.004 * SR)
    need = np.minimum(1.0, db(CEILING) / (np.abs(audio).max(1) + 1e-9))
    need = ndimage.minimum_filter1d(need, 2 * reach + 1)
    return audio * ndimage.uniform_filter1d(need, 2 * reach + 1)[:, None]


# ---- Instruments -----------------------------------------------------------------------

def _rng(seed):
    return np.random.default_rng(seed)


def _place(mono, at, pan, out):
    left, right = math.cos((pan + 1) * math.pi / 4), math.sin((pan + 1) * math.pi / 4)
    end = min(len(out), at + len(mono))
    out[at:end, 0] += mono[:end - at] * left
    out[at:end, 1] += mono[:end - at] * right


def _noise(rng, size, low, high):
    sos = signal.butter(2, [low, high], "band", fs=SR, output="sos")
    return signal.sosfilt(sos, rng.standard_normal(size))


def room(audio, size=0.35, wet=0.18):
    return Pedalboard([Reverb(room_size=size, damping=0.6, wet_level=wet, dry_level=1.0, width=1.0)])(
        audio.T.astype(np.float32), SR).T.astype(np.float64)


def boots(seed, men=32):
    """One step of a column on gravel: a thud, then the crunch. Nobody is quite in time."""
    rng = _rng(seed)
    out = np.zeros((int(0.7 * SR), 2))
    for _ in range(men):
        size = int(0.16 * SR)
        t = np.arange(size) / SR
        heel = np.sin(2 * np.pi * rng.uniform(62, 105) * t * (1 - 0.9 * t)) * np.exp(-t * 34)
        grit = _noise(rng, size, 900, 5200) * np.exp(-t * rng.uniform(26, 44)) * (rng.random(size) ** 3)
        toe = np.roll(grit, int(0.045 * SR)) * (t > 0.045)
        step = heel * 0.9 + grit * 1.5 + toe * 0.7
        _place(step * rng.uniform(0.5, 1.0), int(max(0.0, rng.normal(0.024, 0.011)) * SR), rng.uniform(-0.9, 0.9), out)
    return room(out / np.abs(out).max(), 0.3, 0.10)


def anvil(seed, pitch=1.0):
    """A hammer on thick steel. Short and high, so that it is never taken for the ship's bell."""
    rng = _rng(seed)
    size = int(0.9 * SR)
    t = np.arange(size) / SR
    ring = np.zeros(size)
    for ratio, level, fade in ((1.0, 0.5, 13), (1.51, 0.8, 11), (2.13, 1.0, 9), (2.74, 0.7, 12), (3.46, 0.6, 16), (4.61, 0.45, 22), (5.9, 0.3, 30)):
        ring += level * np.sin(2 * np.pi * 1480 * pitch * ratio * rng.uniform(0.995, 1.005) * t + rng.uniform(0, 6)) * np.exp(-t * fade)
    blow = _noise(rng, size, 1800, 11000) * np.exp(-t * 130) * 1.6 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 60)
    out = np.zeros((size + SR, 2))
    _place(ring * 0.55 + blow, 0, rng.uniform(-0.35, 0.35), out)
    return room(out / np.abs(out).max(), 0.55, 0.22)


def press(seed):
    """A steam press: it drops, it locks, it lets off steam."""
    rng = _rng(seed)
    size = int(1.5 * SR)
    t = np.arange(size) / SR
    drop = np.sin(2 * np.pi * (52 + 40 * np.exp(-t * 30)) * t) * np.exp(-t * 11)
    clank = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * 48) for f in (410, 667, 1130, 1790)) * 0.22
    late = np.maximum(0.0, t - 0.14)
    steam = _noise(rng, size, 2600, 9500) * (1 - np.exp(-late * 60)) * np.exp(-late * 4.6) * (t > 0.14) * 0.55
    out = np.zeros((size + SR // 2, 2))
    _place(drop + clank, 0, 0.0, out)
    _place(steam, 0, 0.45, out)
    _place(np.roll(steam, 311), 0, -0.45, out)
    return room(out / np.abs(out).max(), 0.5, 0.16)


def boom(seed, length=2.6):
    """Something very large hits the ground."""
    rng = _rng(seed)
    size = int(length * SR)
    t = np.arange(size) / SR
    fall = np.cumsum(34 + 62 * np.exp(-t * 7)) / SR
    body = np.sin(2 * np.pi * fall) * np.exp(-t * 1.9)
    dirt = _noise(rng, size, 60, 1400) * np.exp(-t * 6.5) * 0.9
    out = np.stack([body + dirt, body + np.roll(dirt, 433)], 1)
    return room(out / np.abs(out).max(), 0.75, 0.25)


def riser(length, seed=5):
    """Air that is drawn in before a blow."""
    rng = _rng(seed)
    size = int(length * SR)
    t = np.arange(size) / size
    low = _noise(rng, size, 300, 1800) * (1 - t)
    high = _noise(rng, size, 1800, 9000) * t
    out = np.stack([low + high, np.roll(low, 200) + np.roll(high, 777)], 1) * (t ** 2.6)[:, None]
    fade = int(0.01 * SR)
    out[-fade:] *= np.linspace(1, 0, fade)[:, None]
    return out / np.abs(out).max()


def voices(word, count, seed):
    """Many people saying one word together, as deep as a platoon and heard across a yard."""
    found = []
    with tarfile.open(fetch("speech")) as archive:
        for member in archive:
            if member.name.startswith(f"./{word}/") and member.isfile():
                # Out of the archive in one go. Going back in it means unpacking it again.
                with AudioFile(io.BytesIO(archive.extractfile(member).read())).resampled_to(SR) as file:
                    clip = file.read(file.frames)[0].astype(np.float64)
                clip = signal.sosfilt(signal.butter(2, 140, "high", fs=SR, output="sos"), clip)
                block = 441
                power = (clip[:len(clip) // block * block].reshape(-1, block) ** 2).mean(1)
                hiss = np.sort(power)[:len(power) // 5].mean() + 1e-10
                loud = np.nonzero(power > power.max() * 0.06)[0]
                # A clear recording, with the word well inside it.
                if 10 < loud[0] < 55 and loud[-1] < len(power) - 6:
                    found.append((power.max() / hiss, member.name, clip[max(0, loud[0] - 2) * block:(loud[-1] + 8) * block]))
    found.sort(reverse=True, key=lambda item: item[:2])
    rng = _rng(seed)
    out = np.zeros((int(1.3 * SR), 2))
    for _, _, clip in found[:count]:
        deep = rng.uniform(0.80, 0.97)
        clip = np.interp(np.arange(0, len(clip) - 1, deep), np.arange(len(clip)), clip)
        fade = min(1500, len(clip) // 4)
        clip[-fade:] *= np.linspace(1, 0, fade)
        _place(clip / np.abs(clip).max(), int(abs(rng.normal(0.012, 0.010)) * SR), rng.uniform(-0.8, 0.8), out)
    sos = signal.butter(2, [220, 4200], "band", fs=SR, output="sos")
    out = signal.sosfilt(sos, out, axis=0)
    out = np.tanh(out / np.abs(out).max() * 3.0)
    return room(out / np.abs(out).max(), 0.6, 0.28)


# ---- Arranging -------------------------------------------------------------------------

class Piece:
    def __init__(self, bpm, bars, loop=True):
        self.bpm, self.bars, self.loop = bpm, bars, loop
        self.size = self.at(bars)
        # Room for a seam before the first bar and for what rings on after the last.
        self.pre = SR
        self.audio = np.zeros((self.pre + self.size + 8 * SR, 2))
        self.notes, self.joins = [], []

    def at(self, bar, beat=0.0):
        return round((bar * 4 + beat) * 60.0 / self.bpm * SR)

    def part(self, key, start, bars, at, gain=0.0, tempo=None, pitch=0.0, ring=0.0, lead=LEAD):
        """Bars of a track. Each cut hides in the last moment before a downbeat."""
        source = track(key, tempo, pitch)
        own = tempo or BOOK["sources"][key]["bpm"]
        begin = round((lead * BOOK["sources"][key]["bpm"] / own + start * 240.0 / own) * SR)
        size = self.at(at + bars) - self.at(at)
        tail = int(ring * SR)
        index = np.arange(begin - SEAM, begin + size + tail)
        piece = np.where(((index >= 0) & (index < len(source)))[:, None], source[np.clip(index, 0, len(source) - 1)], 0.0)
        curve = np.sin(np.linspace(0, np.pi / 2, SEAM))[:, None]
        piece[:SEAM] *= curve
        if tail:
            piece[-tail:] *= np.cos(np.linspace(0, np.pi / 2, tail))[:, None] ** 2
        else:
            piece[-SEAM:] *= curve[::-1]
        where = self.pre + self.at(at) - SEAM
        self.audio[where:where + len(piece)] += piece * db(gain)
        self.joins += [at, at + bars]
        return self

    def layer(self, name, hits, level):
        """Lay samples on the beat, as (sample, bar, beat, level), and set the whole layer
        this many dB over or under the music that plays at the same moments."""
        over = np.zeros_like(self.audio)
        for sample, bar, beat, gain in hits:
            where = self.pre + self.at(bar, beat)
            end = min(len(over), where + len(sample))
            over[where:end] += sample[:end - where] * db(gain)
        return self.blend(name, over, level)

    def blend(self, name, over, level):
        loud = ndimage.maximum_filter1d(np.abs(over).max(1), int(0.05 * SR))
        when = loud > loud.max() * 0.1
        # Where the music rests, a layer keeps to its usual level.
        whole = presence(self.audio[self.pre:self.pre + self.size])
        over = over * db(max(presence(self.audio, when), whole - 5.0) + level - presence(over, when))
        self.notes.append(f"{name}: {clear(over, self.audio):+.1f} dB where it is easiest to hear, peaks at {20 * math.log10(np.abs(over).max()):.1f} dB")
        self.audio += over
        return self

    def finish(self, tone=(), fade_in=0.0, fade_out=0.0):
        audio, size = self.audio, self.size
        if self.loop:
            body = audio[self.pre:self.pre + size].copy()
            tail = audio[self.pre + size:]
            body[:len(tail)] += tail
            body[-self.pre:] += audio[:self.pre]
            # Filters and compressor start as if the loop had already been playing.
            work = np.concatenate([body[-4 * SR:], body])
        else:
            body = audio[self.pre:self.pre + size].copy()
            work = np.concatenate([np.zeros((4 * SR, 2)), body])
        work *= db(-20.0 - loudness(work))
        chain = Pedalboard([HighpassFilter(30), *tone, Compressor(threshold_db=-19, ratio=1.8, attack_ms=25, release_ms=220)])
        work = chain(work.T.astype(np.float32), SR).T
        for _ in range(2):
            work = hold(work * db(LOUDNESS - loudness(work[4 * SR:])))
        work = work[4 * SR:]
        if not self.loop:
            work[:SEAM // 4] *= np.linspace(0, 1, SEAM // 4)[:, None]
        if fade_in:
            n = int(fade_in * SR)
            work[:n] *= np.linspace(0, 1, n)[:, None] ** 2
        if fade_out:
            n = int(fade_out * SR)
            work[-n:] *= np.cos(np.linspace(0, np.pi / 2, n))[:, None] ** 2
        self.master = work
        return self


def march(piece, first, last, every=1.0, level=0.0, seed=10):
    """Left, right, left, right. The left foot is the heavier one."""
    feet = [boots(seed + n) for n in range(6)]
    beats = np.arange(0, (last - first) * 4, every)
    return [(feet[int(n) % 6], first, b, level - 1.6 * (n % 2)) for n, b in enumerate(beats)]


def strikes(first, last, beats, seed=40, level=0.0, pitch=1.0, every=1):
    irons = [anvil(seed + n, pitch * (1.0, 0.94, 1.06)[n]) for n in range(3)]
    return [(irons[(bar + n) % 3], bar, beat, level - 2.5 * (n % 2)) for bar in range(first, last, every) for n, beat in enumerate(beats)]


def snares(piece, start, bars, at):
    """The snare line by itself, in the tempo of the piece. Its bass stays out of the way."""
    line = Piece(piece.bpm, piece.bars)
    line.part("militaire", start, bars, at, tempo=piece.bpm)
    over = np.zeros_like(piece.audio)
    over[:len(line.audio)] = signal.sosfiltfilt(signal.butter(2, 170, "high", fs=SR, output="sos"), line.audio, axis=0)[:len(over)]
    return over


def cadence(first, last, seed=70, men=36):
    """Left. Left. Left, right, left."""
    left, right = voices("left", men, seed), voices("right", men, seed + 1)
    return [(word, bar + n, beat, 0.0) for bar in range(first, last, 2)
            for n, beat, word in ((0, 0, left), (0, 2, left), (1, 0, left), (1, 1, right), (1, 2, left))]


def idle(piece):
    """Diesels that turn over on a low A, and swell and sink with every eight bars.
    All of it repeats with the piece, so the loop has no seam here either."""
    rng, size = _rng(60), piece.size
    t = np.arange(size) / size
    seconds = size / SR
    hertz = np.fft.rfftfreq(size, 1 / SR)
    sides = []
    for side in range(2):
        grit = np.fft.irfft(np.fft.rfft(rng.standard_normal(size)) * ((hertz > 70) & (hertz < 420)), size)
        knock = (0.5 + 0.5 * np.sin(2 * np.pi * round((13.1 + 0.3 * side) * seconds) * t)) ** 3
        tone = sum(np.sin(2 * np.pi * round(55 * seconds) * k * t + side * 0.7) / k for k in range(1, 9))
        sides.append(tone * 0.25 + grit / grit.std() * knock)
    swell = 0.65 - 0.35 * np.cos(2 * np.pi * (piece.bars // 8) * t)
    out = np.zeros_like(piece.audio)
    out[piece.pre:piece.pre + size] = np.stack(sides, 1) * swell[:, None]
    return out


# Alerts speak between 450 and 1,300 Hz. Everything that plays during a fight leaves them room.
SPACE = PeakFilter(820, gain_db=-3.0, q=0.7)


# ---- The pieces ------------------------------------------------------------------------

def title():
    """Hammers and boots, brass, and the guitars after twenty seconds."""
    p = Piece(90, 52)
    up = dict(pitch=1.0)  # Crusade is in A. Motherlode's guitars are in B flat and stay as they are.
    p.part("crusade", 4, 4, 0, 2.0, **up)
    p.part("crusade", 24, 4, 4, 2.0, **up)
    p.part("motherlode", 8, 8, 8).part("crusade", 36, 8, 8, -3.0, **up)
    p.part("motherlode", 16, 16, 16)
    p.part("motherlode", 0, 8, 32).part("crusade", 44, 8, 32, -3.0, **up)
    p.part("crusade", 69, 12, 40, 2.0, **up)
    p.layer("boots", march(p, 0, 8) + march(p, 40, 52), -7.0)
    p.layer("anvils", strikes(0, 8, (2,)) + strikes(8, 16, (1, 3)) + strikes(32, 40, (1, 3)) + strikes(40, 52, (2,)), -9.0)
    p.layer("booms", [(boom(1), bar, 0, 0) for bar in (0, 4, 8, 16, 32, 40)], -10.0)
    return p.finish()


def night_shift():
    p = Piece(110, 100)
    p.part("cinematic", 0, 100, 0)
    p.layer("press", [(press(3), bar, 0, 0) for bar in (*range(0, 36, 2), *range(56, 76, 2))], -14.0)
    p.layer("anvils", strikes(36, 56, (2.5,), every=2, level=-3) + strikes(76, 100, (1, 3), every=2), -14.0)
    return p.finish()


def assembly_line():
    p = Piece(124, 76)
    p.part("cephalopod", 0, 76, 0)
    p.layer("press", [(press(4), bar, 0, 0) for bar in range(0, 76, 4)], -14.0)
    p.layer("anvils", strikes(24, 48, (3.5,), every=2, level=-2), -11.0)
    return p.finish([HighShelfFilter(5000, gain_db=-2.0)])


def smokestacks():
    p = Piece(120, 76)
    p.part("coming", 8, 24, 0)
    p.part("coming", 72, 24, 24)
    p.part("coming", 109, 24, 48)
    p.part("coming", 0, 4, 72)
    p.layer("press", [(press(6), bar, 0, 0) for bar in (*range(0, 12, 2), *range(24, 36, 2), *range(72, 76, 2))], -14.0)
    p.layer("anvils", strikes(48, 72, (1, 3), every=2), -11.0)
    return p.finish()


def heavy_industry():
    p = Piece(90, 62)
    p.part("crusade", 69, 62, 0)
    p.layer("press", [(press(7), bar, 0, 0) for bar in (*range(0, 8, 2), *range(54, 62, 2))], -14.0)
    return p.finish()


def ceasefire_over():
    """Drums, a crowd and a blow. The next piece takes over from its last bars."""
    p = Piece(120, 9, loop=False)
    p.part("takeover", 8, 4, 3, ring=3.5)
    p.layer("riser", [(riser(5.9), 0, 0, 0)], -4.0)
    p.blend("snare line", snares(p, 1, 3, 0), 1.0)
    p.blend("snare line later", snares(p, 4, 4, 3), -9.0)
    p.layer("boots", march(p, 0, 3), -3.0)
    go = voices("go", 44, 90)
    p.layer("crowd", [(go, 1, 0, -5), (go, 1, 2, -4), (go, 2, 0, -2), (go, 2, 1, -2), (go, 2, 2, 0)], 1.0)
    p.layer("boom", [(boom(2, 3.4), 3, 0, 0), (boom(2, 3.4), 5, 0, -4)], -7.0)
    p.layer("anvils", strikes(0, 3, (0, 2), level=-3) + strikes(3, 7, (0, 2)), -9.0)
    return p.finish([SPACE], fade_out=3.5)


def column_forward():
    """At war, and nobody in sight. Engines idle and the column marches past."""
    p = Piece(122, 64)
    p.part("militaire", 1, 32, 0)
    p.part("militaire", 17, 8, 32)
    p.part("militaire", 1, 16, 40)
    p.part("militaire", 17, 8, 56)
    p.blend("engines", idle(p), -11.0)
    p.layer("boots", march(p, 0, 64), -3.0)
    p.layer("anvils", strikes(8, 16, (1, 3)) + strikes(24, 32, (1, 3)) + strikes(40, 56, (1, 3)), -9.0)
    p.layer("cadence", cadence(16, 24) + cadence(32, 40), -6.0)
    p.layer("press", [(press(8), bar, 0, 0) for bar in range(0, 64, 4)], -12.0)
    return p.finish([SPACE])


def steel_takes_the_valley():
    p = Piece(120, 104)
    p.part("takeover", 8, 48, 0)
    p.part("takeover", 64, 56, 48)
    p.layer("boots", march(p, 0, 8) + march(p, 40, 56) + march(p, 88, 104), -8.0)
    p.blend("snare line", snares(p, 1, 8, 40) + snares(p, 1, 8, 48) + snares(p, 1, 16, 88), -9.0)
    p.layer("anvils", strikes(8, 16, (1, 3)) + strikes(24, 40, (1, 3)) + strikes(72, 88, (1, 3)), -11.0)
    p.layer("cadence", cadence(96, 104), -11.0)
    p.layer("booms", [(boom(3), bar, 0, 0) for bar in (0, 24, 48, 72)], -10.0)
    return p.finish([SPACE])


def hold_the_ridge():
    p = Piece(130, 128)
    p.part("line", 0, 128, 0)
    p.layer("boots", march(p, 24, 32) + march(p, 56, 64) + march(p, 88, 96) + march(p, 120, 128), -8.0)
    p.layer("anvils", strikes(8, 24, (1, 3)) + strikes(96, 120, (1, 3)), -11.0)
    p.blend("snare line", snares(p, 1, 8, 24) + snares(p, 1, 8, 56) + snares(p, 1, 8, 88) + snares(p, 1, 8, 120), -9.0)
    p.layer("cadence", cadence(120, 128), -10.0)
    return p.finish([SPACE])


def furnace():
    p = Piece(135, 112)
    p.part("harmful", 92, 16, 0)
    p.part("harmful", 112, 28, 16)
    p.part("harmful", 16, 32, 44, 3.5)
    p.part("harmful", 52, 36, 76, 3.0)
    p.layer("anvils", strikes(0, 8, (1, 3)) + strikes(16, 44, (1, 3)) + strikes(44, 60, (2,)) + strikes(76, 92, (1, 3)), -10.0)
    p.layer("boots", march(p, 44, 60) + march(p, 92, 112), -7.0)
    p.layer("booms", [(boom(4), bar, 0, 0) for bar in (0, 16, 44, 76)], -10.0)
    return p.finish([SPACE, LowShelfFilter(90, gain_db=-1.5)])


def metal_storm():
    p = Piece(150, 56)
    p.part("metalmania", 17, 56, 0)
    p.layer("anvils", strikes(0, 16, (0,), every=2) + strikes(40, 56, (0,), every=2), -11.0)
    p.layer("booms", [(boom(5), bar, 0, 0) for bar in (0, 16)], -10.0)
    return p.finish([SPACE, LowShelfFilter(90, gain_db=-2.0)])


def victory():
    p = Piece(90, 16.5, loop=False)
    p.part("motherlode", 72, 16, 0, ring=1.2)
    p.layer("anvils", strikes(0, 16, (0, 2), every=2), -11.0)
    p.layer("crowd", [(voices("yes", 44, 91), 8, 0, 0)], -4.0)
    p.layer("booms", [(boom(6), bar, 0, 0) for bar in (0, 8)], -10.0)
    return p.finish(fade_out=1.0)


def defeat():
    p = Piece(62, 11.5, loop=False)
    p.part("funeral", 22.25, 11.25, 0, ring=0.5)
    p.layer("booms", [(boom(7, 4.0), bar, 0, level) for bar, level in ((0, 0), (2, -2), (4, -2), (6, -3), (8, -3))], -15.0)
    return p.finish(fade_in=0.4, fade_out=2.5)


PIECES = {"title": title, "night-shift": night_shift, "assembly-line": assembly_line, "smokestacks": smokestacks,
          "heavy-industry": heavy_industry, "ceasefire-over": ceasefire_over, "column-forward": column_forward,
          "steel-takes-the-valley": steel_takes_the_valley, "hold-the-ridge": hold_the_ridge, "furnace": furnace,
          "metal-storm": metal_storm, "victory": victory, "defeat": defeat}


def check(path, piece):
    """Read the finished file back. What was encoded is what has to be right."""
    with AudioFile(str(path)) as file:
        audio = file.read(file.frames).T
    faults = []
    if len(audio) != piece.size:
        faults.append(f"{len(audio)} samples, and {piece.size} were written")
    if np.abs(audio).max() > db(-0.3):
        faults.append("it clips")
    if abs(loudness(audio) - LOUDNESS) > 0.5:
        faults.append("it is louder or softer than the others")
    steps = np.abs(np.diff(audio, axis=0)).max(1)
    usual = np.percentile(steps, 99.9)
    seams = [piece.at(bar) for bar in piece.joins if 0 < bar < piece.bars]
    jumps = [steps[max(0, at - SEAM - 40):at + 40].max() for at in seams]
    if piece.loop:
        jumps.append(np.abs(audio[0] - audio[-1]).max())
    elif max(np.abs(audio[:4]).max(), np.abs(audio[-4:]).max()) > 0.02:
        faults.append("it starts or ends with a click")
    worst = max(jumps, default=0.0) / usual
    if jumps and jumps[-1] > usual * 2:
        faults.append("the loop clicks")
    print(f"{path.stem:24s} {len(audio) / SR:6.1f} s  {loudness(audio):6.2f} LUFS  peak {20 * math.log10(np.abs(audio).max()):5.2f} dB  "
          f"seams {worst:4.2f}  {path.stat().st_size / 1e6:4.2f} MB  {'; '.join(faults) or 'good'}")
    return not faults


def main():
    global cache
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    cache = pathlib.Path(sys.argv[1])
    cache.mkdir(parents=True, exist_ok=True)
    (HERE / "tracks").mkdir(exist_ok=True)
    good = True
    for name in sys.argv[2:] or PIECES:
        piece = PIECES[name]()
        out = HERE / "tracks" / (name + ".ogg")
        sound = piece.master.T.astype(np.float32)
        while True:
            with AudioFile(str(out), "w", SR, 2, quality=QUALITY) as file:
                file.write(sound)
            # Scanners for private data read these bytes as text, and now and then a few of
            # them look like a mail address. A hundredth of a decibel less makes other bytes.
            if not ADDRESS.search(out.read_bytes()):
                break
            sound *= db(-0.01)
        good = check(out, piece) and good
        print(*("    " + note for note in piece.notes), sep="\n")
    sys.exit(0 if good else 1)


if __name__ == "__main__":
    main()
