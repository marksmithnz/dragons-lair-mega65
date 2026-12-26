#!/usr/bin/env python3
"""Make the MEGA65 disk image from the assembled programs: make_d81.py build sdcard/DLAIR.D81

The disk starts by itself: AUTOBOOT.C65 is a little menu, written here as BASIC 65.
"""
import os, sys
FILES = [('AUTOBOOT.C65', None), ('DLGAME', 'DLGAME.PRG'), ('DLSPEED', 'DLSPEED.PRG'), ('DLPLAY', 'DLPLAY.PRG')]
PRINT, IF, THEN, RUN, GETKEY, GOTO, EQ = '\x99', '\x8b', '\xa7', '\x8a', '\xa1\xf9', '\x89', '\xb2'
MENU = [
    (10, PRINT+'"\x93\r DRAGON\'S LAIR FOR THE MEGA65\r"'),
    (20, PRINT+'"  1  PLAY THE GAME"'),
    (30, PRINT+'"  2  TEST THE SD CARD\'S SPEED"'),
    (40, PRINT+'"  3  WATCH THE CLIPS\r"'),
    (50, PRINT+'" PRESS 1, 2 OR 3"'),
    (60, GETKEY+' A$'),
    (70, IF+' A$'+EQ+'"1" '+THEN+' '+RUN+' "DLGAME"'),
    (80, IF+' A$'+EQ+'"2" '+THEN+' '+RUN+' "DLSPEED"'),
    (90, IF+' A$'+EQ+'"3" '+THEN+' '+RUN+' "DLPLAY"'),
    (100, GOTO+' 60')]
def basic(lines, at=0x2001):
    o = bytearray(at.to_bytes(2, 'little')); a = at
    for n, t in lines:
        b = n.to_bytes(2, 'little')+t.encode('latin-1')+b'\0'; a += len(b)+2; o += a.to_bytes(2, 'little')+b
    return bytes(o+b'\0\0')
def d81(files, name='DRAGONS LAIR', ident='65'):
    # a 1581 disk: 80 tracks of 40 256-byte sectors. Track 40 holds the header, the map of free sectors and the directory
    img = bytearray(80*40*256); at = lambda t, s: ((t-1)*40+s)*256; free = {t: set(range(40)) for t in range(1, 81)}
    text = lambda s, n: s.encode('ascii')+b'\xa0'*(n-len(s))
    order = [(t, s) for t in list(range(39, 0, -1))+list(range(41, 81)) for s in range(40)]; entries = []
    for nm, data in files:
        k = max(1, -(-len(data)//254)); use = order[:k]; del order[:k]
        for i, (t, s) in enumerate(use):
            c = data[i*254:i*254+254]; link = use[i+1] if i+1 < k else (0, len(c)+1)
            img[at(t, s):at(t, s)+2+len(c)] = bytes(link)+c; free[t].discard(s)
        entries.append(bytes([0x82, *use[0]])+text(nm, 16)+bytes(9)+k.to_bytes(2, 'little'))
    assert len(entries) <= 8; free[40] -= {0, 1, 2, 3}
    h = at(40, 0); img[h:h+4] = bytes([40, 3, 0x44, 0]); img[h+4:h+29] = text(name, 18)+text(ident, 3)+b'3D\xa0\xa0'
    for i, side in enumerate((range(1, 41), range(41, 81))):
        b = at(40, 1+i); img[b:b+7] = bytes([*((40, 2) if i == 0 else (0, 255)), 0x44, 0xbb])+ident.encode()+b'\xc0'
        for j, t in enumerate(side):
            img[b+16+j*6:b+22+j*6] = bytes([len(free[t])])+sum(1 << s for s in free[t]).to_bytes(5, 'little')
    d = at(40, 3); img[d:d+2] = bytes([0, 255])
    for i, e in enumerate(entries): img[d+i*32+2:d+i*32+2+len(e)] = e
    return bytes(img)
if __name__ == '__main__':
    src, out = sys.argv[1:3]
    img = d81([(n, basic(MENU) if f is None else open(os.path.join(src, f), 'rb').read()) for n, f in FILES])
    open(out, 'wb').write(img); print(out, len(img)//1024, 'KB')
