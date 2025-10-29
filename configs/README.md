# Device Configurations

Эта директория содержит конфигурационные файлы для различных устройств.

## Формат

Конфигурационные файлы имеют формат: `config-<device-name>`

Где `<device-name>` - идентификатор устройства.

## Использование

### Сборка с конкретной конфигурацией

```bash
# Способ 1: Именованная цель
make uboost-3000

# Способ 2: Переменная DEVICE
make run DEVICE=uboost-3000

# Способ 3: Дефолтный .config в корне
make run
```

## Доступные конфигурации

### config-uboost-1800
Конфигурация для устройства Uboost 1800.

**Характеристики:**
- Платформа: TBD
- Пакеты: AmneziaWG, Zapret, базовые утилиты

### config-uboost-3000
Конфигурация для устройства Uboost 3000 (MT7981B).

**Характеристики:**
- Платформа: MediaTek Filogic (MT7981B)
- Target: `CONFIG_TARGET_mediatek_filogic_DEVICE_uboost-3000=y`
- WiFi: MT7915E (kmod-mt7915e)
- Network: 2.5G Ethernet
- Storage: SPI NAND (128k blocks, 2048 pagesize)
- Image size: 49152k

**Основные пакеты:**
- `kmod-amneziawg` - AmneziaWG VPN kernel module
- `amneziawg-tools` - AmneziaWG userspace tools
- `zapret`, `nfqws`, `tpws` - DPI bypass tools
- `kmod-mt7915e` - WiFi driver
- `kmod-mt7981-firmware` - Firmware для MT7981
- `custom-theme` - Кастомная тема
- `curl`, `ipset`, `gzip` - Утилиты

## Создание новой конфигурации

### Шаг 1: Базовая конфигурация

```bash
# Запустите menuconfig
make shell
cd /vendor
make menuconfig
```

### Шаг 2: Сохранение конфигурации

```bash
# Скопируйте .config из openwrt/
cp openwrt/.config configs/config-my-device
```

### Шаг 3: Использование

```bash
make run DEVICE=my-device
```

### Шаг 4: (Опционально) Создайте именованную цель

Добавьте в `Makefile`:
```makefile
my-device:
	$(MAKE) run DEVICE=my-device
```

## Структура конфигурационного файла

```bash
# Целевая платформа
CONFIG_TARGET_<arch>=y
CONFIG_TARGET_<arch>_<subtarget>=y
CONFIG_TARGET_<arch>_<subtarget>_DEVICE_<device>=y

# Драйверы и модули ядра
CONFIG_PACKAGE_kmod-*=y

# Пакеты приложений
CONFIG_PACKAGE_<package-name>=y
```

## Ключевые опции для MT7981B (Uboost 3000)

```bash
# Платформа
CONFIG_TARGET_mediatek=y
CONFIG_TARGET_mediatek_filogic=y
CONFIG_TARGET_mediatek_filogic_DEVICE_uboost-3000=y

# WiFi (обязательно для MT7981)
CONFIG_PACKAGE_kmod-mt7915e=y
CONFIG_PACKAGE_kmod-mt7981-firmware=y
CONFIG_PACKAGE_mt7981-wo-firmware=y

# Ethernet (2.5G поддержка)
CONFIG_PACKAGE_kmod-mtk-eth-soc=y

# Flash (SPI NAND)
CONFIG_PACKAGE_kmod-mtd-nand=y
CONFIG_PACKAGE_kmod-nand-core=y

# Crypto (для VPN)
CONFIG_PACKAGE_kmod-crypto-safexcel=y
```

## Сравнение конфигураций

| Опция | uboost-1800 | uboost-3000 |
|-------|-------------|-------------|
| Architecture | TBD | MediaTek MT7981B |
| WiFi | TBD | MT7915E |
| Ethernet | TBD | 2.5G |
| Flash Type | TBD | SPI NAND |
| Image Size | TBD | 49152k |

## Troubleshooting

### Config file not found
```bash
# Проверьте наличие файла
ls -la configs/config-uboost-3000

# Список доступных конфигов
make help
```

### Конфликт пакетов
Если при сборке возникают конфликты зависимостей:
```bash
# Откройте конфиг и проверьте несовместимые опции
vim configs/config-<device>

# Или пересоздайте через menuconfig
make shell
cd /vendor
make menuconfig
```

### Устройство не отображается в menuconfig
Убедитесь что:
1. DTS файл скопирован в `openwrt/target/linux/mediatek/dts/`
2. Патч для `filogic.mk` применён
3. Выполнены feeds update/install

```bash
make shell
cd /vendor
./scripts/feeds update -a
./scripts/feeds install -a
make menuconfig
```

## Best Practices

1. **Комментируйте изменения**: Добавляйте комментарии в config файлы
2. **Версионируйте**: Коммитьте изменения конфигов в git
3. **Тестируйте**: После изменений проверяйте сборку
4. **Документируйте**: Обновляйте этот README при добавлении новых конфигов
