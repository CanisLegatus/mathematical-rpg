# Разработка и тестирование KRPG

Godot **4.7.2 stable**, GDScript и шаблоны экспорта той же версии. Используется рендерер Compatibility.

## Запустить из исходников

```sh
git clone https://github.com/CanisLegatus/mathematical-rpg.git
cd mathematical-rpg
godot --headless --editor --path . --import
godot --path .
```

Проект также можно открыть в редакторе и запустить клавишей F5. Не коммитьте `.godot/`, установочные файлы, локальные сохранения и ключи подписи.

## Проверить изменения

```sh
godot --headless --path . --script tests/run.gd
godot --headless --path . --script tests/world_expedition.gd
godot --headless --path . --script tests/mentor_home.gd
godot --headless --path . --script tests/combat_medkit.gd
godot --headless --path . --script tests/outpost_foe_combat_ui.gd -- wide
```

Полный список проверок находится в [скрипте CI](tools/release/build-bundles.sh). Для изменений интерфейса также проверяйте игру с графическим рендерером: headless не подтверждает читаемость HUD и плавность анимации. Для изменений сохранения проверяйте «Продолжить экспедицию» на файле из предыдущего релиза, а не только новый забег.

## Сборка

```sh
mkdir -p builds
godot --headless --path . --export-release Linux builds/MathematicalRPG.x86_64
godot --headless --path . --export-debug Android builds/MathematicalRPG-local-debug.apk
```

Для Android нужны JDK 17, Android SDK и указанные в [CI](.github/workflows/release-exploration.yml) инструменты сборки. Локальный отладочный APK не заменяет подписанный MRPG Preview.

**Поддержка релиза:** при выпуске увеличьте `config/version` в `project.godot`, а также `version/name` и `version/code` в `export_presets.cfg`. Обновите ссылки в README и историю версий. GitHub Actions проверит проект, соберёт Linux и подпишет APK. Проверочная сборка без релиза запускается из Actions с `publish=false`.

Не меняйте Android ID `org.mathematicalrpg.explorationpreview`, подпись Preview или путь сохранений при обычном выпуске. Ключ подписи хранится в защищённом окружении CI, не в репозитории. Приёмочная проверка Android: обновить старую версию **без удаления** и продолжить существующую экспедицию.

## Где что лежит

| Путь | Назначение |
| --- | --- |
| `game/world/` | Атлас, генерация, разведка и сохранения |
| `game/turns/` | Ходы на карте, перемещения NPC и вход в бой |
| `game/combat/`, `game/math/` | Правила боя и генерация задач |
| `game/ui/`, `assets/` | Управление, экраны, анимация и ресурсы |
| `data/`, `tests/` | Настройки баланса и проверочные сценарии |

[Документация проекта](docs/README.md) · [Дорожная карта](ROADMAP.md)
