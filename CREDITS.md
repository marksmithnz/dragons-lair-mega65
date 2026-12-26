# Credits and sources

Everything this project was made from, who made it, and how it was used.

## Dragon's Lair

The game, its animation, characters, music and voices are the work of the people below. The rights belong to their owners.

- **Rick Dyer** and Advanced Microcomputer Systems: concept and development
- **Don Bluth**, with Gary Goldman, John Pomeroy and the Bluth studio's artists: design and animation
- **Chris Stone**: music
- **Dan Molina** (Dirk), **Vera Lanpher** (Daphne), **Michael Rye** (narrator): voices
- **Michael Knauer** and **Vince Lee**: the original programming
- **Cinematronics**: published it in 1983, with Atari in Europe

The title screen reads "© Starcom 1983".

These names come from [Wikipedia](https://en.wikipedia.org/wiki/Dragon%27s_Lair_(1983_video_game)) and
[Arcade History](https://www.arcade-history.com/game/702/). Corrections are welcome.

This is an unofficial fan project, not connected with or approved by any of them. "Dragon's Lair" is used only to say what the game is.

## What was used

| Source | By | How it was used | In this repository? |
|---|---|---|---|
| Dragon's Lair laserdisc footage: `lair.m2v` and `lair.ogg` from the PAL package of [Dragon's Lair & Daphne Emulator](https://archive.org/details/dragons.lair.and.daphne.emulator), uploaded to the Internet Archive by XSamPlews on 18 July 2021. That page states no licence for the film | the owners of Dragon's Lair | converted into the clips the game plays | Only the screenshots and 49-second recording in `docs`, to show what the game looks like. Not the video or the converted clips |
| [DirkSimple](https://github.com/icculus/DirkSimple), `data/games/lair/game.lua`, commit `d5d75f9` | Ryan C. Gordon | the main source for the rules, scenes, moves, timings and scores | An altered version: `tools/clips.json` and `src/gamedata.inc`. Licence below |
| Dragon's Lair Enhancement (DLE) 2.1 ROM set, 2005, from the [Dragon's Lair Project](https://www.dragons-lair-project.com/tech/enhancements/dle.asp) | Dave Hallock, with Jeff Kulczycki | its data was read to find the drawbridge scene's moves and timings, and where full-length death scenes start and end | Only those moves and frame numbers, in `tools/scenes.py` and the tables made from it. Not the ROM |
| Dragon's Lair arcade ROMs: US revisions and the European version. The European set's notes say Matteo Marioni dumped it in 2001 | Cinematronics, Atari | read for comparison with the DLE ROM | No |
| Disassembly of the arcade program (`lair-asm`, 1998-99), made with DASMx | the arcade code: Cinematronics. Reworked and commented by Matt Ownby | used to understand how the ROMs store their scenes | No |
| MEGA65 ROM 920423 | Commodore and the MEGA65 team | to test with. The game also borrows its letter shapes from the ROM in the machine when it starts | No |

The DLE and arcade ROMs read for this project were the copies in that same Internet Archive package.

The death scenes' exact end points were then set by measuring where the pictures fade or cut in the footage.

Room order, "as the European arcade version is said to have done", rests on second-hand descriptions, not on a check of that ROM.

## Written for this project

The game program, clip player, SD card speed test, video format, compressor and other tools, hint arrows, beeps and documentation were written for this
project in December 2026 by **Claude**, Anthropic's AI model, with **[marksmithnz](https://github.com/marksmithnz)**, whose idea it was. He set the
direction, supplied the material and play-tested it. No code was copied from Daphne, from the arcade ROMs or from other MEGA65 programs.

The program is not a disassembly, translation or conversion of the arcade machine's Z80 code, and no disassembly of the original was made for this project. The existing
disassembly listed above, made by others, was consulted only to understand how the ROMs store their scene data. What was taken from the ROMs is numbers: moves,
timings and laserdisc frame numbers.

## Tools and references

- **[MEGA65](https://mega65.org)**, by Paul Gardner-Stephen, the MEGA team and contributors: the computer, and the manuals describing its hardware
- **[Xemu](https://github.com/lgblgblgb/xemu)**, by Gábor Lénárt (LGB) and contributors: the emulator. The automated tests used a private build of it, changed to
  press keys and record what the game did. That build isn't included, and you don't need it
- **[Daphne](http://www.daphne-emu.com)**, by Matt Ownby and contributors: the laserdisc arcade emulator whose video layout this project uses
- **[Dragon's Lair Project](https://www.dragons-lair-project.com)**, by Jeff Kinder and Dave Hallock
- **[64tass](https://tass64.sourceforge.net/)**, by soci/singular: the assembler
- **[ffmpeg](https://ffmpeg.org)**, **[imageio-ffmpeg](https://github.com/imageio/imageio-ffmpeg)**, **[Python](https://www.python.org)**, **[NumPy](https://numpy.org)**, **[OpenCV](https://opencv.org)**, **[lupa](https://github.com/scoder/lupa)**, **gcc** and **MinGW-w64**: the conversion tools. None of them are included
- [Dan Sanderson's MEGA65 Welcome Guide](https://dansanderson.com/mega65/welcome/): the SD-card instructions in the README follow it

## Licences

**DirkSimple** is under the zlib licence, in full in [LICENSES/DirkSimple.txt](LICENSES/DirkSimple.txt). `tools/clips.json` and
`src/gamedata.inc` are altered versions of its game data: converted to other formats, with the drawbridge scene replaced, death scenes lengthened and
rooms reordered. They are not the original software, and Ryan C. Gordon isn't responsible for them.

**Everything else written for this project** is given to the public domain under the [Unlicense](LICENSE): do what you like with it, no permission or credit needed.

The Unlicense doesn't cover the parts adapted from DirkSimple, including where they are built into `DLGAME.PRG`: the zlib licence applies to those. It also gives
no rights to Dragon's Lair itself: not the film, characters, name, music or ROMs.

## The pictures and recording

The screenshots, `drawbridge.gif` and `intro.mp4` in `docs` were captured from the game running in Xemu with the real converted clips, playing itself. The emulator's own sound
recording drifted slightly, so the video's soundtrack was laid in afterwards from the same sound data the game plays, timed to the recorded pictures. The
game's beeps are missing from it. The Unlicense doesn't cover these files, because they show the film.

If something here is yours and is credited wrongly, or you'd like it removed, please open an issue.
