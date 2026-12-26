#!/usr/bin/env python3
"""Decode a .DLV file the way the MEGA65 does, for checking: decode.py C03561.DLV out.mp4"""
import os, struct, subprocess, sys
import numpy as np
def frames(path):
    b = open(path, 'rb').read(); assert b[:4] == b'DLV2', path
    mem = np.zeros((0x1800, 64), np.uint8); pal = None; o = 64+4*960; shown = None
    while b[o:o+1] != b'E':
        if b[o:o+1] == b'T':                    # the rest is in the T file
            d, f = os.path.split(path); b = open(os.path.join(d, 'T'+f[1:]), 'rb').read(); o = 0; continue
        if b[o:o+1] == b'P': o = (o//2**20+1)*2**20; continue
        assert b[o:o+1] == b'F', (path, o)
        new, nr, ln, po, to = b[o+1], *struct.unpack('<4H', b[o+2:o+10])
        mp = np.frombuffer(b, '<u2', 1000, o+1024); q = o+to*64
        used = set() if shown is None else set(shown.tolist())
        for a, c in struct.iter_unpack('<HH', b[o+3072:o+3072+nr*4]):
            assert used.isdisjoint(range(a, a+c)), 'overwrites a tile on screen'
            mem[a:a+c] = np.frombuffer(b, np.uint8, c*64, q).reshape(c, 64); q += c*64
        assert q == o+ln*64
        if new: p = np.frombuffer(b, np.uint8, 768, o+po*64).reshape(3, 256).T; pal = (p >> 4) | (p << 4)
        yield pal[mem[mp]].reshape(25, 40, 8, 8, 3).transpose(0, 2, 1, 3, 4).reshape(200, 320, 3)
        shown = mp; o += ln*64
if __name__ == '__main__':
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', '320x200', '-r', '24000/1001', '-i', '-',
        '-vf', 'scale=960:720:flags=neighbor', '-pix_fmt', 'yuv420p', sys.argv[2]], stdin=subprocess.PIPE)
    for f in frames(sys.argv[1]): p.stdin.write(f.tobytes())
    p.stdin.close(); p.wait()
