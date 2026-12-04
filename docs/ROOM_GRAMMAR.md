# Room grammar
Each biome has 16 ordered profiles in `game/world/room_catalogs/`. A profile stores its
Russian name, geometry, width × height, spatial floor motif, three spawn weights,
three maximum counts per floor and an accent coverage percentage. The stage bands
are 1–3, 4–7, and 8+. Floor room count ranges are 7–10, 9–12, and 11–14.

Each draw normalizes positive weights of profiles whose cap is not exhausted:
`weight / sum(eligible weights)`. Thus weights are relative, not percentages by
themselves, and chances change within a floor when a profile hits its maximum.
A deterministic floor-specific factor (82–118%) changes the initial tickets even
within a band, without enabling excluded types. The rare zero-weight or zero-cap kinds cannot roll in that stage. The exhibition
ignores those restrictions and includes exactly one of each kind, on one connected
map. Its room browser is a test control, not a feature of the regular expedition.

Shapes and exits are placed before props. Seeded connections span all rooms
with extra loops, and 2×2 assets reserve four collision cells without blocking
the connecting paths. Floor accents are selected spatially within their own
rooms (axis, rim, pipes, patch and so on) with the profile's accent proportion.
The image sheet is not the collision map.

Base cells and each room-specific floor accent are 128×128; a feature is a single
256×256 art object anchored to a 2×2 footprint. The visual atlas and collider do
not drive each other. Menu exhibitions have no encounters; the ordinary seeded
expedition uses the room generator and the original encounter/turn code.

## Interactive objects
The renderer samples `DungeonMap.is_surface()` for floor/wall joins. The movement
system samples `is_floor()`, which also rejects solid object footprints. A
room prop is a `FieldObject`, registered separately from the wall-only furnishing
sprites. Orthogonal adjacency exposes an interaction button; the object
screen pauses route input and can return to the same player position without
advancing the turn. This draft supports inspection; inventory rewards and
machine effects are not coupled to the UI.

## SpaceX: Орбита × Земля

Пятый биом доступен из меню витрин и появляется в процедурном забеге на 9–10-м
этажах первого цикла. Все 16 комнат можно осмотреть в связанной мирной витрине.
На реальных этажах веса и лимиты меняются по мере спуска: на ранних этажах чаще
логистика, сборка и зарядка, на глубоких растёт шанс встретить вычислительный зал
и лаборатории. Реальное расписание первого цикла приводит в биом на глубокой фазе;
ранние веса используются при генерации биома на меньшей глубине, например в тестах.

У отсека есть форма, своя разметка и один отдельный объект на четыре клетки.
Тайлы пола и стен имеют разрешение 128×128. В биоме четыре дополнительных
семейства пола, четыре кадра маяков и вентиляционных индикаторов, отдельные
спрайты объектов 256×256 и текст осмотра каждого. Отдельная сцена осмотра не
выдаёт предметы и не тратит ход.

Проверка с реальным рендером: `godot --path . --script tests/capture_spacex.gd`.
