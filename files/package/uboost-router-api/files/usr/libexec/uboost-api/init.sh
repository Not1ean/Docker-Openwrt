#!/bin/sh

# Скрипт инициализации Uboost API
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "UBoost-Init" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

first_boot_setup() {
    log "Performing first boot setup..."
    
     # ДИНАМИЧЕСКАЯ ОЧИСТКА И СОЗДАНИЕ ФАЕРВОЛА
    log "First boot: Resetting firewall completely..."
    /usr/libexec/uboost-api/firewall-cleaner.sh first-boot
    
    # Генерируем user_id если его нет
    USER_ID=$(get_config_value user_id)
    if [ -z "$USER_ID" ]; then
        log "Generating new user ID..."
        NEW_UID=$(generate_uuid)
        set_config_value user_id "$NEW_UID"
        log "Generated User ID: $NEW_UID"
    fi
    
    # Инициализируем конфиг интеграции если нужно
    if [ ! -f /etc/config/uboost-integration ]; then
        log "Initializing uboost-integration config..."
        uci import uboost-integration << 'EOF'
config integration 'config'
    option dpi_auto_enable '1'
    option vpn_auto_configure '1'
    option payment_check_interval '3600'
    option public_request_id ''
    option subscription_status 'unknown'
    option full_vpn_status 'disabled'
    option youtube_vpn_status 'disabled'

config dpi 'zapret'
    option enabled '0'
    option youtube_blocking '1'
    option status 'disabled'

config vpn 'amneziawg'
    option enabled '0'
    option auto_start '1'
    option status 'disabled'
EOF
        uci commit uboost-integration
    fi
    
    log "First boot setup completed"
}

check_initial_status() {
    log "Checking initial system status..."
    
    # Проверяем интернет соединение
    if check_internet_connection; then
        log "Internet connection: OK"
        set_config_value internet_status "connected"
    else
        log "Internet connection: FAILED"
        set_config_value internet_status "disconnected"
    fi
    
    # Проверяем регистрационный статус
    local public_request_id=$(get_config_value public_request_id)
    if [ -n "$public_request_id" ]; then
        log "Device is registered with public_request_id: $public_request_id"
        
        # Если устройство зарегистрировано, проверяем YouTube VPN
        local youtube_status=$(/usr/libexec/uboost-api/youtube-vpn-manager.sh status)
        if [ "$youtube_status" = "disabled" ]; then
            log "Configuring YouTube VPN for registered device..."
            /usr/libexec/uboost-api/youtube-vpn-manager.sh configure
        fi
        
        # Проверяем статус подписки
        local subscription_status=$(/usr/libexec/uboost-api/status-check.sh --subscription)
        if [ "$subscription_status" = "paid" ] || [ "$subscription_status" = "trial" ]; then
            log "Active subscription detected, checking Full VPN..."
            local full_vpn_status=$(/usr/libexec/uboost-api/vpn-manager.sh status)
            if [ "$full_vpn_status" != "configured" ] && [ "$full_vpn_status" != "connected" ]; then
                log "Configuring Full VPN for active subscription..."
                /usr/libexec/uboost-api/vpn-manager.sh configure-full
            fi
        fi
    else
        log "Device is not registered"
    fi
}

daemon_mode() {
    log "Starting UBoost API daemon mode..."
    
    # Первоначальная проверка статуса
    check_initial_status
    
    # Основной цикл демона
    while true; do
        # Периодическая проверка статуса каждые 5 минут
        /usr/libexec/uboost-api/status-check.sh --periodic >/dev/null 2>&1
        
        # Проверка здоровья сети каждые 2 минуты
        /usr/libexec/uboost-api/network-monitor.sh check >/dev/null 2>&1
        
        # Спим до следующей проверки
        sleep 300
    done
}

case "$1" in
    "firstboot")
        first_boot_setup
        ;;
    "status")
        check_initial_status
        ;;
    "network")
        setup_network_rules
        ;;
    "daemon")
        daemon_mode
        ;;
    *)
        echo "Usage: $0 [firstboot|status|network|daemon]"
        exit 1
        ;;
esac

log "Uboost API initialization completed"
