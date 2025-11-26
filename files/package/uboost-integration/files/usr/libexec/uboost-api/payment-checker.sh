#!/bin/sh

# Payment Status Checker
[ -f /usr/libexec/uboost-api/functions.sh ] && . /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Payment-Checker" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

set_integration_config() {
    local key="$1"
    local value="$2"
    uci set uboost-integration.config.${key}="${value}" 2>/dev/null
    uci commit uboost-integration 2>/dev/null
}

get_integration_config() {
    local key="$1"
    uci get uboost-integration.config.${key} 2>/dev/null || echo ""
}

check_payment_status() {
    log "Checking payment status via get-request..."
    
    local public_request_id=$(get_integration_config public_request_id)
    
    if [ -z "$public_request_id" ]; then
        echo "not_registered"
        return 1
    fi
    
    # Используем get-request для проверки статуса
    local response=$(/usr/libexec/uboost-api/api-proxy.sh GET "/router-api/v1/get-request")
    
    # Проверяем новый формат ответа используя универсальную функцию
    if check_api_response "$response"; then
        local simplified_status=$(extract_api_data "$response" "simplified_status")
        local paid_until=$(extract_api_data "$response" "paid_until")
        
        log "Subscription status: $simplified_status"
        
        case "$simplified_status" in
            "paid"|"trial")
                set_integration_config subscription_status "active"
                set_integration_config paid_until "$paid_until"
                echo "paid"
                ;;
            "blocked")
                set_integration_config subscription_status "blocked"
                echo "blocked"
                ;;
            *)
                set_integration_config subscription_status "inactive"
                echo "unpaid"
                ;;
        esac
    else
        log "Failed to get payment status from API"
        echo "unknown"
        return 1
    fi
}

case "$1" in
    "check")
        check_payment_status
        ;;
    "status")
        get_integration_config subscription_status
        ;;
    *)
        echo "Usage: $0 [check|status]"
        exit 1
        ;;
esac
