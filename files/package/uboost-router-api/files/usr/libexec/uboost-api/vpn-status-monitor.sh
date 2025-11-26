#!/bin/sh

# VPN Status Monitor
# Проверяет статусы amnezia0 и amnezia1

. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "VPN-Monitor" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

check_all_vpn_status() {
    log "Checking all VPN statuses..."
    
    local youtube_status=$("/usr/libexec/uboost-api/amnezia-youtube-setup.sh" status)
    local premium_status=$("/usr/libexec/uboost-api/amnezia-premium-setup.sh" status)
    
    # Обновляем статусы в конфигах
    uci set uboost-integration.config.youtube_vpn_status="$youtube_status" 2>/dev/null
    uci set uboost-integration.config.full_vpn_status="$premium_status" 2>/dev/null
    uci commit uboost-integration 2>/dev/null
    
    # Возвращаем JSON для API
    echo "{\"youtube_vpn\": \"$youtube_status\", \"premium_vpn\": \"$premium_status\"}"
}

case "$1" in
    "check")
        check_all_vpn_status
        ;;
    *)
        echo "Usage: $0 [check]"
        exit 1
        ;;
esac
