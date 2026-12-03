# Реализация First Dungeon 0.1

## Подземелье и ходы

Этаж состоит из комнат разного размера с прямоугольными, срезанными и Г-образными контурами. Случайное остовное дерево соединяет комнаты. Дополнительные рёбра формируют обходные маршруты, а один изолированный от соседних коридоров карман создаёт тупик. Лестница размещается на самой дальней по длине пути клетке от старта. Точки появления противников уникальны и отделены от старта минимум пятью шагами.

Размер, число комнат, плотность, доля дополнительных связей и число противников задаются в `data/dungeon.tres`. При тесной конфигурации генератор увеличивает размер до минимума, необходимого для размещения комнат. Каждый новый этаж выводится из seed забега и его номера.

Ввод игрока запускает ход. Заблокированный шаг не расходует ход. Оба вида скелета пользуются общей логикой обнаружения и преследования. Скелет замечает героя на заданном расстоянии по доступному маршруту, а на следующих ходах приближается к нему. При контакте пошаговое ядро ждёт окончания сражения перед продолжением очереди. Лестница срабатывает после ответных действий противников, если герой выжил. На следующем этаже герой сохраняет характеристики и частично восстанавливает здоровье.

## Бой и опыт

- **Быстрый бой.** Если текущие HP противника укладываются в базовый урон героя, задача сразу открывается поверх карты. Правильный ответ уничтожает противника. Ошибка или тайм-аут вызывают один ответный удар и возвращают управление пошаговому ядру.
- **Полноценный бой.** До начала каждой задачи игрок выбирает атаку, мощную атаку или защиту. Успешная атака гарантированно наносит урон. Выживший противник отвечает. Защита уменьшает его ответный урон и расходует раунд. Ответ на задачу оценивается один раз. Быстрое решение даёт ограниченный бонус к урону или защите.
- **Арифметика.** Сложение, вычитание с неотрицательным ответом, умножение и точное целочисленное деление. Мощная атака повышает сложность. Интеллект ограниченно уменьшает сложность. Ловкость добавляет время до заданного предела. Время считается монотонными часами.
- **Прогрессия.** Опыт начисляется один раз при победе. Избыток опыта переносится на следующий уровень. Максимум здоровья, сила, защита, ловкость и интеллект растут автоматически. С ростом максимума здоровья герой получает соответствующую прибавку к текущему здоровью.

Профили двух скелетов, пороги и коэффициенты вынесены в `data/`. Показатели первого этажа подобраны так, чтобы обычный скелет давал короткое испытание, а усиленный мог потребовать несколько раундов. Рост урона и здоровья противников на более глубоких этажах меняет этот порог.

## Графика ImageGen

Все изображения в `assets/` получены встроенным инструментом ImageGen. Большие оригиналы подготовлены к импорту уменьшением, кадрированием и сохранением альфа-канала у спрайтов. Тайлы и спрайты на карте занимают 32 × 32 пикселя. Максимальный размер боевого фона — 480 × 780 пикселей. Это предварительное художественное направление до отдельного утверждения.

| Файл | Запрос ImageGen |
| --- | --- |
| `hero.png` | Single top-down 2D dungeon game player sprite, armored human adventurer in a petrol-blue hood with short sword, strong readable silhouette, complete figure, centered, occupying 83% of square, true transparent background. Dark medieval fantasy, hand-painted high-resolution pixel-art aesthetic. No text or base. |
| `skeleton.png` | Single top-down 2D dungeon game enemy sprite, bone-white skeleton warrior with chipped blade, readable ivory limbs and skull, complete figure centered occupying 83% of square, transparent background. Dark medieval fantasy hand-painted pixel-art aesthetic. No text or base. |
| `elite.png` | Single top-down 2D dungeon game enemy sprite, heavy armored ivory skeleton warrior, jagged bronze pauldrons and crimson tattered mantle, complete figure centered occupying 83% of square, transparent background, readable silhouette. Dark medieval fantasy hand-painted pixel-art aesthetic. No text. |
| `portrait.png` | Isolated waist-up ivory skeleton warrior with chipped blade, loose rusted chainmail, dramatic chiaroscuro and restrained warm gold rim light, detailed hand-painted medieval dark fantasy illustration, centered within portrait with generous margin, transparent background. Game combat portrait, no text. |
| `portrait_elite.png` | Isolated waist-up undead elite skeleton knight, jagged bronze armor and crimson tattered mantle, riveted greatsword, pale skull, dramatic chiaroscuro and warm red-gold rim light, detailed hand-painted medieval dark fantasy, centered within portrait with margins, transparent background. Game combat portrait, no text. |
| `floor.png` | A single square fully edge-to-edge repeatable tile of moody medieval dungeon floor flagstones, true orthographic overhead map view, subtle muted dark charcoal blue-grey worn texture, low visual contrast, ground only. Readable at 24 pixels. Dark fantasy hand-painted pixel-art aesthetic. No framing, no letters. |
| `wall.png` | A single square fully edge-to-edge repeatable tile of chunky raised dungeon masonry wall blocks seen from strict overhead with a visible cap, muted charcoal slate and blue gray, lighter and clearly distinguishable from dark stone ground, readable at 24 pixels. Dark fantasy hand-painted pixel-art aesthetic. No framing or letters. |
| `stairs.png` | Single square top-down tile of a recessed stone stairway descending into darkness, compact bronze-edged stone steps, isolated on true transparent background. Readable at 24 pixels. Dark medieval fantasy, hand-painted pixel-art aesthetic, no letters. |
| `backdrop.png` | Vertical dark fantasy medieval dungeon environment game combat background with gloomy vaulted stone arches, deep navy charcoal shadows, bronze torchlight along both far edges, atmospheric haze, center kept quiet and dark behind a character portrait. Detailed painterly treatment, no characters, no lettering or interface. |
| `panel.png` | Square dark fantasy RPG interface texture, worn near-black charcoal leather and subtly embossed patinated bronze corner embellishments and thin border, flat orthographic, clean empty center, restrained contrast for white text legibility. Edge to edge fills square. No text, no symbols, no buttons. |
