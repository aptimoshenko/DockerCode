# dockercode

**dockercode** — это лаунчер и Docker-окружение для [OpenCode](https://opencode.ai),
разворачивающее full-stack среду разработки в контейнере. Проект монтируется внутрь
контейнера, все файлы агента остаются у вас на хосте, а окружение (Node.js, Python,
GCC/CMake/Ninja, Git) изолировано в образе.

Два режима работы:

| | Обычный режим | **Safe-mode** (`--safe`) |
| --- | --- | --- |
| Назначение | Повседневная разработка | Конфиденциальные проекты, локальная модель |
| Сеть | bridge / host, доступ к интернету | `--network none` — IP-стека нет вообще |
| Модель | Lemonade на хосте + облачные ключи | Только локальная модель через unix-сокет |
| Пользователь агента | `node` (uid = ваш uid) | непривилегированный `agent` (1001:1001), без sudo |
| Установка пакетов агентом | через `dockercode install` / `upgrade` | запрещена по дизайну |
| Git внутри контейнера | есть | удалён из образа полностью |
| Конфиг OpenCode | проектный `opencode.jsonc` | системный read-only конфиг перебивает проектный |
| Лимиты ресурсов | без ограничений | CPU / RAM / PIDs ограничены |

## Быстрая установка

Требуется Linux/macOS с рабочим Docker (пользователь должен быть в группе `docker`).

```bash
git clone <repo> && cd <repo>

# 1. Установить лаунчер и шаблоны
./install.sh
export PATH="$HOME/.local/bin:$PATH"   # добавьте в .bashrc навсегда

# 2. Собрать базовый образ dev-окружения
docker build \
  --build-arg APP_UID="$(id -u)" \
  --build-arg APP_GID="$(id -g)" \
  -t opencode-dev:2.0.0 .

# 3. (Только для safe-mode) собрать безопасный образ
docker build -t opencode-safe-agent-dev:2.0.0 \
  --build-arg OPENCODE_BASE_IMAGE=opencode-dev:2.0.0 \
  -f Dockerfile.safe .
```

## Быстрый старт

```bash
cd ~/projects/my-app
dockercode                # обычный режим: проект подготовлен, OpenCode запущен
```

Готово. Отсоединиться от UI — `Ctrl+P`, затем `Ctrl+Q`. Вернуться:

```bash
dockercode shell          # bash внутри контейнера (от пользователя node)
```

Конфиденциальный проект с локальной моделью:

```bash
# 1. Релей модели на хосте (в фоне или systemd-юнитом).
#    ВАЖНО: сокет должен лежать в каталоге, доступном демону Docker (например
#    /tmp). $XDG_RUNTIME_DIR (/run/user/<uid>) не подходит: он mode 0700 и
#    скрыт от daemon'а, bind-mount оттуда падает с "bind source path does not
#    exist". nohup + disown — чтобы релей пережил закрытие терминала.
nohup socat UNIX-LISTEN:/tmp/dockercode-lemonade.sock,fork,reuseaddr,mode=600 \
      TCP:127.0.0.1:13305 >/tmp/dockercode-relay.log 2>&1 & disown

# 2. Запуск в safe-mode
cd ~/projects/secret-app
dockercode --safe
```

## Подробное описание работы

### Как устроен запуск

При старте из директории проекта `dockercode`:

1. **Подготовка проекта**: если в корне отсутствуют `Dockerfile`,
   `.dockerignore`, конфиг OpenCode — кладутся шаблоны из
   `~/.config/dockercode/templates/`; правила из шаблона `.gitignore`
   дописываются в проектный `.gitignore` (блок помечается sha256-маркером и
   не дублируется при повторных запусках). Навыки (skills) копируются в
   `.opencode/skills/` без перезаписи существующих.
2. **Имя контейнера** генерируется автоматически:
   `dockercode-<имя-папки>-<hash8>`, где hash — первые 8 символов sha256 от
   абсолютного пути проекта. Два разных проекта никогда не конфликтуют именами,
   а повторный запуск одного проекта попадает в тот же контейнер. Переопределение:
   `--name NAME` или `DOCKERCODE_NAME`. Для совместимости: если над проектом уже
   висит контейнер `opencode-project` со старым лаунчером `oc-docker`, он будет
   подхвачен вместо создания нового.
3. **Монтирования**: проект → `/workspace`; состояние сессий OpenCode →
   отдельная папка `~/.local/share/dockercode/projects/<sha256 пути>` (изолировано
   per-project); `cli.json` и темы из шаблонов → read-only в контейнер.
4. **Модель**: адрес сервера передаётся через `LEMONADE_BASE_URL`
   (по умолчанию `http://host.docker.internal:13305/v1`), id модели —
   `LEMONADE_MODEL_ID`.

### Что происходит в safe-mode

Периметр безопасности строится на сети и правах, а не на запретах команд —
внутри песочницы агент свободен и продуктивен:

- **`--network none`** — у контейнера нет IP-стека, обойти изоляцию через
  DNS/прокси/маршруты невозможно. `host.docker.internal` недоступен.
- **Модель через unix-сокет** — единственный канал к серверу модели. На хосте
  крутится релей `socat UNIX-LISTEN → TCP:127.0.0.1:13305`, сокет монтируется в
  контейнер как `/run/lemonade.sock`, а entrypoint поднимает внутри мост
  `socket → 127.0.0.1:13305` (loopback при `--network none` работает).
- **Права** — агент запускается от пользователя `agent` (uid/gid 1001, без
  пароля, без sudo, не состоит в группе `node`). Он может читать и менять файлы
  проекта (они принадлежат вашему uid), но не может ставить пакеты, править
  системные файлы или конфигурацию образа. Ваш терминал через `dockercode shell`
  в safe-mode — тоже `agent`.
- **Системный конфиг поверх проектного** — `templates/opencode/safe-opencode.json`
  монтируется read-only в `/etc/opencode/opencode.json`. Системный уровень конфига
  OpenCode перебивает проектный: агент не сможет выдать себе веб-доступ,
  отредактировав `opencode.jsonc` в репозитории. В конфиге отключены обновления,
  шеринг, все облачные провайдеры, webfetch/websearch.
- **Образ без git** — `Dockerfile.safe` purгает git целиком. История коммитов и
  работа с репозиторием — только на хосте, руками разработчика. Следствие:
  снапшоты/undo OpenCode в safe-mode не работают, откат изменений на вас.
- **Лимиты ресурсов** — `--cpus`, `--memory`, `--pids-limit`, tmpfs на `/tmp` и
  `~/.cache`, чтобы фоновая сборка confidential-проекта не мешала работе в других
  репозиториях. Настраиваются переменными `DOCKERCODE_SAFE_CPUS` /
  `DOCKERCODE_SAFE_MEMORY` / `DOCKERCODE_SAFE_PIDS` (см. ниже), действуют только
  при создании контейнера.
- **Никаких API-ключей** — переменные окружения облачных провайдеров не
  передаются вообще.

> **Известная проверка (блокер из исследования):** убедитесь, что OpenCode не
> тянет npm-пакеты провайдеров при первом запуске — с `--network none` это
> невозможно. Если тянет — прогрейте кэш на этапе сборки образа
> (`RUN npm i @opencode/ai ...` в `Dockerfile.safe`) или примонтируйте готовый.

## Команды: полный синтаксис

Все команды определяют контейнер текущего проекта по имени/метке, поэтому их
запускают из корня того же проекта. При нестандартном имени добавьте
`--name NAME` или экспортируйте `DOCKERCODE_NAME`.

### `dockercode [start] [--safe] [--name NAME] [-- аргументы...]`

Подготовить проект и запустить контейнер с OpenCode. Без подкоманды `dockercode`
эквивалентен `dockercode start`.

```bash
dockercode                          # обычный запуск из текущей папки проекта
dockercode --safe                   # safe-mode (см. выше про релей socat)
dockercode --name backend           # задать имя контейнера вручную
dockercode start -- --port 8080     # всё после -- пробрасывается команде opencode
```

Аргументы, не распознанные как флаги лаунчера, передаются `opencode` внутри
контейнера (совместимость со старым поведением `oc-docker args...`).

### `dockercode shell`

Интерактивный bash в **запущенном** контейнере — замена
`docker exec -it <name> bash`. Режим определяется автоматически по метке
контейнера:

```bash
dockercode shell
# обычный режим  → вход от node, есть git, сеть, можно всё
# safe-режим     → вход от agent (1001:1001), предупреждение об отсутствии sudo
```

Типичный сценарий: быстро доустановить зависимость и вернуться к агенту:

```bash
dockercode shell
$ npm i -D vitest        # ставится в /workspace, сохранится в проекте
$ exit
```

### `dockercode install <пакет> [пакет...]`

Быстрая установка **системных** apt-пакетов в рабочий контейнер от root — без
per-user sudo в образе:

```bash
dockercode install htop python3-pip cmake
```

Ограничения:
- В safe-mode команда **запрещена** (выводит подсказку редактировать
  `Dockerfile.safe` и пересобрать образ).
- Установленное живёт до пересоздания контейнера. Для постоянства добавьте
  пакет в проектный `Dockerfile` (`USER root → RUN apt-get install → USER node`)
  и пересоберите дочерний образ.

### `dockercode upgrade [--yes|-y]`

Обновить **все** установленные пакеты контейнера до последних доступных версий
(`apt-get update && apt-get upgrade -y` от root). Без `--yes` запрашивает
подтверждение; обновление выполняется неинтерактивно (конфиги пакетов не
перезаписываются промптом):

```bash
dockercode upgrade          # со списком изменений и подтверждением y/N
dockercode upgrade --yes    # без подтверждения (для скриптов)
```

Ограничения — как у `install`: в safe-mode запрещена, изменения живут до
пересоздания контейнера. Чтобы обновления сохранялись между пересборками,
периодически пересобирайте базовый образ (`docker build -t opencode-dev:2.0.0 -f Dockerfile .`).

### `dockercode status`

Состояние контейнера проекта: имя, статус, образ, режим (`normal`/`safe`):

```bash
dockercode status
# NAMES                        STATUS         IMAGE                      MODE
# dockercode-my-app-821d81fa   Up 5 minutes   opencode-dev:2.0.0         normal
```

### `dockercode logs [-f]`

Вывод логов агента; `-f` — режим follow:

```bash
dockercode logs          # весь лог
dockercode logs -f       # смотреть вживую
```

### `dockercode stop`

Остановить контейнер, сохранив его (можно вернуть позже). Если вы отсоединились
от UI (`Ctrl+P Ctrl+Q`), вернуться к сессии можно и без остановки:
`docker attach dockercode-<proj>-<hash>`.

```bash
dockercode stop
```

### `dockercode clean`

Удалить контейнер (даже запущенный, аналог `docker rm -f`). Состояние сессий в
`~/.local/share/dockercode/projects/` сохраняется; файлы проекта — тем более.

```bash
dockercode stop && dockercode clean   # полный цикл перед пересозданием
```

## Переменные окружения

| Переменная | По умолчанию | Описание |
| --- | --- | --- |
| `DOCKERCODE_IMAGE` | `opencode-dev:2.0.0` | Тег обычного образа |
| `DOCKERCODE_SAFE_IMAGE` | `opencode-safe-agent-dev:2.0.0` | Тег safe-образа |
| `DOCKERCODE_NAME` | авто (`dockercode-<proj>-<hash8>`) | Имя контейнера |
| `DOCKERCODE_NETWORK` | `bridge` | `bridge` \| `desktop` \| `host` (обычный режим) |
| `DOCKERCODE_SAFE_CPUS` | `4` | Лимит CPU в safe-mode |
| `DOCKERCODE_SAFE_MEMORY` | `8g` | Лимит RAM в safe-mode |
| `DOCKERCODE_SAFE_PIDS` | `512` | Лимит процессов в safe-mode |
| `DOCKERCODE_SAFE_CONFIG` | шаблон `safe-opencode.json` | Путь к системному safe-конфигу |
| `LEMONADE_SOCKET` | `/tmp/dockercode-lemonade.sock` | Путь хостового сокета релея (должен быть доступен демону Docker — не `$XDG_RUNTIME_DIR`) |
| `LEMONADE_BASE_URL` | зависит от сети | Адрес модели (обычный режим) |
| `LEMONADE_MODEL_ID` | `Qwen3.8-Flash-Next-GGUF` | Id модели |
| `DOCKERCODE_PASS_MOONSHOT=1` | выкл | Передать `MOONSHOT_API_KEY` (обычный режим) |
| `OPENCODE_DOCKER_TEMPLATE_DIR` | `~/.config/dockercode/templates` | Папка шаблонов |

Старые имена `OPENCODE_DOCKER_*` поддерживаются как алиасы.

### Настройка лимитов ресурсов safe-mode

Лимиты передаются в `docker run` как `--cpus` / `--memory` / `--pids-limit` и
применяются только в safe-mode:

```bash
# временное изменение — переменные перед командой
DOCKERCODE_SAFE_CPUS=2 DOCKERCODE_SAFE_MEMORY=4g DOCKERCODE_SAFE_PIDS=256 \
  dockercode start --safe

# постоянное — добавить в ~/.bashrc / ~/.profile
export DOCKERCODE_SAFE_CPUS=2
export DOCKERCODE_SAFE_MEMORY=4g
```

Форматы значений: CPU — дробное число ядер (`0.5`, `2`, `4`); память — с суффиксом
`k`/`m`/`g` или `unlimited`; PIDs — целое число процессов. Лимиты «зашиваются» в
контейнер при создании, поэтому после изменения значений нужно пересоздать его:
`dockercode stop && dockercode clean && dockercode start --safe`. Проверить
фактические лимиты работающего контейнера: `docker inspect <name> | grep -iE "NanoCpus|Memory|PidsLimit"`.

Если Lemonade на Linux-хосте слушает только `127.0.0.1`, используйте
`DOCKERCODE_NETWORK=host dockercode`; для Docker Desktop —
`DOCKERCODE_NETWORK=desktop dockercode`.

## Шаблоны

Заготовки лежат в `~/.config/dockercode/templates/`
(при установке мигрируют из старой папки `oc-docker`):

| Путь относительно templates/ | Куда попадает |
| --- | --- |
| `docker/Dockerfile` | Корень проекта, если файл отсутствует |
| `docker/.dockerignore` | Корень проекта, если файл отсутствует |
| `git/.gitignore` | Правила добавляются в `.gitignore` проекта |
| `opencode/opencode.jsonc` | Корень проекта, если ещё нет конфига |
| `opencode/cli.json` | `~/.config/opencode/cli.json` в контейнере |
| `opencode/safe-opencode.json` | `/etc/opencode/opencode.json` (ro) в safe-mode |
| `opencode/skills/` | `.opencode/skills/` проекта |
| `opencode/themes/` | `~/.config/opencode/themes/` при каждом запуске |

Существующие файлы не перезаписываются — добавляются только новые.

## Структура репозитория

```
dockercode              лаунчер (устанавливается в ~/.local/bin)
Dockerfile              базовый образ opencode-dev:2.0.0 (пользователи node + agent)
Dockerfile.safe         надстройка opencode-safe-agent-dev:2.0.0 (без git, +socat)
docker-entrypoint.sh    старт: копирование конфигов; в safe-mode — мост сокета
install.sh              установка лаунчера и миграция шаблонов
oc-docker.legacy        предыдущая версия лаунчера (справочно)
templates/              заготовки конфигов и проектных Dockerfile
research.md             исследование архитектуры safe-mode
```

## Возврат к сессии и отладка

- Отсоединение от UI OpenCode: `Ctrl+P`, затем `Ctrl+Q`; возврат —
  `docker attach dockercode-<proj>-<hash>` или `dockercode shell` для bash.
- Контейнер persistent: после `stop` данные сессий и установленные через
  `dockercode install` пакеты сохраняются до `clean`.
- Проверить режим и метки: `docker inspect dockercode-<proj>-<hash>`.

## Миграция с oc-docker

1. `./install.sh` поставит `dockercode` и перенесёт шаблоны из
   `~/.config/oc-docker/templates/`; старый бинарник останется работать.
2. Соберите образ с новым тегом `opencode-dev:2.0.0` (или задайте
   `DOCKERCODE_IMAGE=opencode-dev:1.0.0`).
3. Существующий контейнер `opencode-project` вашего проекта будет подхвачен
   автоматически; новые проекты получают имена `dockercode-*`.
