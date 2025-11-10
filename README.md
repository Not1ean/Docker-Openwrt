# OpenWRT Custom Build System

Система сборки кастомных образов OpenWRT с поддержкой:
- **AmneziaWG** VPN
- **Zapret** (обход DPI-блокировок)
- **Argon Theme** (современная тема LuCI)
- **Кастомизированный LuCI** (упрощенный веб-интерфейс)
- Поддержка нескольких устройств через конфигурационные файлы
- Автоматическое применение патчей без изменения upstream кода

## Структура проекта

```
.
├── vendor/                    # Внешние зависимости (git submodules)
│   ├── openwrt/               # OpenWRT v24.10.4 (78b23a2)
│   ├── amneziawg/             # AmneziaWG kernel module (ea2bf16)
│   ├── zapret/                # Zapret v71 DPI bypass (02badb3)
│   └── luci-theme-argon/      # Argon theme for LuCI
├── patches/                   # Патчи, DTS файлы, и LuCI оверлеи
│   ├── mediatek/
│   │   ├── 001-add-uboost-3000.patch
│   │   └── dts/
│   │       └── mt7981b-uboost-3000.dts
│   ├── luci/                  # LuCI меню (7 файлов)
│   │   ├── luci-mod-status/   # Скрыто: Firewall, Logs, Processes
│   │   ├── luci-mod-system/   # Скрыто: System, SSH, Startup
│   │   ├── luci-mod-network/  # Скрыто: Switch, Routes
│   │   └── README.md
│   └── README.md
├── configs/                   # Конфигурации устройств
│   ├── config-uboost-1800
│   ├── config-uboost-3000
│   └── README.md
├── files/                     # Кастомные файлы (overlay)
│   ├── etc/config/network
│   └── package/               # Кастомные OpenWRT пакеты (5 штук)
│       ├── custom-theme       # Кастомизация темы Argon
│       ├── uboost-custom-menu
│       ├── uboost-integration
│       ├── uboost-rename
│       └── uboost-router-api
├── output/                    # Артефакты сборки (gitignored)
│   └── mediatek/filogic/      # Собранные образы прошивок
├── logs/                      # Логи сборки (gitignored)
│   ├── build-*.log            # Timestamped логи каждой сборки
│   └── README.md              # Документация по логам
├── .claude/                   # Claude Code настройки
├── .gitignore                 # Исключения git (output/, *.bin, и т.д.)
├── Dockerfile                 # Docker образ для сборки
├── Makefile                   # Система сборки
├── .config                    # Конфигурация по умолчанию
├── CLAUDE.md                  # Инструкции для Claude Code
└── README.md                  # Этот файл
```

## Быстрый старт

### 1. Инициализация submodules

```bash
git submodule update --init --recursive
```

### 2. Сборка Docker образа

```bash
make build
```

### 3. Сборка для конкретного устройства

```bash
# Для Uboost 3000
make uboost-3000

# Для Uboost 1800
make uboost-1800

# С кастомным конфигом
make compile DEVICE=uboost-3000

# С дефолтным .config
make compile
```

### 4. Интерактивный режим

```bash
make shell
# Внутри контейнера:
cd /vendor
make menuconfig    # Настроить конфигурацию
make -j$(nproc)   # Собрать
```

## Использование

### Команды Makefile

```bash
make help            # Показать справку
make build           # Собрать Docker образ
make compile         # Собрать OpenWRT (неинтерактивно)
make compile VERBOSE=1  # Собрать с детальным логированием (V=s)
make run             # Подготовить окружение и открыть интерактивный shell
make shell           # Открыть bare shell в контейнере
make clean           # Удалить Docker образ
make clean-submodule # Очистить OpenWRT submodule
make clean-full      # Полная очистка (включая toolchain и build_dir)
make clean-output    # Очистить директорию с артефактами сборки
make uboost-1800     # Собрать для Uboost 1800
make uboost-3000     # Собрать для Uboost 3000
```

### Выбор конфигурации

#### Способ 1: Именованные цели (рекомендуется)
```bash
make uboost-3000
```

#### Способ 2: Переменная DEVICE
```bash
# Для сборки
make compile DEVICE=uboost-3000

# Для интерактивного shell
make run DEVICE=uboost-3000
```

#### Способ 3: Дефолтный .config
```bash
make compile
```

### Логирование сборки

Все сборки автоматически создают детальные логи в директории `logs/`:

```bash
# Стандартная сборка (краткий вывод)
make uboost-3000

# Детальная сборка (OpenWRT V=s режим)
make uboost-3000 VERBOSE=1

# Просмотр последнего лога
less $(ls -t logs/build-*.log | head -1)

# Поиск ошибок в логе
grep -i "error\|failed" $(ls -t logs/build-*.log | head -1)
```

**Формат логов:** `logs/build-YYYYMMDD-HHMMSS.log`

См. подробную документацию: [logs/README.md](logs/README.md)

## Конфигурации устройств

### Создание новой конфигурации

1. Создайте файл `configs/config-<device-name>`:
```bash
cp .config configs/config-my-device
```

2. Используйте:
```bash
make run DEVICE=my-device
```

### Текущие конфигурации

- **config-uboost-1800**: Конфигурация для Uboost 1800
- **config-uboost-3000**: Конфигурация для Uboost 3000 (MT7981B)
  - Target: mediatek/filogic
  - WiFi: MT7915E
  - Packages: AmneziaWG, Zapret, custom themes

## Патчи и кастомизация

### Добавление нового устройства

См. подробную документацию в [`patches/README.md`](patches/README.md)

**Кратко:**

1. Создайте DTS файл: `patches/mediatek/dts/<device>.dts`
2. Создайте патч: `patches/mediatek/00X-add-<device>.patch`
3. Патчи применяются автоматически при сборке

### Как работают патчи

При каждом запуске `make run` или `make shell`:
1. ✅ Копируются DTS файлы в `openwrt/target/linux/mediatek/dts/`
2. ✅ Применяются все `.patch` файлы из `patches/`
3. ✅ Submodule остаётся чистым (без изменений)

## Компоненты

### AmneziaWG
- Версия VPN протокола с обфускацией
- Монтируется через Docker volume
- Пакет: `kmod-amneziawg`, `amneziawg-tools`

### Zapret
- Инструмент обхода DPI
- Копируется в пакеты OpenWRT при сборке
- Компоненты: nfqws, tpws, mdig, ip2net

### Custom Files
- Директория `files/` содержит кастомные конфиги
- Копируются в образ через `rsync`
- Пример: `files/etc/config/network`

## Результаты сборки

После успешной сборки артефакты **автоматически копируются** в директорию `output/`:

```
output/
└── mediatek/filogic/
    ├── openwrt-mediatek-filogic-<device>-squashfs-sysupgrade.bin    # Для обновления
    ├── openwrt-mediatek-filogic-<device>-squashfs-factory.bin       # Для первой установки
    ├── sha256sums                                                    # Контрольные суммы
    ├── openwrt-mediatek-filogic-<device>.manifest                   # Список пакетов
    └── packages/                                                     # Собранные .ipk пакеты
```

**Важно**: Директория `output/` исключена из git (в `.gitignore`), поэтому собранные образы не попадут в репозиторий.

Пример для Uboost 3000:
- `output/mediatek/filogic/openwrt-mediatek-filogic-uboost-3000-squashfs-sysupgrade.bin`
- `output/mediatek/filogic/openwrt-mediatek-filogic-uboost-3000-squashfs-factory.bin`

### Очистка артефактов

```bash
# Удалить все собранные образы
make clean-output
```

## Переменные окружения

### Makefile переменные
```makefile
DEVICE              # Имя устройства для config-<DEVICE> (опционально)
IMAGE_NAME          # Имя Docker образа (owrt-builder)
CONTAINER_NAME      # Имя контейнера (owrt-builder)
WORKDIR             # Рабочая директория OpenWRT
AWGDIR              # Директория AmneziaWG
ZAPRETDIR           # Директория Zapret
PATCHDIR            # Директория с патчами
CONFIGDIR           # Директория с конфигами
OUTPUTDIR           # Директория для артефактов сборки (output/)
```

### Docker build переменные
```bash
SOURCE_DATE_EPOCH=<timestamp>      # Для воспроизводимых сборок
REVISION=custom                     # Метка ревизии
VERSION=250511-r71                  # Версия сборки
FORCE_UNSAFE_CONFIGURE=1            # Для сборки от non-root
```

## Требования

- Docker
- Make
- Git
- rsync
- sudo (для копирования файлов в submodule)

## Troubleshooting

### Патч не применяется
```bash
# Проверьте правильность патча
cd vendor/openwrt
patch -p1 --dry-run < ../../patches/mediatek/001-add-uboost-3000.patch

# Если патч устарел после обновления submodule, создайте новый
cd vendor/openwrt
# Внесите изменения вручную
git diff > ../../patches/mediatek/001-add-uboost-3000.patch
git reset --hard HEAD
```

### Config file not found
```bash
# Проверьте наличие конфига
ls -la configs/config-uboost-3000

# Список доступных конфигов
make help

# Используйте дефолтный .config
make run
```

### Submodules пустые или устаревшие
```bash
# Инициализация всех submodules
git submodule update --init --recursive

# Обновление до последних версий
git submodule update --remote --merge

# Проверка статуса
git submodule status
```

### Submodule в dirty состоянии
```bash
# Очистка OpenWRT submodule
make clean-submodule

# Ручная очистка
cd vendor/openwrt && git reset --hard HEAD && git clean -fd
```

### Docker permission denied
```bash
# Убедитесь что пользователь в группе docker
sudo usermod -aG docker $USER
newgrp docker

# Или запускайте с sudo
sudo make build
sudo make run
```

### Сборка падает с ошибками компиляции
```bash
# Проверьте лог последней сборки
less $(ls -t logs/build-*.log | head -1)

# Найдите ошибки в логе
grep -A10 "error:\|ERROR:" $(ls -t logs/build-*.log | head -1)

# Пересоберите с детальным логированием
make clean-submodule
make uboost-3000 VERBOSE=1

# Очистите и пересоберите Docker образ
make clean
make build

# Запустите shell для отладки
make shell
cd /vendor
make V=s  # Verbose output
```

## Лицензия

Компоненты проекта используют различные лицензии:
- OpenWRT: GPL-2.0
- AmneziaWG: GPL-2.0
- Zapret: Собственная лицензия

## Дополнительная информация

### Версии компонентов
- **OpenWRT**: v24.10.4 (commit: 78b23a2)
- **AmneziaWG**: master (commit: ea2bf16)
- **Zapret**: v71 (commit: 02badb3)

### Размеры образов
- Uboost 3000: ~49 MB (kernel + rootfs squashfs)
- Image size limit: 49152k (настраивается в конфиге)

### Поддерживаемые устройства
1. **Uboost 3000** - MT7981B SoC, 2.5G Ethernet, MT7915E WiFi
2. **Uboost 1800** - базовая конфигурация

## Полезные ссылки

### Документация
- [OpenWRT Documentation](https://openwrt.org/docs/start)
- [OpenWRT Build System](https://openwrt.org/docs/guide-developer/build-system/start)
- [MediaTek Filogic Platform](https://openwrt.org/docs/techref/targets/mediatek)
- [Device Tree Reference](https://www.kernel.org/doc/Documentation/devicetree/)

### Компоненты проекта
- [AmneziaWG Linux Kernel Module](https://github.com/amnezia-vpn/amneziawg-linux-kernel-module)
- [Zapret DPI Bypass](https://github.com/bol-van/zapret)
- [MT7981 Datasheet](https://www.mediatek.com/products/home-networking/mediatek-filogic-820)

### Сообщество
- [OpenWRT Forum](https://forum.openwrt.org/)
- [OpenWRT Wiki](https://openwrt.org/)

## CI/CD и автоматические релизы

### GitHub Actions

Проект поддерживает автоматическую сборку прошивок через GitHub Actions. При создании тега, система автоматически соберет все устройства и опубликует готовые образы в GitHub Releases.

### Создание релиза

**Автоматический релиз (рекомендуется):**

```bash
# Создайте и запушьте тег
git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions автоматически:
1. Соберет прошивки для всех устройств (параллельно)
2. Создаст релиз с тегом `v1.0.0`
3. Загрузит все `.bin` файлы и checksums в релиз

**Ручной запуск:**

1. Перейдите в **Actions** → **Build OpenWRT Firmware**
2. Нажмите **Run workflow**
3. Введите имя тега (например, `v1.0.1`)
4. Нажмите **Run workflow**

### Артефакты релиза

Каждый релиз содержит:

**Прошивки для всех устройств:**
- `openwrt-mediatek-filogic-uboost-1800-squashfs-factory.bin`
- `openwrt-mediatek-filogic-uboost-1800-squashfs-sysupgrade.bin`
- `openwrt-mediatek-filogic-uboost-3000-squashfs-factory.bin`
- `openwrt-mediatek-filogic-uboost-3000-squashfs-sysupgrade.bin`

**Контрольные суммы:**
- `sha256sums-uboost-1800.txt` - для каждого устройства отдельно
- `sha256sums-uboost-3000.txt`
- `sha256sums-all.txt` - общий файл для всех прошивок

**Build logs** доступны как артефакты workflow (хранятся 30 дней)

### Версионирование

Рекомендуется использовать [Semantic Versioning](https://semver.org/):

```bash
v1.0.0    # Major release (первый полноценный релиз)
v1.1.0    # Minor update (новые функции)
v1.1.1    # Patch release (исправления багов)
v1.2.0-rc1 # Release candidate (предрелизная версия)
```

### Подробности

См. полную документацию: [.github/workflows/README.md](.github/workflows/README.md)
