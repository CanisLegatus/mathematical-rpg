"""Generate top-down wall atlas entries for all N/E/S/W edge masks."""
from pathlib import Path
from PIL import Image

SIZE = 128
# Each tile is row-major by its bit mask (N=1, E=2, S=4, W=8).
ATLAS_DIR = Path(__file__).resolve().parents[2] / "assets" / "rooms"
SOURCE_DEPTH = 13
SPECIAL_DEPTH = {"beaver": 28, "outcast": 22}


def oriented(x, y, side):
    """Map edge depth for this side to the south-facing strip on the source."""
    return ((x, 127 - y), (127 - y, x), (x, y), (y, 127 - x))[side]


def bake(path):
    art = Image.open(path).convert("RGB")
    assert art.size == (2 * SIZE, SIZE)
    raw = art.load()
    depth_limit = SPECIAL_DEPTH.get(path.name.split("-")[0], SOURCE_DEPTH)
    atlas = Image.new("RGB", (4 * SIZE, 4 * SIZE))
    dest = atlas.load()
    for mask in range(16):
        for y in range(SIZE):
            for x in range(SIZE):
                distances = (y, 127 - x, 127 - y, x)
                sides = [i for i in range(4) if mask & (1 << i) and distances[i] < depth_limit]
                base = raw[x + SIZE, y]
                px = base
                if sides:
                    # At a corner, the nearer edge wins; at the miter use the
                    # average so the two rims join, not brighten or erase each other.
                    depth = min(distances[i] for i in sides)
                    changes = []
                    for i in sides:
                        if distances[i] != depth:
                            continue
                        u, v = oriented(x, y, i)
                        rim = raw[u, v]
                        if depth_limit == SOURCE_DEPTH:
                            neutral = raw[u + SIZE, v]
                            changes.append(tuple(a - b for a, b in zip(rim, neutral)))
                        else:
                            # Beaver and outcast have different base painting in
                            # the two source cells. Crossfade their rim material.
                            weight = min(1.0, (depth_limit - depth) / 8.0)
                            changes.append(tuple((a - b) * weight for a, b in zip(rim, base)))
                    px = tuple(max(0, min(255, round(base[c] + sum(t[c] for t in changes) / len(changes))))
                               for c in range(3))
                dest[x + SIZE * (mask % 4), y + SIZE * (mask // 4)] = px
    atlas.save(path.with_name(path.name.replace("-wallcaps", "-walljoins")), optimize=True)


if __name__ == "__main__":
    for source in sorted(ATLAS_DIR.glob("*-wallcaps.png")):
        bake(source)
