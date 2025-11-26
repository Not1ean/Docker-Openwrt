#!/bin/sh
# UBOOST CONFIG RESTORATION SCRIPT - автовосстановление после обновления
# Назначение: Автоматически восстанавливает конфиги после обновления прошивки

LOG_FILE="/tmp/uboost-restore.log"
BACKUP_DIR="/overlay/uboost-backup"
UPDATE_MARKER="/overlay/uboost-update-in-progress"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - UBoost-Restore: $1" | tee -a "$LOG_FILE"
    logger -t "UBoost-Restore" "$1"
}

main() {
    log "UBoost restoration script started"
    
    if [ -f "$UPDATE_MARKER" ] && [ -d "$BACKUP_DIR" ]; then
        log "Update detected with backup - restoration needed"
        
        log "Restoring UBoost configuration..."
        log "Backup contents: $(ls "$BACKUP_DIR" 2>/dev/null | tr '\n' ' ')"
        
        for field_file in "$BACKUP_DIR"/*; do
            if [ -f "$field_file" ] && [ ! "$field_file" = "*" ]; then
                field=$(basename "$field_file")
                value=$(cat "$field_file" 2>/dev/null)
                case "$field" in
                    *.uci) continue ;;
                    update_test_field) log "Test field: $value"; continue ;;
                esac
                if uci set uboost-router.@uboost[0].$field="$value" 2>/dev/null; then
                    log "Restored: $field = $value"
                fi
            fi
        done
        
        uci commit uboost-router 2>/dev/null
        uci commit uboost-integration 2>/dev/null
        
        echo "UBOOST RESTORE COMPLETED SUCCESSFULLY" > /tmp/uboost-restore-completed.txt
        echo "Timestamp: $(date)" >> /tmp/uboost-restore-completed.txt
        uci show uboost-router.@uboost[0] >> /tmp/uboost-restore-completed.txt 2>/dev/null
        
        rm -rf "$BACKUP_DIR"
        rm -f "$UPDATE_MARKER"
        
        log "Restoration completed successfully"
        
        if [ -f "/etc/init.d/uboost-api" ]; then
            /etc/init.d/uboost-api restart
        fi
    else
        log "No restoration needed"
    fi
}

main
EOF
