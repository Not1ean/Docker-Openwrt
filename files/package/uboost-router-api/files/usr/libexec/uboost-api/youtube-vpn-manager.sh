#!/bin/sh

# YouTube VPN Manager - ПОЛНОСТЬЮ ИЗОЛИРОВАННЫЙ VPN ДЛЯ YOUTUBE
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "YouTube-VPN-Manager" "$1"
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


configure_youtube_vpn() {
    local provided_config="$1"
    
    log "Configuring YouTube VPN via AmneziaWG..."
    
    # Просто передаем конфиг в новый менеджер
    local result=$(/usr/libexec/uboost-api/amnezia-youtube-setup.sh setup "$provided_config")
    
    if [ $? -eq 0 ]; then
        log "YouTube VPN configured successfully via AmneziaWG"
        echo '{"success": true, "data": {"message": "YouTube VPN configured"}, "error": null}'
    else
        log "YouTube VPN configuration failed"
        echo '{"success": false, "data": null, "error": {"code": "AMNEZIA_SETUP_FAILED", "localized_message": "AmneziaWG setup failed"}}'
    fi
}

enable_youtube_vpn() {
    log "Enabling ISOLATED YouTube VPN routing..."
    
    # Включаем маршрутизацию для изолированного YouTube VPN
    if [ -x "/usr/libexec/uboost-api/youtube-routing.sh" ]; then
        /usr/libexec/uboost-api/youtube-routing.sh setup
    fi
    
    set_integration_config youtube_vpn_status "enabled"
    log "ISOLATED YouTube VPN enabled"
}

check_youtube_vpn_status() {
    local status=$(get_integration_config youtube_vpn_status)
    if [ -n "$status" ]; then
        echo "$status"
    else
        echo "disabled"
    fi
}

# Функция для автоматической настройки при первом включении
setup_first_boot_youtube() {
    log "Setting up ISOLATED YouTube VPN on first boot..."
    
    # Генерируем device_id если его нет
    local device_id=$(get_config_value user_id)
    if [ -z "$device_id" ]; then
        log "Generating device ID for first boot..."
        local new_device_id=$(generate_uuid)
        set_config_value user_id "$new_device_id"
        device_id="$new_device_id"
    fi
    
    # Создаем временную заявку для получения анонимного ключа
    local temp_public_request_id=$(generate_uuid)
    set_config_value public_request_id "$temp_public_request_id"
    set_config_value registration_status "anonymous"
    
    # Настраиваем YouTube VPN
    configure_youtube_vpn
    
    if [ $? -eq 0 ]; then
        log "First boot ISOLATED YouTube VPN setup completed successfully"
        return 0
    else
        log "First boot ISOLATED YouTube VPN setup failed"
        return 1
    fi
}

# ОБНОВЛЕННАЯ ОБРАБОТКА АРГУМЕНТОВ
case "$1" in
    "configure")
        # Поддерживаем передачу конфигурации через stdin или второй параметр
        local config_data=""
        if [ -n "$2" ]; then
            config_data="$2"
        elif ! tty -s && [ ! -t 0 ]; then
            # Читаем из stdin если есть данные
            config_data=$(cat)
        fi
        
        configure_youtube_vpn "$config_data"
        ;;
    "enable")
        enable_youtube_vpn  
        ;;
    "status")
        check_youtube_vpn_status
        ;;
    "first-boot")
        setup_first_boot_youtube
        ;;
    *)
        echo "Usage: $0 [configure [config_data]|enable|status|first-boot]"
        echo ""
        echo "Examples:"
        echo "  $0 configure                    # Download config from backend"
        echo "  $0 configure \"[Interface]...\"   # Use provided config"
        echo "  echo \"[Interface]...\" | $0 configure  # Pipe config from stdin"
        exit 1
        ;;
esac
