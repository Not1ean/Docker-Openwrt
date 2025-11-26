#!/bin/sh

# AmneziaWG Premium VPN Setup  
# Настраивает AmneziaWG для Premium сетей на интерфейсе amnezia1

. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Amnezia-Premium" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

setup_premium_amnezia() {
    local config_data="$1"
    
    log "Setting up AmneziaWG Premium VPN on amnezia1..."
    
    # Проверяем статус подписки
    local subscription_status=$(uci get uboost-integration.config.subscription_status 2>/dev/null)
    if [ "$subscription_status" != "paid" ] && [ "$subscription_status" != "trial" ]; then
        log "ERROR: Premium VPN requires active subscription"
        return 1
    fi
    
    # Сохраняем конфиг AmneziaWG
    if [ -n "$config_data" ]; then
        log "Saving AmneziaWG Premium configuration..."
        echo "$config_data" > /etc/amneziawg/premium.conf
        
        # Создаем симлинк для amnezia1
        ln -sf /etc/amneziawg/premium.conf /etc/amneziawg/amnezia1.conf 2>/dev/null
        
        log "AmneziaWG Premium config saved"
    else
        log "ERROR: No configuration data provided"
        return 1
    fi
    
    # Создаем UCI конфиг для amnezia1
    setup_amnezia_uci_config "amnezia1" "premium"
    
    # Перезапускаем AmneziaWG для загрузки обоих конфигов
    if [ -f /etc/init.d/amneziawg ]; then
        /etc/init.d/amneziawg restart
        log "AmneziaWG Premium service started"
    else
        log "WARNING: AmneziaWG service not found"
    fi
    
    # Обновляем статус
    uci set uboost-integration.config.full_vpn_status="configured" 2>/dev/null
    uci commit uboost-integration 2>/dev/null
    
    log "AmneziaWG Premium VPN setup completed"
    return 0
}

setup_amnezia_uci_config() {
    local interface="$1"
    local network="$2"
    
    log "Setting up UCI config for $interface on network $network..."
    
    # Конфигурация для amnezia1 (другая подсеть)
    uci set amneziawg.$interface=interface
    uci set amneziawg.$interface.proto='amneziawg'
    uci set amneziawg.$interface.device="$interface"
    uci set amneziawg.$interface.private_key=''
    uci set amneziawg.$interface.listen_port='51821'  # Другой порт
    uci set amneziawg.$interface.addresses="192.168.101.1/24"  # Другая подсеть
    
    uci set network.$interface=interface
    uci set network.$interface.proto='amneziawg' 
    uci set network.$interface.device="$interface"
    uci set network.$interface.private_key=''
    uci set network.$interface.listen_port='51821'
    uci set network.$interface.addresses="192.168.101.1/24"
    
    uci commit amneziawg
    uci commit network
    
    log "UCI config for $interface created"
}

check_premium_amnezia_status() {
    if [ -f /etc/init.d/amneziawg ] && /etc/init.d/amneziawg enabled && /etc/init.d/amneziawg running; then
        # Проверяем что интерфейс amnezia1 существует
        if ip link show amnezia1 >/dev/null 2>&1; then
            echo "connected"
        else
            echo "configured"
        fi
    else
        echo "disabled"
    fi
}

case "$1" in
    "setup")
        setup_premium_amnezia "$2"
        ;;
    "status") 
        check_premium_amnezia_status
        ;;
    *)
        echo "Usage: $0 [setup <config_data>|status]"
        exit 1
        ;;
esac
