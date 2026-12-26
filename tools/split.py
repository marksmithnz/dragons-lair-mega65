#!/usr/bin/env python3
"""Rearrange the clips that encode.py makes, ready for the game. make_clips.py runs this for you. The pictures and sound aren't changed.

  python3 tools/split.py clips.json FROM TO

Takes the .DLV files that encode.py makes in FROM, and writes to TO: the same clips without their padding, and with
each death scene, or anything else a room can jump to at any moment, in two files. C?????.DLV holds its first quarter of a megabyte, and T?????.DLV the rest.
"""
import json, os, struct, sys
import gamedata
MB = 1 << 20; HEAD = 256*1024
pad = lambda b: b + bytes(-len(b) % 512)
def packets(b):
    o = 64+3840
    while b[o:o+1] != b'E':
        if b[o:o+1] == b'P': o = (o//MB+1)*MB; continue
        assert b[o:o+1] == b'F', o
        n = struct.unpack('<H', b[o+4:o+6])[0]*64; yield b[o:o+n]; o += n
def split(b, quick):
    top = b[:64+3840]; P = list(packets(b)); end = b'E'+bytes(63)
    if not quick: return pad(top+b''.join(P)+end), None
    n = len(top)+64; k = 0
    while k < len(P) and n+len(P[k]) <= HEAD: n += len(P[k]); k += 1
    return pad(top+b''.join(P[:k])+b'T'+bytes(63)), pad(b''.join(P[k:])+end)
if __name__ == '__main__':
    n = 0; d = json.load(open(sys.argv[1])); src, dst = sys.argv[2:4]; os.makedirs(dst, exist_ok=True); g = gamedata.compile(d); K = {g['start'][c] for v in gamedata.quick_clips(g).values() for c in v}; t = 0
    names = {f.upper(): f for f in os.listdir(src)}
    for c in d['clips']:
        s = c['start']; f = f'C{s:05d}.DLV'
        if f not in names: continue
        n += 1; a, b = split(open(os.path.join(src, names[f]), 'rb').read(), s in K)
        for m, x in ((f, a), ('T'+f[1:], b)):
            if x is None: continue
            t += len(x); open(os.path.join(dst, m), 'wb').write(x)
    print(n, 'clips,', t//MB, 'MB, in', dst)
