#!/bin/sh

# Wi-Fi Network Manager for UBoost
# Управление четырьмя Wi-Fi сетями с разной маршрутизацией

[ -f /usr/libexec/uboost-api/functions.sh ] && . /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "WiFi-Manager" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

create_wifi_networks() {
    log "Creating UBoost Wi-Fi networks..."
    
    # Удаляем стандартные сети если они есть
    uci delete wireless.default_radio0 2>/dev/null
    uci delete wireless.default_radio1 2>/dev/null
    
    # === 2.4 GHz СЕТИ ===
    
    # Uboost 2.4G - чистый интернет
    uci set wireless.uboost_2g=wifi-iface
    uci set wireless.uboost_2g.device='radio0'
    uci set wireless.uboost_2g.network='lan'
    uci set wireless.uboost_2g.mode='ap'
    uci set wireless.uboost_2g.ssid='Uboost 2.4G'
    uci set wireless.uboost_2g.encryption='psk2'
    uci set wireless.uboost_2g.key='uboost12345678'
    uci set wireless.uboost_2g.isolate='1'
    uci set wireless.uboost_2g.disabled='0'
    
    # Uboost YouTube 2.4G - YouTube VPN доступ
    uci set wireless.uboost_youtube_2g=wifi-iface
    uci set wireless.uboost_youtube_2g.device='radio0'
    uci set wireless.uboost_youtube_2g.network='youtube_bridge'  # 🔥 ИСПРАВЛЕНИЕ: было 'youtube'
    uci set wireless.uboost_youtube_2g.mode='ap'
    uci set wireless.uboost_youtube_2g.ssid='Uboost YouTube 2.4G'
    uci set wireless.uboost_youtube_2g.encryption='psk2'
    uci set wireless.uboost_youtube_2g.key='uboost12345678'
    uci set wireless.uboost_youtube_2g.isolate='1'
    uci set wireless.uboost_youtube_2g.disabled='0'
    
    # Uboost Premium 2.4G - полный VPN доступ
    uci set wireless.uboost_premium_2g=wifi-iface
    uci set wireless.uboost_premium_2g.device='radio0'
    uci set wireless.uboost_premium_2g.network='premium_bridge'  # 🔥 ИСПРАВЛЕНИЕ: было 'premium'
    uci set wireless.uboost_premium_2g.mode='ap'
    uci set wireless.uboost_premium_2g.ssid='Uboost Premium 2.4G'
    uci set wireless.uboost_premium_2g.encryption='psk2'
    uci set wireless.uboost_premium_2g.key='uboost12345678'
    uci set wireless.uboost_premium_2g.isolate='1'
    uci set wireless.uboost_premium_2g.disabled='0'
    
    # === 5 GHz СЕТИ ===
    
    # Uboost 5G - чистый интернет
    uci set wireless.uboost_5g=wifi-iface
    uci set wireless.uboost_5g.device='radio1'
    uci set wireless.uboost_5g.network='lan'
    uci set wireless.uboost_5g.mode='ap'
    uci set wireless.uboost_5g.ssid='Uboost 5G'
    uci set wireless.uboost_5g.encryption='psk2'
    uci set wireless.uboost_5g.key='uboost12345678'
    uci set wireless.uboost_5g.isolate='1'
    uci set wireless.uboost_5g.disabled='0'
    
    # Uboost YouTube 5G - YouTube VPN доступ
    uci set wireless.uboost_youtube_5g=wifi-iface
    uci set wireless.uboost_youtube_5g.device='radio1'
    uci set wireless.uboost_youtube_5g.network='youtube_bridge'  # 🔥 ИСПРАВЛЕНИЕ: было 'youtube'
    uci set wireless.uboost_youtube_5g.mode='ap'
    uci set wireless.uboost_youtube_5g.ssid='Uboost YouTube 5G'
    uci set wireless.uboost_youtube_5g.encryption='psk2'
    uci set wireless.uboost_youtube_5g.key='uboost12345678'
    uci set wireless.uboost_youtube_5g.isolate='1'
    uci set wireless.uboost_youtube_5g.disabled='0'
    
    # Uboost Premium 5G - полный VPN доступ
    uci set wireless.uboost_premium_5g=wifi-iface
    uci set wireless.uboost_premium_5g.device='radio1'
    uci set wireless.uboost_premium_5g.network='premium_bridge'  # 🔥 ИСПРАВЛЕНИЕ: было 'premium'
    uci set wireless.uboost_premium_5g.mode='ap'
    uci set wireless.uboost_premium_5g.ssid='Uboost Premium 5G'
    uci set wireless.uboost_premium_5g.encryption='psk2'
    uci set wireless.uboost_premium_5g.key='uboost12345678'
    uci set wireless.uboost_premium_5g.isolate='1'
    uci set wireless.uboost_premium_5g.disabled='0'
    
    # Активируем радио интерфейсы
    uci set wireless.radio0.disabled='0'
    uci set wireless.radio1.disabled='0'
    
    uci commit wireless
    wifi reload
    
    log "Wi-Fi networks created: 6 networks (2.4G/5G x Uboost/YouTube/Premium)"
}

# 🔥 ДОБАВЛЕНА НОВАЯ ФУНКЦИЯ: Создание bridge интерфейсов
setup_bridge_interfaces() {
    log "Setting up bridge interfaces for VPN networks..."
    
    # === YOUTUBE BRIDGE ===
    if ! uci get network.youtube_bridge >/dev/null 2>&1; then
        uci set network.youtube_bridge=interface
    fi
    uci set network.youtube_bridge.proto='static'
    uci set network.youtube_bridge.ipaddr='192.168.10.1'
    uci set network.youtube_bridge.netmask='255.255.255.0'
    uci set network.youtube_bridge.type='bridge'
    
    # === PREMIUM BRIDGE ===
    if ! uci get network.premium_bridge >/dev/null 2>&1; then
        uci set network.premium_bridge=interface
    fi
    uci set network.premium_bridge.proto='static'
    uci set network.premium_bridge.ipaddr='192.168.20.1'
    uci set network.premium_bridge.netmask='255.255.255.0'
    uci set network.premium_bridge.type='bridge'
    
    uci commit network
    
    # === DHCP ДЛЯ BRIDGE ИНТЕРФЕЙСОВ ===
    
    # YouTube bridge DHCP
    if ! uci get dhcp.youtube_bridge >/dev/null 2>&1; then
        uci set dhcp.youtube_bridge=dhcp
    fi
    uci set dhcp.youtube_bridge.interface='youtube_bridge'
    uci set dhcp.youtube_bridge.start='100'
    uci set dhcp.youtube_bridge.limit='150'
    uci set dhcp.youtube_bridge.leasetime='12h'
    uci set dhcp.youtube_bridge.dhcpv6='disabled'
    uci set dhcp.youtube_bridge.ra='disabled'
    
    # Premium bridge DHCP
    if ! uci get dhcp.premium_bridge >/dev/null 2>&1; then
        uci set dhcp.premium_bridge=dhcp
    fi
    uci set dhcp.premium_bridge.interface='premium_bridge'
    uci set dhcp.premium_bridge.start='100'
    uci set dhcp.premium_bridge.limit='150'
    uci set dhcp.premium_bridge.leasetime='12h'
    uci set dhcp.premium_bridge.dhcpv6='disabled'
    uci set dhcp.premium_bridge.ra='disabled'
    
    uci commit dhcp
    
    log "Bridge interfaces configured: youtube_bridge(192.168.10.1/24), premium_bridge(192.168.20.1/24)"
}

# 🔥 ОБНОВЛЕННАЯ ФУНКЦИЯ setup: теперь создает и bridge интерфейсы
setup_wifi_networks() {
    log "Starting complete Wi-Fi and bridge setup..."
    
    # 1. Создаем bridge интерфейсы
    setup_bridge_interfaces
    
    # 2. Создаем WiFi сети
    create_wifi_networks
    
    # 3. Перезапускаем сеть чтобы применить bridge
    /etc/init.d/network restart
    sleep 3
    /etc/init.d/dnsmasq restart
    
    log "Complete Wi-Fi and bridge setup finished"
}

get_wifi_status() {
    local radio0_status=$(uci get wireless.radio0.disabled 2>/dev/null || echo "1")
    local radio1_status=$(uci get wireless.radio1.disabled 2>/dev/null || echo "1")
    
    if [ "$radio0_status" = "0" ] && [ "$radio1_status" = "0" ]; then
        echo "active"
    else
        echo "inactive"
    fi
}

get_network_status() {
    echo "=== UBoost Wi-Fi Networks ==="
    echo ""
    echo "=== 2.4 GHz Networks ==="
    
    # Internet 2.4G
    if uci get wireless.uboost_2g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_2g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_2g.disabled 2>/dev/null || echo "1")
        echo "📡 UBoost 2.4G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - Чистый интернет"
    else
        echo "❌ UBoost 2.4G: NOT CONFIGURED"
    fi
    
    # YouTube 2.4G
    if uci get wireless.uboost_youtube_2g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_youtube_2g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_youtube_2g.disabled 2>/dev/null || echo "1")
        echo "🎬 UBoost YouTube 2.4G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - YouTube VPN"
    else
        echo "❌ UBoost YouTube 2.4G: NOT CONFIGURED"
    fi
    
    # Premium 2.4G
    if uci get wireless.uboost_premium_2g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_premium_2g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_premium_2g.disabled 2>/dev/null || echo "1")
        echo "🔒 UBoost Premium 2.4G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - Полный VPN"
    else
        echo "❌ UBoost Premium 2.4G: NOT CONFIGURED"
    fi
    
    echo ""
    echo "=== 5 GHz Networks ==="
    
    # Internet 5G
    if uci get wireless.uboost_5g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_5g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_5g.disabled 2>/dev/null || echo "1")
        echo "📡 UBoost 5G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - Чистый интернет"
    else
        echo "❌ UBoost 5G: NOT CONFIGURED"
    fi
    
    # YouTube 5G
    if uci get wireless.uboost_youtube_5g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_youtube_5g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_youtube_5g.disabled 2>/dev/null || echo "1")
        echo "🎬 UBoost YouTube 5G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - YouTube VPN"
    else
        echo "❌ UBoost YouTube 5G: NOT CONFIGURED"
    fi
    
    # Premium 5G
    if uci get wireless.uboost_premium_5g >/dev/null 2>&1; then
        local ssid=$(uci get wireless.uboost_premium_5g.ssid 2>/dev/null)
        local disabled=$(uci get wireless.uboost_premium_5g.disabled 2>/dev/null || echo "1")
        echo "🔒 UBoost Premium 5G: $ssid [$( [ "$disabled" = "1" ] && echo "❌ DISABLED" || echo "✅ ACTIVE")] - Полный VPN"
    else
        echo "❌ UBoost Premium 5G: NOT CONFIGURED"
    fi
    
    echo ""
    echo "=== Bridge Status ==="
    if ip link show youtube_bridge >/dev/null 2>&1; then
        echo "✅ YouTube Bridge: UP"
    else
        echo "❌ YouTube Bridge: DOWN"
    fi
    
    if ip link show premium_bridge >/dev/null 2>&1; then
        echo "✅ Premium Bridge: UP"
    else
        echo "❌ Premium Bridge: DOWN"
    fi
}

change_wifi_password() {
    local new_password="$1"
    
    if [ -z "$new_password" ]; then
        log "Error: No password provided"
        return 1
    fi
    
    if [ ${#new_password} -lt 8 ]; then
        log "Error: Password must be at least 8 characters"
        return 1
    fi
    
    log "Changing Wi-Fi passwords for all networks..."
    
    # Меняем пароли для всех сетей если они существуют
    uci set wireless.uboost_2g.key="$new_password" 2>/dev/null
    uci set wireless.uboost_youtube_2g.key="$new_password" 2>/dev/null
    uci set wireless.uboost_premium_2g.key="$new_password" 2>/dev/null
    uci set wireless.uboost_5g.key="$new_password" 2>/dev/null
    uci set wireless.uboost_youtube_5g.key="$new_password" 2>/dev/null
    uci set wireless.uboost_premium_5g.key="$new_password" 2>/dev/null
    
    uci commit wireless
    wifi reload
    
    log "Wi-Fi passwords updated successfully"
}

case "$1" in
    "setup")
        setup_wifi_networks
        ;;
    "status")
        get_wifi_status
        ;;
    "details")
        get_network_status
        ;;
    "change-password")
        if [ -n "$2" ]; then
            change_wifi_password "$2"
        else
            echo "Usage: $0 change-password <new_password>"
            exit 1
        fi
        ;;
    "restart")
        wifi down
        sleep 2
        wifi up
        log "Wi-Fi restarted"
        ;;
    "setup-bridges")
        setup_bridge_interfaces
        ;;
    *)
        echo "Usage: $0 [setup|status|details|change-password|restart|setup-bridges]"
        exit 1
        ;;
esac
