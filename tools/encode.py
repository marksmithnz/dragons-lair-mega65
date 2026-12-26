#!/usr/bin/env python3
"""Compress Dragon's Lair for the MEGA65 tile player. Runs once, on the PC: one .DLV file per clip.

make_clips.py runs this for you, and shows how.

clips.json comes from scenes.py. Files are named after their laserdisc frame: C03561.DLV. Finished files are skipped,
so a stopped run can be restarted. Needs Python 3 with numpy and opencv-python, plus ffmpeg on the PATH.
The file format is described in FORMAT.md.
"""
import argparse, ctypes, json, multiprocessing, multiprocessing.pool, os, re, subprocess, sys
import numpy as np, cv2

FPS = 24000/1001
SPF = 920                 # audio samples per video frame (22058 Hz)
LEAD = 4                  # audio is sent this many frames ahead of its picture
MB = 1 << 20
OFFSET = 151              # laserdisc frame number of the video's first frame
# 64-byte tile slots, $10000-$37FFF without colour RAM's shadow at $1F7C0-$1FFFF.
# The player adds $28000 to every address for every second clip, so a new clip never disturbs the picture on screen.
SLOTS = np.array([a for a in range(0x400, 0xE00) if not 0x7DF <= a < 0x800])
HERE = os.path.dirname(os.path.abspath(__file__))

FFMPEG = os.environ.get('FFMPEG', 'ffmpeg')
def passthrough():        # ffmpeg's way of saying "every frame once" changed its name
    v = re.search(r'version n?(\d+)', subprocess.run([FFMPEG, '-version'], stdout=subprocess.PIPE).stdout.decode('utf-8', 'replace'))
    return '-vsync' if v and int(v[1]) < 6 else '-fps_mode'
def read_video(path, first, n, mode):
    p = subprocess.run([FFMPEG, '-v', 'error', '-threads', '1', '-ss', f'{max(0, first-.5)/FPS:.5f}', '-i', path, '-frames:v', str(n),
        mode, 'passthrough', '-pix_fmt', 'rgb24', '-f', 'rawvideo', '-'], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True)
    f = np.frombuffer(p.stdout, np.uint8).reshape(-1, 200, 320, 3)
    assert len(f) == n, (first, len(f), n)
    return f

def read_audio(path, first, n, peak):
    s = np.memmap(path, '<i2', 'r'); i = first*SPF
    c = np.array(s[i:i+n*SPF], np.float32); c = np.pad(c, (0, n*SPF-len(c)))
    k = 64; c[:k] *= np.linspace(0, 1, k); c[-k:] *= np.linspace(1, 0, k)   # no clicks at jumps
    return np.clip(np.round(c*peak), -127, 127).astype(np.int8)

def tiles(img):           # (200,320,c) -> (1000,64*c)
    c = img.shape[2] if img.ndim == 3 else 1
    return img.reshape(25, 8, 40, 8, c).transpose(0, 2, 1, 3, 4).reshape(1000, -1)

def find_shots(f):
    small = np.stack([cv2.resize(x, (32, 20), interpolation=cv2.INTER_AREA) for x in f]).astype(np.int16)
    d = np.abs(np.diff(small, axis=0)).mean((1, 2, 3))
    return [0] + [i+1 for i in range(len(d)) if d[i] > 18 and d[i] > 2.5*np.median(d[max(0, i-6):i+7])] + [len(f)]

def make_palette(f):      # 253 colours, k-means; 0 is black, 254 white (clip number), 255 red (border warning)
    px = f[::max(1, len(f)//24)].reshape(-1, 3)
    rng = np.random.default_rng(1)
    px = px[rng.choice(len(px), min(len(px), 90000), replace=False)].astype(np.float32)
    # half the sample is drawn evenly over the colours in use, so small bright areas keep their colours
    u = np.unique(px.astype(np.uint8) >> 2, axis=0).astype(np.float32)*4+2
    u = u[rng.choice(len(u), min(len(u), 20000), replace=False)]
    _, _, c = cv2.kmeans(np.concatenate([px, u]), 253, None, (3, 25, .3), 1, cv2.KMEANS_PP_CENTERS)
    pal = np.zeros((256, 3), np.uint8); pal[1:254] = np.clip(np.round(c), 0, 255); pal[254] = 255; pal[255] = (255, 0, 0)
    return pal

def lookup(pal):          # nearest palette entry for every 6-bit-per-channel colour
    g = np.arange(64)*4+2
    c = np.stack(np.meshgrid(g, g, g, indexing='ij'), -1).reshape(-1, 3).astype(np.float32); p = pal[:254].astype(np.float32)
    return np.concatenate([((p*p).sum(1) - 2*x@p.T).argmin(1) for x in np.array_split(c, 32)]).astype(np.uint8)

def nearest(px, lut):
    q = (px >> 2).astype(np.int32)
    return lut[(q[..., 0] << 12) | (q[..., 1] << 6) | q[..., 2]]

swap = lambda a: ((a >> 4) | (a << 4)).astype(np.uint8)
pad = lambda b, n: b + bytes(-len(b) % n)

class Encoder:
    def __init__(s, tol):
        s.tol = tol; n = len(SLOTS); s.lib = ctypes.CDLL(os.path.join(HERE, 'match.dll' if os.name == 'nt' else 'match.so'))
        s.lib.match.argtypes = [ctypes.c_void_p]*3+[ctypes.c_int, ctypes.c_void_p, ctypes.c_float, ctypes.c_void_p]
        s.rgb = np.zeros((n, 192), np.uint8); s.valid = np.zeros(n, bool)
        s.shown = np.full(1000, -1, np.int32); s.hand = 0
    def frame(s, img, idx, pal, newpal):
        src = np.ascontiguousarray(tiles(img)); it = tiles(idx)
        if newpal: s.valid[:] = False                    # old tiles were drawn with other colours
        mp = np.full(1000, -1, np.int32); v = np.flatnonzero(s.valid).astype(np.int32)
        if len(v):
            sh = np.where((s.shown >= 0) & s.valid[s.shown], s.shown, -1).astype(np.int32)
            s.lib.match(src.ctypes.data, s.rgb.ctypes.data, v.ctypes.data, len(v), sh.ctypes.data, s.tol, mp.ctypes.data)
        new = np.flatnonzero(mp < 0); seen = {}; inv = []; first = []      # identical new tiles are stored once
        for t in new:
            k = it[t].tobytes()
            if k not in seen: seen[k] = len(first); first.append(t)
            inv.append(seen[k])
        uniq = it[first] if first else it[:0]
        # never overwrite a tile that the last frame is showing, or that this frame reuses
        busy = np.zeros(len(SLOTS), bool); busy[s.shown[s.shown >= 0]] = True; busy[mp[mp >= 0]] = True
        # next-fit around the pool: gives long runs and replaces the oldest tiles first
        order = (s.hand+np.arange(len(SLOTS))) % len(SLOTS)
        slots = order[~busy[order]][:len(uniq)]
        assert len(slots) == len(uniq), 'tile memory full'
        if len(slots): s.hand = (slots[-1]+1) % len(SLOTS)
        slots = np.sort(slots)
        if len(new): mp[new] = slots[inv]
        s.rgb[slots] = pal[uniq].reshape(-1, 192); s.valid[slots] = True
        s.shown = mp.copy(); runs = []
        for a in SLOTS[slots]:
            if runs and runs[-1][0]+runs[-1][1] == a: runs[-1][1] += 1
            else: runs.append([int(a), 1])
        return mp, uniq, runs

def encode(f, snd, tol):
    n = len(f); aud = lambda k: snd[k*SPF:(k+1)*SPF].tobytes() if 0 <= k < n else bytes(SPF)
    shots = find_shots(f); enc = Encoder(tol); err = 0; sizes = []
    out = bytearray(pad(b'DLV2' + n.to_bytes(2, 'little') + SPF.to_bytes(2, 'little'), 64))
    for k in range(LEAD): out += pad(aud(k), 64)
    ends = dict(zip(shots, shots[1:]))
    for t in range(n):
        newpal = t in ends
        if newpal: pal = make_palette(f[t:ends[t]]); lut = lookup(pal)
        mp, uniq, runs = enc.frame(f[t], nearest(f[t], lut), pal, newpal)
        body = pad(aud(t+LEAD), 64) + pad(SLOTS[mp].astype('<u2').tobytes(), 64)
        body += pad(b''.join(a.to_bytes(2, 'little')+c.to_bytes(2, 'little') for a, c in runs), 64)
        po = 64+len(body)
        if newpal: body += b''.join(swap(pal[:, c]).tobytes() for c in range(3))
        to = 64+len(body); body += uniq.tobytes(); ln = 64+len(body)
        hdr = b'F'+bytes([newpal])+b''.join(x.to_bytes(2, 'little') for x in (len(runs), ln//64, po//64, to//64))
        # a packet never crosses a megabyte, so the player's DMA jobs never need splitting
        if len(out)//MB != (len(out)+ln+64)//MB: out += b'P'+bytes(63); out += bytes(-len(out) % MB)
        out += pad(hdr, 64)+body; sizes.append(ln)
        err += cv2.norm(enc.rgb[mp], np.ascontiguousarray(tiles(f[t])), cv2.NORM_L2SQR)/192000
    return pad(bytes(out+b'E'+bytes(63)), 512), err/n, sizes

def job(a):
    e, o = a; name = os.path.join(o.out, f"C{e['start']:05d}.DLV")
    if os.path.exists(name) and not o.force: return None
    n = e['frames']; first = e['start']-OFFSET
    data, mse, sizes = encode(read_video(o.video, first, n, o.mode), read_audio(o.audio, first, n, o.peak), o.tol)
    with open(name+'.tmp', 'wb') as h: h.write(data)
    os.replace(name+'.tmp', name)
    k = np.array(sizes)*FPS/1000; busy = np.convolve(k, np.ones(min(24, n))/min(24, n), 'valid').max()
    return json.dumps(dict(clip=e['start'], name=e['names'][0], frames=n, bytes=len(data), kbs=round(k.mean()), busiest=round(busy),
                          psnr=round(10*np.log10(65025/max(mse, .01)), 1)))

def work(a): return a[0], job(a)

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for k in ('video', 'audio', 'clips', 'out'): ap.add_argument('--'+k, required=True)
    ap.add_argument('--tol', type=float, default=3.5, help='how different a tile may be before it is resent: lower is better and bigger')
    ap.add_argument('--only', help='comma-separated clip numbers'); ap.add_argument('--force', action='store_true')
    ap.add_argument('--jobs', type=int, default=3); ap.add_argument('--details', action='store_true', help='print the size and quality of each clip')
    o = ap.parse_args(); cv2.setNumThreads(1)
    s = np.memmap(o.audio, '<i2', 'r'); o.peak = float(124/max(1, np.abs(np.array(s, np.int32)).max()))   # one volume for the whole game
    del s; o.mode = passthrough()
    c = json.load(open(o.clips))['clips']
    if o.only: c = [e for e in c if e['start'] in set(map(int, o.only.split(',')))]
    os.makedirs(o.out, exist_ok=True); c.sort(key=lambda e: -e['frames'])
    with multiprocessing.get_context('fork' if os.name != 'nt' else None).Pool(o.jobs) if o.jobs > 1 else multiprocessing.pool.ThreadPool(1) as p:
        total = sum(e['frames'] for e in c); done = 0
        for e, r in p.imap_unordered(work, [(e, o) for e in c], 1):
            done += e['frames']
            if o.details and r: print(r, flush=True)
            print(f'\r  {100*done//total:3d}%  ', end='', flush=True)
        print()

if __name__ == '__main__': main()
