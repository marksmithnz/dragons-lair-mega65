# DLV stream format

There are two kinds of file. `C?????.DLV` is a clip, named after its laserdisc frame number. Clips that a room can jump to at any moment, which are
mostly deaths, are cut in two: the `C` file holds the first 256K at most, and `T?????.DLV` the rest.
The game looks for them in the folder `DLAIR` at the top level of the SD card, or at the top level itself if there's no such folder.

All packets start on a 64-byte boundary. Numbers are little-endian. Files are padded to a multiple of 512 bytes, a sector.

A `C` file starts with a header, 64 bytes: `DLV2`, frame count (2), sound samples per frame (2).
Then four 960-byte sound blocks (920 samples used), for frames 0-3.

Then packets. A `T` file has only these:

| Type | Meaning |
|---|---|
| `F` ($46) | a frame |
| `T` ($54) | the clip carries on in the `T` file |
| `E` ($45) | end of film |

Frame packet:

| Offset | Contents |
|---|---|
| 0 | `F`, new-palette flag (1), run count (2), packet length/64 (2), palette offset/64 (2), tile offset/64 (2) |
| 64 | sound for four frames later, 920 signed 8-bit samples, padded to 960 |
| 1024 | tile map, 40x25 16-bit tile numbers, padded to 2048 |
| 3072 | run list: first tile number (2), tile count (2) per run, padded to 64 |
| | palette, if flagged: 256 red, 256 green, 256 blue, nibbles swapped as the VIC-IV wants |
| | new tiles, 64 bytes each, in run-list order |

A tile number is its chip RAM address / 64. The encoder decides where every tile goes, and never overwrites one that
is on screen. Tiles use $10000-$37FFF, except $1F7C0-$1FFFF. The player adds $28000 for every second clip, so the first
frame of a clip never disturbs the picture before it. Palette entry 254 is white and 255 is red in every palette.

The encoder's own output, before `split.py`, isn't cut in two, and has one more type of packet: `P` ($50) skips to the next megabyte.

## How the game keeps them in memory

| Attic RAM | Contents |
|---|---|
| $8000000-$83FFFFF | a ring: the rest of this clip, then the clip that should come next |
| $8400000-$85FFFFF | the `C` files of one room's cut clips, 256K each |
| $8600000-$87FFFFF | the same for another room, so this room and the next are both ready |
