#!/bin/sh

# Auto YouTube VPN Setup after registration
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Auto-YouTube-Setup" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

setup_youtube_vpn() {
    log "Starting automatic YouTube VPN setup..."
    
    # Проверяем что устройство зарегистрировано
    local public_request_id=$(get_config_value public_request_id)
    local device_id=$(get_config_value user_id)
    
    if [ -z "$public_request_id" ] || [ -z "$device_id" ]; then
        log "Device not registered, skipping YouTube VPN setup"
        return 1
    fi
    
    # Проверяем не настроен ли уже YouTube VPN
    local current_status=$(uci get uboost-integration.config.youtube_vpn_status 2>/dev/null)
    if [ "$current_status" = "configured" ] || [ "$current_status" = "enabled" ]; then
        log "YouTube VPN already configured (status: $current_status)"
        return 0
    fi
    
    log "Device is registered, configuring YouTube VPN..."
    log "Public Request ID: $public_request_id"
    log "Device ID: $device_id"
    
    # Вызываем существующий менеджер YouTube VPN
    local result=$(/usr/libexec/uboost-api/youtube-vpn-manager.sh configure)
    
    if check_api_response "$result"; then
        log "YouTube VPN configured successfully"
        return 0
    else
        log "YouTube VPN configuration failed: $result"
        return 1
    fi
}

# Основная логика
case "$1" in
    "check-and-setup")
        setup_youtube_vpn
        ;;
    "status")
        uci get uboost-integration.config.youtube_vpn_status 2>/dev/null || echo "not_configured"
        ;;
    *)
        echo "Usage: $0 [check-and-setup|status]"
        exit 1
        ;;
esac
