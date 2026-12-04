# Exploration biome atlases

These are original assets for the project, covered by the repository license.
They are drawn at native resolution, strictly from above. Use nearest-neighbor
sampling with mipmaps disabled.

Each image is an RGBA atlas, 256 × 32 px. Each frame is 32 × 32 px; atlas row is
always zero.

| Column | Usage | Alpha |
| --- | --- | --- |
| 0 | Main wall (blocked) | Opaque |
| 1 | Alternate wall (blocked) | Opaque |
| 2 | Main floor (walkable) | Opaque |
| 3 | Alternate floor I (walkable) | Opaque |
| 4 | Alternate floor II (walkable) | Opaque |
| 5 | Stair entrance, placed over the floor | Overlay |
| 6 | Light source, placed over a wall | Overlay |
| 7 | Accent, placed over a wall or a blocked alcove | Overlay |

- Starter: outpost masonry, torches, and barrels.
- Salt: cool masonry, crystalline markings, torches, and salt clusters.
- Archive: engraved ochre floors, roots, shelves, lanterns, and fungi.
- Copper: teal industrial panels, vents, blue torches, and valves.

The four checked-in PNGs are the ready-to-use game resources. To regenerate them,
run `python make_atlases.py` from this folder with Pillow installed. This tool is
not required at game runtime.
