#!/bin/sh

# System Diagnostics Script
. /usr/libexec/uboost-api/functions.sh

log() {
    logger -t "System-Diagnostics" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

collect_system_info() {
    log "Collecting system information..."
    
    echo "=== System Information ==="
    echo "Uptime: $(uptime)"
    echo "Load: $(cat /proc/loadavg 2>/dev/null || echo 'N/A')"
    echo "Memory: $(free -m 2>/dev/null | awk 'NR==2{printf "%.1f/%.1f MB", $3, $2}' || echo 'N/A')"
    echo "Disk: $(df -h / | awk 'NR==2{print $4 " free / " $2 " total"}' 2>/dev/null || echo 'N/A')"
    echo ""
}

collect_network_info() {
    log "Collecting network information..."
    
    echo "=== Network Information ==="
    echo "IP Address: $(uci get network.lan.ipaddr 2>/dev/null || echo 'N/A')"
    echo "Internet Status: $(uci get uboost-router.status.internet_status 2>/dev/null || echo 'N/A')"
    echo "Default Gateway: $(ip route show default 2>/dev/null | awk '{print $3}' | head -1 || echo 'N/A')"
    echo "DNS Servers: $(cat /tmp/resolv.conf.auto 2>/dev/null | grep nameserver | awk '{print $2}' | tr '\n' ' ' || echo 'N/A')"
    echo ""
}

collect_uboost_info() {
    log "Collecting UBoost information..."
    
    echo "=== UBoost Information ==="
    echo "Device ID: $(uci get uboost-router.@uboost[0].user_id 2>/dev/null || uci get uboost-router.config.user_id 2>/dev/null || echo 'N/A')"
    echo "Registration Status: $(uci get uboost-router.@uboost[0].registration_status 2>/dev/null || uci get uboost-router.config.registration_status 2>/dev/null || echo 'N/A')"
    echo "Public Request ID: $(uci get uboost-router.@uboost[0].public_request_id 2>/dev/null || uci get uboost-router.config.public_request_id 2>/dev/null || echo 'N/A')"
    echo "User Email: $(uci get uboost-router.@uboost[0].user_email 2>/dev/null || uci get uboost-router.config.user_email 2>/dev/null || echo 'N/A')"
    echo "Subscription Status: $(uci get uboost-router.status.subscription_status 2>/dev/null || echo 'N/A')"
    echo "YouTube VPN Status: $(uci get uboost-integration.config.youtube_vpn_status 2>/dev/null || echo 'N/A')"
    echo "Full VPN Status: $(uci get uboost-integration.config.full_vpn_status 2>/dev/null || echo 'N/A')"
    echo ""
}

collect_service_info() {
    log "Collecting service information..."
    
    echo "=== Service Status ==="
    echo "UBoost API: $(/etc/init.d/uboost-api status 2>/dev/null | grep -o 'running\|stopped' || echo 'unknown')"
    echo "UBoost Integration: $(/etc/init.d/uboost-integration status 2>/dev/null | grep -o 'running\|stopped' || echo 'unknown')"
    echo "AmneziaWG: $(/etc/init.d/amneziawg status 2>/dev/null | grep -o 'running\|stopped' || echo 'unknown')"
    echo "Network: $(/etc/init.d/network status 2>/dev/null | grep -o 'running\|stopped' || echo 'unknown')"
    echo "Firewall: $(/etc/init.d/firewall status 2>/dev/null | grep -o 'running\|stopped' || echo 'unknown')"
    echo ""
}

test_connectivity() {
    log "Testing connectivity..."
    
    echo "=== Connectivity Tests ==="
    
    # Test internet connectivity
    if ping -c 1 -W 3 8.8.8.8 >/dev/null 2>&1; then
        echo "✅ Internet: OK"
    else
        echo "❌ Internet: FAILED"
    fi
    
    # Test DNS resolution
    if nslookup google.com >/dev/null 2>&1; then
        echo "✅ DNS: OK"
    else
        echo "❌ DNS: FAILED"
    fi
    
    # Test backend connectivity
    if curl -s --connect-timeout 5 -I https://wroubst.click/ >/dev/null 2>&1; then
        echo "✅ Backend: OK"
    else
        echo "❌ Backend: FAILED"
    fi
    
    echo ""
}

run_diagnostics() {
    local output_file="${1:-/tmp/uboost-diagnostics.txt}"
    
    log "Starting system diagnostics..."
    
    {
        echo "UBoost System Diagnostics"
        echo "Generated: $(date)"
        echo "=========================================="
        echo ""
        
        collect_system_info
        collect_network_info
        collect_uboost_info
        collect_service_info
        test_connectivity
        
        echo "=== Recent Logs ==="
        logread | tail -20 2>/dev/null | sed 's/^/  /'
        
    } > "$output_file"
    
    log "Diagnostics saved to: $output_file"
    cat "$output_file"
}

case "$1" in
    "run")
        run_diagnostics "$2"
        ;;
    "quick")
        # Быстрая проверка только критических компонентов
        test_connectivity
        collect_uboost_info
        ;;
    *)
        echo "Usage: $0 [run|quick]"
        echo "  run [output_file] - Run full diagnostics"
        echo "  quick             - Quick system check"
        exit 1
        ;;
esac
