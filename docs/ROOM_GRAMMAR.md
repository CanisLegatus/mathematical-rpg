# Room grammar
Each biome has 16 ordered functional profiles in `game/world/room_catalogs/`.
A profile supplies preferred dimensions and layout family, floor treatment,
three spawn weights, three maximum counts per floor and accent coverage.
Those dimensions are not fixed room footprints. From them `RoomGeometry`
samples bounded width, height, aspect, compatible outline, cutouts, bays and
protected travel lanes. Loop platforms stay horizontal and long enough for
the parked vehicle; ring chambers keep a path around their central island.
The stage bands are floors 1–3, 4–7, and 8+. The bands control catalog
weights and per-type limits; the seeded world sector dice control how many
catalog chambers and vacant halls are selected. Vacant halls do not contain
furniture or pre-placed encounters.

Each draw normalizes positive weights of profiles whose cap is not exhausted:
`weight / sum(eligible weights)`. Thus weights are relative, not percentages by
themselves, and chances change within a floor when a profile hits its maximum.
A deterministic floor-specific factor (82–118%) changes the initial tickets even
within a band, without enabling excluded types. The rare zero-weight or zero-cap kinds cannot roll in that stage. The exhibition
ignores those restrictions and includes exactly one of each kind, on one connected
map. Its room browser is a test control, not a feature of the regular expedition.

In ordinary expeditions, `ExpeditionTopology` grows a connected, irregular room
skeleton with variable-length, variable-width corridors and some room-level
detours. A separate `CorridorMaze` pass braids the actual walkable tiles:
corridors can unexpectedly connect across a wall field, loop back to the same
aisle, or intersect a newly carved branch to create a secondary junction.
Each connector adds one independent physical loop; existing routes remain,
so a loop can be a faster shortcut or a longer alternate approach. Seeded
ring, switchback and crossroad preferences vary with the biome. Blind alleys
remain one-way branches, and the pass protects room footprints, entrances
and the already carved dead ends. Unfurnished halls are kept sparse and
carry no 2×2 furniture, semantic floor paint, or encounter spawn.

The showcase stays a connected 4×4 gallery with all 16 purposes. Floors and
corridor approaches are laid out before props. A 2×2 fixture cannot cover a
protected lane or obstruct an entrance, and its room remains traversable.
Where used, material patches follow the physical floorplan: a capsule apron,
vehicle bays, platform edge or drainage channel.
Decorative glyphs from the original atlas are not used in the map.

Floor art and the orthographic wall caps are sampled at 128×128; a feature is a
separate 256×256 art object anchored to a 2×2 footprint. Wall caps rotate to
the floor-facing edge without showing a standing facade. The sprite art does
not drive collision. Menu exhibitions have no encounters; the ordinary seeded
expedition uses the room generator and the original encounter/turn code.

## Expedition sector scale

Each sector rolls its own seeded values for furnished chambers, vacant
halls, corridor junctions, local spacing and aspect, hall size, branching,
turns, corridor width, rings, shortcuts, and blind alleys. There are no
whole-sector presets. A site's biome and owning faction are unchanged.
The starting sector only biases the minimum counts for a legible arrival;
its shape, corridors, and other features still come from the same dice.

Rooms and undecorated corridor junctions are interleaved into the same
connected backbone; junctions are not empty rooms. Shortcuts and loops
are carved through the surviving walls as a separate tile pass. Draws can
combine short room connectors with a long crooked axis, or a few
side halls with many loops and unoccupied dead ends. A single vacant
hall, closely spaced halls, a compact maze, and a large wandering complex
are possible combinations of values, not separate generation algorithms.

World gateways and stairs are added after the sector geometry. No other
automatic transition is required to approach a gateway. Catalogue showcases
retain their authored room ordering. Already visited sectors are restored
from their exact saved geometry, including layouts created by older generators.

## Interactive objects
The renderer samples `DungeonMap.is_surface()` for floor/wall joins. The movement
system samples `is_floor()`, which also rejects solid object footprints. A
room prop is a `FieldObject`, registered separately from the wall-only furnishing
sprites. Orthogonal adjacency exposes an interaction button; the object
screen pauses route input and can return to the same player position without
advancing the turn. This draft supports inspection; inventory rewards and
machine effects are not coupled to the UI.

### Doors and shafts

New sectors put horizontal gateways in their boundary walls and internal
doors at suitable narrow room thresholds. A closed door blocks movement
and sight. From an orthogonally adjacent tile the player can open or break
it, or close an open door if its tile is clear. Each action spends a turn.
The leaf swings away from the player on either side of the door. A broken
door stays passable and cannot be closed: the leaf flies forward, bursts into
fragments, and leaves no permanent rubble. A door's state and opening side
persist in the save. Older maps are restored without adding doors or
regenerating visited sectors.

Ladders appear where the world generator connects two depths, not in every
sector. Discovered vertical connections are marked with ↑ and ↓ on the atlas.

### Motion and ambient effects

A click-to-move route preserves one logical turn per cell, including an
interruption at combat or stairs. The first and last visual segments alone
ease at the outer endpoint. Interior tiles and corners keep speed across
frame boundaries and feed the rendered position to the camera. Pan and
pinch cancel the remaining route, finishing the already committed step.

Fixtures and furniture keep a fixed base and collision. Flame, light, fan
rotation, bubbles, steam, pump motion and indicator lights are independent,
time-driven overlays. Effects outside the camera are not redrawn. Inert
props remain still, and opening their interaction screen is free.


## SpaceX: Орбита × Земля

Пятый биом доступен из меню витрин и появляется в процедурном забеге на 9–10-м
этажах первого цикла. Все 16 комнат можно осмотреть в связанной мирной витрине.
На реальных этажах веса и лимиты меняются по мере спуска: на ранних этажах чаще
логистика, сборка и зарядка, на глубоких растёт шанс встретить вычислительный зал
и лаборатории. Реальное расписание первого цикла приводит в биом на глубокой фазе;
ранние веса используются при генерации биома на меньшей глубине, например в тестах.

У отсека есть форма, своя разметка и один отдельный объект на четыре клетки.
Тайлы пола и стен имеют разрешение 128×128. В биоме четыре дополнительных
семейства пола, плавные циклы маяков и вентиляционных индикаторов, отдельные
спрайты объектов 256×256 и текст осмотра каждого. Отдельная сцена осмотра не
выдаёт предметы и не тратит ход.

Проверка с реальным рендером: `godot --path . --script tests/capture_spacex.gd`.

Для записи игрового поля и циклов используйте `godot --fixed-fps 30 --path . --script tests/capture_polish.gd` с рендерером.

## Бобры: Подплотье

Шестой биом в духе Beaver Mayhem, на 11–12-м этажах первого круга обычного
забега. Мирная витрина содержит по одному экземпляру всех 16 комнат: от
шлюза, плотницкой, пристани и таверны до караванного двора, управы, архива
зарубок и машинной водоколёсной. Объекты занимают 2×2 клетки и имеют отдельные
описания осмотра. Свет, вода и кипящая смола анимированы; мирные бобры в
плотницкой, таверне и управе служат декорацией и не блокируют клетки.
Боевые правила и набор боевых противников не менялись.

`tests/capture_beaver.gd` снимает все комнаты в Godot, а
`tests/capture_expedition_layouts.gd` экспортирует фактические клетки
разных сидов обычного забега вместе с достижимым маршрутом до лестницы.

## Лесорубы и Изгои

На первом круге обычного забега «Лесорубы: Вырубка» занимают 13–14-й этажи,
а «Изгои: Гнилая мгла» — 15–16-й. Оба биома доступны сразу как мирные витрины:
по 16 типов комнат с отдельными объектами, осмотром и собственными тайлсетами.

Вырубка оформлена как светлое американское лесное хозяйство: красные
амбарные стены, выбеленные доски, тёплый камень, опилки и светлый грунт.
На Вырубке генератор чаще соединяет цеха широкими грузовыми проходами и
четырёхсторонними перекрёстками. Гнилая мгла чаще разветвляется на узкие кривые
ходы. Существующие ограничения настоящих тупиков, достижимого выхода, размеров
комнат и безопасных зон вокруг объектов остаются в силе.

Туман Изгоев — визуальный слой над полем и под персонажами. Он движется в
мировых координатах, слабее у героя и лестницы, не скрывает навигационные клетки
и не изменяет коллизию, маршрут или боевые правила. В остальных биомах этот слой
выключен. `tests/capture_mists_biomes.gd` снимает обе витрины и движение тумана.
