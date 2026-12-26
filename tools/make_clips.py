#!/usr/bin/env python3
"""Turn your own copy of the Dragon's Lair video into the clips the game plays. You only need to do this once.

  Windows:          drag the zip file onto make-clips.bat
  Linux or a Mac:   python3 tools/make_clips.py "Dragon's Lair & Daphne Emulator (PAL).zip"

Instead of the zip, you can give it the folder it was unpacked to, or the two files lair.m2v and lair.ogg.
With nothing at all, it looks for the zip next to make-clips.bat and in your Downloads folder.

The clips go into sdcard/DLAIR. If it's stopped, run it again and it carries on where it left off.
"""
import argparse, glob, json, os, shutil, subprocess, sys, zipfile
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE); sys.path.insert(0, HERE)
import gamedata
FRAMES = 31800            # nothing after this is used
SIZE = 893769849          # lair.m2v, in the package this was made for
GB = 1 << 30
class Stop(Exception): pass
def run(*a):
    try: subprocess.run(a, check=True, stdin=subprocess.DEVNULL)
    except subprocess.CalledProcessError: raise Stop('That step failed. The lines above should say why.')
    except FileNotFoundError: raise Stop(f'{a[0]} is needed, but it is not installed.')
def make(path, *a):       # a file only gets its real name once it is complete
    if os.path.exists(path): return
    b, e = os.path.splitext(path); run(*a, b+'.part'+e); os.replace(b+'.part'+e, path)
def drop(*paths):         # our own working files, once they're no longer needed
    for p in paths:
        if os.path.isdir(p): shutil.rmtree(p)
        elif os.path.exists(p): os.remove(p)
def ffmpeg():
    f = shutil.which('ffmpeg')
    if f: return f
    try: import imageio_ffmpeg; return imageio_ffmpeg.get_ffmpeg_exe()
    except ImportError: raise Stop('ffmpeg is needed. Install it, or run: python3 -m pip install imageio-ffmpeg')
def look():
    for d in (ROOT, os.getcwd(), os.path.join(os.path.expanduser('~'), 'Downloads')):
        z = sorted(f for f in glob.glob(os.path.join(glob.escape(d), '*.zip')) if 'daphne' in os.path.basename(f).lower())
        z = [f for f in z if 'pal' in os.path.basename(f).lower()] or z
        if z: return z[0]
    raise Stop("Which video? Drag the file \"Dragon's Lair & Daphne Emulator (PAL).zip\" onto make-clips.bat,\nor put it in the same folder and run this again.")
def find(src, work):      # -> video and sound, unpacked if need be
    if len(src) == 2: v, a = src
    elif len(src) == 1 and os.path.isfile(src[0]) and src[0].lower().endswith('.m2v'): v, a = src[0], src[0][:-3]+'ogg'
    elif len(src) == 1 and os.path.isdir(src[0]):
        v = next((os.path.join(d, 'lair.m2v') for d, _, f in os.walk(src[0]) if 'lair.m2v' in f), None)
        if not v: raise Stop(f'There is no lair.m2v in {src[0]}')
        a = v[:-3]+'ogg'
    else:
        z = src[0] if src else look()
        if not os.path.exists(z): raise Stop(f'Not found: {z}')
        print('Using', z)
        try: zf = zipfile.ZipFile(z)
        except zipfile.BadZipFile: raise Stop('That zip file is damaged or not finished. Try downloading it again.')
        with zf:
            r = []
            for want in ('lair.m2v', 'lair.ogg'):
                m = next((i for i in zf.infolist() if i.filename.replace('\\', '/').lower().split('/')[-1] == want), None)
                if not m: raise Stop(f'There is no {want} in that zip file. Is it the right one?')
                p = os.path.join(work, want); r.append(p)
                if os.path.exists(p) and os.path.getsize(p) == m.file_size: continue
                print('Unpacking', want)
                with zf.open(m) as i, open(p, 'wb') as o: shutil.copyfileobj(i, o, 1 << 22)
        v, a = r
    for p in (v, a):
        if not os.path.exists(p): raise Stop(f'Not found: {p}')
    if os.path.getsize(v) != SIZE:
        print('\nWARNING: this is not the same video that the game was made for. The scenes may start in the wrong places.\n')
    return v, a
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('source', nargs='*', help='the zip file, its unpacked folder, or lair.m2v and lair.ogg')
    p.add_argument('--out', default=os.path.join(ROOT, 'sdcard', 'DLAIR')); p.add_argument('--work', default=os.path.join(ROOT, 'work'))
    p.add_argument('--jobs', type=int, default=os.cpu_count() or 2); p.add_argument('--tol', type=float, default=3.5, help='4.5 makes smaller, blockier clips')
    p.add_argument('--only', help='comma-separated clip numbers, for a quick test'); p.add_argument('--keep', action='store_true', help="don't delete the working files")
    p.add_argument('--again', action='store_true', help='make the clips again even if they are all there')
    o = p.parse_args(); clips = os.path.join(HERE, 'clips.json'); d = json.load(open(clips)); g = gamedata.compile(d)
    cut = {g['start'][c] for v in gamedata.quick_clips(g).values() for c in v}
    start = [c['start'] for c in d['clips']] if not o.only else [int(x) for x in o.only.split(',')]
    want = [f'C{s:05d}.DLV' for s in start]+[f'T{s:05d}.DLV' for s in start if s in cut]
    missing = lambda: [f for f in want if not os.path.exists(os.path.join(o.out, f))]
    if not o.only and not missing() and not o.again: print('All the clips are already in', o.out); return
    os.makedirs(o.work, exist_ok=True); os.makedirs(o.out, exist_ok=True)
    raw = os.path.join(o.work, f'clips-{o.tol:g}'); film, snd = os.path.join(o.work, 'film.mkv'), os.path.join(o.work, 'sound.pcm')
    if o.again: drop(raw)
    if not all(os.path.exists(os.path.join(raw, f'C{s:05d}.DLV')) for s in start):
        if shutil.disk_usage(o.work).free < 5*GB and not o.only: print('NOTE: this needs about 5 GB of free disk space, and there is less than that.')
        os.environ['FFMPEG'] = ff = ffmpeg()
        lib = os.path.join(HERE, 'match.dll' if os.name == 'nt' else 'match.so')
        if os.name != 'nt': make(lib, shutil.which('gcc') or 'cc', '-O3', '-shared', '-fPIC', os.path.join(HERE, 'match.c'), '-o')
        if not (os.path.exists(film) and os.path.exists(snd)):
            v, a = find(o.source, o.work)
            print('Step 1 of 3: the sound', flush=True)
            make(snd, ff, '-v', 'error', '-y', '-i', a, '-ac', '1', '-ar', '22058', '-f', 's16le')
            print('Step 2 of 3: shrinking the picture. This takes a few minutes', flush=True)
            make(film, ff, '-v', 'error', '-stats', '-y', '-i', v, '-vf', 'scale=320:200:flags=area', '-pix_fmt', 'yuv444p',
                 '-frames:v', str(FRAMES), '-c:v', 'ffv1', '-g', '1', '-slices', '4')
            if not o.keep: drop(*(os.path.join(o.work, f) for f in ('lair.m2v', 'lair.ogg')))
        print('\nStep 3 of 3: making the clips. This is the slow part', flush=True)
        run(sys.executable, os.path.join(HERE, 'encode.py'), '--video', film, '--audio', snd, '--clips', clips, '--out', raw,
            '--jobs', str(max(1, min(o.jobs, 60))), '--tol', str(o.tol), *(['--only', o.only] if o.only else []))
    if not o.keep and not o.only: drop(film, snd)
    run(sys.executable, os.path.join(HERE, 'split.py'), clips, raw, o.out)
    if missing(): raise Stop(f'{len(missing())} files are missing. Run this again to carry on.')
    if not o.keep and not o.only: drop(raw)
    print('\nDone! The clips are in', o.out)
if __name__ == '__main__':
    try: main()
    except Stop as e: print('\n'+str(e)); sys.exit(1)
    except KeyboardInterrupt: print('\nStopped. Run it again to carry on.'); sys.exit(1)
