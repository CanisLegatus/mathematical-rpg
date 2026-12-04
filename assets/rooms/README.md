# Room art
Original dedicated ImageGen art, composed from room-design briefs and the approved
biome references. Sliced and packed for the game, not cropped from dungeon screenshots.

* `<biome>-base.png`: eight columns × four rows of 128×128 cells. The first
  row holds two walls, three floors, stairs and two furnishings. Furnishings
  use a fixed base and now animate as independent local components.
* `<biome>-wallcaps.png`: two 128×128 overhead wall surfaces, straight edge then
  junction cap. The straight cap faces south and rotates with the grid.
* `<biome>.png`: legacy floor motif sheets, four columns × four rows. The
  renderer selects natural materials only, and builds functional markings
  from map geometry rather than stamping glyphs.
* `<biome>-features.png`: sixteen 256×256 transparent objects, four columns ×
  four rows, aligned to game footprints of two by two cells.
* `field_actors.png`: three transparent 128×128 sprites for exploration.

Each of the sixteen motif and feature indices uses the same row-major position
as its catalog entry in `game/world/room_catalogs/<biome>.gd`.

`beaver-worker.png` is a transparent one-cell environmental resident used in
selected Podplotye rooms. It has no collision, turns, or combat behavior.
