#!/bin/sh

# YouTube Routing Manager
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "YouTube-Routing" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

setup_youtube_routing() {
    log "Setting up YouTube VPN routing for Uboost 5G..."
    
    # Создаем таблицу маршрутизации
    if ! grep -q "youtube_rt" /etc/iproute2/rt_tables 2>/dev/null; then
        echo "100 youtube_rt" >> /etc/iproute2/rt_tables
        log "Created youtube_rt routing table"
    fi
    
    # Очищаем старые правила
    ip rule del fwmark 0x29 2>/dev/null || true
    ip route flush table youtube_rt 2>/dev/null || true
    
    # 🔥 Маркируем ВЕСЬ трафик (пока без изоляции по IP)
    iptables -t mangle -F PREROUTING 2>/dev/null || true
    iptables -t mangle -A PREROUTING -j MARK --set-mark 0x29
    
    # Правило маршрутизации для маркированных пакетов
    ip rule del fwmark 0x29 2>/dev/null || true
    ip rule add fwmark 0x29 table youtube_rt
    
    log "YouTube routing rules configured"
}

start_youtube_vpn() {
    log "Starting YouTube VPN tunnel..."
    
    # Проверяем есть ли конфиг
    if [ ! -f "/etc/amneziawg/youtube.conf" ]; then
        log "ERROR: YouTube VPN config not found at /etc/amneziawg/youtube.conf"
        return 1
    fi
    
    # Останавливаем старый интерфейс
    ip link del dev wg-youtube 2>/dev/null || true
    sleep 1
    
    # Создаем WireGuard интерфейс
    ip link add dev wg-youtube type wireguard
    sleep 1
    
    # Применяем конфигурацию
    wg setconf wg-youtube /etc/amneziawg/youtube.conf
    sleep 1
    
    # Поднимаем интерфейс
    ip link set up dev wg-youtube
    sleep 2
    
    # 🔥 КРИТИЧЕСКОЕ: Добавляем маршрут для ВСЕГО трафика через YouTube VPN
    ip route add default dev wg-youtube table youtube_rt
    
    log "YouTube VPN tunnel started successfully"
    
    # Проверяем статус
    if ip link show wg-youtube | grep -q "state UP"; then
        log "YouTube VPN interface is UP"
        return 0
    else
        log "YouTube VPN interface is DOWN"
        return 1
    fi
}

check_routing_status() {
    if ip link show wg-youtube 2>/dev/null | grep -q "state UP"; then
        echo "active"
    else
        echo "inactive"
    fi
}

case "$1" in
    "setup")
        setup_youtube_routing
        ;;
    "start-vpn")
        start_youtube_vpn
        ;;
    "status")
        check_routing_status
        ;;
    "stop")
        ip link del dev wg-youtube 2>/dev/null && echo "stopped" || echo "not_running"
        ;;
    *)
        echo "Usage: $0 [setup|start-vpn|status|stop]"
        exit 1
        ;;
esac
