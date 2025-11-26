#!/bin/sh

# Прокси для API запросов к бэкенду UBoost - ИСПРАВЛЕННАЯ ВЕРСИЯ
. /usr/libexec/uboost-api/functions.sh

METHOD="$1"
ENDPOINT="$2"
DATA="$3"

log() {
    logger -t "API-Proxy" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >&2
}

get_device_info() {
    DEVICE_ID=$(uci get uboost-router.@uboost[0].user_id 2>/dev/null || uci get uboost-router.config.user_id 2>/dev/null || echo "")
    VERSION="1.12.12.39"
    
    if [ -z "$DEVICE_ID" ]; then
        log "WARNING: Device ID not found, generating temporary one"
        DEVICE_ID="temp-$(cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "$(date +%s)")"
    fi
    echo "$DEVICE_ID"
}

# УНИВЕРСАЛЬНАЯ ФУНКЦИЯ ДЛЯ ВСЕХ API ВЫЗОВОВ
call_api() {
    local method="$1"
    local url="$2"
    local data="$3"
    local content_type="$4"
    
    local device_id=$(get_device_info)
    
    log "API Call: $method $url"
    log "Device-ID: $device_id"
    
    # Создаем временные файлы
    local temp_file=$(mktemp)
    local temp_header=$(mktemp)
    
    # Базовые заголовки
    local curl_cmd="curl -s -X '$method'"
    curl_cmd="$curl_cmd -H 'User-Agent: uboost-router/$VERSION'"
    curl_cmd="$curl_cmd -H 'X-Device-Id: $device_id'"
    curl_cmd="$curl_cmd -H 'X-Supported-Awg-Version: 1.5'"
    
    # Content-Type
    if [ -n "$content_type" ]; then
        curl_cmd="$curl_cmd -H 'Content-Type: $content_type'"
    fi
    
    # Данные
    if [ -n "$data" ]; then
        curl_cmd="$curl_cmd -d '$data'"
    fi
    
    # Таймауты и вывод
    curl_cmd="$curl_cmd --connect-timeout 10"
    curl_cmd="$curl_cmd --max-time 30"
    curl_cmd="$curl_cmd -w 'HTTP_STATUS:%{http_code}'"
    curl_cmd="$curl_cmd -o '$temp_file'"
    curl_cmd="$curl_cmd -D '$temp_header'"
    curl_cmd="$curl_cmd '$url'"
    
    # Выполняем запрос
    local http_status_line=$(eval $curl_cmd 2>/dev/null)
    local curl_exit_code=$?
    
    # Читаем response
    local response=$(cat "$temp_file" 2>/dev/null)
    
    # Парсим HTTP статус
    local http_status="000"
    if echo "$http_status_line" | grep -q "HTTP_STATUS:"; then
        http_status=$(echo "$http_status_line" | grep "HTTP_STATUS:" | cut -d':' -f2)
    fi
    
    log "CURL exit code: $curl_exit_code, HTTP status: $http_status"
    
    # Очистка
    rm -f "$temp_file" "$temp_header"
    
    # Обработка ошибок
    if [ $curl_exit_code -ne 0 ]; then
        log "API call failed: Network error"
        echo '{"data": null, "error": {"code": "NETWORK_ERROR", "message": "Network error", "localized_message": "Network error"}}'
        return 1
    fi
    
    if [ "$http_status" != "200" ] && [ "$http_status" != "201" ]; then
        log "API call failed: HTTP status $http_status"
        if [ -n "$response" ]; then
            echo "$response"
        else
            echo "{\"data\": null, \"error\": {\"code\": \"HTTP_${http_status}\", \"localized_message\": \"HTTP error ${http_status}\"}}"
        fi
        return 1
    fi
    
    if [ -z "$response" ]; then
        log "Empty API response"
        echo '{"data": null, "error": {"code": "EMPTY_RESPONSE", "message": "Empty response from server", "localized_message": "Empty response from server"}}'
        return 1
    fi
    
    echo "$response"
    return 0
}

# ФУНКЦИЯ ДЛЯ ИЗВЛЕЧЕНИЯ ПУТИ ИЗ ПОЛНОГО URL
extract_path_from_url() {
    local url="$1"
    echo "$url" | sed 's|^https://[^/]*||' | cut -d'?' -f1
}

# ОСНОВНАЯ ЛОГИКА ОБРАБОТКИ ENDPOINTS
case "$ENDPOINT" in
    "/router-api/v1/request-email-verification"*)
        if [ "$METHOD" = "POST" ]; then
            call_api "POST" "https://wroubst.click$(extract_path_from_url "$ENDPOINT")" "$DATA" "application/x-www-form-urlencoded"
        else
            echo '{"data": null, "error": {"code": "METHOD_NOT_ALLOWED", "message": "Method not allowed", "localized_message": "Method not allowed"}}'
        fi
        ;;
        
    "/router-api/v1/check-email-otp"*)
        if [ "$METHOD" = "POST" ]; then
            call_api "POST" "https://wroubst.click$(extract_path_from_url "$ENDPOINT")" "$DATA" "application/json"
        else
            echo '{"data": null, "error": {"code": "METHOD_NOT_ALLOWED", "message": "Method not allowed", "localized_message": "Method not allowed"}}'
        fi
        ;;
        
    "/router-api/v1/get-request"*)
        if [ "$METHOD" = "GET" ]; then
            PUBLIC_REQUEST_ID=$(uci get uboost-router.@uboost[0].public_request_id 2>/dev/null || uci get uboost-router.config.public_request_id 2>/dev/null)
            if [ -n "$PUBLIC_REQUEST_ID" ]; then
                call_api "GET" "https://wroubst.click$(extract_path_from_url "$ENDPOINT")?public_request_id=${PUBLIC_REQUEST_ID}" "" ""
            else
                echo '{"data": null, "error": {"code": "DEVICE_NOT_REGISTERED", "message": "Device not registered", "localized_message": "Device not registered"}}'
            fi
        else
            echo '{"data": null, "error": {"code": "METHOD_NOT_ALLOWED", "message": "Method not allowed", "localized_message": "Method not allowed"}}'
        fi
        ;;
        
    "/router-api/v1/download-anonymous-key"*)
        if [ "$METHOD" = "GET" ]; then
            PUBLIC_REQUEST_ID=$(uci get uboost-router.@uboost[0].public_request_id 2>/dev/null || uci get uboost-router.config.public_request_id 2>/dev/null)
            DEVICE_ID=$(uci get uboost-router.@uboost[0].user_id 2>/dev/null || uci get uboost-router.config.user_id 2>/dev/null)
            if [ -n "$PUBLIC_REQUEST_ID" ] && [ -n "$DEVICE_ID" ]; then
                # Извлекаем путь и добавляем параметры
                BASE_PATH=$(extract_path_from_url "$ENDPOINT")
                call_api "GET" "https://wroubst.click${BASE_PATH}?public_request_id=${PUBLIC_REQUEST_ID}&key_type=youtube" "" ""
            else
                echo '{"data": null, "error": {"code": "DEVICE_NOT_REGISTERED", "message": "Device not registered", "localized_message": "Device not registered"}}'
            fi
        else
            echo '{"data": null, "error": {"code": "METHOD_NOT_ALLOWED", "message": "Method not allowed", "localized_message": "Method not allowed"}}'
        fi
        ;;
        
    *)
        log "Unknown endpoint: $ENDPOINT"
        echo '{"data": null, "error": {"code": "UNKNOWN_ENDPOINT", "message": "Unknown endpoint", "localized_message": "Unknown endpoint"}}'
        ;;
esac
