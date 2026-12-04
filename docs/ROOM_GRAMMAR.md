# Room grammar
Each biome has 16 ordered functional profiles in `game/world/room_catalogs/`.
A profile supplies preferred dimensions and layout family, floor treatment,
three spawn weights, three maximum counts per floor and accent coverage.
Those dimensions are not fixed room footprints. From them `RoomGeometry`
samples bounded width, height, aspect, compatible outline, cutouts, bays and
protected travel lanes. Loop platforms stay horizontal and long enough for
the parked vehicle; ring chambers keep a path around their central island.
The stage bands are floors 1–3, 4–7, and 8+. Counts for furnished semantic
rooms are 7–10, 9–12, and 11–14. An ordinary expedition can add one or two
unfurnished entrance lobbies or empty halls outside that count.

Each draw normalizes positive weights of profiles whose cap is not exhausted:
`weight / sum(eligible weights)`. Thus weights are relative, not percentages by
themselves, and chances change within a floor when a profile hits its maximum.
A deterministic floor-specific factor (82–118%) changes the initial tickets even
within a band, without enabling excluded types. The rare zero-weight or zero-cap kinds cannot roll in that stage. The exhibition
ignores those restrictions and includes exactly one of each kind, on one connected
map. Its room browser is a test control, not a feature of the regular expedition.

Footprints and exits are laid out before props. In an ordinary run,
`ExpeditionTopology` grows non-rectangular room layouts with long and short
legs, protected true dead ends, variable corridor widths and optional
shortcut loops. It chooses between branching, junction-rich, and detour styles.
A lobby or empty hall has no 2×2 furniture, motifs, or encounter spawn. The
showcase still uses its readable 4×4 gallery with all 16 purposes. A 2×2 fixture cannot cover a protected lane or obstruct a
door, and its room remains traversable. Material patches are assigned only
to room floor. Where it has a purpose, painted geometry follows the actual
floorplan: a capsule apron, vehicle bays, platform edge or drainage channel.
Decorative glyphs from the original atlas are not used in the map.

Floor art and the orthographic wall caps are sampled at 128×128; a feature is a
separate 256×256 art object anchored to a 2×2 footprint. Wall caps rotate to
the floor-facing edge without showing a standing facade. The sprite art does
not drive collision. Menu exhibitions have no encounters; the ordinary seeded
expedition uses the room generator and the original encounter/turn code.

## Interactive objects
The renderer samples `DungeonMap.is_surface()` for floor/wall joins. The movement
system samples `is_floor()`, which also rejects solid object footprints. A
room prop is a `FieldObject`, registered separately from the wall-only furnishing
sprites. Orthogonal adjacency exposes an interaction button; the object
screen pauses route input and can return to the same player position without
advancing the turn. This draft supports inspection; inventory rewards and
machine effects are not coupled to the UI.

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
