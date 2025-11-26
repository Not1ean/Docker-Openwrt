#!/bin/sh

# UBoost Remote Config Service
# Получает конфиг с серверов и проверяет обновлений

. /usr/libexec/uboost-api/functions.sh

REMOTE_CONFIG_CACHE="/tmp/uboost-remote-config.json"
REMOTE_CONFIG_TS="/tmp/uboost-remote-config.timestamp"
CONFIG_TTL=3600  # 1 час

log() {
    logger -t "UBoost-RemoteConfig" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >&2
}

# Функция определения модели роутера и бренда
get_router_info() {
    local model_file="/tmp/sysinfo/model"
    local board_name=""
    
    # Пробуем получить модель из sysinfo
    if [ -f "$model_file" ]; then
        board_name=$(cat "$model_file" 2>/dev/null | tr '[:upper:]' '[:lower:]')
        log "Raw model from sysinfo: '$board_name'"
    else
        log "WARNING: Model file $model_file not found"
    fi
    
    # Также проверяем другие возможные места
    local uboot_env=$(fw_printenv 2>/dev/null | grep -i "model\|board" | head -1)
    if [ -n "$uboot_env" ]; then
        log "U-Boot env info: $uboot_env"
    fi
    
    local cpuinfo=$(cat /proc/cpuinfo 2>/dev/null | grep -i "machine\|model" | head -1)
    if [ -n "$cpuinfo" ]; then
        log "CPU info: $cpuinfo"
    fi
    
    # Определяем бренд и модель по содержимому
    local result=""
    if echo "$board_name" | grep -q "ax3000"; then
        if echo "$board_name" | grep -q "naruzhu"; then
            result="ax3000-naruzhu"
        else
            result="ax3000-uboost"
        fi
    elif echo "$board_name" | grep -q "ax1800"; then
        if echo "$board_name" | grep -q "naruzhu"; then
            result="ax1800-naruzhu"
        else
            result="ax1800-uboost"
        fi
    else
        # Fallback: проверяем по другим признакам или используем дефолт
        log "WARNING: Cannot detect router model from '$board_name', using default AX3000-Uboost"
        result="ax3000-uboost"
    fi
    
    log "Detected router: $result"
    echo "$result"
}

# Получение RemoteConfig с приоритетом источников
fetch_remote_config() {
    local config_content=""
    local router_info=$(get_router_info)
    local brand_model=$(echo "$router_info" | cut -d'-' -f2-)
    local model_only=$(echo "$router_info" | cut -d'-' -f1)
    
    log "Detected router: $router_info (brand: $brand_model, model: $model_only)"
    
    # Определяем URL источники в зависимости от модели
    if [ "$brand_model" = "uboost" ]; then
        local url1="https://raw.githubusercontent.com/ulta-plus/public/refs/heads/main/uboost/router/${model_only}/config.json"
        local url2="https://storage.googleapis.com/uboost/router/${model_only}/config.json"
        local url3="https://storage.yandexcloud.net/vpnn-web-configs/uboost/router/${model_only}/config.json"
    elif [ "$brand_model" = "naruzhu" ]; then
        local url1="https://raw.githubusercontent.com/ulta-plus/public/refs/heads/main/naruzhu/router/${model_only}/config.json"
        local url2="https://storage.googleapis.com/naruzhu/router/${model_only}/config.json"
        local url3="https://storage.yandexcloud.net/vpnn-web-configs/naruzhu/router/${model_only}/config.json"
    else
        log "ERROR: Unknown router brand: $brand_model"
        return 1
    fi
    
    log "Using URLs:"
    log "  - $url1"
    log "  - $url2" 
    log "  - $url3"
    
    for url in "$url1" "$url2" "$url3"; do
        log "Trying RemoteConfig source: $url"
        
        # Пробуем скачать конфиг
        config_content=$(curl -s --connect-timeout 10 --max-time 15 "$url" 2>/dev/null)
        
        if [ $? -eq 0 ] && [ -n "$config_content" ]; then
            # Проверяем валидность JSON
            if echo "$config_content" | grep -q '"api_base_url"' && echo "$config_content" | grep -q '"update_info"'; then
                log "✓ Valid RemoteConfig received from: $(echo "$url" | cut -d'/' -f3)"
                
                # Сохраняем в кеш
                echo "$config_content" > "$REMOTE_CONFIG_CACHE"
                echo "$(date +%s)" > "$REMOTE_CONFIG_TS"
                
                # Сохраняем API URL для других сервисов
                local api_url=$(echo "$config_content" | grep -o '"api_base_url":"[^"]*"' | cut -d'"' -f4)
                if [ -n "$api_url" ]; then
                    echo "$api_url" > /tmp/uboost-api-base-url
                    log "API base URL updated: $api_url"
                fi
                
                echo "$config_content"
                return 0
            else
                log "✗ Invalid JSON from: $url"
            fi
        else
            log "✗ Failed to fetch from: $url"
        fi
    done
    
    log "❌ All RemoteConfig sources failed"
    return 1
}

# Получение кешированного конфига (если не устарел)
get_cached_config() {
    if [ ! -f "$REMOTE_CONFIG_CACHE" ] || [ ! -f "$REMOTE_CONFIG_TS" ]; then
        return 1
    fi
    
    local cache_age=$(($(date +%s) - $(cat "$REMOTE_CONFIG_TS")))
    
    if [ $cache_age -lt $CONFIG_TTL ]; then
        cat "$REMOTE_CONFIG_CACHE"
        return 0
    fi
    
    return 1
}

# Улучшенный парсинг JSON
parse_json_value() {
    local json="$1"
    local key="$2"
    echo "$json" | grep -o "\"$key\":\"[^\"]*\"" | head -1 | cut -d'"' -f4
}

# Основная функция проверки обновлений
check_firmware_update() {
    local current_version=$(uci get uboost-router.@uboost[0].firmware_version 2>/dev/null || echo "1.0.0.0")
    local remote_config=""
    
    log "Checking firmware update for version: $current_version"
    
    # Пробуем взять из кеша, если нет - запрашиваем новый
    remote_config=$(get_cached_config || fetch_remote_config)
    
    if [ $? -ne 0 ] || [ -z "$remote_config" ]; then
        log "Failed to get RemoteConfig"
        echo '{"current_version": "'"$current_version"'", "update_available": false, "error": "CONFIG_UNAVAILABLE"}'
        return 1
    fi
    
    # УЛУЧШЕННЫЙ ПАРСИНГ - удаляем переносы строк для надежного парсинга
    local clean_json=$(echo "$remote_config" | tr -d '\n\r' | sed 's/ //g')
    
    # Ищем update_info объект (теперь без переносов)
    local update_info_section=$(echo "$clean_json" | grep -o '"update_info":{[^}]*}')
    
    if [ -z "$update_info_section" ]; then
        log "No update_info section found in cleaned JSON"
        echo '{"current_version": "'"$current_version"'", "available_version": null, "update_available": false, "download_url": null}'
        return 0
    fi
    
    # Парсим данные из update_info
    local available_version=$(parse_json_value "$update_info_section" "available_version")
    local download_url=$(parse_json_value "$update_info_section" "download_url")
    
    log "Parsed - available_version: '$available_version', download_url: '$download_url'"
    
    # Если update_info null или пустой - обновлений нет
    if [ -z "$available_version" ] || [ "$available_version" = "null" ]; then
        echo '{"current_version": "'"$current_version"'", "available_version": null, "update_available": false, "download_url": null}'
        return 0
    fi
    
    # Сравниваем версии
    local update_available=false
    if [ "$current_version" != "$available_version" ]; then
        update_available=true
        log "Update available: $current_version -> $available_version"
    fi
    
    # Возвращаем результат
    echo '{"current_version": "'"$current_version"'", "available_version": "'"$available_version"'", "update_available": '"$update_available"', "download_url": "'"$download_url"'"}'
    return 0
}

# Принудительное обновление конфига (для ручной проверки)
force_update_check() {
    rm -f "$REMOTE_CONFIG_CACHE" "$REMOTE_CONFIG_TS"
    check_firmware_update
}

# Обновление версии в конфиге (после успешного обновления прошивки)
update_firmware_version() {
    local new_version="$1"
    if [ -n "$new_version" ]; then
        uci set uboost-router.@uboost[0].firmware_version="$new_version"
        uci commit uboost-router
        log "Firmware version updated to: $new_version"
    fi
}

# Отладочная информация
debug_info() {
    echo "=== Router Debug Information ==="
    echo "Model file content: '$(cat /tmp/sysinfo/model 2>/dev/null || echo 'NOT_FOUND')'"
    echo "Detected router: $(get_router_info)"
    echo "U-Boot env: $(fw_printenv 2>/dev/null | grep -i "model\|board" | head -1 || echo 'NOT_AVAILABLE')"
    echo "CPU info: $(cat /proc/cpuinfo 2>/dev/null | grep -i "machine\|model" | head -1 || echo 'NOT_AVAILABLE')"
    echo "Current firmware version: $(uci get uboost-router.@uboost[0].firmware_version 2>/dev/null || echo 'UNKNOWN')"
    echo "Remote config cache: $(ls -la $REMOTE_CONFIG_CACHE 2>/dev/null || echo 'NOT_FOUND')"
    echo "Remote config timestamp: $(cat $REMOTE_CONFIG_TS 2>/dev/null || echo 'NOT_FOUND')"
}

case "$1" in
    "check")
        check_firmware_update
        ;;
    "force-check")
        force_update_check
        ;;
    "update-version")
        update_firmware_version "$2"
        ;;
    "get-config")
        get_cached_config || fetch_remote_config
        ;;
    "get-router-info")
        get_router_info
        ;;
    "debug-info")
        debug_info
        ;;
    *)
        echo "Usage: $0 [check|force-check|update-version|get-config|get-router-info|debug-info]"
        exit 1
        ;;
esac
