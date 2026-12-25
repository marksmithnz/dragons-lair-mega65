#!/usr/bin/env python3
"""Draw the hint arrows and sword as MEGA65 sprites: arrows.py src/arrows.inc"""
import sys
import numpy as np
def tri():
    a = np.zeros((21, 24), bool)                      # pointing right
    a[7:14, 2:12] = True
    for x in range(11, 23): h = (22-x)*9//11; a[10-h:11+h, x] = True
    return a
def up():
    a = np.zeros((21, 24), bool)
    for y in range(1, 11): h = (y-1)*10//9+1; a[y, 12-h:12+h] = True
    a[11:20, 8:16] = True
    return a
def sword():
    a = np.zeros((21, 24), bool)                      # blade up, hilt down
    a[1, 11:13] = True; a[2:14, 10:14] = True; a[14:16, 5:19] = True; a[16:19, 11:13] = True; a[19, 10:14] = True
    return a
def fat(a):                                           # black edge, one pixel all round
    b = np.pad(a, 1); return (b | np.roll(b, 1, 0) | np.roll(b, -1, 0) | np.roll(b, 1, 1) | np.roll(b, -1, 1) |
        np.roll(b, (1, 1), (0, 1)) | np.roll(b, (1, -1), (0, 1)) | np.roll(b, (-1, 1), (0, 1)) | np.roll(b, (-1, -1), (0, 1)))[1:-1, 1:-1]
if __name__ == '__main__':
    u, r, s = up(), tri(), sword(); out = ['; made by arrows.py: each shape, then its black edge', '        .align 64', 'shapes']
    for n, a in (('up', u), ('down', u[::-1]), ('left', r[:, ::-1]), ('right', r), ('sword', s)):
        for m, x in ((n, a), (n+' edge', fat(a))):
            b = list(np.packbits(x, axis=1).ravel())+[0]
            out += ['        ; '+m]+['        .byte '+','.join(f'${v:02x}' for v in b[i:i+16]) for i in range(0, 64, 16)]
    open(sys.argv[1], 'w').write('\n'.join(out)+'\n')
