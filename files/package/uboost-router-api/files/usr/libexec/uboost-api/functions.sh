#!/bin/sh

# Общие функции для Uboost API - ПОЛНАЯ ВЕРСИЯ
LOG_TAG="Uboost-API"

#log() {
#    logger -t "$LOG_TAG" "$1"
#    # ВСЕ ЛОГИ ТОЛЬКО В stderr (>&2)
#    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >&2
#}

get_config_value() {
    local key="$1"
    local config_file="${2:-/etc/config/uboost-router}"
    uci get "${config_file}.@uboost[0].${key}" 2>/dev/null || \
    uci get "${config_file}.config.${key}" 2>/dev/null || echo ""
}

set_config_value() {
    local key="$1"
    local value="$2"
    local config_file="${3:-/etc/config/uboost-router}"
    
    # Пробуем разные возможные пути в конфиге
    if uci get "${config_file}.@uboost[0]" >/dev/null 2>&1; then
        uci set "${config_file}.@uboost[0].${key}=${value}"
    elif uci get "${config_file}.config" >/dev/null 2>&1; then
        uci set "${config_file}.config.${key}=${value}"
    else
        log "ERROR: Cannot find config section in $config_file"
        return 1
    fi
    
    uci commit "$config_file"
}

get_serial_number() {
    local serial
    serial=$(cat /tmp/sysinfo/serial_number 2>/dev/null)
    if [ -z "$serial" ]; then
        serial=$(dd if=/dev/urandom bs=1 count=8 2>/dev/null | hexdump -e '8/1 "%02x"')
    fi
    echo "$serial"
}

generate_uuid() {
    cat /proc/sys/kernel/random/uuid 2>/dev/null || \
    echo "$(date +%s | sha256sum | cut -d' ' -f1 | head -c 32)"
}

check_internet_connection() {
    log "Checking internet connectivity..."
    
    # Проверяем базовую сетевую доступность
    if ! ip route show default 2>/dev/null | grep -q default; then
        log "No default route configured"
        return 1
    fi
    
    # Проверяем несколько endpoints для надежности
    local test_hosts="8.8.8.8 1.1.1.1 208.67.222.222"
    local connected=0
    
    for host in $test_hosts; do
        if ping -c1 -W3 "$host" >/dev/null 2>&1; then
            log "✓ Ping test passed: $host"
            connected=1
            break
        else
            log "✗ Ping test failed: $host"
        fi
    done
    
    if [ $connected -eq 0 ]; then
        log "All ping tests failed"
        return 1
    fi
    
    # Проверяем DNS разрешение
    if nslookup google.com >/dev/null 2>&1 || nslookup 8.8.8.8 >/dev/null 2>&1; then
        log "✓ DNS resolution: OK"
    else
        log "✗ DNS resolution: FAILED"
        return 1
    fi
    
    # Проверяем HTTPS доступность (бэкенд API)
    if curl -s --connect-timeout 5 --max-time 10 -I https://wroubst.click/ >/dev/null 2>&1; then
        log "✓ Backend API reachable: OK"
        return 0
    else
        log "⚠ Backend API temporarily unreachable (may be normal during setup)"
        # Возвращаем успех, если базовая connectivity есть, даже если бэкенд недоступен
        return 0
    fi
}

# Функция для проверки ответов API в новом формате (data/error)
check_api_response_new() {
    local response="$1"
    
    # Если ответ пустой - ошибка
    if [ -z "$response" ]; then
        log "Empty API response"
        return 1
    fi
    
    # Проверяем базовую структуру JSON
    if ! echo "$response" | grep -qE '^[[:space:]]*\{'; then
        log "Invalid JSON response (does not start with brace): $(echo "$response" | head -c 100)"
        return 1
    fi
    
    # Новый формат: если есть data и error = null - успех
    if echo "$response" | grep -q '"data"' && echo "$response" | grep -q '"error":\s*null'; then
        return 0
    fi
    
    # Если содержит явный error с кодом - ошибка
    if echo "$response" | grep -q '"error"\s*:\s*{\s*"code"\s*:' || echo "$response" | grep -q '"success":\s*false'; then
        local error_code=$(extract_json_value "$response" "code")
        local error_msg=$(extract_json_value "$response" "localized_message")
        log "API response contains error: $error_code - $error_msg"
        return 1
    fi
    
    log "API response format unknown or ambiguous: $(echo "$response" | head -c 200)"
    return 1
}

# Старая функция для обратной совместимости
check_api_response() {
    local response="$1"
    
    # Сначала пробуем новый формат
    if check_api_response_new "$response"; then
        return 0
    fi
    
    # Затем старый формат для обратной совместимости
    if [ -z "$response" ]; then
        log "Empty API response"
        return 1
    fi
    
    if ! echo "$response" | grep -qE '^[[:space:]]*\{'; then
        log "Invalid JSON response: $(echo "$response" | head -c 100)"
        return 1
    fi
    
    if echo "$response" | grep -q '"success":\s*true'; then
        return 0
    fi
    
    if echo "$response" | grep -q '"data"' && ! echo "$response" | grep -q '"error"'; then
        return 0
    fi
    
    if echo "$response" | grep -q '"data":\s*null' && echo "$response" | grep -q '"error":\s*null'; then
        log "API response: data:null, error:null - treating as SUCCESS"
        return 0
    fi
    
    return 1
}

# УЛУЧШЕННАЯ ФУНКЦИЯ: Извлечение данных из JSON
extract_json_value() {
    local json="$1"
    local key="$2"
    
    if [ -z "$json" ] || [ -z "$key" ]; then
        echo ""
        return
    fi
    
    # Удаляем пробелы и переносы для надежного парсинга
    local clean_json=$(echo "$json" | tr -d '\n\r' | sed 's/ //g')
    
    # Ищем ключ:значение в формате "key":"value"
    echo "$clean_json" | grep -o "\"$key\":\"[^\"]*\"" | cut -d'"' -f4
}

# УЛУЧШЕННАЯ ФУНКЦИЯ: Извлечение данных из объекта data
extract_data_value() {
    local json="$1"
    local key="$2"
    
    # Удаляем пробелы и переносы
    local clean_json=$(echo "$json" | tr -d '\n\r' | sed 's/ //g')
    
    # Ищем в объекте data: "data":{"key":"value"}
    echo "$clean_json" | grep -o "\"data\":{\"$key\":\"[^\"]*\"" | cut -d'"' -f6
}

# УЛУЧШЕННАЯ ФУНКЦИЯ: Извлечение данных из API ответа (универсальная)
extract_api_data() {
    local json="$1"
    local key="$2"
    
    if [ -z "$json" ] || [ -z "$key" ]; then
        echo ""
        return
    fi
    
    # Пробуем извлечь из data.request (новый формат)
    local value=$(echo "$json" | grep -o "\"data\"[^}]*\"request\"[^}]*\"$key\":\"[^\"]*\"" | cut -d'"' -f8)
    
    if [ -n "$value" ]; then
        echo "$value"
        return
    fi
    
    # Пробуем извлечь из data.request с null значениями
    value=$(echo "$json" | grep -o "\"data\"[^}]*\"request\"[^}]*\"$key\":[^,}]*" | cut -d':' -f2 | sed 's/^[ \t]*//;s/[ \t]*$//;s/^"//;s/"$//')
    
    if [ -n "$value" ] && [ "$value" != "null" ]; then
        echo "$value"
        return
    fi
    
    # Пробуем прямой поиск в JSON
    value=$(echo "$json" | grep -o "\"$key\":\"[^\"]*\"" | cut -d'"' -f4)
    
    if [ -n "$value" ]; then
        echo "$value"
        return
    fi
    
    # Пробуем прямой поиск с null значениями
    value=$(echo "$json" | grep -o "\"$key\":[^,}]*" | cut -d':' -f2 | sed 's/^[ \t]*//;s/[ \t]*$//;s/^"//;s/"$//')
    
    if [ -n "$value" ] && [ "$value" != "null" ]; then
        echo "$value"
        return
    fi
    
    echo ""
}

# УЛУЧШЕННАЯ ФУНКЦИЯ: Логирование API запросов
log_api_call() {
    local method="$1"
    local endpoint="$2"
    local data="$3"
    local response="$4"
    local status="$5"
    
    log "API $method $endpoint - Status: $status"
    if [ -n "$data" ]; then
        log "Request data: $data"
    fi
    if [ -n "$response" ]; then
        # Логируем только краткую информацию об ответе
        if check_api_response_new "$response"; then
            log "Response: SUCCESS (data/error format)"
        elif echo "$response" | grep -q '"success":\s*true'; then
            log "Response: SUCCESS (success: true)"
        elif echo "$response" | grep -q '"data"'; then
            log "Response: SUCCESS (contains data)"
        else
            local error_code=$(extract_json_value "$response" "code")
            local error_msg=$(extract_json_value "$response" "localized_message")
            if [ -n "$error_code" ]; then
                log "Response: ERROR - $error_code: $error_msg"
            else
                log "Response: UNKNOWN_FORMAT"
            fi
        fi
    fi
}

# УЛУЧШЕННАЯ ФУНКЦИЯ: Безопасное выполнение API запросов
safe_api_call() {
    local method="$1"
    local endpoint="$2" 
    local data="$3"
    local retries="${4:-3}"
    local timeout="${5:-10}"
    
    for i in $(seq 1 $retries); do
        log "API attempt $i/$retries: $method $endpoint"
        
        local response=$(/usr/libexec/uboost-api/api-proxy.sh "$method" "$endpoint" "$data")
        
        if check_api_response_new "$response"; then
            log_api_call "$method" "$endpoint" "$data" "$response" "SUCCESS"
            echo "$response"
            return 0
        else
            local error_code=$(extract_json_value "$response" "code")
            log_api_call "$method" "$endpoint" "$data" "$response" "FAILED ($error_code)"
            
            if [ $i -lt $retries ]; then
                local backoff_time=$((i * 2))
                log "Retrying in $backoff_time seconds..."
                sleep $backoff_time
            fi
        fi
    done
    
    log "All API attempts failed for $method $endpoint"
    echo '{"data": null, "error": {"code": "API_MAX_RETRIES", "localized_message": "All API attempts failed"}}'
    return 1
}

check_backend_connectivity() {
    log "Checking backend API connectivity..."
    
    if ! check_internet_connection; then
        log "No internet connection available"
        return 1
    fi
    
    # Специфическая проверка доступности бэкенда
    local backend_url="https://wroubst.click"
    local timeout=10
    local retries=2
    
    for i in $(seq 1 $retries); do
        log "Backend connectivity attempt $i/$retries..."
        
        if curl -s --connect-timeout $timeout --max-time $timeout -I "$backend_url" >/dev/null 2>&1; then
            log "✓ Backend API is reachable"
            return 0
        elif curl -s --connect-timeout $timeout --max-time $timeout "$backend_url" >/dev/null 2>&1; then
            log "✓ Backend API is reachable (with content)"
            return 0
        else
            log "✗ Backend connectivity attempt $i failed"
            sleep 1
        fi
    done
    
    log "Backend API is unreachable after $retries attempts"
    return 1
}

validate_email() {
    local email="$1"
    echo "$email" | grep -qE '^[^\s@]+@[^\s@]+\.[^\s@]+$'
    return $?
}

# Функция для отправки уведомлений в систему
send_notification() {
    local message="$1"
    local type="${2:-info}"
    
    case "$type" in
        "error")
            log "ERROR: $message"
            ;;
        "warning") 
            log "WARNING: $message"
            ;;
        "success")
            log "SUCCESS: $message"
            ;;
        *)
            log "INFO: $message"
            ;;
    esac
}

# Функция для проверки зависимостей
check_dependencies() {
    local missing=""
    local deps="uci curl nslookup ping"
    
    for dep in $deps; do
        if ! command -v "$dep" >/dev/null 2>&1; then
            missing="$missing $dep"
        fi
    done
    
    if [ -n "$missing" ]; then
        log "Missing dependencies:$missing"
        return 1
    fi
    
    # Проверяем наличие CA certificates для HTTPS
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ] && [ ! -d /etc/ssl/certs ]; then
        log "WARNING: CA certificates may not be installed"
    fi
    
    return 0
}

# Функция для безопасного выполнения команд
safe_exec() {
    local command="$1"
    local description="$2"
    
    log "Executing: $description"
    eval "$command"
    local exit_code=$?
    
    if [ $exit_code -ne 0 ]; then
        log "ERROR: $description failed with exit code $exit_code"
        return $exit_code
    else
        log "SUCCESS: $description completed"
        return 0
    fi
}

# НОВАЯ ФУНКЦИЯ: Валидация JSON ответа
validate_json_response() {
    local json="$1"
    local expected_fields="$2"
    
    if [ -z "$json" ]; then
        return 1
    fi
    
    # Проверяем базовую структуру
    if ! echo "$json" | grep -qE '^[[:space:]]*\{'; then
        return 1
    fi
    
    # Проверяем обязательные поля если указаны
    if [ -n "$expected_fields" ]; then
        for field in $expected_fields; do
            if ! echo "$json" | grep -q "\"$field\""; then
                log "Missing expected field: $field"
                return 1
            fi
        done
    fi
    
    return 0
}

# НОВАЯ ФУНКЦИЯ: Простой парсинг JSON для shell
simple_json_get() {
    local json="$1"
    local key="$2"
    
    if [ -z "$json" ] || [ -z "$key" ]; then
        echo ""
        return
    fi
    
    # Простой поиск ключа: "key": "value"
    echo "$json" | grep -o "\"$key\"\s*:\s*\"[^\"]*\"" | head -1 | cut -d'"' -f4
}

# Функции для работы с WireGuard конфигурацией
is_wireguard_config() {
    local config="$1"
    echo "$config" | grep -q "\[Interface\]" && echo "$config" | grep -q "PrivateKey"
    return $?
}

parse_wireguard_config() {
    local config="$1"
    local private_key=$(echo "$config" | grep "PrivateKey" | cut -d'=' -f2 | sed 's/ //g')
    local endpoint=$(echo "$config" | grep "Endpoint" | cut -d'=' -f2 | sed 's/ //g')
    local address=$(echo "$config" | grep "Address" | cut -d'=' -f2 | sed 's/ //g')
    local dns=$(echo "$config" | grep "DNS" | cut -d'=' -f2 | sed 's/ //g')
    local public_key=$(echo "$config" | grep "PublicKey" | cut -d'=' -f2 | sed 's/ //g')
    
    echo "${private_key}|${endpoint}|${address}|${dns}|${public_key}"
}

# Функция для установки значений в конфиг интеграции
set_integration_config() {
    local key="$1"
    local value="$2"
    uci set uboost-integration.config.${key}="${value}" 2>/dev/null
    uci commit uboost-integration 2>/dev/null
}

# Функция для получения значений из конфига интеграции
get_integration_config() {
    local key="$1"
    uci get uboost-integration.config.${key} 2>/dev/null || echo ""
}

# Функция для проверки статуса сервисов
check_service_status() {
    local service="$1"
    if [ -f "/etc/init.d/$service" ] && /etc/init.d/$service enabled && /etc/init.d/$service running; then
        echo "running"
    else
        echo "stopped"
    fi
}

# Функция для перезапуска сервиса
restart_service() {
    local service="$1"
    if [ -f "/etc/init.d/$service" ]; then
        /etc/init.d/$service restart
        return $?
    else
        log "Service $service not found"
        return 1
    fi
}

# Функция для проверки наличия файла
check_file_exists() {
    local file="$1"
    if [ -f "$file" ]; then
        echo "exists"
    else
        echo "missing"
    fi
}

# Функция для создания директории если не существует
ensure_directory() {
    local dir="$1"
    if [ ! -d "$dir" ]; then
        mkdir -p "$dir"
        log "Created directory: $dir"
    fi
}

# Функция для получения IP адреса интерфейса
get_interface_ip() {
    local interface="$1"
    ip addr show dev "$interface" 2>/dev/null | grep -o 'inet [0-9.]*' | cut -d' ' -f2
}

# Функция для проверки порта
check_port() {
    local host="$1"
    local port="$2"
    nc -z -w 3 "$host" "$port" 2>/dev/null
    return $?
}

# Функция для получения внешнего IP
get_external_ip() {
    curl -s --connect-timeout 5 https://api.ipify.org 2>/dev/null || echo "unknown"
}

# Функция для проверки использования памяти
get_memory_usage() {
    free | awk 'NR==2{printf "%.1f/%.1f MB", $3/1024, $2/1024}'
}

# Функция для проверки использования диска
get_disk_usage() {
    df -h / | awk 'NR==2{print $4 " free / " $2 " total"}'
}

# Функция для логирования с меткой времени
log_with_timestamp() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] $message" >&2
}

# Функция для безопасного выполнения с таймаутом
execute_with_timeout() {
    local timeout="$1"
    local command="$2"
    local description="$3"
    
    log "Executing with timeout ${timeout}s: $description"
    timeout "$timeout" sh -c "$command"
    local exit_code=$?
    
    if [ $exit_code -eq 124 ]; then
        log "ERROR: $description timed out after ${timeout}s"
        return 1
    elif [ $exit_code -ne 0 ]; then
        log "ERROR: $description failed with exit code $exit_code"
        return $exit_code
    else
        log "SUCCESS: $description completed"
        return 0
    fi
}

# Функция для проверки версии пакета
get_package_version() {
    local package="$1"
    opkg list-installed "$package" 2>/dev/null | awk '{print $3}' || echo "not installed"
}

# Функция для проверки обновлений пакета
check_package_update() {
    local package="$1"
    opkg list-upgradable | grep -q "^$package"
    return $?
}
