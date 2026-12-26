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
If you try it, please open an issue and say how it went. There's a [speed test](#check-the-cards-speed-first) to try first.

**The film is not included**, apart from the pictures and short recording above. This repository holds the program, the tools and the documentation. Dragon's Lair is
copyrighted, so you need your own copy of the video, which the tools turn into files for the MEGA65. Please don't share
the converted `.DLV` files either.

This is an unofficial fan project, not connected with or approved by the owners of Dragon's Lair.
See [CREDITS.md](CREDITS.md) for where everything came from and who made it.

## What you need

- The Dragon's Lair video and sound, laid out as for the Daphne emulator: `lair.m2v` and `lair.ogg`
- A PC with Python 3, ffmpeg and gcc, for the one-off conversion
- About 1.3 GB of space for the finished clips, and 3.5 GB more while converting
- Either Xemu and a MEGA65 ROM file, or a MEGA65

## Step 1: get this repository

Click **Code > Download ZIP** on GitHub and unpack it, or:

    git clone https://github.com/marksmithnz/dragons-lair-mega65
    cd dragons-lair-mega65

The game is already built: `sdcard/DLGAME.PRG`.

## Step 2: make the video clips

The conversion has only been run on Linux. On Windows, the simplest way is to install Ubuntu with WSL (`wsl --install`) and
work there. Your C: drive appears as `/mnt/c`.

    sudo apt install python3-numpy python3-opencv ffmpeg gcc
    python3 tools/make_clips.py /path/to/lair.m2v /path/to/lair.ogg

It fills the `sdcard` folder with 389 `.DLV` files: 252 named `C?????.DLV`, and 137 named `T?????.DLV`. Expect it to take several minutes or more, depending on the PC.
If it is stopped, run it again and it carries on. Afterwards you can delete the `work` folder.

If you made clips with the first version of this project, you don't need to convert the film again. Move them to another folder, then run
`python3 tools/split.py tools/clips.json THAT_FOLDER sdcard`.

**Your video must match.** The clips are cut by frame number, so the video has to have the same frames as the one used here:
23.976 frames a second, 640x480, with its first frame being laserdisc frame 151. That is the video whose Daphne frame file
says `151 lair.m2v`. With a different edition, the scenes will start in the wrong places. To check early, make one clip and look at it:

    python3 tools/make_clips.py lair.m2v lair.ogg --only 3561
    python3 tools/decode.py sdcard/C03561.DLV test.mp4

It should start exactly where the burning ropes room begins.

## Step 3a: play it in Xemu

1. Download Xemu from <https://github.lgb.hu/xemu/> and install it. You want its MEGA65 emulator, `xmega65`.
2. Get a MEGA65 ROM file. It is Commodore's copyrighted code with the MEGA65 team's changes, so it can't be included here.
   The [Xemu wiki](https://github.com/lgblgblgb/xemu/wiki/MEGA65-quickstart) explains how to get one. This game was tested with version 920423.
3. Start Xemu once by itself. Let it create its SD-card image, then right-click its window and use
   **SD-card > Re-format SD image**, then **Disks > SD-card > Update files on SD image**, and choose your ROM file.
   Check that you reach the MEGA65's BASIC screen, then close Xemu.
4. On Windows, double-click `play-game.bat`. If Xemu isn't in `C:\Program Files\xemu`, edit the path in that file first.
   On Linux or a Mac, run this from the repository's folder (not tested):

       xmega65 -hdosvirt -hdosdir sdcard -prg sdcard/DLGAME.PRG

There's no need to copy the clips into Xemu's SD-card image: `-hdosdir` lets it read the `sdcard` folder directly.
If Xemu says it can't find its signature on the SD-card image, click OK.

In Xemu, the numeric keypad is a joystick: 8, 2, 4 and 6 to move, 5 to fire.

## Step 3b: play it on a real MEGA65 (not tested yet)

You need a fast microSD card that the MEGA65 has prepared, with at least 1.5 GB free.

### Check the card's speed first

This saves copying 1.3 GB to a card that's too slow. Once the card is prepared (step 1 below), copy just `DLSPEED.PRG` and `SPEED.DAT` to it. They're in the
`sdcard` folder. On the MEGA65, type:

    DLOAD "DLSPEED.PRG",U12
    RUN

It reads 4 MB the way the game does, and tells you the speed:

| Speed | What to expect |
|---|---|
| 1,450 KB a second or more | fast enough |
| 1,200 to 1,450 | short pauses in the busiest scenes |
| less | frequent pauses |

### Set it up

1. **Prepare the card**, if it isn't already the one your MEGA65 uses. Put it in the external slot on the back. Hold **Alt** while
   switching on, choose **SDCard FDisk+Format Utility**, and pick the external slot. **This erases the card.** Use this utility
   rather than formatting the card on a PC. Let it put the system files on. While a card is in the external slot, the MEGA65 ignores the internal one, so the
   new card also needs a ROM file (`MEGA65.ROM`).
2. **Copy the files.** Switch the MEGA65 off, move the card to a PC's card reader, and copy `DLGAME.PRG` and all 389 `.DLV` files to
   the top level of the card, not into a folder. Keep the names as they are. You can also send files over the network with M65Connect or
   `mega65_ftp`, but 1.3 GB may take a long time.
3. **Eject the card properly**, put it back in the MEGA65 and switch on.
4. **Start the game** from the BASIC prompt:

       DLOAD "DLGAME.PRG",U12
       RUN

   `U12` means the SD card itself, not a disk image. `DIR "DL*",U12` should list the game.
5. **When you're done, reset the machine.** The game uses the ROM's memory for pictures.

A joystick works in either port.

What it relies on: the MEGA65's 8 MB of Attic RAM, and a card that can keep up. On average the clips need about 1,100 KB a second,
and the busiest second about 1,600 KB. The game reads ahead to even that out. Nobody has checked yet whether real cards manage it.

| If you see | It means |
|---|---|
| Red flashes in the border | A picture wasn't ready in time: the card is too slow. Try a newer card, or one freshly formatted so the files aren't in pieces |
| A solid red screen | A clip wasn't found. Check that all 389 `.DLV` files are at the top level of the card |
| `FILE NOT FOUND` from `DLOAD` | `DLGAME.PRG` isn't at the top level, or its name changed |

If the card is too slow, `make_clips.py` with `--tol 4.5` makes smaller, blockier clips. Delete the `work/clips` folder first.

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

`watch-clips.bat` (`DLPLAY.PRG`) plays the video clips one after another instead. Its keys: cursor right/left for the next/previous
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

You need the [64tass](https://tass64.sourceforge.net/) assembler:

    64tass --cbm-prg -a src/game.asm -o sdcard/DLGAME.PRG
    64tass --cbm-prg -a src/player.asm -o sdcard/DLPLAY.PRG
    64tass --cbm-prg -a src/speed.asm -o sdcard/DLSPEED.PRG

| File | What it is |
|---|---|
| `src/game.asm` | the game |
| `src/player.asm` | the clip player |
| `src/speed.asm` | the SD card speed test. `sdcard/SPEED.DAT`, which it reads, is 4 MB of zeros |
| `src/gamedata.inc`, `clips.inc`, `arrows.inc` | tables made by the tools |
| `tools/make_clips.py` | runs the whole conversion |
| `tools/encode.py`, `match.c` | the video compressor |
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

- The self-playing mode gets through all 37 rooms in disc order.
- About 130 deaths, in both room orders, lead back to the right place.
- With the real video, the screen matches the original clips pixel for pixel in the nine rooms checked. The two tests above used stand-in clips
  of the same size as the real ones.
- Slower SD cards, using a copy of Xemu changed to slow its reading down. This is how long the game spent waiting for pictures, playing itself
  through to the dragon's lair, which takes about ten minutes. The speeds are what `DLSPEED` reports:

  | Card | Waiting |
  |---|---|
  | 1,460 KB a second | none |
  | 1,210 KB a second | 9 seconds |

Not tested:

- A real MEGA65, or how fast a real SD card is
- NTSC, beyond a brief look at an early version
- Converting on Windows itself or on a Mac, or with any other copy of the video

## Licence

Public domain, under the [Unlicense](LICENSE): do what you like with it. Two exceptions: the game data adapted from DirkSimple is under the
[zlib licence](LICENSES/DirkSimple.txt), and Dragon's Lair itself belongs to its owners. [CREDITS.md](CREDITS.md) has the details.
