# Room art
Original dedicated ImageGen art, composed from room-design briefs and the approved
biome references. Sliced and packed for the game, not cropped from dungeon screenshots.

* `<biome>-base.png`: eight columns × four rows of 128×128 cells. The first
  row holds two walls, three floors, stairs and two furnishings. Furnishings
  animate in the same columns across four rows.
* `<biome>.png`: sixteen opaque 128×128 floor motif tiles, four columns × four rows.
* `<biome>-features.png`: sixteen 256×256 transparent objects, four columns ×
  four rows, aligned to game footprints of two by two cells.
* `field_actors.png`: three transparent 128×128 sprites for exploration.

Each of the sixteen motif and feature indices uses the same row-major position
as its catalog entry in `game/world/room_catalogs/<biome>.gd`.
