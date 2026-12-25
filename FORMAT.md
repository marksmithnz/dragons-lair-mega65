# DLV stream format

All packets start on a 64-byte boundary and never cross a megabyte. Numbers are little-endian.

File header, 64 bytes: `DLV2`, frame count (2), sound samples per frame (2).
Then four 960-byte sound blocks (920 samples used), for frames 0-3.

Then packets:

| Type | Meaning |
|---|---|
| `F` ($46) | a frame |
| `P` ($50) | padding: skip to the next megabyte |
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
