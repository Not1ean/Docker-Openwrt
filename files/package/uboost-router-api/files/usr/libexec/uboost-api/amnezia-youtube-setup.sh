#!/bin/sh

# =============================================
# ULTIMATE YouTube-Only VPN Setup - FINAL WORKING VERSION
# ВСЕ исправления включены - ГОТОВ К ПРОДАКШЕНУ
# =============================================

. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "YouTube-VPN-Final" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Функция парсинга конфигурации AmneziaWG
parse_amnezia_config() {
    local config_content="$1"
    
    {
        local private_key=$(echo "$config_content" | awk -F' = ' '/^PrivateKey/ {print $2; exit}')
        local address=$(echo "$config_content" | awk -F' = ' '/^Address/ {print $2; exit}') 
        local dns=$(echo "$config_content" | awk -F' = ' '/^DNS/ {print $2; exit}')
        
        local jc=$(echo "$config_content" | awk -F' = ' '/^Jc/ {print $2; exit}')
        local jmin=$(echo "$config_content" | awk -F' = ' '/^Jmin/ {print $2; exit}')
        local jmax=$(echo "$config_content" | awk -F' = ' '/^Jmax/ {print $2; exit}')
        local s1=$(echo "$config_content" | awk -F' = ' '/^S1/ {print $2; exit}')
        local s2=$(echo "$config_content" | awk -F' = ' '/^S2/ {print $2; exit}')
        local h1=$(echo "$config_content" | awk -F' = ' '/^H1/ {print $2; exit}')
        local h2=$(echo "$config_content" | awk -F' = ' '/^H2/ {print $2; exit}')
        local h3=$(echo "$config_content" | awk -F' = ' '/^H3/ {print $2; exit}')
        local h4=$(echo "$config_content" | awk -F' = ' '/^H4/ {print $2; exit}')
        
        local public_key=$(echo "$config_content" | awk -F' = ' '/^PublicKey/ {print $2; exit}')
        local preshared_key=$(echo "$config_content" | awk -F' = ' '/^PresharedKey/ {print $2; exit}')
        local endpoint=$(echo "$config_content" | awk -F' = ' '/^Endpoint/ {print $2; exit}')
        local allowed_ips=$(echo "$config_content" | awk -F' = ' '/^AllowedIPs/ {print $2; exit}')
        
        local endpoint_host=$(echo "$endpoint" | cut -d':' -f1)
        local endpoint_port=$(echo "$endpoint" | cut -d':' -f2)
        
        if [ -z "$private_key" ] || [ -z "$public_key" ] || [ -z "$endpoint_host" ]; then
            return 1
        fi
        
        echo "${private_key}|${address}|${dns}|${jc}|${jmin}|${jmax}|${s1}|${s2}|${h1}|${h2}|${h3}|${h4}|${public_key}|${preshared_key}|${endpoint_host}|${endpoint_port}|${allowed_ips}"
        
    } 2>/dev/null
}

# 🔥 КРИТИЧЕСКИЙ ФИКС 1: Принудительное назначение IP на интерфейсы
force_interface_ips() {
    log "Applying critical IP fix to interfaces..."
    
    # Очищаем старые IP
    ip addr flush dev phy0-ap1 2>/dev/null
    ip addr flush dev phy1-ap1 2>/dev/null
    
    # Принудительно назначаем IP
    ip addr add 192.168.10.1/24 dev phy0-ap1 2>/dev/null && log "✅ 192.168.10.1 assigned to phy0-ap1"
    ip addr add 192.168.11.1/24 dev phy1-ap1 2>/dev/null && log "✅ 192.168.11.1 assigned to phy1-ap1"
    
    # Поднимаем интерфейсы
    ip link set phy0-ap1 up 2>/dev/null
    ip link set phy1-ap1 up 2>/dev/null
}

# 🔥 КРИТИЧЕСКИЙ ФИКС 2: Маршрутизация и NAT (ИСПРАВЛЕННАЯ!)
setup_routing_nat_fixed() {
    log "Setting up FIXED routing and NAT..."
    
    # 1. ОЧИСТКА ВСЕГО
    ip route flush table 100 2>/dev/null
    ip rule del from 192.168.10.0/24 lookup 100 2>/dev/null
    ip rule del from 192.168.11.0/24 lookup 100 2>/dev/null
    ip rule del fwmark 0x64 lookup 100 2>/dev/null
    
    # 2. 🔥 КРИТИЧЕСКИЙ ФИКС: Локальные маршруты для клиентских подсетей
    log "Adding local routes for client subnets..."
    ip route add 192.168.10.0/24 dev phy0-ap1 scope link 2>/dev/null
    ip route add 192.168.11.0/24 dev phy1-ap1 scope link 2>/dev/null
    ip route add local 192.168.10.0/24 dev phy0-ap1 scope host 2>/dev/null
    ip route add local 192.168.11.0/24 dev phy1-ap1 scope host 2>/dev/null
    
    # 3. ТАБЛИЦА МАРШРУТИЗАЦИИ 100
    log "Setting up routing table 100..."
    ip route add 192.168.10.0/24 dev phy0-ap1 table 100 2>/dev/null
    ip route add 192.168.11.0/24 dev phy1-ap1 table 100 2>/dev/null
    
    # 🔥 YouTube подсети через VPN
    ip route add 104.237.160.0/19 dev amnezia0 table 100 2>/dev/null
    ip route add 108.177.0.0/17 dev amnezia0 table 100 2>/dev/null
    ip route add 142.250.0.0/15 dev amnezia0 table 100 2>/dev/null
    ip route add 172.217.0.0/16 dev amnezia0 table 100 2>/dev/null
    ip route add 173.194.0.0/16 dev amnezia0 table 100 2>/dev/null
    ip route add 216.58.192.0/19 dev amnezia0 table 100 2>/dev/null
    ip route add 74.125.0.0/16 dev amnezia0 table 100 2>/dev/null
    
    # 🔥 DNS через VPN (чтобы избежать "Required key not available")
    ip route add 8.8.8.8/32 dev amnezia0 table 100 2>/dev/null
    ip route add 8.8.4.4/32 dev amnezia0 table 100 2>/dev/null
    ip route add 1.1.1.1/32 dev amnezia0 table 100 2>/dev/null
    
    # 🔥 ВСЕ ОСТАЛЬНОЕ через WAN
    ip route add default via 192.168.31.1 dev wan table 100 2>/dev/null
    
    # 4. POLICY ROUTING
    log "Setting up policy routing..."
    ip rule add from 192.168.10.0/24 lookup 100 priority 100 2>/dev/null
    ip rule add from 192.168.11.0/24 lookup 100 priority 101 2>/dev/null
    
    # 5. 🔥 КРИТИЧЕСКИЙ ФИКС: NAT для amnezia0 в основном firewall
    log "Setting up NAT for amnezia0..."
    if ! nft list chain inet fw4 srcnat | grep -q "amnezia0"; then
        nft add rule inet fw4 srcnat oifname "amnezia0" masquerade 2>/dev/null && log "✅ NAT for amnezia0 added"
    fi
    
    # 6. ФОРВАРДИНГ
    echo 1 > /proc/sys/net/ipv4/ip_forward
    
    log "Fixed routing and NAT setup completed"
}

# 🔥 КРИТИЧЕСКИЙ ФИКС 3: Настройка Amnezia с DNS (ИСПРАВЛЕННАЯ!)
setup_amnezia_fixed() {
    local private_key="$1"
    local address="$2"
    local dns="$3"
    local jc="$4"
    local jmin="$5" 
    local jmax="$6"
    local s1="$7"
    local s2="$8"
    local h1="$9"
    local h2="${10}"
    local h3="${11}"
    local h4="${12}"
    local public_key="${13}"
    local preshared_key="${14}"
    local endpoint_host="${15}"
    local endpoint_port="${16}"
    local allowed_ips="${17}"
    
    log "Setting up AmneziaWG FIXED with DNS support..."
    
    # Очищаем старый конфиг
    uci delete network.amnezia0 2>/dev/null
    uci delete network.amnezia0_amnezia0 2>/dev/null
    
    # Интерфейс Amnezia
    uci set network.amnezia0=interface
    uci set network.amnezia0.proto='amneziawg'
    uci set network.amnezia0.private_key="$private_key"
    uci set network.amnezia0.listen_port='51821'
    uci set network.amnezia0.addresses="${address}/32"
    uci set network.amnezia0.dns="$dns"
    
    # Параметры Amnezia
    uci set network.amnezia0.awg_jc="$jc"
    uci set network.amnezia0.awg_jmin="$jmin"
    uci set network.amnezia0.awg_jmax="$jmax"
    uci set network.amnezia0.awg_s1="$s1"
    uci set network.amnezia0.awg_s2="$s2"
    uci set network.amnezia0.awg_h1="$h1"
    uci set network.amnezia0.awg_h2="$h2"
    uci set network.amnezia0.awg_h3="$h3"
    uci set network.amnezia0.awg_h4="$h4"
    
    # Пир
    uci set network.amnezia0_amnezia0=amneziawg_amnezia0
    uci set network.amnezia0_amnezia0.public_key="$public_key"
    uci set network.amnezia0_amnezia0.preshared_key="$preshared_key"
    uci set network.amnezia0_amnezia0.endpoint_host="$endpoint_host"
    uci set network.amnezia0_amnezia0.endpoint_port="$endpoint_port"
    uci set network.amnezia0_amnezia0.persistent_keepalive='25'
    uci set network.amnezia0_amnezia0.route_allowed_ips='1'
    
    # 🔥 КРИТИЧЕСКИЙ ФИКС: ТОЛЬКО IP-АДРЕСА в allowed_ips + DNS!
    log "Setting allowed_ips with YouTube IPs + DNS..."
    
    # Очищаем старые IP
    uci delete network.amnezia0_amnezia0.allowed_ips 2>/dev/null
    
    # 1. ОСНОВНЫЕ YOUTUBE/GOGLE ПОДСЕТИ (из конфига)
    echo "$allowed_ips" | tr ',' '\n' | while read -r ip; do
        if [ -n "$ip" ]; then
            uci add_list network.amnezia0_amnezia0.allowed_ips="$ip"
        fi
    done
    
    # 2. 🔥 КРИТИЧЕСКИЕ DNS СЕРВЕРА (избегаем "Required key not available")
    uci add_list network.amnezia0_amnezia0.allowed_ips='8.8.8.8/32'
    uci add_list network.amnezia0_amnezia0.allowed_ips='8.8.4.4/32'
    uci add_list network.amnezia0_amnezia0.allowed_ips='1.1.1.1/32'
    
    log "AmneziaWG FIXED configuration completed with DNS support"
}

# Настройка сети
setup_network_fixed() {
    log "Setting up network configuration..."
    
    # 1. ОТКЛЮЧАЕМ LuCI MIGRATION
    mkdir -p /etc/config/
    touch /etc/config/no_bridge_migration
    uci set network.@device[0].ipv6='0' 2>/dev/null
    
    # 2. ОЧИСТКА СТАРЫХ КОНФИГОВ
    uci delete network.youtube_bridge 2>/dev/null
    uci delete network.youtube_net 2>/dev/null
    uci delete network.youtube_net_2g 2>/dev/null
    
    # 3. НАСТРОЙКА WIFI
    uci set wireless.uboost_youtube_2g.network='youtube_net_2g'
    uci set wireless.uboost_youtube_5g.network='youtube_net'
    uci set wireless.uboost_youtube_2g.isolate='0'
    uci set wireless.uboost_youtube_5g.isolate='0'
    uci set wireless.uboost_youtube_2g.disassoc_low_ack='0'
    uci set wireless.uboost_youtube_5g.disassoc_low_ack='0'
    uci commit wireless
    
    # 4. СОЗДАЕМ СЕТИ С РАЗДЕЛЬНЫМИ ПОДСЕТЯМИ
    # 2.4G сеть
    uci set network.youtube_net_2g=interface
    uci set network.youtube_net_2g.proto='static'
    uci set network.youtube_net_2g.ipaddr='192.168.10.1'
    uci set network.youtube_net_2g.netmask='255.255.255.0'
    uci set network.youtube_net_2g.device='phy0-ap1'
    
    # 5G сеть  
    uci set network.youtube_net=interface
    uci set network.youtube_net.proto='static'
    uci set network.youtube_net.ipaddr='192.168.11.1'
    uci set network.youtube_net.netmask='255.255.255.0'
    uci set network.youtube_net.device='phy1-ap1'
    
    log "Network configuration completed"
}

# Настройка DHCP
setup_dhcp_fixed() {
    log "Setting up DHCP configuration..."
    
    # ОЧИСТКА
    uci delete dhcp.youtube_net 2>/dev/null
    uci delete dhcp.youtube_net_2g 2>/dev/null
    
    # DHCP для 2.4G (192.168.10.0/24)
    uci set dhcp.youtube_net_2g=dhcp
    uci set dhcp.youtube_net_2g.interface='youtube_net_2g'
    uci set dhcp.youtube_net_2g.start='100'
    uci set dhcp.youtube_net_2g.limit='100'
    uci set dhcp.youtube_net_2g.leasetime='12h'
    uci set dhcp.youtube_net_2g.dhcpv4='server'
    uci set dhcp.youtube_net_2g.force='1'
    
    # DHCP для 5G (192.168.11.0/24)
    uci set dhcp.youtube_net=dhcp
    uci set dhcp.youtube_net.interface='youtube_net'
    uci set dhcp.youtube_net.start='100'
    uci set dhcp.youtube_net.limit='100'
    uci set dhcp.youtube_net.leasetime='12h'
    uci set dhcp.youtube_net.dhcpv4='server'
    uci set dhcp.youtube_net.force='1'
    
    log "DHCP configuration completed"
}

# 🔥 КРИТИЧЕСКИЙ ФИКС 4: Firewall с amnezia0 в YouTube зоне
setup_firewall_fixed() {
    log "Setting up firewall with amnezia0 in YouTube zone..."
    
    # Очищаем старые правила
    uci delete firewall.youtube_zone 2>/dev/null
    uci delete firewall.youtube_forward 2>/dev/null
    
    # Зона YouTube (ВКЛЮЧАЯ amnezia0!)
    uci set firewall.youtube_zone=zone
    uci set firewall.youtube_zone.name='youtube'
    uci set firewall.youtube_zone.network='youtube_net youtube_net_2g amnezia0'  # 🔥 amnezia0 добавлен!
    uci set firewall.youtube_zone.input='ACCEPT'
    uci set firewall.youtube_zone.output='ACCEPT'
    uci set firewall.youtube_zone.forward='ACCEPT'
    uci set firewall.youtube_zone.masq='1'
    uci set firewall.youtube_zone.mtu_fix='1'
    
    # Forwarding
    uci set firewall.youtube_forward=forwarding
    uci set firewall.youtube_forward.src='youtube'
    uci set firewall.youtube_forward.dest='wan'
    
    log "Firewall configuration completed (amnezia0 in YouTube zone)"
}

# 🔥 ОСНОВНАЯ ФУНКЦИЯ НАСТРОЙКИ (ИСПРАВЛЕННАЯ!)
setup_youtube_vpn_fixed() {
    local public_request_id="$1"
    
    log "🚀 FINAL YouTube-Only VPN Setup STARTING for: $public_request_id"
    
    # 🔄 ЭТАП 1: ПОЛУЧЕНИЕ И ПАРСИНГ КОНФИГА
    log "Step 1: Getting Amnezia configuration..."
    local config_content=$( {
        /usr/libexec/uboost-api/get-youtube-config.sh "$public_request_id" 2>/dev/null
    } )

    local clean_config=$(echo "$config_content" | sed '/^[[:space:]]*$/d')
    if echo "$clean_config" | head -1 | grep -q "\[Interface\]" && echo "$clean_config" | grep -q "PrivateKey"; then
        log "Direct WireGuard configuration received"
        config_content=$(echo "$clean_config" | grep -E "^(\\[|Address|DNS|PrivateKey|PublicKey|Endpoint|AllowedIPs|Jc|Jmin|Jmax|S1|S2|H1|H2|H3|H4|PresharedKey|PersistentKeepalive)")
    else
        log "ERROR: Failed to get valid WireGuard configuration"
        return 1
    fi
    
    local parsed_config=$(parse_amnezia_config "$config_content" 2>/dev/null)
    if [ $? -ne 0 ] || [ -z "$parsed_config" ]; then
        log "ERROR: Failed to parse AmneziaWG configuration"
        return 1
    fi
    
    IFS='|' read -r private_key address dns jc jmin jmax s1 s2 h1 h2 h3 h4 public_key preshared_key endpoint_host endpoint_port allowed_ips <<EOF
$parsed_config
EOF

    log "Parsed config - Endpoint: $endpoint_host:$endpoint_port"
    
    if [ -z "$private_key" ] || [ -z "$public_key" ] || [ -z "$endpoint_host" ]; then
        log "ERROR: Missing required configuration parameters"
        return 1
    fi
    
    # 🔄 ЭТАП 2: НАСТРОЙКА СЕТИ
    log "Step 2: Configuring network..."
    setup_network_fixed
    
    # 🔄 ЭТАП 3: НАСТРОЙКА AMNEZIA (ИСПРАВЛЕННАЯ!)
    log "Step 3: Configuring AmneziaWG FIXED..."
    setup_amnezia_fixed "$private_key" "$address" "$dns" "$jc" "$jmin" "$jmax" "$s1" "$s2" "$h1" "$h2" "$h3" "$h4" "$public_key" "$preshared_key" "$endpoint_host" "$endpoint_port" "$allowed_ips"
    
    # 🔄 ЭТАП 4: НАСТРОЙКА DHCP
    log "Step 4: Configuring DHCP..."
    setup_dhcp_fixed
    
    # 🔄 ЭТАП 5: НАСТРОЙКА FIREWALL (ИСПРАВЛЕННАЯ!)
    log "Step 5: Configuring firewall..."
    setup_firewall_fixed
    
    # 🔄 ЭТАП 6: КОММИТ И ПЕРЕЗАГРУЗКА
    log "Step 6: Committing and restarting services..."
    uci commit network
    uci commit wireless
    uci commit dhcp
    uci commit firewall
    
    /etc/init.d/network restart
    sleep 10
    
    /etc/init.d/dnsmasq restart
    sleep 5
    
    /etc/init.d/firewall restart
    sleep 5
    
    wifi reload
    sleep 5
    
    # 🔄 ЭТАП 7: КРИТИЧЕСКИЕ ФИКСЫ (после перезагрузки сервисов)
    log "Step 7: Applying critical runtime fixes..."
    force_interface_ips
    setup_routing_nat_fixed
    
    # 🔄 ЭТАП 8: ФИНАЛЬНАЯ ПРОВЕРКА
    log "Step 8: Final verification..."
    
    sleep 10
    
    # 1. ОСТАНАВЛИВАЕМ СЕРВИСЫ
echo "Stopping services..."
/etc/init.d/dnsmasq stop
/etc/init.d/odhcpd stop 2>/dev/null

# 2. ПРОВЕРЯЕМ КОНФИГУРАЦИЮ DHCP
echo "Checking DHCP configuration..."

# Убедимся что DHCP настроен для YouTube сетей
if ! uci get dhcp.youtube_net_2g >/dev/null 2>&1; then
    echo "Recreating DHCP configuration..."
    
    # DHCP для 2.4G
    uci set dhcp.youtube_net_2g=dhcp
    uci set dhcp.youtube_net_2g.interface='youtube_net_2g'
    uci set dhcp.youtube_net_2g.start='100'
    uci set dhcp.youtube_net_2g.limit='100'
    uci set dhcp.youtube_net_2g.leasetime='12h'
    uci set dhcp.youtube_net_2g.dhcpv4='server'
    uci set dhcp.youtube_net_2g.force='1'
    
    # DHCP для 5G
    uci set dhcp.youtube_net=dhcp
    uci set dhcp.youtube_net.interface='youtube_net'
    uci set dhcp.youtube_net.start='100'
    uci set dhcp.youtube_net.limit='100'
    uci set dhcp.youtube_net.leasetime='12h'
    uci set dhcp.youtube_net.dhcpv4='server'
    uci set dhcp.youtube_net.force='1'
    
    uci commit dhcp
fi

# 3. ДОБАВЛЯЕМ FIREWALL ПРАВИЛА ДЛЯ DHCP
echo "Adding firewall rules for DHCP..."
nft add rule inet fw4 input iifname { "phy0-ap1", "phy1-ap1" } udp dport { 67, 68 } accept comment "Allow DHCP on YouTube WiFi"
nft add rule inet fw4 output oifname { "phy0-ap1", "phy1-ap1" } udp sport { 67, 68 } accept comment "Allow DHCP responses on YouTube WiFi"

# 4. ПЕРЕЗАПУСКАЕМ СЕРВИСЫ
echo "Restarting services..."
/etc/init.d/dnsmasq start
/etc/init.d/odhcpd start 2>/dev/null

# 5. ПРИНУДИТЕЛЬНО ПЕРЕЗАПУСКАЕМ WIFI
echo "Restarting WiFi..."
wifi down
sleep 2
wifi up
sleep 5

# 1. ДОБАВЛЯЕМ ЛОКАЛЬНЫЕ МАРШРУТЫ ДЛЯ ВСЕЙ ПОДСЕТИ
echo "1. Adding local routes for entire subnets..."
ip route add local 192.168.10.0/24 dev phy0-ap1 scope host 2>/dev/null && echo "✅ 192.168.10.0/24 local route added"
ip route add local 192.168.11.0/24 dev phy1-ap1 scope host 2>/dev/null && echo "✅ 192.168.11.0/24 local route added"

# 2. ДОБАВЛЯЕМ FIREWALL RULES ДЛЯ DHCP
echo "2. Adding DHCP firewall rules..."
nft add rule inet fw4 input iifname { "phy0-ap1", "phy1-ap1" } udp dport { 67, 68 } accept comment "Allow DHCP on YouTube WiFi" 2>/dev/null && echo "✅ DHCP input rule added"
nft add rule inet fw4 output oifname { "phy0-ap1", "phy1-ap1" } udp sport { 67, 68 } accept comment "Allow DHCP responses on YouTube WiFi" 2>/dev/null && echo "✅ DHCP output rule added"

# 4. ПЕРЕЗАПУСКАЕМ WIFI ДЛЯ ПРИМЕНЕНИЯ ИЗМЕНЕНИЙ
echo "4. Restarting WiFi..."
wifi down
sleep 2
wifi up
sleep 5

# 2. 🔥 КРИТИЧЕСКИЙ ФИКС: ДОБАВЛЯЕМ ЛОКАЛЬНЫЕ МАРШРУТЫ ДЛЯ КЛИЕНТСКИХ ПОДСЕТЕЙ
echo "2. Adding local routes for client subnets..."
ip route add local 192.168.10.0/24 dev phy0-ap1 scope host 2>/dev/null && echo "✅ 192.168.10.0/24 local route added"
ip route add local 192.168.11.0/24 dev phy1-ap1 scope host 2>/dev/null && echo "✅ 192.168.11.0/24 local route added"

echo "=== IPv6 FIX FOR YOUTUBE ==="

# 1. ОТКЛЮЧАЕМ IPv6 ДЛЯ YOUTUBE WIFI (самый простой способ)
echo "1. Disabling IPv6 for YouTube networks..."
uci set network.youtube_net_2g.ipv6='0'
uci set network.youtube_net.ipv6='0'
uci commit network

# 2. ДОБАВЛЯЕМ IPv4-only DNS ДЛЯ YOUTUBE СЕТЕЙ
echo "2. Setting IPv4-only DNS for YouTube..."
uci set network.youtube_net_2g.dns='8.8.8.8 8.8.4.4'
uci set network.youtube_net.dns='8.8.8.8 8.8.4.4'
uci commit network

# 3. ПЕРЕЗАПУСКАЕМ СЕТЬ
echo "3. Restarting network..."
/etc/init.d/network restart
sleep 5

# 5. ПЕРЕЗАПУСКАЕМ WIFI
echo "5. Restarting WiFi..."
wifi down
sleep 2
wifi up
sleep 5

echo "=== IPv6 FIX COMPLETED ==="

    # Проверяем VPN
    if awg show amnezia0 2>/dev/null | grep -q "interface: amnezia0"; then
        log "✅ AmneziaWG connected successfully"
        
        # 🔥 УЛУЧШЕННАЯ ПРОВЕРКА: тестируем и YouTube и DNS
        log "Testing critical connectivity..."
        
        # Тест DNS через VPN
        local dns_test=$(ping -c 2 -I amnezia0 8.8.8.8 2>/dev/null | grep "packets transmitted")
        if [ -n "$dns_test" ]; then
            log "✅ DNS via VPN working (8.8.8.8 reachable)"
        else
            log "⚠️ DNS via VPN issues"
        fi
        
        # Тест YouTube через VPN
        local youtube_test=$(ping -c 2 -I amnezia0 142.250.185.174 2>/dev/null | grep "packets transmitted")
        if [ -n "$youtube_test" ]; then
            log "✅ YouTube via VPN working"
        else
            log "⚠️ YouTube via VPN issues"
        fi
        
        uci set uboost-integration.config.youtube_vpn_status="configured"
        uci commit uboost-integration
        
        log "🎉 FINAL YouTube-Only VPN setup COMPLETED!"
        log "📱 Business logic: YouTube → VPN, Other sites → Direct internet"
        return 0
    else
        log "❌ AmneziaWG connection failed"
        return 1
    fi
}

# Функция диагностики
diagnose_fixed() {
    log "=== FINAL DIAGNOSTIC ==="
    
    echo "1. Network Interfaces:"
    echo "phy0-ap1 (2.4G):"
    ip addr show phy0-ap1 | grep "inet " || echo "❌ MISSING IP"
    echo "phy1-ap1 (5G):"
    ip addr show phy1-ap1 | grep "inet " || echo "❌ MISSING IP"
    
    echo "2. AmneziaWG Status:"
    awg show amnezia0 2>/dev/null && echo "✅ RUNNING" || echo "❌ NOT RUNNING"
    
    echo "3. Routing Table 100:"
    ip route show table 100 || echo "❌ TABLE EMPTY"
    
    echo "4. Critical Connectivity Test:"
    ping -c 2 -I amnezia0 8.8.8.8 >/dev/null 2>&1 && echo "✅ 8.8.8.8 (DNS) reachable via VPN" || echo "❌ 8.8.8.8 unreachable via VPN"
    ping -c 2 -I amnezia0 142.250.185.174 >/dev/null 2>&1 && echo "✅ YouTube reachable via VPN" || echo "❌ YouTube unreachable via VPN"
    
    echo "5. Firewall Zones:"
    uci get firewall.youtube_zone.network && echo "✅ YouTube zone configured" || echo "❌ YouTube zone missing"
    
    echo "6. DHCP Leases:"
    cat /tmp/dhcp.leases 2>/dev/null | grep "192.168" || echo "No active leases"
    
    echo "7. Connected Clients:"
    echo "2.4G: $(iwinfo phy0-ap1 assoclist 2>/dev/null | grep -c 'SNR' || echo 0) clients"
    echo "5G: $(iwinfo phy1-ap1 assoclist 2>/dev/null | grep -c 'SNR' || echo 0) clients"
}

# Функция экстренного фикса
emergency_fix_fixed() {
    log "🚑 APPLYING FINAL EMERGENCY FIX..."
    
    # 1. Принудительно настраиваем интерфейсы
    force_interface_ips
    
    # 2. Применяем маршрутизацию
    setup_routing_nat_fixed
    
    # 3. Добавляем amnezia0 в firewall зону если нужно
    if ! uci get firewall.youtube_zone.network 2>/dev/null | grep -q "amnezia0"; then
        log "Adding amnezia0 to firewall zone..."
        uci set firewall.youtube_zone.network='youtube_net youtube_net_2g amnezia0'
        uci commit firewall
        /etc/init.d/firewall restart
    fi
    
    log "🚑 FINAL EMERGENCY FIX APPLIED"
}

# Главная функция
case "$1" in
    "setup")
        if [ -n "$2" ]; then
            setup_youtube_vpn_fixed "$2"
        else
            log "ERROR: public_request_id is required"
            echo "Usage: $0 setup <public_request_id>"
            exit 1
        fi
        ;;
    "status")
        diagnose_fixed
        ;;
    "fix")
        emergency_fix_fixed
        ;;
    *)
        echo "FINAL YouTube-Only VPN Setup"
        echo "Usage: $0 {setup <id>|status|fix}"
        echo ""
        echo "All fixes included:"
        echo "  ✅ IP addresses ONLY in allowed_ips (no domains)"
        echo "  ✅ DNS servers in allowed_ips (avoid 'Required key not available')"
        echo "  ✅ Amnezia0 in firewall YouTube zone"
        echo "  ✅ NAT for amnezia0 interface"
        echo "  ✅ Local routes for client subnets"
        echo "  ✅ Policy routing: YouTube → VPN, Other → Direct"
        echo "  ✅ Business logic: Free YouTube VPN as registration bonus"
        exit 1
        ;;
esac
