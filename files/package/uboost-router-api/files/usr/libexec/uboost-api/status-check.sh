#!/bin/sh

# Скрипт проверки статуса Uboost сервисов
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Status-Check" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

check_internet_connection() {
    if ping -c1 -W3 8.8.8.8 >/dev/null 2>&1; then
        echo "connected"
    else
        echo "disconnected"
    fi
}

check_vpn_status() {
    # Проверяем статус основного VPN (AmneziaWG)
    if [ -f /etc/init.d/amneziawg ] && /etc/init.d/amneziawg enabled && /etc/init.d/amneziawg running; then
        echo "connected"
    elif [ -f /etc/config/network ] && uci get network.amneziawg >/dev/null 2>&1; then
        echo "configured"
    else
        echo "disabled"
    fi
}

check_youtube_status() {
    # Проверяем статус YouTube VPN
    local status=$(uci get uboost-integration.config.youtube_vpn_status 2>/dev/null)
    if [ -n "$status" ]; then
        echo "$status"
    else
        echo "disabled"
    fi
}

check_subscription_status() {
    local device_id=$(uci get uboost-router.@uboost[0].user_id 2>/dev/null)
    
    if [ -z "$device_id" ]; then
        echo "not_registered"
        return
    fi
    
    # Проверяем статус подписки через API
    local last_check=$(uci get uboost-router.@status[0].last_check 2>/dev/null)
    local current_time=$(date +%s)
    
    # Если давно не проверяли (больше 1 часа), обновляем статус
    if [ -z "$last_check" ] || [ $((current_time - last_check)) -gt 3600 ]; then
        log "Updating subscription status via API..."
        local public_request_id=$(uci get uboost-router.@uboost[0].public_request_id 2>/dev/null)
        
        if [ -n "$public_request_id" ]; then
            local response=$(/usr/libexec/uboost-api/api-proxy.sh GET "/router-api/v1/get-request")
            
            # Проверяем новый формат ответа используя универсальную функцию
            if check_api_response "$response"; then
                # Используем улучшенный парсинг для вложенных структур
                local simplified_status=$(echo "$response" | grep -o '"simplified_status":"[^"]*"' | head -1 | cut -d'"' -f4)
                local paid_until=$(echo "$response" | grep -o '"paid_until":"[^"]*"' | head -1 | cut -d'"' -f4)
                
                if [ -n "$simplified_status" ]; then
                    uci set uboost-router.@status[0].subscription_status="$simplified_status"
                    uci set uboost-router.@status[0].last_check="$current_time"
                    uci set uboost-router.@status[0].paid_until="$paid_until"
                    uci commit uboost-router
                    
                    # Обновляем также в интеграции для удобства
                    uci set uboost-integration.config.subscription_status="$simplified_status" 2>/dev/null
                    uci commit uboost-integration 2>/dev/null
                    
                    echo "$simplified_status"
                else
                    # Если не удалось, возвращаем сохраненный статус
                    uci get uboost-router.@status[0].subscription_status 2>/dev/null || echo "unknown"
                fi
            else
                log "Failed to get subscription status from API"
                uci get uboost-router.@status[0].subscription_status 2>/dev/null || echo "unknown"
            fi
        else
            echo "not_registered"
        fi
    else
        uci get uboost-router.@status[0].subscription_status 2>/dev/null || echo "unknown"
    fi
}

# Исправленная функция периодической проверки статуса заявки
periodic_status_check() {
    log "Performing periodic status check..."
    
    local public_request_id=$(uci get uboost-router.@uboost[0].public_request_id 2>/dev/null)
    
    if [ -n "$public_request_id" ]; then
        local response=$(/usr/libexec/uboost-api/api-proxy.sh GET "/router-api/v1/get-request")
        
        # Проверяем новый формат ответа
        if check_api_response "$response"; then
            # Используем улучшенный парсинг для вложенных структур
            local simplified_status=$(extract_api_data "$response" "simplified_status")
            local paid_until=$(extract_api_data "$response" "paid_until")
            
            # Обновляем статусы
            uci set uboost-router.@status[0].subscription_status="$simplified_status"
            uci set uboost-router.@status[0].paid_until="$paid_until"
            uci commit uboost-router
            
            log "Periodic check: subscription_status=$simplified_status, paid_until=$paid_until"
            
            # Если статус изменился на paid/trial, настраиваем полный VPN
            if [ "$simplified_status" = "paid" ] || [ "$simplified_status" = "trial" ]; then
                local current_vpn_status=$(uci get uboost-integration.config.full_vpn_status 2>/dev/null)
                if [ "$current_vpn_status" != "configured" ] && [ "$current_vpn_status" != "enabled" ]; then
                    log "Subscription activated, configuring full VPN..."
                    /usr/libexec/uboost-api/vpn-manager.sh configure-full
                fi
            fi
        else
            log "Periodic status check failed"
        fi
    fi
}

get_full_status() {
    log "Performing full status check..."
    
    INTERNET_STATUS=$(check_internet_connection)
    VPN_STATUS=$(check_vpn_status)
    YOUTUBE_STATUS=$(check_youtube_status)
    SUBSCRIPTION_STATUS=$(check_subscription_status)
    
    # Обновляем конфиг статуса
    uci set uboost-router.@status[0].internet_status="$INTERNET_STATUS"
    uci set uboost-router.@status[0].vpn_status="$VPN_STATUS"
    uci set uboost-router.@status[0].youtube_status="$YOUTUBE_STATUS"
    uci set uboost-router.@status[0].subscription_status="$SUBSCRIPTION_STATUS"
    uci set uboost-router.@status[0].last_check=$(date +%s)
    uci commit uboost-router
    
    # Выполняем периодическую проверку
    periodic_status_check
    
    # Выводим JSON для API - ОДНОЙ СТРОКОЙ без переносов
    printf '{"internet_status":"%s","vpn_status":"%s","youtube_status":"%s","subscription_status":"%s","last_check":%s}' \
        "$INTERNET_STATUS" "$VPN_STATUS" "$YOUTUBE_STATUS" "$SUBSCRIPTION_STATUS" "$(date +%s)"
}

case "$1" in
    "--full")
        get_full_status
        ;;
        
    "--subscription")
        check_subscription_status
        ;;
        
    "--internet")
        check_internet_connection
        ;;
        
    "--vpn")
        check_vpn_status
        ;;
        
    "--youtube")
        check_youtube_status
        ;;
        
    "--periodic")
        periodic_status_check
        ;;
        
    *)
        echo "Usage: $0 [--full|--subscription|--internet|--vpn|--youtube|--periodic]"
        exit 1
        ;;
esac
