#!/bin/sh

# OTP Verification Script - ЛОГИ ТОЛЬКО В stderr, stdout ТОЛЬКО JSON
. /usr/libexec/uboost-api/functions.sh

# ПЕРЕНАПРАВЛЯЕМ ВСЕ ЛОГИ В stderr
exec 2>/tmp/uboost-otp-debug.log

log() {
    logger -t "OTP-Verifier" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >&2
}

# Функция: Настройка Wi-Fi сетей после регистрации
setup_wifi_networks_after_registration() {
    log "Setting up Wi-Fi networks after registration..."
    
    # Обновляем Wi-Fi конфигурацию для 4 сетей
    local result=$(/usr/libexec/uboost-api/wifi-manager.sh setup)
    
    if [ $? -eq 0 ]; then
        log "Wi-Fi networks configured successfully"
        return 0
    else
        log "Wi-Fi networks configuration failed: $result"
        return 1
    fi
}

verify_otp() {
    local email="$1"
    local otp_code="$2"
    
    log "START OTP verification: email=$email, otp_code=$otp_code"
    
    if [ -z "$email" ] || [ -z "$otp_code" ]; then
        echo '{"success": false, "error": {"code": "MISSING_PARAMS", "localized_message": "Email and OTP code are required"}}'
        return 1
    fi
    
    # JSON данные
    local json_data="{\"email\": \"$email\", \"otp_code\": \"$otp_code\"}"
    
    log "DEBUG: JSON data: $json_data"
    
    # Вызываем API через api-proxy
    local api_response=$(/usr/libexec/uboost-api/api-proxy.sh POST "/router-api/v1/check-email-otp" "$json_data" 2>/dev/null)
    local exit_code=$?
    
    log "DEBUG: API exit code: $exit_code"
    
    if [ $exit_code -ne 0 ]; then
        log "ERROR: API call failed with exit code: $exit_code"
        echo '{"success": false, "error": {"code": "API_CALL_FAILED", "localized_message": "API call failed"}}'
        return 1
    fi
    
    # Очищаем response от лишних логов - берем только последнюю строку
    local clean_response=$(echo "$api_response" | tail -1)
    
    log "DEBUG: Clean API response: $clean_response"
    
    # ПРОВЕРЯЕМ УСПЕШНЫЙ ОТВЕТ
    if echo "$clean_response" | grep -q '"data".*"request"' && echo "$clean_response" | grep -q '"error":null'; then
        log "SUCCESS: Valid API response format detected"
        
        # ИЗВЛЕКАЕМ ДАННЫЕ
        local public_request_id=$(echo "$clean_response" | grep -o '"public_request_id":"[^"]*"' | head -1 | cut -d'"' -f4)
        local simplified_status=$(echo "$clean_response" | grep -o '"simplified_status":"[^"]*"' | head -1 | cut -d'"' -f4)
        local paid_until=$(echo "$clean_response" | grep -o '"paid_until":"[^"]*"' | head -1 | cut -d'"' -f4)
        local payment_link=$(echo "$clean_response" | grep -o '"payment_link":"[^"]*"' | head -1 | cut -d'"' -f4)
        
        log "DEBUG: Extracted - public_request_id: '$public_request_id', status: '$simplified_status'"
        
        if [ -n "$public_request_id" ] && [ "$public_request_id" != "null" ]; then
            log "SUCCESS: OTP verification successful! Saving configuration..."
            
            # 🔥 КРИТИЧЕСКОЕ ИСПРАВЛЕНИЕ: ГАРАНТИРУЕМ НАЛИЧИЕ device_id
            local device_id=$(get_config_value user_id)
            if [ -z "$device_id" ] || [ "$device_id" = "temp-"* ]; then
                log "Generating permanent device ID..."
                device_id=$(generate_uuid)
                set_config_value user_id "$device_id"
                uci set uboost-integration.config.user_id="$device_id" 2>/dev/null
                uci commit uboost-integration 2>/dev/null
                log "New permanent device ID generated: $device_id"
            fi
            
            # СОХРАНЯЕМ ДАННЫЕ В КОНФИГ
            set_config_value public_request_id "$public_request_id"
            set_config_value subscription_status "$simplified_status"
            set_config_value paid_until "$paid_until"
            set_config_value user_email "$email"
            set_config_value registration_status "completed"
            
            # Также сохраняем в интеграцию
            uci set uboost-integration.config.public_request_id="$public_request_id" 2>/dev/null
            uci set uboost-integration.config.subscription_status="$simplified_status" 2>/dev/null
            uci set uboost-integration.config.user_id="$device_id" 2>/dev/null
            uci commit uboost-integration 2>/dev/null
            
            log "DEBUG: Configuration saved successfully, device_id: $device_id"
            
            # 🔄 ЗАПУСКАЕМ АВТОМАТИЧЕСКУЮ НАСТРОЙКУ YOUTUBE VPN ПОСЛЕ РЕГИСТРАЦИИ
            log "Starting automatic YouTube VPN setup in background..."
            
            # Обновляем статус для веб-интерфейса
            uci set uboost-integration.config.youtube_vpn_status="configuring"
            uci commit uboost-integration
            
            # Запускаем новый скрипт настройки AmneziaWG в фоне
            /usr/libexec/uboost-api/amnezia-youtube-setup.sh setup "$public_request_id" >/dev/null 2>&1 &
            
            log "YouTube VPN setup process started with PID: $!"
            
            # ВОЗВРАЩАЕМ УСПЕШНЫЙ ОТВЕТ - ТОЛЬКО JSON В stdout
            echo '{"success": true, "data": {"public_request_id": "'"$public_request_id"'", "subscription_status": "'"$simplified_status"'", "paid_until": "'"$paid_until"'", "payment_link": "'"$payment_link"'"}, "error": null}'
            return 0
        else
            log "ERROR: Could not extract public_request_id from response"
            echo '{"success": false, "error": {"code": "INVALID_RESPONSE", "message": "Invalid response format", "localized_message": "Invalid response format"}}'
            return 1
        fi
        
    else
        log "ERROR: API response contains error or invalid format"
        
        # Извлекаем ошибку
        local error_code=$(echo "$clean_response" | grep -o '"code":"[^"]*"' | head -1 | cut -d'"' -f4)
        local error_msg=$(echo "$clean_response" | grep -o '"localized_message":"[^"]*"' | head -1 | cut -d'"' -f4)
        
        if [ -z "$error_msg" ]; then
            error_msg=$(echo "$clean_response" | grep -o '"message":"[^"]*"' | head -1 | cut -d'"' -f4)
        fi
        
        log "DEBUG: Error details: code=$error_code, message=$error_msg"
        
        echo '{"success": false, "error": {"code": "'"${error_code:-VERIFICATION_FAILED}"'", "message": "'"${error_msg:-OTP verification failed}"'", "localized_message": "'"${error_msg:-OTP verification failed}"'"}}'
        return 1
    fi
}
case "$1" in
    "--verify")
        if [ -n "$2" ] && [ -n "$3" ]; then
            verify_otp "$2" "$3"
        else
            echo '{"success": false, "error": {"code": "INVALID_PARAMS", "localized_message": "Email and OTP code are required"}}'
            exit 1
        fi
        ;;
    *)
        echo '{"success": false, "error": {"code": "UNKNOWN_COMMAND", "localized_message": "Unknown command"}}'
        exit 1
        ;;
esac
