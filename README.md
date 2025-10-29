# OpenWRT Custom Build System

Система сборки кастомных образов OpenWRT с поддержкой:
- **AmneziaWG** VPN
- **Zapret** (обход DPI-блокировок)
- Поддержка нескольких устройств через конфигурационные файлы
- Автоматическое применение патчей без изменения upstream кода

## Структура проекта

```
.
├── vendor/                # Внешние зависимости (git submodules)
│   ├── openwrt/           # Submodule OpenWRT v24.10.4
│   ├── amneziawg/         # Submodule AmneziaWG пакета
│   └── zapret/            # Submodule Zapret v71
├── patches/               # Патчи и DTS файлы
│   ├── mediatek/
│   │   ├── 001-add-uboost-3000.patch
│   │   └── dts/
│   │       └── mt7981b-uboost-3000.dts
│   └── README.md
├── configs/               # Конфигурации для устройств
│   ├── config-uboost-1800
│   └── config-uboost-3000
├── files/                 # Кастомные файлы для прошивки
├── Dockerfile             # Docker образ для сборки
├── Makefile               # Автоматизация сборки
└── .config                # Конфигурация по умолчанию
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
make run DEVICE=uboost-3000

# С дефолтным .config
make run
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
make help          # Показать справку
make build         # Собрать Docker образ
make run           # Собрать OpenWRT с .config
make shell         # Открыть shell в контейнере
make clean         # Удалить Docker образ
make uboost-1800   # Собрать для Uboost 1800
make uboost-3000   # Собрать для Uboost 3000
```

### Выбор конфигурации

#### Способ 1: Именованные цели
```bash
make uboost-3000
```

#### Способ 2: Переменная DEVICE
```bash
make run DEVICE=uboost-3000
```

#### Способ 3: Дефолтный .config
```bash
make run
```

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

После успешной сборки образы находятся в:
```
openwrt/bin/targets/mediatek/filogic/
├── openwrt-*-sysupgrade.bin    # Для обновления
└── openwrt-*-factory.bin       # Для первой установки
```

## Переменные окружения

```makefile
DEVICE        # Имя устройства (config-<DEVICE>)
IMAGE_NAME    # Имя Docker образа (owrt-builder)
NOW           # Timestamp для SOURCE_DATE_EPOCH
VERSION       # Версия сборки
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
# Проверьте, что патч создан правильно
cd openwrt
patch -p1 --dry-run < ../patches/mediatek/001-add-uboost-3000.patch
```

### Config file not found
```bash
# Проверьте наличие конфига
ls -la configs/config-uboost-3000

# Или используйте дефолтный
make run
```

### Submodules пустые
```bash
git submodule update --init --recursive
# Все submodules находятся в vendor/
```

## Лицензия

Компоненты проекта используют различные лицензии:
- OpenWRT: GPL-2.0
- AmneziaWG: GPL-2.0
- Zapret: Собственная лицензия

## Полезные ссылки

- [OpenWRT Documentation](https://openwrt.org/docs/start)
- [AmneziaWG](https://github.com/amnezia-vpn/amneziawg-linux-kernel-module)
- [Zapret](https://github.com/bol-van/zapret)
- [MediaTek Filogic Platform](https://openwrt.org/docs/techref/targets/mediatek)
