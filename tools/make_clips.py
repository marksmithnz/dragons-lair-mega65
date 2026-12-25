#!/usr/bin/env python3
"""Turn your own copy of the Dragon's Lair video into the clips the game plays. Run once, on a PC:

  python3 tools/make_clips.py lair.m2v lair.ogg

Fills the sdcard folder with 252 .DLV files, about 1.3 GB. Needs about 2 GB more for working files, in the work folder,
which you can delete afterwards. If it is stopped, run it again and it carries on. Needs ffmpeg, gcc and Python 3 with numpy and opencv.
"""
import argparse, json, os, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
FRAMES = 31800            # nothing after this is used
def run(*a): print('>', ' '.join(a), flush=True); subprocess.run(a, check=True)
def make(path, *a):       # a file only gets its real name once it is complete
    if os.path.exists(path): return
    b, e = os.path.splitext(path); run(*a, b+'.part'+e); os.replace(b+'.part'+e, path)
def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('video', help='the video, laid out as for Daphne: lair.m2v'); p.add_argument('audio', help='its sound: lair.ogg')
    p.add_argument('--out', default=os.path.join(ROOT, 'sdcard')); p.add_argument('--work', default=os.path.join(ROOT, 'work'))
    p.add_argument('--jobs', type=int, default=os.cpu_count() or 2); p.add_argument('--tol', type=float, default=3.5, help='4.5 makes smaller, blockier files')
    p.add_argument('--only', help='comma-separated clip numbers, for a quick test')
    o = p.parse_args(); os.makedirs(o.work, exist_ok=True)
    lib = os.path.join(HERE, 'match.dll' if os.name == 'nt' else 'match.so')
    make(lib, 'gcc', '-O3', '-march=native', '-shared', '-fPIC', os.path.join(HERE, 'match.c'), '-o')
    film, snd = os.path.join(o.work, 'all.mkv'), os.path.join(o.work, 'all.pcm')
    make(snd, 'ffmpeg', '-v', 'error', '-y', '-i', o.audio, '-ac', '1', '-ar', '22058', '-f', 's16le')
    make(film, 'ffmpeg', '-v', 'error', '-stats', '-y', '-i', o.video, '-vf', 'scale=320:200:flags=area', '-pix_fmt', 'yuv444p',
         '-frames:v', str(FRAMES), '-c:v', 'ffv1', '-g', '1', '-slices', '4')
    clips = os.path.join(HERE, 'clips.json')
    run(sys.executable, os.path.join(HERE, 'encode.py'), '--video', film, '--audio', snd, '--clips', clips, '--out', o.out,
        '--jobs', str(o.jobs), '--tol', str(o.tol), *(['--only', o.only] if o.only else []))
    n = sum(os.path.exists(os.path.join(o.out, f"C{c['start']:05d}.DLV")) for c in json.load(open(clips))['clips'])
    print(n, 'of 252 clips are in', o.out)
if __name__ == '__main__': main()
