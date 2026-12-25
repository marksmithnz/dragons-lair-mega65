#!/usr/bin/env python3
"""Turn DirkSimple's game.lua into a list of the video clips the game can play.

A clip starts wherever the game makes the disc jump. It runs until the last moment play can still carry on
without another jump. Needs lupa (pip install lupa).
"""
import json, math, sys
FPS = 23.976
def load(path):
    import lupa
    L = lupa.LuaRuntime()
    L.execute("DirkSimple=setmetatable({},{__index=function() return function() return 0 end end})")
    src = open(path, encoding='utf8').read() + "\nSCENES_OUT = scenes\nROWS_OUT = scene_manager.rows\n"
    L.execute(src)
    out = {}
    for sc, seqs in L.globals().SCENES_OUT.items():
        out[sc] = {}
        for n, q in seqs.items():
            st = q['start_time']; a = []
            for x in (q['actions'].values() if q['actions'] else []):
                a.append(dict(input=x['input'], frm=x['from'], to=x['to'], next=x['nextsequence'],
                              points=x['points'] or 0, interrupt=x['interrupt'] is not None))
            t = q['timeout']
            out[sc][n] = dict(start=None if st == -1 else round((st+6297)*FPS/1000), actions=a, kills=bool(q['kills_player']), single=bool(q['is_single_frame']),
                timeout=None if not t else dict(when=t['when'], next=t['nextsequence'], points=t['points'] or 0, interrupt=t['interrupt'] is not None))
    return out, [list(r.values()) for r in L.globals().ROWS_OUT.values()]
# Death scenes, so that each one plays right to its end (the arcade starts some late and cuts many short): scene, sequence, first and last laserdisc frame of the whole thing.
# Worked out from the Dragon's Lair Enhancement 2.1 ROM, and from where each scene fades or cuts in the video.
FULL_DEATHS = [
    ('alice_room', 'burned_to_death', 18486, 18522),
    ('alice_room', 'drinks_potion', 18378, 18486),
    ('black_knight', 'seq6', 25850, 25886),
    ('black_knight', 'seq7', 25886, 25958),
    ('black_knight', 'seq9', 25918, 25958),
    ('bower', 'trapped_in_wall', 9281, 9329),
    ('bubbling_cauldron', 'seq10', 5495, 5543),
    ('bubbling_cauldron', 'seq8', 5423, 5459),
    ('bubbling_cauldron', 'seq9', 5459, 5495),
    ('catwalk_bats', 'seq8', 12537, 12585),
    ('catwalk_bats', 'seq9', 12477, 12537),
    ('crypt_creeps', 'captured_by_ghouls', 11977, 12049),
    ('crypt_creeps', 'crushed_by_hand', 11917, 11941),
    ('crypt_creeps', 'eaten_by_skulls', 11904, 11917),
    ('crypt_creeps', 'eaten_by_slime', 11940, 11977),
    ('crypt_creeps', 'overpowered_by_skulls', 11881, 11917),
    ('crypt_creeps_reversed', 'seq10', 19077, 19090),
    ('crypt_creeps_reversed', 'seq11', 19090, 19114),
    ('crypt_creeps_reversed', 'seq12', 19114, 19150),
    ('crypt_creeps_reversed', 'seq13', 19150, 19222),
    ('crypt_creeps_reversed', 'seq9', 19054, 19090),
    ('electric_cage_and_geyser', 'seq6', 27050, 27086),
    ('electric_cage_and_geyser', 'seq7', 27085, 27122),
    ('electric_cage_and_geyser', 'seq8', 27122, 27158),
    ('falling_platform_long', 'fell_to_death', 15338, 15366),
    ('falling_platform_long', 'missed_jump', 15306, 15366),
    ('falling_platform_long_reversed', 'seq6', 22450, 22478),
    ('falling_platform_long_reversed', 'seq8', 22418, 22478),
    ('falling_platform_short', 'crash_landing', 15226, 15338),
    ('falling_platform_short', 'fell_to_death', 15338, 15366),
    ('falling_platform_short', 'missed_jump', 15306, 15366),
    ('fire_room', 'seq7', 9821, 9881),
    ('fire_room', 'seq8', 9857, 9881),
    ('flaming_ropes', 'fall_to_death', 3963, 3999),
    ('flaming_ropes', 'misses_landing', 3879, 3925),
    ('flaming_ropes_reversed', 'seq7', 13041, 13089),
    ('flaming_ropes_reversed', 'seq8', 13089, 13163),
    ('flaming_ropes_reversed', 'seq9', 13127, 13163),
    ('flattening_staircase', 'seq11', 6731, 6827),
    ('flattening_staircase', 'seq7', 6647, 6695),
    ('flattening_staircase', 'seq8', 6695, 6731),
    ('flattening_staircase', 'seq9', 6731, 6827),
    ('flying_horse', 'burned_to_death', 10565, 10601),
    ('flying_horse', 'hit_brick_wall', 10501, 10565),
    ('flying_horse', 'hit_pillar', 10453, 10501),
    ('flying_horse_reversed', 'seq10', 17024, 17088),
    ('flying_horse_reversed', 'seq11', 17088, 17124),
    ('flying_horse_reversed', 'seq9', 16976, 17024),
    ('giant_bat', 'seq10', 14679, 14707),
    ('giant_bat', 'seq11', 14575, 14611),
    ('giant_bat', 'seq8', 14611, 14659),
    ('giddy_goons', 'fall_to_death', 6163, 6199),
    ('giddy_goons', 'fight_off_one_before_swarm', 5947, 6039),
    ('giddy_goons', 'knife_in_back', 6039, 6091),
    ('giddy_goons', 'shoves_off_edge', 6091, 6199),
    ('giddy_goons', 'swarm_of_goons', 6015, 6039),
    ('grim_reaper', 'seq7', 8395, 8449),
    ('grim_reaper', 'seq8', 8449, 8533),
    ('grim_reaper', 'seq9', 8533, 8569),
    ('grim_reaper_reversed', 'seq7', 19872, 19926),
    ('grim_reaper_reversed', 'seq8', 19926, 20010),
    ('grim_reaper_reversed', 'seq9', 20010, 20046),
    ('introduction', 'crushed', 6695, 6731),
    ('introduction', 'falls', 12477, 12537),
    ('introduction', 'grabbed', 2049, 2085),
    ('lizard_king', 'seq15', 18036, 18060),
    ('lizard_king', 'seq16', 18060, 18142),
    ('lizard_king', 'seq17', 18082, 18142),
    ('mudmen', 'seq12', 25194, 25300),
    ('mudmen', 'seq13', 25098, 25146),
    ('mudmen', 'seq14', 25360, 25396),
    ('mudmen', 'seq15', 25300, 25360),
    ('mudmen', 'seq16', 25146, 25194),
    ('robot_knight', 'seq11', 11269, 11317),
    ('robot_knight', 'seq12', 11317, 11349),
    ('robot_knight_reversed', 'seq11', 21740, 21788),
    ('robot_knight_reversed', 'seq12', 21788, 21820),
    ('rolling_balls', 'big_ball_crushes', 26579, 26613),
    ('rolling_balls', 'small_ball_crushes', 26613, 26638),
    ('smithee', 'seq10', 7549, 7597),
    ('smithee', 'seq11', 7611, 7649),
    ('smithee', 'seq12', 7649, 7673),
    ('smithee', 'seq13', 7673, 7745),
    ('smithee', 'seq8', 7489, 7525),
    ('smithee', 'seq9', 7525, 7549),
    ('smithee_reversed', 'seq10', 16208, 16256),
    ('smithee_reversed', 'seq11', 16270, 16308),
    ('smithee_reversed', 'seq12', 16308, 16332),
    ('smithee_reversed', 'seq13', 16332, 16404),
    ('smithee_reversed', 'seq8', 16148, 16184),
    ('smithee_reversed', 'seq9', 16184, 16208),
    ('snake_room', 'seq7', 3397, 3421),
    ('tentacle_room', 'left_tentacle_grabs', 2729, 2801),
    ('tentacle_room', 'squeeze_to_death', 2801, 2849),
    ('tentacle_room', 'squeeze_to_death_by_door', 2921, 2957),
    ('tentacle_room', 'two_front_war', 2849, 2921),
    ('the_dragons_lair', 'seq14', 31238, 31298),
    ('the_dragons_lair', 'seq15', 31298, 31394),
    ('the_dragons_lair', 'seq16', 31345, 31394),
    ('the_dragons_lair', 'seq17', 31394, 31455),
    ('the_dragons_lair', 'seq18', 31454, 31503),
    ('throne_room', 'electrified_floor', 21000, 21030),
    ('throne_room', 'electrified_sword', 20928, 21000),
    ('throne_room', 'electrified_throne', 21030, 21072),
    ('tilting_room', 'catches_fire', 20450, 20486),
    ('tilting_room', 'falls_to_death', 20486, 20533),
    ('tilting_room', 'wrong_door', 20384, 20450),
    ('underground_river', 'boulders_crash', 23938, 23962),
    ('underground_river', 'boulders_crash2', 23962, 23986),
    ('underground_river', 'boulders_crash3', 23986, 24034),
    ('underground_river', 'boulders_crash4', 24010, 24034),
    ('underground_river', 'miss_chain', 24187, 24238),
    ('underground_river', 'rapids_crash', 24034, 24094),
    ('underground_river', 'whirlpools_crash', 24094, 24158),
    ('vestibule', 'fell_to_death', 2085, 2133),
    ('wind_room', 'sucked_in', 8925, 9008),
    ('yellow_brick_road', 'seq12', 4639, 4663),
    ('yellow_brick_road', 'seq14', 4711, 4758),
    ('yellow_brick_road', 'seq15', 4759, 4839),
    ('yellow_brick_road', 'seq16', 4839, 4875),
    ('yellow_brick_road', 'seq17', 4875, 4923),
    ('yellow_brick_road', 'seq18', 4923, 4983),
    ('yellow_brick_road_reversed', 'seq12', 13803, 13827),
    ('yellow_brick_road_reversed', 'seq14', 13875, 13922),
    ('yellow_brick_road_reversed', 'seq15', 13923, 14003),
    ('yellow_brick_road_reversed', 'seq16', 14003, 14039),
    ('yellow_brick_road_reversed', 'seq17', 14039, 14087),
    ('yellow_brick_road_reversed', 'seq18', 14087, 14147),
]
def drawbridge():
    """The opening scene on the drawbridge, which the US arcade game skips.

    The moves and timings come from the Dragon's Lair Enhancement 2.1 ROM, joined up here so that a good run plays
    straight through from the castle to the gates. Numbers are laserdisc frames.
    """
    ms = lambda f: f*1000/FPS
    def seq(start, first, last, next, moves=(), kills=False, interrupt=False):
        return dict(start=start, kills=kills, single=False, timeout=dict(when=ms(last-first), next=next, points=0, interrupt=interrupt),
            actions=[dict(input=i, frm=ms(a-first), to=ms(b-first), next=n, points=p, interrupt=False) for i, a, b, n, p in moves])
    every = lambda a, b, dead, *dirs: [(d, a, b, dead, 0) for d in dirs]
    return dict(
        start_dead=seq(1367, 1367, 1416, 'castle_exterior'),
        start_alive=seq(None, 0, 0, 'castle_exterior'),
        # the castle, then Dirk walks out onto the drawbridge. UP is optional: he walks anyway, and falls through
        castle_exterior=seq(1424, 1424, 1637, 'hanging',
            [('up', 1572, 1624, 'hanging', 0)]+every(1572, 1624, 'falls', 'left', 'right')),
        # he hangs from the hole as the tentacles rise. Climbing at once works too
        hanging=seq(None, 1637, 1715, 'grabbed', [('action', 1692, 1714, 'fought_off', 49), ('up', 1692, 1714, 'climbs_early', 49)]
            +every(1676, 1714, 'grabbed', 'down', 'left', 'right')),
        fought_off=seq(None, 1715, 1740, 'grabbed', [('up', 1725, 1739, 'climbs', 49)]+every(1723, 1739, 'grabbed', 'action', 'down', 'left', 'right')),
        climbs=seq(None, 1740, 1788, 'crushed', [('right', 1767, 1787, 'gets_away', 49)]+every(1767, 1787, 'crushed', 'action', 'down', 'left')),
        climbs_early=seq(1735, 1735, 1788, 'crushed', [('right', 1767, 1787, 'gets_away', 49)]+every(1767, 1787, 'crushed', 'action', 'down', 'left')),
        gets_away=seq(None, 1788, 1821, 'exit_room'),
        exit_room=seq(None, 1821, 1888, None),               # through the gates
        grabbed=seq(2049, 2049, 2080, None, kills=True),
        crushed=seq(6695, 6695, 6726, None, kills=True),
        falls=seq(12477, 12477, 12531, None, kills=True),
        game_over=seq(2214, 2214, 2298, None, interrupt=True))
def clips(sc):
    up = lambda ms: math.ceil(ms*FPS/1000-1e-6)              # the game counts whole frames, rounded up
    best = {}
    for s, seqs in sc.items():
        def length(n, seen=()):
            q = seqs[n]
            if n in seen: return 0
            w = up(q['timeout']['when']); nx = [q['timeout']['next']]+[a['next'] for a in q['actions']]
            # a move that needs no jump still waits for the sequence to finish
            return w+max([length(x, seen+(n,)) for x in nx if x and seqs[x]['start'] is None], default=0)
        for n, q in seqs.items():
            if q['start'] is not None:
                k = q['start']; d = length(n)
                e = best.setdefault(k, dict(start=k, frames=0, names=[])); e['frames'] = max(e['frames'], d+4); e['names'].append(f'{s}/{n}')
    out = sorted(best.values(), key=lambda e: e['start'])
    return out
if __name__ == '__main__':
    s, rows = load(sys.argv[1]); s['introduction'] = drawbridge()
    for a, b, f, l in FULL_DEATHS: s[a][b]['start'] = f; s[a][b]['timeout']['when'] = (l-f)*1000/FPS
    c = clips(s)
    json.dump(dict(scenes=s, rows=rows, clips=c), open(sys.argv[2], 'w'), indent=1)
    n = sum(e['frames'] for e in c); print(len(s), 'scenes', len(c), 'clips', n, 'frames', round(n/FPS/60, 1), 'min')
    print('longest', sorted(((e['frames'], e['names'][0]) for e in c), reverse=True)[:6]); print('shortest', sorted((e['frames'], e['names'][0]) for e in c)[:8])
    print('no timeout', [(a, b) for a in s for b in s[a] if not s[a][b]['timeout']], 'end', max(e['start']+e['frames'] for e in c)-151)
