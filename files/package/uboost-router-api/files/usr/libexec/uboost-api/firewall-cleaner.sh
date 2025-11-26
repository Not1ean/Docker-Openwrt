#!/bin/sh

# UBoost Firewall Manager - динамическое удаление ВСЕХ зон и создание наших

. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "Firewall-Manager" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

reset_firewall_completely() {
    log "Resetting firewall - removing ALL zones and creating UBoost zones..."
    
    # 1. Останавливаем фаервол
    /etc/init.d/firewall stop
    sleep 2
    
    # 2. 🔥 ДИНАМИЧЕСКИ НАХОДИМ И УДАЛЯЕМ ВСЕ СУЩЕСТВУЮЩИЕ ЗОНЫ
    remove_all_firewall_zones
    
    # 3. 🔥 ДИНАМИЧЕСКИ НАХОДИМ И УДАЛЯЕМ ВСЕ FORWARDING ПРАВИЛА
    remove_all_forwarding_rules
    
    # 4. СОЗДАЕМ ЧИСТЫЙ КОНФИГ С НУЛЯ
    create_clean_firewall_config
    
    # 5. Запускаем фаервол
    /etc/init.d/firewall start
    sleep 3
    
    # 6. Проверяем результат
    if verify_firewall_config; then
        log "✅ Firewall reset completed successfully"
        return 0
    else
        log "❌ Firewall reset failed"
        return 1
    fi
}

remove_all_firewall_zones() {
    log "Removing ALL firewall zones..."
    
    # 🔥 УДАЛЯЕМ ВСЕ ЗОНЫ ПО ИНДЕКСАМ (динамически)
    local zone_index=0
    while uci get firewall.@zone[$zone_index] >/dev/null 2>&1; do
        uci delete firewall.@zone[$zone_index]
        log "Removed zone by index: @zone[$zone_index]"
        # Не увеличиваем index - после удаления индексы сдвигаются
    done
    
    # 🔥 УДАЛЯЕМ ВСЕ ЗОНЫ ПО ИМЕНАМ (динамически)
    local all_zone_names=$(uci show firewall 2>/dev/null | grep "=zone" | cut -d'.' -f2 | cut -d'=' -f1 | sort | uniq)
    
    for zone_name in $all_zone_names; do
        # Пропускаем наши будущие зоны и стандартные, если они есть
        case "$zone_name" in
            "@zone"*|"zone_wan"|"zone_lan"|"zone_youtube"|"zone_premium"|"zone_youtube_bridge"|"zone_premium_bridge")
                continue
                ;;
            *)
                uci delete firewall.${zone_name} 2>/dev/null
                log "Removed zone by name: $zone_name"
                ;;
        esac
    done
    
    log "All existing zones removed"
}

remove_all_forwarding_rules() {
    log "Removing ALL forwarding rules..."
    
    # 🔥 УДАЛЯЕМ ВСЕ FORWARDING ПРАВИЛА ПО ИНДЕКСАМ
    local forward_index=0
    while uci get firewall.@forwarding[$forward_index] >/dev/null 2>&1; do
        local src=$(uci get firewall.@forwarding[$forward_index].src 2>/dev/null || echo "unknown")
        local dest=$(uci get firewall.@forwarding[$forward_index].dest 2>/dev/null || echo "unknown")
        uci delete firewall.@forwarding[$forward_index]
        log "Removed forwarding: $src -> $dest"
        # Не увеличиваем index - после удаления индексы сдвигаются
    done
    
    # 🔥 УДАЛЯЕМ ВСЕ FORWARDING ПРАВИЛА ПО ИМЕНАМ
    local all_forward_names=$(uci show firewall 2>/dev/null | grep "=forwarding" | cut -d'.' -f2 | cut -d'=' -f1 | sort | uniq)
    
    for forward_name in $all_forward_names; do
        case "$forward_name" in
            "@forwarding"*|"forwarding_lan_wan"|"forwarding_youtube_wan"|"forwarding_premium_wan"|"forwarding_youtube_bridge_wan"|"forwarding_premium_bridge_wan")
                continue
                ;;
            *)
                uci delete firewall.${forward_name} 2>/dev/null
                log "Removed forwarding by name: $forward_name"
                ;;
        esac
    done
    
    log "All forwarding rules removed"
}

create_clean_firewall_config() {
    log "Creating clean UBoost firewall configuration..."
    
    # === DEFAULT НАСТРОЙКИ ===
    if ! uci get firewall.defaults >/dev/null 2>&1; then
        uci set firewall.defaults=defaults
    fi
    uci set firewall.defaults.input='ACCEPT'
    uci set firewall.defaults.output='ACCEPT'
    uci set firewall.defaults.forward='REJECT'
    uci set firewall.defaults.synflood_protect='1'
    
    # === БАЗОВЫЕ ЗОНЫ ===
    
    # WAN зона
    if ! uci get firewall.zone_wan >/dev/null 2>&1; then
        uci set firewall.zone_wan=zone
    fi
    uci set firewall.zone_wan.name='wan'
    uci set firewall.zone_wan.network='wan'
    uci set firewall.zone_wan.input='REJECT'
    uci set firewall.zone_wan.output='ACCEPT'
    uci set firewall.zone_wan.forward='REJECT'
    uci set firewall.zone_wan.masq='1'
    uci set firewall.zone_wan.mtu_fix='1'
    
    # LAN зона
    if ! uci get firewall.zone_lan >/dev/null 2>&1; then
        uci set firewall.zone_lan=zone
    fi
    uci set firewall.zone_lan.name='lan'
    uci set firewall.zone_lan.network='lan'
    uci set firewall.zone_lan.input='ACCEPT'
    uci set firewall.zone_lan.output='ACCEPT'
    uci set firewall.zone_lan.forward='ACCEPT'
    
    # 🔥 ДОБАВЛЕНЫ ЗОНЫ ДЛЯ BRIDGE ИНТЕРФЕЙСОВ
    
    # YouTube Bridge зона
    #if ! uci get firewall.zone_youtube_bridge >/dev/null 2>&1; then
    #    uci set firewall.zone_youtube_bridge=zone
    #fi
    #uci set firewall.zone_youtube_bridge.name='youtube_bridge'
    #uci set firewall.zone_youtube_bridge.network='youtube_bridge'
    #uci set firewall.zone_youtube_bridge.input='ACCEPT'
    #uci set firewall.zone_youtube_bridge.output='ACCEPT'
    #uci set firewall.zone_youtube_bridge.forward='ACCEPT'
    #uci set firewall.zone_youtube_bridge.masq='1'
    #uci set firewall.zone_youtube_bridge.mtu_fix='1'
    
    # Premium Bridge зона
    #if ! uci get firewall.zone_premium_bridge >/dev/null 2>&1; then
    #    uci set firewall.zone_premium_bridge=zone
    #fi
    #uci set firewall.zone_premium_bridge.name='premium_bridge'
    #uci set firewall.zone_premium_bridge.network='premium_bridge'
    #uci set firewall.zone_premium_bridge.input='ACCEPT'
    #uci set firewall.zone_premium_bridge.output='ACCEPT'
    #uci set firewall.zone_premium_bridge.forward='ACCEPT'
    #uci set firewall.zone_premium_bridge.masq='1'
    #uci set firewall.zone_premium_bridge.mtu_fix='1'
    
    # === FORWARDING ПРАВИЛА ===
    
    # LAN -> WAN
    if ! uci get firewall.forwarding_lan_wan >/dev/null 2>&1; then
        uci set firewall.forwarding_lan_wan=forwarding
    fi
    uci set firewall.forwarding_lan_wan.src='lan'
    uci set firewall.forwarding_lan_wan.dest='wan'
    
    # YouTube Bridge -> WAN
    #if ! uci get firewall.forwarding_youtube_bridge_wan >/dev/null 2>&1; then
    #    uci set firewall.forwarding_youtube_bridge_wan=forwarding
    #fi
    #uci set firewall.forwarding_youtube_bridge_wan.src='youtube_bridge'
    #uci set firewall.forwarding_youtube_bridge_wan.dest='wan'
     
    # Premium Bridge -> WAN
    #if ! uci get firewall.forwarding_premium_bridge_wan >/dev/null 2>&1; then
    #    uci set firewall.forwarding_premium_bridge_wan=forwarding
    #fi
    #uci set firewall.forwarding_premium_bridge_wan.src='premium_bridge'
    #uci set firewall.forwarding_premium_bridge_wan.dest='wan'
    #
    # Базовые правила
    create_basic_firewall_rules
    
    uci commit firewall
    log "Clean UBoost firewall configuration created"
}

create_basic_firewall_rules() {
    # DNS
    if ! uci get firewall.rule_dns >/dev/null 2>&1; then
        uci set firewall.rule_dns=rule
    fi
    uci set firewall.rule_dns.name='Allow-DNS'
    uci set firewall.rule_dns.src='wan'
    uci set firewall.rule_dns.dest_port='53'
    uci set firewall.rule_dns.proto='tcpudp'
    uci set firewall.rule_dns.target='ACCEPT'
    
    # DHCP
    if ! uci get firewall.rule_dhcp >/dev/null 2>&1; then
        uci set firewall.rule_dhcp=rule
    fi
    uci set firewall.rule_dhcp.name='Allow-DHCP'
    uci set firewall.rule_dhcp.src='wan'
    uci set firewall.rule_dhcp.src_port='67-68'
    uci set firewall.rule_dhcp.dest_port='67-68'
    uci set firewall.rule_dhcp.proto='udp'
    uci set firewall.rule_dhcp.target='ACCEPT'
    
    # Ping
    if ! uci get firewall.rule_ping >/dev/null 2>&1; then
        uci set firewall.rule_ping=rule
    fi
    uci set firewall.rule_ping.name='Allow-Ping'
    uci set firewall.rule_ping.src='wan'
    uci set firewall.rule_ping.proto='icmp'
    uci set firewall.rule_ping.icmp_type='echo-request'
    uci set firewall.rule_ping.family='ipv4'
    uci set firewall.rule_ping.target='ACCEPT'
}

verify_firewall_config() {
    log "Verifying firewall configuration..."
    
    local required_zones="wan lan"
    local missing_zones=""
    
    for zone in $required_zones; do
        if ! uci get firewall.zone_${zone} >/dev/null 2>&1; then
            missing_zones="$missing_zones $zone"
        fi
    done
    
    if [ -n "$missing_zones" ]; then
        log "❌ Missing firewall zones:$missing_zones"
        return 1
    fi
    
    log "✅ Firewall configuration verified - all zones present"
    
    # Показываем финальное состояние
    log "=== FINAL FIREWALL STATE ==="
    uci show firewall | grep -E "(zone|forwarding)" | grep -v "@zone" | grep -v "@forwarding"
    
    return 0
}

case "$1" in
    "first-boot")
        reset_firewall_completely
        ;;
    "verify")
        verify_firewall_config
        ;;
    *)
        echo "Usage: $0 [first-boot|verify]"
        exit 1
        ;;
esac
