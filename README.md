# OpenCode в проекте

Заготовки находятся в ~/.config/oc-docker/templates/.

| Путь относительно templates/ | Куда попадает |
| --- | --- |
| docker/Dockerfile | Корень проекта, если файл отсутствует |
| docker/.dockerignore | Корень проекта, если файл отсутствует |
| git/.gitignore | Правила добавляются в .gitignore проекта |
| opencode/opencode.jsonc | Корень проекта, если ещё нет проектного конфига |
| opencode/cli.json | ~/.config/opencode/cli.json внутри контейнера |
| opencode/skills/ | .opencode/skills/ проекта, со всеми вложенными файлами |
| opencode/themes/ | ~/.config/opencode/themes/ внутри контейнера при каждом запуске |

Навыки копируются целиком, включая scripts, схемы, лицензии и node_modules.
Существующие файлы навыков в проекте сохраняются. Новые добавляются.
Тема выбирается через /themes или через theme.name в cli.json.
Для muted-slate.json имя темы равно muted-slate.

В архиве есть примеры конфигов и пустые папки skills и themes.
Твои настройки, тема и навык docx будут взяты из уже подготовленной папки
на Ubuntu. Приложенный вывод tree содержит только имена файлов.

## Установка и обновление

Выполни из распакованного каталога обычным пользователем, у которого
работает Docker.

```bash
./install.sh
docker build \
  --build-arg APP_UID="$(id -u)" \
  --build-arg APP_GID="$(id -g)" \
  -t opencode-dev:1.0.0 .
export PATH="$HOME/.local/bin:$PATH"
```

Установщик сохраняет существующие заготовки в новой структуре.
Для отсутствующих конфигов он использует старые заготовки из корня
templates, если они есть, или примеры из архива. Отсутствующую .dockerignore
он добавляет автоматически. Обычный tree скрывает этот файл, для проверки
используй tree -a.

При переходе с предыдущего архива пересобери базовый образ.
Основной Dockerfile архива создаёт opencode-dev:1.0.0 со всеми инструментами.
templates/docker/Dockerfile наследует этот образ и служит для дополнительных
зависимостей конкретного проекта.

## Запуск

```bash
cd ~/projects/my-project
oc-docker
```

Команда добавляет отсутствующие файлы и запускает OpenCode.
Проект подключён в контейнер как /workspace, поэтому созданные файлы
остаются на Ubuntu. `oc-docker --init` выполняет только подготовку проекта.

База содержит Node.js/npm, Python с venv, Git, curl, jq, ripgrep, unzip,
GCC/G++, Make, CMake, Ninja и pkg-config. Для дополнительных системных пакетов
отредактируй проектный Dockerfile и выполни:

```bash
docker build -t opencode-my-project:2 .
OPENCODE_DOCKER_IMAGE=opencode-my-project:2 oc-docker
```

Проектная .dockerignore исключает все файлы из контекста сборки. Если
потребуется COPY, добавь разрешающие правила для нужных файлов.

## Подключение модели

Пример конфига использует Lemonade и переменные, которые передаёт скрипт.
По умолчанию адрес равен http://host.docker.internal:13305/v1, модель
Qwen3.8-Flash-Next-GGUF. Другие значения задаются через LEMONADE_BASE_URL и
LEMONADE_MODEL_ID.

Если на Docker Engine под Linux Lemonade слушает только 127.0.0.1, выполни:

```bash
OPENCODE_DOCKER_NETWORK=host oc-docker
```

Для Docker Desktop используй `OPENCODE_DOCKER_NETWORK=desktop oc-docker`.
Настройки адреса действуют на конфиги со ссылкой {env:LEMONADE_BASE_URL}.

Для передачи ключа Moonshot экспортируй MOONSHOT_API_KEY и запусти
`OPENCODE_DOCKER_PASS_MOONSHOT=1 oc-docker`. В проектном конфиге укажи
{env:MOONSHOT_API_KEY} в settings.apiKey соответствующего провайдера.

Данные сессий сохраняются под ~/.local/share/opencode-docker/projects/
отдельно для каждого абсолютного пути проекта. При заданном XDG_DATA_HOME
используется этот каталог. Заготовки можно перенести через
OPENCODE_DOCKER_TEMPLATE_DIR.

## Git

Шаблон templates/git/.gitignore исключает локальные настройки OpenCode,
навыки, темы и служебное окружение Docker. Dockerfile и .gitignore
остаются доступными для коммита. Правило /docker/ исключает папку docker
в корне проекта целиком.

Правила добавляются в существующий .gitignore с сохранением его содержимого.
Повторный запуск с тем же шаблоном не дублирует блок. При изменении шаблона
новый блок добавится в конец файла. Чтобы отменить старое исключение,
добавь в шаблон правило с ! или удали старое правило из проектного файла.
Существующий пользовательский шаблон установщик сохраняет.

Gitignore влияет на ещё не отслеживаемые файлы. Уже добавленные в Git файлы
останутся в индексе. Скрипт не изменяет индекс автоматически.
[Документация Git](https://git-scm.com/docs/gitignore)

## Возврат в контейнер

Контейнер сохраняется после остановки. Для каждого проекта задавай своё
имя через OPENCODE_DOCKER_NAME, например
OPENCODE_DOCKER_NAME=opencode-my-project oc-docker.
По умолчанию используется имя opencode-project.

Отсоединение от работающего OpenCode — Ctrl+P, затем Ctrl+Q.
Возврат к работающему контейнеру — docker attach opencode-my-project.
Запуск остановленного — docker start -ai opencode-my-project.

Повторный oc-docker создаёт новый контейнер и выдаст ошибку при занятом
имени. Обновление образа применяется к новым контейнерам.

Если ранее созданный проектный Dockerfile использует opencode-dev:2,
при сборке дочернего образа передай
--build-arg OPENCODE_BASE_IMAGE=opencode-dev:1.0.0 или обнови его ARG.
