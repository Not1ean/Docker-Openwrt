#!/bin/sh

# UBoost Firmware Update Script
# Реальная логика обновления прошивки

. /usr/libexec/uboost-api/functions.sh

BACKUP_DIR="/etc/uboost-update-backup"
UPDATE_DIR="/tmp/uboost-update"
FIRMWARE_FILE="$UPDATE_DIR/firmware.bin"

log() {
    logger -t "UBoost-FirmwareUpdate" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >&2
}

# Скачивание прошивки
download_firmware() {
    local download_url="$1"
    
    if [ -z "$download_url" ]; then
        log "❌ No download URL provided"
        return 1
    fi
    
    log "Downloading firmware from: $download_url"
    
    mkdir -p "$UPDATE_DIR"
    
    # Скачиваем прошивку
    if ! wget -O "$FIRMWARE_FILE" "$download_url" 2>/dev/null; then
        log "❌ Failed to download firmware"
        return 1
    fi
    
    # Проверяем что файл не пустой
    if [ ! -s "$FIRMWARE_FILE" ]; then
        log "❌ Downloaded file is empty"
        return 1
    fi
    
    log "✓ Firmware downloaded: $(ls -lh "$FIRMWARE_FILE")"
    return 0
}

# Проверка целостности прошивки
validate_firmware() {
    log "Validating firmware..."
    
    if [ ! -f "$FIRMWARE_FILE" ]; then
        log "❌ Firmware file not found"
        return 1
    fi
    
    # Проверяем что это валидная прошивка OpenWrt
    if ! sysupgrade -c "$FIRMWARE_FILE" >/dev/null 2>&1; then
        log "❌ Firmware validation failed - not a valid OpenWrt image"
        return 1
    fi
    
    # Проверяем подпись если есть
    if [ -f "${FIRMWARE_FILE}.sig" ]; then
        if ! usign -V -p /etc/opkg/keys -m "$FIRMWARE_FILE" 2>/dev/null; then
            log "❌ Firmware signature verification failed"
            return 1
        fi
        log "✓ Firmware signature verified"
    fi
    
    log "✓ Firmware validation passed"
    return 0
}

# Автоматическая установка прошивки
install_firmware() {
    log "Starting automatic firmware installation..."
    
    if [ ! -f "$FIRMWARE_FILE" ]; then
        log "❌ Firmware file not found for installation"
        return 1
    fi
    
    log "Installing firmware: $(ls -lh "$FIRMWARE_FILE")"
    
    # 🔥 КРИТИЧЕСКОЕ ИЗМЕНЕНИЕ: Устанавливаем с сохранением конфигов и форсированием
    # -n = сохранять конфиги (противоположно тому что было)
    # -f = форсировать установку даже если версия такая же
    log "Executing: sysupgrade -n -F \"$FIRMWARE_FILE\""
    
    if sysupgrade -n -f "$FIRMWARE_FILE"; then
        log "✅ Firmware installation initiated successfully"
        log "⚠️ Router will reboot automatically"
        return 0
    else
        log "❌ Firmware installation failed"
        return 1
    fi
}

# Полный процесс обновления (скачивание + установка)
perform_full_update() {
    local download_url="$1"
    
    log "Starting complete firmware update process..."
    
    # Фаза 1: Скачивание
    if ! download_firmware "$download_url"; then
        log "❌ Firmware download failed"
        return 1
    fi
    
    # Фаза 2: Валидация
    if ! validate_firmware; then
        log "❌ Firmware validation failed"
        return 1
    fi
    
    # Фаза 3: Установка
    if ! install_firmware; then
        log "❌ Firmware installation failed"
        return 1
    fi
    
    return 0
}

# Очистка временных файлов
cleanup() {
    rm -rf "$UPDATE_DIR"
    log "Cleaned up temporary files"
}

case "$1" in
    "update")
        perform_full_update "$2"
        ;;
    "download-only")
        download_firmware "$2"
        ;;
    "install-only")
        install_firmware
        ;;
    "validate")
        validate_firmware
        ;;
    "cleanup")
        cleanup
        ;;
    *)
        echo "Usage: $0 [update URL|download-only URL|install-only|backup|restore|validate|cleanup]"
        exit 1
        ;;
esac
