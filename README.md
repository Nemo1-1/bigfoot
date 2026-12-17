# Bigfoot

**Новый чат и продолжение работы** — [состояние на 17 декабря 2026](docs/Состояние.md). Актуальная ветка GitHub — `codex/match-items`. Полная сцена хранится в Roblox Studio.

Асимметричный хоррор на Roblox: 3–6 игроков в ночном лесу, один из них Бигфут. Дизайн-документы лежат в [docs/](docs/INDEX.md).

## Установка (один раз)

1. Roblox Studio, Git, VS Code, [Rokit](https://github.com/rojo-rbx/rokit).
2. В папке проекта: `rokit install` (поставит Rojo, Selene, StyLua, Wally нужных версий).
3. Плагин Rojo в Studio: `rojo plugin install`.

## Работа

В игре два места, у каждого свой файл проекта Rojo:

| Место | Команда | Порт |
|---|---|---|
| Lobby | `rojo serve lobby.project.json --port 34872` | 34872 |
| Match | `rojo serve match.project.json --port 34873` | 34873 |

Откройте нужное место в Studio, нажмите в плагине Rojo «Connect» с тем же портом. Код из `src/` будет сам появляться в Studio.

## Структура

| Папка | Куда попадает в игре |
|---|---|
| `src/shared` | ReplicatedStorage/Shared (меняем только по договорённости) |
| `src/server/Common` | ServerScriptService/ServerCommon |
| `src/server/Lobby`, `src/server/Match` | ServerScriptService/Server |
| `src/client/Common` | StarterPlayerScripts/ClientCommon |
| `src/client/Lobby`, `src/client/Match` | StarterPlayerScripts/Client |
| `assets/` | Модели (Blender, GLB) |
| `docs/` | — (хранилище Obsidian) |

## Проверки

- Формат: `stylua src`
- Линтер: `selene src`

GitHub проверяет оба при каждом push и pull request.
