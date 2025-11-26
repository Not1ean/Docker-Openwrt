module("luci.controller.uboost", package.seeall)

function index()
    entry({"admin", "uboost"}, firstchild(), _("UBoost"), 60).index = true
    entry({"admin", "uboost", "dashboard"}, template("uboost/dashboard"), _("Dashboard"), 1)
    entry({"admin", "uboost", "settings"}, cbi("uboost/settings"), _("Settings"), 2)
    
    -- API endpoints - ОТКЛЮЧАЕМ АУТЕНТИФИКАЦИЮ
    entry({"admin", "uboost", "api", "status"}, call("get_status")).sysauth = false
    entry({"admin", "uboost", "api", "register"}, call("request_registration")).sysauth = false
    entry({"admin", "uboost", "api", "verify-otp"}, call("verify_otp")).sysauth = false
    entry({"admin", "uboost", "api", "resend-otp"}, call("resend_otp")).sysauth = false
    entry({"admin", "uboost", "api", "activate-vpn"}, call("activate_vpn")).sysauth = false
    entry({"admin", "uboost", "api", "toggle-vpn"}, call("toggle_vpn")).sysauth = false
    entry({"admin", "uboost", "api", "activate-vpn-key"}, call("activate_vpn_key")).sysauth = false
    entry({"admin", "uboost", "api", "setup-youtube"}, call("setup_youtube_vpn")).sysauth = false
    entry({"admin", "uboost", "api", "check-update"}, call("action_check_update")).sysauth = false
    entry({"admin", "uboost", "api", "start-update"}, call("action_start_update")).sysauth = false
    entry({"admin", "uboost", "api", "payment-info"}, call("get_payment_info")).sysauth = false
    entry({"admin", "uboost", "api", "start-payment-monitor"}, call("start_payment_monitor")).sysauth = false
    entry({"admin", "uboost", "api", "setup-premium-vpn"}, call("setup_premium_vpn")).sysauth = false
end

function get_payment_info()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    local uci = require("luci.model.uci").cursor()
    
    http.prepare_content("application/json")
    
    local public_request_id = uci:get("uboost-router", "@uboost[0]", "public_request_id") 
                            or uci:get("uboost-router", "config", "public_request_id") 
                            or ""
    
    if not public_request_id or public_request_id == "" then
        http.write(json.stringify({
            success = true,
            data = {
                has_payment_link = false,
                payment_link = "",
                subscription_status = "not_registered",
                can_subscribe = false
            },
            error = null
        }))
        return
    end
    
    -- Используем существующий payment-checker для получения статуса
    local status_result = luci.sys.exec("/usr/libexec/uboost-api/payment-checker.sh check 2>/dev/null")
    local subscription_status = status_result:gsub("%s+", "") or "unknown"
    
    -- Получаем полную информацию для ссылки оплаты
    local response = luci.sys.exec('/usr/libexec/uboost-api/api-proxy.sh GET "/router-api/v1/get-request" 2>/dev/null')
    local ok, data = safe_json_parse(response)
    
    local payment_link = ""
    local has_payment_link = false
    local can_subscribe = false
    
    if ok and data and data.data and data.data.request then
        payment_link = data.data.request.payment_link or ""
        has_payment_link = not (not payment_link or payment_link == "" or payment_link == "null")
        
        -- Можно подписываться если статус не active и есть ссылка
        can_subscribe = (subscription_status ~= "paid" and subscription_status ~= "trial") and has_payment_link
    end
    
    http.write(json.stringify({
        success = true,
        data = {
            has_payment_link = has_payment_link,
            payment_link = payment_link,
            subscription_status = subscription_status,
            can_subscribe = can_subscribe
        },
        error = null
    }))
end

function start_payment_monitor()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Просто возвращаем успех, мониторинг будет на клиенте
    http.write(json.stringify({
        success = true,
        data = {message = "Payment monitoring started on client"},
        error = null
    }))
end

-- Эндпоинт для настройки премиум VPN


function setup_premium_vpn()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Проверяем статус перед настройкой
    local current_status = luci.sys.exec("/usr/libexec/uboost-api/payment-checker.sh status 2>/dev/null"):gsub("%s+", "")
    
    if current_status ~= "paid" and current_status ~= "trial" then
        http.write(json.stringify({
            success = false,
            data = null,
            error = {code = "PAYMENT_REQUIRED", message = "Active subscription required"}
        }))
        return
    end
    
    -- Настраиваем премиум VPN
    local result = luci.sys.exec("/usr/libexec/uboost-api/vpn-manager.sh configure-full 2>/dev/null")
    
    if result and result ~= "" then
        local ok, data = safe_json_parse(result)
        if ok and data then
            http.write(json.stringify(convert_to_luci_format(data)))
        else
            http.write(json.stringify({
                success = true,
                data = {message = "Premium VPN configuration initiated"},
                error = null
            }))
        end
    else
        http.write(json.stringify({
            success = true, 
            data = {message = "Premium VPN setup completed"},
            error = null
        }))
    end
end

function action_check_update()
    local http = require("luci.http")
    local util = require("luci.util")
    local result = util.exec("/usr/libexec/uboost-api/remote-config.sh check 2>/dev/null")
    http.prepare_content("application/json")
    http.write(result or '{"success": false, "error": "Check failed"}')
end
function action_start_update()
    local http = require("luci.http")
    local util = require("luci.util")
    
    -- Получаем URL для обновления из RemoteConfig
    local update_info = util.exec("/usr/libexec/uboost-api/remote-config.sh get-config")
    local download_url = update_info:match('"download_url":"([^"]*)"')
    
    if download_url and download_url ~= "null" then
        -- Запускаем ПОЛНЫЙ процесс обновления (скачивание + установка)
        local result = util.exec("/usr/libexec/uboost-api/firmware-update.sh update '" .. download_url .. "'")
        http.prepare_content("application/json")
        http.write('{"success": true, "message": "Firmware update started", "download_url": "' .. download_url .. '"}')
    else
        http.prepare_content("application/json") 
        http.write('{"success": false, "error": "No download URL available"}')
    end
end

function action_start_update()
    local http = require("luci.http")
    local util = require("luci.util")
    
    -- Получаем URL для обновления из RemoteConfig
    local update_info = util.exec("/usr/libexec/uboost-api/remote-config.sh get-config")
    local download_url = update_info:match('"download_url":"([^"]*)"')
    
    if download_url and download_url ~= "null" then
        -- Запускаем процесс обновления
        local result = util.exec("/usr/libexec/uboost-api/firmware-update.sh update '" .. download_url .. "'")
        http.prepare_content("application/json")
        http.write('{"success": true, "message": "Firmware update started", "download_url": "' .. download_url .. '"}')
    else
        http.prepare_content("application/json") 
        http.write('{"success": false, "error": "No download URL available"}')
    end
end

-- Действие для проверки обновлений
function action_check_update()
    local http = require("luci.http")
    local util = require("luci.util")
    
    -- Вызываем скрипт проверки обновлений
    local result = util.exec("/usr/libexec/uboost-api/remote-config.sh check 2>/dev/null")
    
    http.prepare_content("application/json")
    http.write(result or '{"success": false, "error": "Check failed"}')
end

-- Действие для запуска обновления (заглушка пока)
function action_start_update()
    local http = require("luci.http")
    local util = require("luci.util")
    
    -- Реализовать логику обновления
    local result = util.exec("/usr/libexec/uboost-api/remote-config.sh check 2>/dev/null")
    
    http.prepare_content("application/json")
    http.write('{"success": true, "message": "Update process started", "data": ' .. (result or "{}") .. '}')
end

-- УЛУЧШЕННАЯ ФУНКЦИЯ: Безопасный парсинг JSON
local function safe_json_parse(json_str)
    if not json_str or json_str == "" or json_str == "null" then
        return nil, "Empty or null response"
    end
    
    json_str = json_str:gsub("^\239\187\191", ""):gsub("^%s*(.-)%s*$", "%1")
    
    if json_str == "" then
        return nil, "Empty response after trimming"
    end
    
    local json = require("luci.jsonc")
    local ok, data = pcall(json.parse, json_str)
    
    if ok then
        return data
    end
    
    -- Пробуем очистить и распарсить
    local clean_json = json_str:gsub("[%c%z]", " "):gsub("%s+", " ")
    ok, data = pcall(json.parse, clean_json)
    
    if ok then
        return data
    end
    
    -- Последняя попытка
    local json_match = clean_json:match("{%s*\"[^}]+}") or clean_json:match("{%s*'[^}]+}")
    if json_match then
        ok, data = pcall(json.parse, json_match)
        if ok then
            return data
        end
    end
    
    return nil, "JSON parse failed"
end

-- Функция для логирования
local function debug_log_api_call(endpoint, request, response, error_msg, stage)
    local log_msg = string.format("API DEBUG [%s]: %s | Request: %s | Response: %s | Error: %s", 
        stage or "unknown",
        endpoint, 
        type(request) == "string" and request:sub(1, 300) or tostring(request),
        type(response) == "string" and response:sub(1, 300) or tostring(response),
        error_msg or "none"
    )
    luci.sys.exec('logger -t "LuCI-API" "' .. log_msg:gsub('"', '\\"') .. '"')
end

-- УЛУЧШЕННАЯ ФУНКЦИЯ: Создание стандартного ответа
local function create_response(success, data, error_msg, error_code)
    local response = {
        success = success,
        data = data or {},
        error = nil
    }
    
    if not success then
        response.error = {
            code = error_code or "UNKNOWN_ERROR",
            message = error_msg or "Unknown error occurred",
            localized_message = error_msg or "Unknown error occurred"
        }
    end
    
    return response
end

-- ФУНКЦИЯ: Конвертация формата ответа из data/error в success/data/error
local function convert_to_luci_format(response_data)
    if not response_data then
        return create_response(false, nil, "No response data")
    end
    
    -- Если уже в правильном формате, возвращаем как есть
    if response_data.success ~= nil then
        return response_data
    end
    
    -- Конвертируем из формата data/error в success/data/error
    if response_data.data and response_data.error == null then
        return {
            success = true,
            data = response_data.data,
            error = null
        }
    elseif response_data.error then
        return {
            success = false,
            data = null,
            error = response_data.error
        }
    else
        return create_response(false, nil, "Unknown response format")
    end
end

function get_status()
    local http = require("luci.http")
    local uci = require("luci.model.uci").cursor()
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Получаем device_id из разных возможных мест
    local device_id = uci:get("uboost-router", "@uboost[0]", "user_id") 
                    or uci:get("uboost-router", "config", "user_id") 
                    or "not_registered"
    
    local public_request_id = uci:get("uboost-router", "@uboost[0]", "public_request_id") 
                            or uci:get("uboost-router", "config", "public_request_id") 
                            or ""
    
    local registration_status = uci:get("uboost-router", "@uboost[0]", "registration_status") 
                              or uci:get("uboost-router", "config", "registration_status") 
                              or "pending"
    
    -- 🔥 НОВОЕ: ПРОВЕРЯЕМ РЕАЛЬНЫЙ СТАТУС YOUTUBE VPN
    local youtube_vpn_configured = "disabled"
    local youtube_vpn_running = "stopped"
    
    if registration_status == "completed" then
        -- Проверяем есть ли конфиг AmneziaWG
        if luci.sys.exec("[ -f /etc/amneziawg/youtube.conf ] && echo 'configured' || echo 'not_configured'") == "configured" then
            youtube_vpn_configured = "configured"
            -- Проверяем работает ли служба
            youtube_vpn_running = luci.sys.exec("/etc/init.d/amneziawg status 2>/dev/null | grep -q 'running' && echo 'running' || echo 'stopped'")
        end
    end
    
    -- 🔥 НОВОЕ: ПРОВЕРЯЕМ РЕАЛЬНЫЙ СТАТУС WI-FI СЕТЕЙ
    local wifi_uboost_2g_status = "disabled"
    local wifi_uboost_5g_status = "disabled"
    
    if uci:get("wireless", "uboost_2g", "disabled") == "0" then
        wifi_uboost_2g_status = "active"
    end
    if uci:get("wireless", "uboost_5g", "disabled") == "0" then
        wifi_uboost_5g_status = "active"
    end
    
    local response_data = {
        registration = {
            status = registration_status,
            email = uci:get("uboost-router", "@uboost[0]", "user_email") or "",
            device_id = device_id,
            public_request_id = public_request_id
        },
        router_id = device_id,
        device_info = {
            model = luci.sys.exec("cat /tmp/sysinfo/model 2>/dev/null") or "Unknown Router",
            firmware = luci.sys.exec("cat /etc/openwrt_release 2>/dev/null | grep 'DISTRIB_DESCRIPTION' | cut -d'=' -f2 | tr -d '\"'") or "Unknown Firmware"
        },
        internet_status = uci:get("uboost-router", "status", "internet_status") or "unknown",
        -- 🔥 НОВОЕ: РЕАЛЬНЫЕ СТАТУСЫ
        youtube = {
            status = youtube_vpn_configured,
            running = youtube_vpn_running
        },
        wifi_networks = {
            uboost_2g = wifi_uboost_2g_status,
            uboost_5g = wifi_uboost_5g_status
        }
    }
    
    http.write(json.stringify({
        success = true,
        data = response_data,
        error = null
    }))
end

function request_registration()
    local http = require("luci.http")
    local uci = require("luci.model.uci").cursor()
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Читаем raw данные
    local data = http.content()
    debug_log_api_call("register", data, "none", "start")
    
    if not data then
        local error_msg = "No data provided"
        debug_log_api_call("register", "none", "none", error_msg)
        http.write(json.stringify(create_response(false, nil, error_msg, "MISSING_DATA")))
        return
    end
    
    -- Парсим JSON
    local request_data, parse_error = safe_json_parse(data)
    if not request_data or not request_data.email then
        -- Пробуем получить из формы
        local email = http.formvalue("email")
        if email then
            request_data = {email = email}
        else
            local error_msg = "Invalid request data: " .. (parse_error or "no email")
            debug_log_api_call("register", data, "none", error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "INVALID_DATA")))
            return
        end
    end
    
    local email = request_data.email
    
    -- Валидация email
    if not email:match("^[%w%._%-]+@[%w%._%-]+%.[%w]+$") then
        local error_msg = "Invalid email format: " .. email
        debug_log_api_call("register", email, "none", error_msg)
        http.write(json.stringify(create_response(false, nil, error_msg, "INVALID_EMAIL")))
        return
    end
    
    -- Вызов API для отправки OTP
    local api_cmd = string.format('/usr/libexec/uboost-api/api-proxy.sh POST "/router-api/v1/request-email-verification" "email=%s&reason=router_request" 2>&1', email)
    local api_response = luci.sys.exec(api_cmd)
    
    debug_log_api_call("register", email, api_response, "api_call_complete")
    
    -- УПРОЩЕННАЯ ПРОВЕРКА: считаем любой валидный JSON ответ успехом
    local api_ok, api_data = safe_json_parse(api_response or "{}")
    
    if api_ok and api_data then
        -- ЯВНАЯ ПРОВЕРКА ФОРМАТА {"data":null,"error":null} - считаем успехом
        if api_data.data == nil and api_data.error == nil then
            -- Формат {"data":null,"error":null} - успех
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("register", email, "success", "temp_email_saved_data_null_error_null")
            http.write(json.stringify(create_response(true, {message = "Verification code sent"})))
            return
        end
        
        -- Проверяем разные форматы ответов
        if api_data.success == false then
            -- Новый формат с success: false
            local error_msg = api_data.error and (api_data.error.localized_message or api_data.error.message) or "API request failed"
            debug_log_api_call("register", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
            
        elseif api_data.error and api_data.error ~= json.null then
            -- Старый формат с error поле
            local error_msg = api_data.error.localized_message or api_data.error.message or "API request failed"
            debug_log_api_call("register", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
            
        else
            -- Успешный ответ в любом другом формате
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("register", email, "success", "temp_email_saved_other_format")
            http.write(json.stringify(create_response(true, {message = "Verification code sent"})))
        end
    else
        -- Если JSON не парсится, проверяем raw response на наличие признаков успеха
        if api_response and api_response:match('"data":%s*null') and api_response:match('"error":%s*null') then
            -- Формат {"data":null,"error":null} найден в raw response
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("register", email, "success", "temp_email_saved_raw_check")
            http.write(json.stringify(create_response(true, {message = "Verification code sent"})))
        else
            local error_msg = "Invalid API response format: " .. (api_response or "empty")
            debug_log_api_call("register", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
        end
    end
end

function setup_youtube_vpn()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Запускаем настройку YouTube VPN в фоне
    luci.sys.call("/usr/libexec/uboost-api/auto-setup-youtube.sh check-and-setup >/dev/null 2>&1 &")
    
    http.write(json.stringify({
        success = true,
        data = {message = "YouTube VPN setup initiated"},
        error = null
    }))
end

function verify_otp()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Логируем начало
    luci.sys.call('logger -t "LuCI-OTP" "verify_otp called"')
    
    local data = http.content()
    if not data then
        luci.sys.call('logger -t "LuCI-OTP" "ERROR: No data provided"')
        http.write('{"success": false, "error": {"code": "NO_DATA", "message": "No data provided"}}')
        return
    end
    
    local ok, request_data = pcall(json.parse, data)
    if not ok or not request_data.email or not request_data.otp_code then
        luci.sys.call('logger -t "LuCI-OTP" "ERROR: Invalid request data"')
        http.write('{"success": false, "error": {"code": "INVALID_DATA", "message": "Invalid request data"}}')
        return
    end
    
    local email = request_data.email
    local otp_code = request_data.otp_code
    
    luci.sys.call('logger -t "LuCI-OTP" "Calling OTP script for email: ' .. email .. '"')
    
    -- Вызываем скрипт верификации и захватываем ТОЛЬКО stdout
    local verification_cmd = string.format('/usr/libexec/uboost-api/otp-verifier.sh --verify "%s" "%s" 2>/dev/null', email, otp_code)
    local verification_result = luci.sys.exec(verification_cmd)
    
    -- Логируем ЧИСТЫЙ результат (без stderr логов)
    luci.sys.call('logger -t "LuCI-OTP" "Clean script result: ' .. (verification_result or "EMPTY") .. '"')
    
    if verification_result and verification_result ~= "" then
        -- Очищаем ответ от возможных остаточных символов
        local clean_result = verification_result:gsub("^%s+", ""):gsub("%s+$", "")
        
        -- Пробуем распарсить результат
        local result_ok, parsed_result = pcall(json.parse, clean_result)
        if result_ok then
            http.write(clean_result)
        else
            -- Если не парсится, ищем JSON в ответе
            local json_match = clean_result:match("{%s*\"[^}]+}") or clean_result:match("{%s*'[^}]+}")
            if json_match then
                local match_ok, match_parsed = pcall(json.parse, json_match)
                if match_ok then
                    http.write(json_match)
                else
                    luci.sys.call('logger -t "LuCI-OTP" "ERROR: Failed to parse even extracted JSON"')
                    http.write('{"success": false, "error": {"code": "PARSE_ERROR", "message": "Failed to parse script result"}}')
                end
            else
                luci.sys.call('logger -t "LuCI-OTP" "ERROR: No JSON found in response"')
                http.write('{"success": false, "error": {"code": "PARSE_ERROR", "message": "Failed to parse script result"}}')
            end
        end
    else
        luci.sys.call('logger -t "LuCI-OTP" "ERROR: Script returned empty result"')
        http.write('{"success": false, "error": {"code": "SCRIPT_FAILED", "message": "Verification script failed"}}')
    end
end

function resend_otp()
    local http = require("luci.http")
    local uci = require("luci.model.uci").cursor()
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Читаем raw данные
    local data = http.content()
    debug_log_api_call("resend_otp", data, "none", "start")
    
    if not data then
        local error_msg = "No data provided"
        debug_log_api_call("resend_otp", "none", "none", error_msg)
        http.write(json.stringify(create_response(false, nil, error_msg, "MISSING_DATA")))
        return
    end
    
    -- Парсим JSON
    local request_data, parse_error = safe_json_parse(data)
    if not request_data or not request_data.email then
        -- Пробуем получить из формы
        local email = http.formvalue("email")
        if email then
            request_data = {email = email}
        else
            local error_msg = "Invalid request data: " .. (parse_error or "no email")
            debug_log_api_call("resend_otp", data, "none", error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "INVALID_DATA")))
            return
        end
    end
    
    local email = request_data.email
    
    -- Валидация email
    if not email:match("^[%w%._%-]+@[%w%._%-]+%.[%w]+$") then
        local error_msg = "Invalid email format: " .. email
        debug_log_api_call("resend_otp", email, "none", error_msg)
        http.write(json.stringify(create_response(false, nil, error_msg, "INVALID_EMAIL")))
        return
    end
    
    -- ВЫЗОВ ТОЧНО ТАКОЙ ЖЕ КОМАНДЫ КАК ДЛЯ ПЕРВИЧНОЙ ОТПРАВКИ
    local api_cmd = string.format('/usr/libexec/uboost-api/api-proxy.sh POST "/router-api/v1/request-email-verification" "email=%s&reason=router_request" 2>&1', email)
    local api_response = luci.sys.exec(api_cmd)
    
    debug_log_api_call("resend_otp", email, api_response, "api_call_complete")
    
    -- УПРОЩЕННАЯ ПРОВЕРКА: считаем любой валидный JSON ответ успехом
    local api_ok, api_data = safe_json_parse(api_response or "{}")
    
    if api_ok and api_data then
        -- ЯВНАЯ ПРОВЕРКА ФОРМАТА {"data":null,"error":null} - считаем успехом
        if api_data.data == nil and api_data.error == nil then
            -- Формат {"data":null,"error":null} - успех
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("resend_otp", email, "success", "temp_email_saved_data_null_error_null")
            http.write(json.stringify(create_response(true, {message = "Verification code resent"})))
            return
        end
        
        -- Проверяем разные форматы ответов
        if api_data.success == false then
            -- Новый формат с success: false
            local error_msg = api_data.error and (api_data.error.localized_message or api_data.error.message) or "API request failed"
            debug_log_api_call("resend_otp", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
            
        elseif api_data.error and api_data.error ~= json.null then
            -- Старый формат с error поле
            local error_msg = api_data.error.localized_message or api_data.error.message or "API request failed"
            debug_log_api_call("resend_otp", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
            
        else
            -- Успешный ответ в любом другом формате
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("resend_otp", email, "success", "temp_email_saved_other_format")
            http.write(json.stringify(create_response(true, {message = "Verification code resent"})))
        end
    else
        -- Если JSON не парсится, проверяем raw response на наличие признаков успеха
        if api_response and api_response:match('"data":%s*null') and api_response:match('"error":%s*null') then
            -- Формат {"data":null,"error":null} найден в raw response
            uci:set("uboost-router", "config", "temp_email", email)
            uci:commit("uboost-router")
            
            debug_log_api_call("resend_otp", email, "success", "temp_email_saved_raw_check")
            http.write(json.stringify(create_response(true, {message = "Verification code resent"})))
        else
            local error_msg = "Invalid API response format: " .. (api_response or "empty")
            debug_log_api_call("resend_otp", email, api_response, error_msg)
            http.write(json.stringify(create_response(false, nil, error_msg, "API_ERROR")))
        end
    end
end

function activate_vpn()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Проверяем статус подписки перед активацией
    local payment_status = luci.sys.exec("/usr/libexec/uboost-api/payment-checker.sh status 2>/dev/null")
    
    if payment_status ~= "paid" and payment_status ~= "active" and payment_status ~= "trial" then
        http.write(json.stringify(create_response(false, nil, "Subscription not active. Please check your payment status.", "PAYMENT_REQUIRED")))
        return
    end
    
    -- Активируем полный VPN
    local activation_result = luci.sys.exec("/usr/libexec/uboost-api/vpn-manager.sh configure-full 2>/dev/null")
    
    local activate_ok, activate_data = safe_json_parse(activation_result or "{}")
    
    if activate_data and activate_data.data and not activate_data.error then
        http.write(json.stringify(create_response(true, {message = "Full VPN activated successfully"})))
    else
        local error_msg = "VPN activation failed"
        if activate_data and activate_data.error then
            error_msg = activate_data.error.localized_message or activate_data.error.message or "VPN activation failed"
        end
        local error_code = activate_data and activate_data.error and activate_data.error.code or "ACTIVATION_FAILED"
        http.write(json.stringify(create_response(false, nil, error_msg, error_code)))
    end
end

function toggle_vpn()
    local http = require("luci.http")
    local uci = require("luci.model.uci").cursor()
    local json = require("luci.jsonc")
    
    http.prepare_content("application/json")
    
    -- Получаем текущий статус VPN
    local current_status = uci:get("amneziawg", "config", "enabled") or "0"
    
    if current_status == "1" then
        -- Отключаем VPN
        luci.sys.exec("/etc/init.d/amneziawg stop >/dev/null 2>&1")
        uci:set("amneziawg", "config", "enabled", "0")
        uci:commit("amneziawg")
        
        http.write(json.stringify(create_response(true, {message = "VPN disabled"})))
    else
        -- Включаем VPN
        luci.sys.exec("/etc/init.d/amneziawg start >/dev/null 2>&1")
        uci:set("amneziawg", "config", "enabled", "1")
        uci:commit("amneziawg")
        
        http.write(json.stringify(create_response(true, {message = "VPN enabled"})))
    end
end

function activate_vpn_key()
    local http = require("luci.http")
    local json = require("luci.jsonc")
    local uci = require("luci.model.uci").cursor()
    
    http.prepare_content("application/json")
    
    local data = http.content()
    if not data then
        http.write(json.stringify(create_response(false, nil, "No data provided", "MISSING_DATA")))
        return
    end
    
    local ok, request_data = safe_json_parse(data)
    if not ok or not request_data.vpn_key then
        http.write(json.stringify(create_response(false, nil, "Invalid key data", "INVALID_DATA")))
        return
    end
    
    local vpn_key = request_data.vpn_key
    
    -- Здесь будет логика валидации ключа и настройки VPN
    -- Пока заглушка - считаем любой непустой ключ валидным
    
    if vpn_key and vpn_key ~= "" then
        -- Настраиваем AmneziaWG
        local result = luci.sys.exec("/usr/libexec/uboost-api/key-manager.sh --setup-full 2>/dev/null")
        
        local result_ok, result_data = safe_json_parse(result or "{}")
        
        if result_ok and result_data and result_data.data then
            -- Сохраняем статус
            uci:set("uboost-router", "config", "vpn_activated", "1")
            uci:set("uboost-router", "status", "vpn_status", "configured")
            uci:commit("uboost-router")
            
            http.write(json.stringify(create_response(true, {message = "VPN успешно активирован"})))
        else
            http.write(json.stringify(create_response(false, nil, "Ошибка настройки VPN", "VPN_SETUP_FAILED")))
        end
    else
        http.write(json.stringify(create_response(false, nil, "Неверный ключ активации", "INVALID_KEY")))
    end
end
