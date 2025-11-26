#!/bin/sh

# DPI Manager for Zapret integration
[ -f /usr/libexec/uboost-api/functions.sh ] && . /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "DPI-Manager" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

set_integration_config() {
    local key="$1"
    local value="$2"
    uci set uboost-integration.config.${key}="${value}" 2>/dev/null
    uci commit uboost-integration 2>/dev/null
}

get_integration_config() {
    local key="$1"
    uci get uboost-integration.config.${key} 2>/dev/null || echo ""
}

enable_dpi() {
    log "Enabling DPI (Zapret) for YouTube..."
    
    # Проверяем согласие на использование DPI
    local dpi_auto_enable=$(get_integration_config dpi_auto_enable)
    if [ "$dpi_auto_enable" != "1" ]; then
        log "DPI auto-enable is disabled in configuration"
        return 1
    fi
    
    # Включаем Zapret
    if [ -f /etc/init.d/zapret ]; then
        /etc/init.d/zapret enable
        /etc/init.d/zapret start
        log "Zapret service started"
    else
        log "Zapret service not found"
        return 1
    fi
    
    # Настраиваем правила для YouTube
    if command -v zapret >/dev/null; then
        zapret enable youtube
        log "YouTube blocking enabled via Zapret"
    fi
    
    set_integration_config dpi_status "enabled"
    return 0
}

disable_dpi() {
    log "Disabling DPI..."
    
    if [ -f /etc/init.d/zapret ]; then
        /etc/init.d/zapret stop
        /etc/init.d/zapret disable
    fi
    
    set_integration_config dpi_status "disabled"
}

check_dpi_status() {
    if [ -f /etc/init.d/zapret ] && /etc/init.d/zapret enabled && /etc/init.d/zapret running; then
        echo "enabled"
    else
        echo "disabled"
    fi
}

case "$1" in
    "enable")
        enable_dpi
        ;;
    "disable")
        disable_dpi
        ;;
    "status")
        check_dpi_status
        ;;
    *)
        echo "Usage: $0 [enable|disable|status]"
        exit 1
        ;;
esac
