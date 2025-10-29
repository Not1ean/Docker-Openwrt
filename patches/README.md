# OpenWRT Patches

Эта директория содержит патчи и дополнительные файлы для кастомизации OpenWRT без изменения submodule.

## Структура

```
patches/
├── mediatek/
│   ├── 001-add-uboost-3000.patch  # Патч для добавления поддержки Uboost 3000 в filogic.mk
│   └── dts/
│       └── mt7981b-uboost-3000.dts  # Device Tree для Uboost 3000
└── README.md
```

## Как работает

При запуске `make run` или `make shell`:

1. **Копирование DTS файлов**: Все `.dts` и `.dtsi` файлы из `patches/` копируются в `openwrt/target/linux/mediatek/dts/`

2. **Применение патчей**: Все `.patch` файлы из `patches/` применяются к openwrt submodule с помощью `patch -p1`

3. **Сборка**: Запускается стандартный процесс сборки OpenWRT

## Добавление новых устройств

### 1. Добавьте DTS файл

Создайте файл в `patches/mediatek/dts/<device-name>.dts`:

```dts
/dts-v1/;
#include "mt7981.dtsi"

/ {
    model = "Your Device";
    compatible = "vendor,model", "mediatek,mt7981";
    ...
}
```

### 2. Создайте патч для filogic.mk

Создайте файл `patches/mediatek/00X-add-<device>.patch`:

```diff
--- a/target/linux/mediatek/image/filogic.mk
+++ b/target/linux/mediatek/image/filogic.mk
@@ -XXXX,X +XXXX,XX @@
+define Device/<device-name>
+  DEVICE_VENDOR := Vendor
+  DEVICE_MODEL := Model
+  DEVICE_DTS := mt7981b-<device-name>
+  ...
+endef
+TARGET_DEVICES += <device-name>
```

## Важно

- Патчи применяются **каждый раз** при сборке
- Submodule `openwrt/` **не коммитится** с изменениями
- Все кастомизации должны быть в директории `patches/`
- При обновлении submodule, возможно потребуется обновить патчи

## Текущие устройства

- **Uboost 3000** (MT7981B)
  - DTS: `patches/mediatek/dts/mt7981b-uboost-3000.dts`
  - Patch: `patches/mediatek/001-add-uboost-3000.patch`
  - Supported devices: `tenbay,wr3000k`, `cmcc,wr3000k`, `uboost,3000`
