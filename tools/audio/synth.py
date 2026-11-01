"""Gemeinsame Synthese-Bausteine (numpy, kein scipy)."""
import os, subprocess, tempfile, wave
import numpy as np

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")


def secs(d):
    return int(round(d * SR))


def tv(n):
    return np.arange(n, dtype=np.float64) / SR


def rnd(seed):
    return np.random.default_rng(seed)


def freqs(n):
    return np.fft.rfftfreq(n, 1 / SR)


def spec(x, gain, pad=True):
    """Filter im Frequenzbereich. gain(f) -> Betrag. pad=False: zirkulär (für Loops)."""
    x = np.asarray(x, np.float64)
    n = x.shape[-1]
    N = n * 2 if pad else n
    X = np.fft.rfft(x, N, axis=-1)
    y = np.fft.irfft(X * gain(freqs(N)), N, axis=-1)
    return y[..., :n]


def gauss_band(f, f0, oct_w):
    return np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / f0) / oct_w) ** 2)


def band(f0, oct_w):
    return lambda f: gauss_band(f, f0, oct_w)


def hp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (fc / np.maximum(f, 1.0)) ** (2 * order))


def lp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order))


def bandpass(lo, hi, order=2):
    return lambda f: hp(lo, order)(f) * lp(hi, order)(f)


def noise(n, seed=None, r=None):
    r = r if r is not None else rnd(seed)
    return r.standard_normal(n)


def env_exp(n, tau, attack=0.0):
    t = tv(n)
    e = np.exp(-t / tau)
    if attack > 0:
        e *= np.minimum(1, t / attack)
    return e


def modal(dur, modes, r=None, jitter=0.01):
    """modes: (Frequenz, Amplitude, tau)."""
    n = secs(dur)
    t = tv(n)
    y = np.zeros(n)
    for f, a, tau in modes:
        if r is not None:
            f = f * (1 + r.normal(0, jitter))
            a = a * (1 + r.normal(0, 0.12))
            tau = tau * (1 + r.normal(0, 0.1))
        y += a * np.sin(2 * np.pi * f * t + (r.uniform(0, 6.28) if r is not None else 0)) * np.exp(-t / tau)
    return y


def impulse_response(t60=1.6, dur=None, lo=180, hi=5500, seed=1, predelay=0.012, early=True):
    dur = dur or t60 * 1.15
    n = secs(dur)
    r = rnd(seed)
    t = tv(n)
    # höhere Bänder klingen schneller ab
    nb = noise(n, r=r)
    lowb = spec(nb, bandpass(lo, 1200)) * np.exp(-6.9 * t / t60)
    midb = spec(nb, bandpass(1200, 3500)) * np.exp(-6.9 * t / (t60 * 0.7))
    highb = spec(nb, bandpass(3500, hi * 2)) * np.exp(-6.9 * t / (t60 * 0.4))
    h = lowb + 0.8 * midb + 0.5 * highb
    h *= np.minimum(1, t / 0.02)
    p = secs(predelay)
    h = np.concatenate((np.zeros(p), h))[:n]
    if early:
        for _ in range(9):
            d = secs(r.uniform(0.012, 0.09))
            h[d] += r.choice((-1, 1)) * r.uniform(0.3, 1.0) * h.std() * 12
    return h / (np.sqrt(np.sum(h ** 2)) + 1e-9)


def convolve(x, h, tail=True):
    n = x.shape[-1] + (h.shape[-1] if tail else 0)
    N = int(2 ** np.ceil(np.log2(x.shape[-1] + h.shape[-1])))
    y = np.fft.irfft(np.fft.rfft(x, N) * np.fft.rfft(h, N), N)
    return y[..., :n]


def convolve_circ(x, h):
    """Zirkuläre Faltung: Nachhall wickelt um den Loop."""
    n = x.shape[-1]
    hh = np.zeros(n)
    m = min(n, h.shape[-1])
    hh[:m] = h[:m]
    return np.fft.irfft(np.fft.rfft(x, axis=-1) * np.fft.rfft(hh), n, axis=-1)


def room(x, wet=0.2, t60=1.3, seed=1, tail=0.5):
    """Einzelklang in die Halle setzen, Mono."""
    h = impulse_response(t60, seed=seed)
    w = convolve(x, h)[: x.size + secs(tail)]
    d = np.concatenate((x, np.zeros(max(0, w.size - x.size))))
    return d * (1 - wet) + w * wet * 2.2


def fade(x, a=0.002, b=0.02):
    x = np.array(x, np.float64)
    na, nb = secs(a), secs(b)
    if na:
        x[..., :na] *= np.linspace(0, 1, na)
    if nb:
        x[..., -nb:] *= np.linspace(1, 0, nb) ** 2
    return x


def add_circ(buf, start, x):
    """x zirkulär in buf mischen (buf[..., N], x[..., M])."""
    N = buf.shape[-1]
    s = int(start) % N
    M = x.shape[-1]
    while M > 0:
        k = min(M, N - s)
        buf[..., s:s + k] += x[..., x.shape[-1] - M:x.shape[-1] - M + k]
        M -= k
        s = 0


def softclip(x, drive=1.0):
    return np.tanh(x * drive) / np.tanh(drive)


def write_wav(path, x):
    x = np.atleast_2d(x)
    if x.shape[0] > x.shape[1]:
        x = x.T
    d = (np.clip(x.T, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(x.shape[0])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(d.tobytes())


def decode(path):
    p = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-acodec", "pcm_f32le", "-"], capture_output=True, check=True)
    ch = int(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=channels", "-of", "csv=p=0", path],
                            capture_output=True, text=True).stdout.strip().split(",")[0])
    return np.frombuffer(p.stdout, np.float32).reshape(-1, ch).T.copy()


def encode(x, path, q=6):
    with tempfile.TemporaryDirectory() as td:
        wv = os.path.join(td, "a.wav")
        write_wav(wv, x)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", wv, "-c:a", "libvorbis", "-q:a", str(q), "-ar", str(SR), path], check=True)


def save(name, x, peak_db=-1.0, q=6):
    """Spitze auf peak_db normieren, codieren, Nach-Codierungs-Spitze korrigieren."""
    os.makedirs(OUT, exist_ok=True)
    x = np.asarray(x, np.float64)
    x = x - x.mean(axis=-1, keepdims=True)
    tgt = 10 ** (peak_db / 20)
    x = x * tgt / np.max(np.abs(x))
    path = os.path.join(OUT, name + ".ogg")
    encode(x, path, q)
    pk2 = np.max(np.abs(decode(path)))
    best, best_x = abs(20 * np.log10(pk2 / tgt)), x
    for _ in range(7):
        if best < 0.05:
            break
        x = x * (tgt / pk2) ** 0.75          # Vorbis reagiert nicht linear, darum gedämpft
        encode(x, path, q)
        pk2 = np.max(np.abs(decode(path)))
        e = abs(20 * np.log10(pk2 / tgt))
        if e < best:
            best, best_x = e, x
    encode(best_x, path, q)
    pk2 = np.max(np.abs(decode(path)))
    print(f"{name:20s} {x.shape[-1] / SR:6.2f}s  peak {20 * np.log10(pk2):+.2f} dBFS", flush=True)
