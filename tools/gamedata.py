#!/usr/bin/env python3
"""Compile clips.json into assembler tables for the MEGA65: gamedata.py clips.json src/gamedata.inc

All times become video frames (23.976 a second), counted from the start of the sequence.
"""
import json, math, sys
F = .023976
INPUT = dict(up=1, down=2, left=4, right=8, action=16, start=32, upleft=5, upright=9, downleft=6, downright=10)
def compile(d):
    sc = d['scenes']; clip = {e['start']: i for i, e in enumerate(d['clips'])}
    ids = {k: i for i, k in enumerate(sc)}; seqs = [(k, n) for k in sc for n in sc[k]]; num = {x: i for i, x in enumerate(seqs)}
    pts = sorted({a['points'] for k, n in seqs for a in sc[k][n]['actions']} | {sc[k][n]['timeout']['points'] for k, n in seqs})
    S = []; A = []
    for k, n in seqs:
        q = sc[k][n]; t = q['timeout']; nx = lambda x: 0xFFFF if not x else num[k, x]; first = len(A)
        for a in q['actions']:
            fr, to = math.ceil(a['frm']*F-1e-6), math.floor(a['to']*F+1e-6)
            assert to >= fr
            A.append((INPUT[a['input']], fr, to, nx(a['next']), pts.index(a['points']), a['interrupt']))
        S.append(dict(clip=255 if q['start'] is None else clip[q['start']], flags=q['kills']*0x80+q['single']*0x40+t['interrupt']*0x20,
            when=math.ceil(t['when']*F-1e-6), next=nx(t['next']), pts=pts.index(t['points']), first=first, n=len(A)-first))
    return dict(S=S, A=A, pts=pts, ids=ids, seqs=seqs, num=num, rows=[[ids[x] for x in r] for r in d['rows']], start=[e['start'] for e in d['clips']])
def disc_order(d):
    first = lambda k: min(q['start'] for n, q in d['scenes'][k].items() if q['start'] and not q['kills'] and n not in ('start_dead', 'game_over'))
    return sorted((k for k in d['scenes'] if k not in ('attract_mode', 'introduction', 'vestibule', 'falling_platform_short')), key=first)
def first(g, room, key):      # the first clip played by one of a room's entrances, 255 if there's none
    i = g['num'].get((room, key))
    if i is None: return 255
    while g['S'][i]['clip'] == 255: assert g['S'][i]['when'] == 0; i = g['S'][i]['next']
    return g['S'][i]['clip']
def quick_clips(g):           # clips a room can jump to at any moment: its deaths, mostly. Their starts are kept in memory
    r = {k: set() for k in g['ids']}
    for q, (k, n) in zip(g['S'], g['seqs']):
        if k != 'attract_mode' and q['clip'] != 255 and q['clip'] not in [first(g, k, e) for e in ('start_alive', 'start_dead', 'game_over')]: r[k].add(q['clip'])
    return r
def main():
    d = json.load(open(sys.argv[1])); g = compile(d); o = ["; made by gamedata.py from clips.json, which is adapted from DirkSimple's Dragon's Lair script (see CREDITS.md)"]
    def tab(name, v, op='.byte', n=16):
        o.append(name); v = list(v)
        for i in range(0, len(v), n): o.append(f'        {op} '+','.join(map(str, v[i:i+n])))
    o.append(f"NCLIPS = {len(g['start'])}\nS_ATTRACT = {g['ids']['attract_mode']}\nS_INTRO = {g['ids']['introduction']}\nS_LAIR = {g['ids']['the_dragons_lair']}\nS_VEST = {g['ids']['vestibule']}")
    tab('cliplo', (x & 255 for x in g['start'])); tab('cliphi', (x >> 8 for x in g['start']))
    bcd = lambda x: int(str(x), 16)
    tab('ptslo', (bcd(x) & 255 for x in g['pts'])); tab('ptshi', (bcd(x) >> 8 for x in g['pts']))
    for nm in ('alive', 'dead', 'over'):
        key = dict(alive='start_alive', dead='start_dead', over='game_over')[nm]
        v = [g['num'].get((k, key), 0xFFFF) for k in g['ids']]; tab(nm+'lo', (x & 255 for x in v)); tab(nm+'hi', (x >> 8 for x in v))
    tab('rows', sum(g['rows'], []), n=3)
    # the order the rooms lie on the disc. The short falling platform is the same footage as the long one, so it's left out
    tab('discseq', (g['ids'][k] for k in disc_order(d)))
    # for reading ahead: each room's first clips, what follows each clip when all goes well, and its quick clips
    S, st = g['S'], g['start']; quick = quick_clips(g); Q = set().union(*quick.values())
    ent = lambda key, k: first(g, k, key)
    tab('alivec', (ent('start_alive', k) for k in g['ids'])); tab('deadc', (ent('start_dead', k) for k in g['ids'])); tab('overc', (ent('game_over', k) for k in g['ids']))
    def follow(c):
        seen = set(); go = [i for i, q in enumerate(S) if q['clip'] == c]; good = set(); end = False
        while go:
            i = go.pop(); q = S[i]
            if i in seen: continue
            seen.add(i)
            for n in [q['next']]+[a[3] for a in g['A'][q['first']:q['first']+q['n']]]:
                if n == 0xFFFF: end |= not q['flags'] & 128
                elif S[n]['clip'] == 255: go.append(n)
                elif S[n]['clip'] != c: good.add(S[n]['clip'])
        if any(S[i]['flags'] & 0x20 for i in seen): return 253  # game over: nothing
        att = any(g['seqs'][i][0] == 'attract_mode' for i in seen)
        if end and not att: return 255                  # the room is over
        good -= Q
        return good.pop() if len(good) == 1 else 254 if good else 253      # 254 = the room's first clip
    tab('nextc', (follow(c) for c in range(len(st))))
    tab('quickc', (int(c in Q) for c in range(len(st))))
    D = []; F = []; N = []
    for k in g['ids']:
        v = sorted(quick[k]); assert len(v) <= 8, k
        F.append(len(D)); N.append(len(v)); D += v
    tab('quickat', F); tab('quickn', N); tab('quicks', D)
    o.append('; 10 bytes each: clip (255 = keep playing), flags, timeout, next, points, action count, first action\nseqtab')
    for i, (q, n) in enumerate(zip(g['S'], g['seqs'])):
        o.append(f"        .byte {q['clip']},{q['flags']}\n        .word {q['when']},{q['next']}\n        .byte {q['pts']},{q['n']}\n        .word acttab+{q['first']*8} ; {i} {n[0]}/{n[1]}")
    o.append('; 8 bytes each: input, points, first frame, last frame, next\nacttab')
    for m, a, b, nx, p, i in g['A']: o.append(f'        .byte {m},{p}\n        .word {a},{b},{nx}')
    open(sys.argv[2], 'w').write('\n'.join(o)+'\n'); print(len(g['S']), 'sequences', len(g['A']), 'actions', len(g['S'])*10+len(g['A'])*8, 'bytes')
if __name__ == '__main__': main()
