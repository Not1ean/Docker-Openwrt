#!/bin/sh

# Менеджер ключей Amnezia WireGuard
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Key-Manager" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

apply_wireguard_config() {
    local private_key="$1"
    local public_key="$2"
    local endpoint="$3"
    local address="$4"
    local dns="${5:-1.1.1.1}"
    
    log "Applying WireGuard configuration for endpoint: $endpoint"
    
    # Валидация обязательных параметров
    if [ -z "$private_key" ] || [ -z "$endpoint" ] || [ -z "$address" ]; then
        log "ERROR: Missing required WireGuard parameters"
        return 1
    fi
    
    # Создаем конфиг для Amnezia WireGuard
    local config_content="[Interface]
PrivateKey = $private_key
Address = $address
DNS = $dns

[Peer]
PublicKey = $public_key
Endpoint = $endpoint
AllowedIPs = 0.0.0.0/0
PersistentKeepalive = 25"
    
    # Сохраняем конфигурацию
    mkdir -p /etc/amneziawg
    echo "$config_content" > /etc/amneziawg/wg0.conf
    
    # Создаем UCI конфиг
    uci set amneziawg.config=enabled
    uci set amneziawg.config.private_key="$private_key"
    uci set amneziawg.config.public_key="$public_key"
    uci set amneziawg.config.endpoint="$endpoint"
    uci set amneziawg.config.address="$address"
    uci set amneziawg.config.dns="$dns"
    uci commit amneziawg
    
    # Перезапускаем службу если она установлена
    if [ -f /etc/init.d/amneziawg ]; then
        /etc/init.d/amneziawg enable
        /etc/init.d/amneziawg restart
        log "AmneziaWG service restarted with new configuration"
    else
        log "WARNING: AmneziaWG service not found"
    fi
    
    return 0
}

configure_youtube_vpn() {
    log "Configuring YouTube VPN via key manager..."
    
    # Параметры теперь передаются из youtube-vpn-manager.sh
    local private_key="$1"
    local public_key="$2"
    local endpoint="$3"
    local address="$4"
    local dns="$5"
    
    if [ -z "$private_key" ]; then
        log "Failed to get YouTube VPN configuration - missing private key"
        echo '{"data": null, "error": {"code": "MISSING_CONFIG", "localized_message": "Missing VPN configuration"}}'
        return 1
    fi
    
    # Применяем конфигурацию WireGuard
    if apply_wireguard_config "$private_key" "$public_key" "$endpoint" "$address" "$dns"; then
        log "YouTube VPN configuration applied successfully"
        echo '{"data": {"message": "YouTube VPN configured"}, "error": null}'
    else
        log "YouTube VPN configuration failed"
        echo '{"data": null, "error": {"code": "CONFIG_APPLY_FAILED", "localized_message": "Failed to apply VPN configuration"}}'
        return 1
    fi
}

configure_full_vpn() {
    log "Configuring Full VPN via activation key..."
    
    # Параметры теперь передаются из vpn-manager.sh
    local private_key="$1"
    local public_key="$2"
    local endpoint="$3"
    local address="$4"
    local dns="$5"
    
    if [ -z "$private_key" ]; then
        log "Failed to get Full VPN configuration - missing private key"
        echo '{"data": null, "error": {"code": "MISSING_CONFIG", "localized_message": "Missing VPN configuration"}}'
        return 1
    fi
    
    # Применяем конфигурацию WireGuard
    if apply_wireguard_config "$private_key" "$public_key" "$endpoint" "$address" "$dns"; then
        # Сохраняем статус
        uci set uboost-integration.config.full_vpn_status="configured" 2>/dev/null
        uci commit uboost-integration 2>/dev/null
        
        log "Full VPN configuration applied successfully"
        echo '{"data": {"message": "Full VPN configured"}, "error": null}'
    else
        log "Full VPN configuration failed"
        echo '{"data": null, "error": {"code": "FULL_VPN_SETUP_FAILED", "localized_message": "Failed to configure Full VPN"}}'
        return 1
    fi
}

case "$1" in
    "--setup-youtube")
        # Передаем параметры из командной строки
        configure_youtube_vpn "$2" "$3" "$4" "$5" "$6"
        ;;
    "--setup-full")
        configure_full_vpn "$2" "$3" "$4" "$5" "$6"
        ;;
    *)
        echo "Usage: $0 [--setup-youtube|--setup-full]"
        exit 1
        ;;
esac
