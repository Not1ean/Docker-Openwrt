#!/bin/sh

# Network Monitoring Script
# Мониторинг состояния сетей и автоматическое восстановление

[ -f /usr/libexec/uboost-api/functions.sh ] && . /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Network-Monitor" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

check_network_health() {
    local issues=0
    
    log "Performing network health check..."
    
    # Проверяем интернет соединение
    if ! ping -c 2 -W 3 8.8.8.8 >/dev/null 2>&1; then
        log "WARNING: Internet connection failed"
        issues=$((issues + 1))
    fi
    
    # Проверяем Wi-Fi сети
    if ! iwconfig 2>/dev/null | grep -q "ESSID"; then
        log "WARNING: Wi-Fi networks not available"
        issues=$((issues + 1))
    fi
    
    # Проверяем VPN соединения
    local youtube_status=$(uci get uboost-integration.config.youtube_vpn_status 2>/dev/null)
    local full_vpn_status=$(uci get uboost-integration.config.full_vpn_status 2>/dev/null)
    
    if [ "$youtube_status" = "configured" ] || [ "$youtube_status" = "enabled" ]; then
        if ! ping -c 1 -W 3 10.8.2.1 >/dev/null 2>&1; then
            log "WARNING: YouTube VPN connection issue"
            issues=$((issues + 1))
        fi
    fi
    
    if [ "$full_vpn_status" = "configured" ] || [ "$full_vpn_status" = "enabled" ]; then
        if ! ping -c 1 -W 3 10.8.1.1 >/dev/null 2>&1; then
            log "WARNING: Full VPN connection issue"
            issues=$((issues + 1))
        fi
    fi
    
    if [ $issues -eq 0 ]; then
        log "Network health: OK"
        echo "healthy"
    else
        log "Network health: $issues issue(s) detected"
        echo "degraded"
    fi
}

restart_network_services() {
    log "Restarting network services..."
    
    # Перезапускаем сетевые службы в правильном порядке
    /etc/init.d/network restart
    sleep 5
    
    /etc/init.d/firewall restart  
    sleep 3
    
    wifi down
    sleep 2
    wifi up
    sleep 5
    
    # Перезапускаем VPN службы если они настроены
    if [ -f /etc/init.d/amneziawg ]; then
        /etc/init.d/amneziawg restart
        sleep 3
    fi
    
    log "Network services restarted"
}

monitor_daemon() {
    log "Starting network monitor daemon..."
    
    local consecutive_failures=0
    local max_failures=3
    
    while true; do
        local health=$(check_network_health)
        
        if [ "$health" = "degraded" ]; then
            consecutive_failures=$((consecutive_failures + 1))
            log "Network issues detected ($consecutive_failures/$max_failures)"
            
            if [ $consecutive_failures -ge $max_failures ]; then
                log "Critical network issues detected, attempting recovery..."
                restart_network_services
                
                # Сбрасываем счетчик после восстановления
                consecutive_failures=0
                
                # Проверяем после восстановления
                sleep 30
                health=$(check_network_health)
                
                if [ "$health" = "degraded" ]; then
                    log "CRITICAL: Network recovery failed, requiring manual intervention"
                    # Можно добавить отправку уведомления
                else
                    log "Network recovery successful"
                fi
            fi
        else
            # Сбрасываем счетчик при нормальной работе
            consecutive_failures=0
        fi
        
        # Проверяем каждые 2 минуты
        sleep 120
    done
}

case "$1" in
    "check")
        check_network_health
        ;;
    "restart")
        restart_network_services
        ;;
    "daemon")
        monitor_daemon
        ;;
    *)
        echo "Usage: $0 [check|restart|daemon]"
        exit 1
        ;;
esac

