#!/bin/sh

# Network Routing Manager for UBoost
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Network-Routing" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

setup_network_routing() {
    log "Setting up network routing for 6 Wi-Fi networks..."
    
    # Создаем отдельные bridge интерфейсы для каждой группы сетей
    setup_network_interfaces
    setup_firewall_rules
    setup_routing_policies
    
    log "Network routing setup completed"
}

setup_network_interfaces() {
    # Создаем bridge интерфейсы для разных типов трафика
    if ! uci get network.youtube_vpn >/dev/null 2>&1; then
        uci set network.youtube_vpn=interface
        uci set network.youtube_vpn.proto='none'
        uci set network.youtube_vpn.auto='1'
    fi
    
    if ! uci get network.full_vpn >/dev/null 2>&1; then
        uci set network.full_vpn=interface  
        uci set network.full_vpn.proto='none'
        uci set network.full_vpn.auto='1'
    fi
    
    uci commit network
}

setup_firewall_rules() {
    # Зона для YouTube VPN трафика
    if ! uci get firewall.youtube_zone >/dev/null 2>&1; then
        uci add firewall zone
        uci set firewall.@zone[-1].name='youtube_zone'
        uci set firewall.@zone[-1].network='youtube_vpn'
        uci set firewall.@zone[-1].input='REJECT'
        uci set firewall.@zone[-1].output='ACCEPT'
        uci set firewall.@zone[-1].forward='REJECT'
        uci set firewall.@zone[-1].masq='1'
        uci set firewall.@zone[-1].mtu_fix='1'
    fi
    
    # Зона для Full VPN трафика
    if ! uci get firewall.fullvpn_zone >/dev/null 2>&1; then
        uci add firewall zone
        uci set firewall.@zone[-1].name='fullvpn_zone'
        uci set firewall.@zone[-1].network='full_vpn'
        uci set firewall.@zone[-1].input='REJECT'
        uci set firewall.@zone[-1].output='ACCEPT'
        uci set firewall.@zone[-1].forward='REJECT'
        uci set firewall.@zone[-1].masq='1'
        uci set firewall.@zone[-1].mtu_fix='1'
    fi
    
    uci commit firewall
}

# Обновляем Wi-Fi конфиг для использования разных сетевых интерфейсов
update_wifi_networks() {
    log "Updating Wi-Fi networks configuration..."
    
    # Uboost сети (YouTube VPN) использует youtube_vpn интерфейс
    uci set wireless.uboost_2g.network='youtube_vpn'
    uci set wireless.uboost_5g.network='youtube_vpn'
    
    # VPN сети (Full VPN) использует full_vpn интерфейс  
    uci set wireless.vpn_2g.network='full_vpn'
    uci set wireless.vpn_5g.network='full_vpn'
    
    # Internet сети используют lan интерфейс
    uci set wireless.internet_2g.network='lan'
    uci set wireless.internet_5g.network='lan'
    
    uci commit wireless
    wifi reload
}

case "$1" in
    "setup")
        setup_network_routing
        update_wifi_networks
        ;;
    *)
        echo "Usage: $0 [setup]"
        exit 1
        ;;
esac
