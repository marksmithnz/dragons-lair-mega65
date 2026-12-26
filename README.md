# Dragon's Lair for the MEGA65

The 1983 laserdisc arcade game, playable on the MEGA65: full-screen 320x200 video in 256 colours at the film's own
23.976 frames a second, with sound, streamed from the SD card. The game runs entirely on the MEGA65. A PC is only needed
once, beforehand, to compress the video.

[![Dirk crosses the drawbridge, in the Xemu emulator](docs/drawbridge.gif)](docs/intro.mp4)

**[Watch the opening with sound](docs/intro.mp4)** (49 seconds, recorded in Xemu)

| | |
|---|---|
| ![Title screen](docs/1-title.png) | ![The drawbridge](docs/2-drawbridge.png) |
| ![The tentacle room, with a hint to press up](docs/3-tentacles.png) | ![The Giddy Goons, with a hint to use the sword](docs/4-giddy-goons.png) |
| ![The Lizard King](docs/5-lizard-king.png) | ![The black knight, with a hint to press left](docs/6-black-knight.png) |
| ![The dragon and Princess Daphne](docs/7-dragon.png) | ![Fighting the dragon](docs/8-fight.png) |

The arrows and swords are the optional hints. The game was playing itself here, which is why it says AUTO.

**Status:** the whole game can be played from start to finish in the Xemu emulator. **It has not been tried on a real MEGA65 yet.**
If you try it, please open an issue and say how it went. The disk image has an SD card speed test to try first.

**The film is not included**, apart from the pictures and short recording above. This repository holds the program, the tools and the documentation. Dragon's Lair is
copyrighted, so you need your own copy of the video, which the tools turn into files for the MEGA65. Please don't share
the converted `.DLV` files either.

This is an unofficial fan project, not connected with or approved by the owners of Dragon's Lair.
See [CREDITS.md](CREDITS.md) for where everything came from and who made it.

## Installing

There are three steps: download this, make the video clips on a PC, and then either play in Xemu or copy everything to a MEGA65's SD card.

### What you need

- **This project.** On GitHub, click **Code > Download ZIP** and unpack it. It includes the game, ready to run, as a disk image: `sdcard/DLAIR.D81`.
- **The video**, which isn't included. The script is made for the file **`Dragon's Lair & Daphne Emulator (PAL).zip`**, about 880 MB. Leave it zipped.
  [CREDITS.md](CREDITS.md) says where the copy used for this project came from. The film is copyrighted, so whether you may use a copy is for you to check.
- **A PC** with about 5 GB of free disk space. When it's finished, the clips take up 1.3 GB.
- **[Python](https://www.python.org/downloads/)** 3.9 or later, which is free. On Windows, tick **Add python.exe to PATH** in its installer.
- **To play:** either [Xemu](https://github.lgb.hu/xemu/) and a MEGA65 ROM file, or a MEGA65 and a microSD card with 1.5 GB free.

### Step 1: make the video clips

**On Windows:** drag the zip file onto `make-clips.bat`. Or put the zip in the same folder and double-click `make-clips.bat`.

The first time, it downloads the Python packages that it needs. After that it unpacks the video, shrinks it and cuts it into clips. Allow 15 minutes on a
fast PC and half an hour or more on a slow one. If you stop it, run it again and it carries on. It deletes its big working files when it's done.

**On Linux or a Mac** (not tested on a Mac), with a C compiler installed:

    python3 -m pip install numpy opencv-python-headless imageio-ffmpeg
    python3 tools/make_clips.py "Dragon's Lair & Daphne Emulator (PAL).zip"

Either way, you end up with this:

    sdcard/
        DLAIR.D81       the disk image: game, speed test and clip viewer
        DLAIR/          the video clips: 389 files

If you already have clips from an earlier version of this project, put the `C?????.DLV` and `T?????.DLV` files in `sdcard/DLAIR`. If you only have `C` files,
move them to another folder and run `python3 tools/split.py tools/clips.json THAT_FOLDER sdcard/DLAIR`.

### Step 2a: play in Xemu

1. **Install Xemu** from <https://github.lgb.hu/xemu/>. You want its MEGA65 emulator, `xmega65`.
2. **Get a MEGA65 ROM file.** It is Commodore's copyrighted code with the MEGA65 team's changes, so it can't be included here.
   The [Xemu wiki](https://github.com/lgblgblgb/xemu/wiki/MEGA65-quickstart) explains how to get one. This game was tested with version 920423.
3. **Set Xemu up**, if you haven't used it before. Start it by itself and let it create its SD-card image. Right-click its window and use
   **SD-card > Re-format SD image**, then **Disks > SD-card > Update files on SD image**, and choose your ROM file.
   When you see the MEGA65's BASIC screen, close Xemu.
4. **Double-click `play-game.bat`.** The menu appears after a few seconds. Press 1 to play.

You don't need to copy anything into Xemu's SD-card image: it reads the `sdcard` folder directly. If it says it can't find its signature on the
SD-card image, click OK. If Xemu isn't in `C:\Program Files\xemu`, edit the path near the top of `play-game.bat`.

On Linux or a Mac (not tested on a Mac), use:

    xmega65 -hdosvirt -hdosdir sdcard -8 sdcard/DLAIR.D81

On Linux, Xemu only finds files with lower-case names, so make a second copy for it. Use the original for a real MEGA65:

    cp -r sdcard xemu-sdcard
    find xemu-sdcard -depth -mindepth 1 -execdir sh -c 'mv "$1" "$(echo "$1" | tr A-Z a-z)"' _ {} \;
    xmega65 -hdosvirt -hdosdir xemu-sdcard -8 xemu-sdcard/dlair.d81

In Xemu, the numeric keypad is a joystick: 8, 2, 4 and 6 to move, 5 to fire.

### Step 2b: play on a real MEGA65 (not tested yet)

1. **Prepare the card**, if it isn't already the one your MEGA65 uses. Put it in the external slot on the back. Hold **Alt** while
   switching on, choose **SDCard FDisk+Format Utility**, and pick the external slot. **This erases the card.** Use this utility
   rather than formatting the card on a PC. Let it put the system files on. While a card is in the external slot, the MEGA65 ignores the internal one, so the
   new card also needs a ROM file (`MEGA65.ROM`).
2. **Test the card's speed**, before copying 1.3 GB to it. Switch the MEGA65 off, move the card to a PC's card reader, and copy just `DLAIR.D81` to its top level.
   Eject it properly, put it back and switch on. Then type:

       MOUNT "DLAIR.D81"
       BOOT

   Press 2 at the menu:

   | Speed | What to expect |
   |---|---|
   | 1,450 KB a second or more | fast enough |
   | 1,200 to 1,450 | short pauses in the busiest scenes |
   | less | frequent pauses. Try a faster card |

3. **Copy the clips.** Put the card back in the PC and copy the whole `DLAIR` folder to the top level too, so the card has the same layout as the `sdcard` folder
   above. Keep the names as they are.
4. **Play.** Type `MOUNT "DLAIR.D81"` and `BOOT` again, and press 1.
5. **When you're done, reset the machine.** The game uses the ROM's memory for pictures.

A joystick works in either port. You need the MEGA65's 8 MB of Attic RAM, which every production model has.

### If something goes wrong

| If you see | It means |
|---|---|
| `Python is needed` | Install it, with **Add python.exe to PATH** ticked, and run `make-clips.bat` again |
| `This is not the same video` | The clips are cut by frame number, so only the video in the PAL package is known to line up. Try the first few scenes and see |
| A solid red screen | The game can't find a clip. Check that the `DLAIR` folder is at the top level of the card, with all 389 files in it |
| `DLAIR.D81 WASN'T FOUND` | The speed test reads the disk image, so it has to be at the top level of the card, with that name |
| Red flashes in the border | A picture wasn't ready in time: the card is too slow. Try a newer card, or one freshly formatted so the files aren't in pieces |

If every card you have is too slow, you can make smaller, blockier clips: `python3 tools/make_clips.py --tol 4.5 --again "Dragon's Lair & Daphne Emulator (PAL).zip"`.
On Windows, use `make-clips.bat --tol 4.5 --again` with the zip in the same folder.

## Playing

| Key | Does |
|---|---|
| Return, 1 or fire | start |
| Cursor keys or joystick | move Dirk |
| Space or fire | sword |
| H | hints on or off: a flashing yellow arrow or sword, while the move will work. It turns white when you get it right |
| I | endless lives on or off |
| O | room order for the next game: disc or random. The title screen shows which |
| A | the game plays itself, on or off. It pauses before each move so you can see the hint |
| Esc or Run/Stop | end the game |

A high beep means a move was accepted, even if it's a fatal one. A low buzz means it did nothing. You have five lives.

Number 3 on the menu plays the video clips one after another instead. Its keys: cursor right/left for the next/previous
clip, down/up for ten at a time, R to replay, Space to hide the clip number.

## How it differs from the arcade game

- It opens on the **drawbridge**, which the early US arcade versions left out. UP along the bridge (optional), SWORD at the tentacles, UP to climb,
  RIGHT to reach the door. You have to get across to enter the castle. The small yellow room behind the gates comes next, as on the disc.
- By default the rooms come in the **order they lie on the laserdisc**, as the European arcade version is said to have done, and when you die
  you try the same room again. Press O before starting for the US arcade's shuffled order, where you move on and up to eight of the
  rooms you died in come back before the dragon's lair.
- The arcade cut many **death scenes** short. Here they play to their end, followed by about a second's pause before Dirk comes back, much as
  when a laserdisc player had to find the next scene.
- Each new room stands still for a second before the action starts, so you can see what's there. Moves don't count until it comes to life.
  To change how long, edit `LOOK` in `src/game.asm` and rebuild the game.
- The hints, the self-playing mode and endless lives are extras.

## Is this the arcade machine's code?

No. The MEGA65 program was written from scratch. It is not a disassembly, translation or conversion of the arcade machine's Z80 program, contains none of its
code, and no disassembly of the original was made for this project.

The rules, moves, timings and scores are mostly adapted from [DirkSimple](https://github.com/icculus/DirkSimple) by Ryan C. Gordon, an open-source player
whose game logic was itself written from scratch. The drawbridge's moves and timings, and some death-scene frame numbers, were read as data from the Dragon's Lair
Enhancement ROM. A disassembly published by others years ago was consulted to understand how that data is laid out. [CREDITS.md](CREDITS.md) has the details.

## How it works

The PC does the hard work. It cuts each picture into 1,000 tiles of 8x8 pixels, finds which are already in the MEGA65's memory,
and stores only the new ones, with a map saying which tile goes where. The MEGA65 copies the new tiles into place with its DMA
hardware and switches to the new map. The processor never handles a pixel. 

That leaves nearly all its time for reading ahead. Half of the 8 MB of Attic RAM holds the rest of the current clip, followed by the start of the next room.
The other half holds the opening of every death in this room and the next, so that a death can start at once, whichever it is. If the game guessed
wrong, for example when you press Start, there's a short pause while it opens the right clip. [FORMAT.md](FORMAT.md) describes the files.

## Changing or rebuilding it

You need the [64tass](https://tass64.sourceforge.net/) assembler. From the project's folder:

    mkdir build
    64tass --cbm-prg -a src/game.asm -o build/DLGAME.PRG
    64tass --cbm-prg -a src/player.asm -o build/DLPLAY.PRG
    64tass --cbm-prg -a src/speed.asm -o build/DLSPEED.PRG
    python3 tools/make_d81.py build sdcard/DLAIR.D81

| File | What it is |
|---|---|
| `src/game.asm` | the game |
| `src/player.asm` | the clip player |
| `src/speed.asm` | the SD card speed test |
| `src/gamedata.inc`, `clips.inc`, `arrows.inc` | tables made by the tools |
| `make-clips.bat`, `tools/make_clips.py` | make the clips from your copy of the video |
| `tools/encode.py`, `match.c` | the video compressor. `match.dll` is `match.c` compiled for Windows |
| `tools/make_d81.py` | makes the disk image, with its menu |
| `tools/split.py` | arranges the clips so the game can read ahead |
| `tools/decode.py` | turns a clip back into a normal video, to check it |
| `tools/scenes.py` | works out the clips, moves and timings from DirkSimple's `game.lua`. Needs `lupa` |
| `tools/clips.json` | its result |
| `tools/gamedata.py` | turns `clips.json` into `gamedata.inc` |
| `tools/arrows.py` | draws the hint arrows |

If you change the moves or timings, run these, then rebuild the game. (`scenes.py` may list the scenes in a different order each time. That's harmless.)

    python3 tools/scenes.py game.lua tools/clips.json
    python3 tools/gamedata.py tools/clips.json src/gamedata.inc

`game.lua` is `data/games/lair/game.lua` from [DirkSimple](https://github.com/icculus/DirkSimple), commit `d5d75f9`. `clips.inc` lists the clip
numbers for the clip player, and needs changing by hand if clips are added or removed.

## What has and hasn't been tested

Tested, all in Xemu with ROM 920423:

- Started from the disk image, with the clips in their folder, the self-playing mode gets through all 37 rooms in disc order.
- About 130 deaths, in both room orders, lead back to the right place.
- With the real video, the screen matches the original clips pixel for pixel in the nine rooms checked. The two tests above used stand-in clips
  of the same size as the real ones.
- Slower SD cards, using a copy of Xemu changed to slow its reading down. This is how long the game spent waiting for pictures, playing itself
  through to the dragon's lair, which takes about ten minutes. The speeds are what the speed test reports:

  | Card | Waiting |
  |---|---|
  | 1,460 KB a second | none |
  | 1,210 KB a second | 9 seconds |

Not tested:

- A real MEGA65, or how fast a real SD card is
- NTSC, beyond a brief look at an early version
- Making the clips on Windows itself. It was tested with Windows versions of everything, but under Wine on Linux
- Making the clips on a Mac, or with any other copy of the video

## Licence

Public domain, under the [Unlicense](LICENSE): do what you like with it. Two exceptions: the game data adapted from DirkSimple is under the
[zlib licence](LICENSES/DirkSimple.txt), and Dragon's Lair itself belongs to its owners. [CREDITS.md](CREDITS.md) has the details.
