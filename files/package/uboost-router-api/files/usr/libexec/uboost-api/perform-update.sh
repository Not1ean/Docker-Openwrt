#!/bin/sh
# UBOOST FIRMWARE UPDATE SCRIPT - основной процесс обновления
# Назначение: Выполняет бекап данных и запускает обновление прошивки

. /usr/libexec/uboost-api/functions.sh

BACKUP_DIR="/overlay/uboost-backup"
FIRMWARE_FILE="$2"
UPDATE_MARKER="/overlay/uboost-update-in-progress"

log() {
    logger -t "UBoost-Update" "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

create_backup() {
    log "Creating backup of UBoost configuration..."
    mkdir -p "$BACKUP_DIR"
    
    local critical_data="
    public_request_id
    user_id  
    user_email
    registration_status
    firmware_version
    subscription_status
    paid_until
    "
    
    for field in $critical_data; do
        local value=$(uci get uboost-router.@uboost[0].$field 2>/dev/null)
        if [ -n "$value" ]; then
            echo "$value" > "$BACKUP_DIR/$field"
            log "Backed up: $field = $value"
        fi
    done
    
    uci show uboost-router > "$BACKUP_DIR/uboost-router.uci"
    uci show uboost-integration > "$BACKUP_DIR/uboost-integration.uci"
    echo "update_test_$(date +%s)" > "$BACKUP_DIR/update_test_field"
    log "Backup completed: $(ls "$BACKUP_DIR" | wc -l) files"
}

perform_update() {
    log "Starting UBoost firmware update process..."
    
    if [ -z "$FIRMWARE_FILE" ] || [ ! -f "$FIRMWARE_FILE" ]; then
        log "Firmware file not found: $FIRMWARE_FILE"
        return 1
    fi
    
    log "Firmware file: $(ls -lh "$FIRMWARE_FILE")"
    
    if ! create_backup; then
        log "Backup creation failed"
        return 1
    fi
    
    echo "update_started_$(date +%s)" > "$UPDATE_MARKER"
    
    log "PERFORMING FIRMWARE UPDATE - ROUTER WILL REBOOT!"
    log "Backup saved at: $BACKUP_DIR"
    
    sleep 3
    
    log "Executing: sysupgrade -n -F $FIRMWARE_FILE"
    
    if sysupgrade -n -F "$FIRMWARE_FILE"; then
        log "Firmware update initiated successfully"
        return 0
    else
        log "Firmware update failed"
        rm -f "$UPDATE_MARKER"
        rm -rf "$BACKUP_DIR"
        return 1
    fi
}

perform_restoration() {
    log "Performing post-update restoration..."
    
    if [ ! -d "$BACKUP_DIR" ]; then
        log "No backup found"
        return 0
    fi
    
    log "Restoring UBoost configuration from backup..."
    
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
    
    echo "UBOOST RESTORE COMPLETED: $(date)" > /tmp/uboost-restore-completed.txt
    uci show uboost-router.@uboost[0] >> /tmp/uboost-restore-completed.txt 2>/dev/null
    
    rm -rf "$BACKUP_DIR"
    rm -f "$UPDATE_MARKER"
    
    log "Restoration completed successfully"
    
    if [ -f "/etc/init.d/uboost-api" ]; then
        /etc/init.d/uboost-api restart
    fi
}

check_and_restore() {
    if [ -f "$UPDATE_MARKER" ] && [ -d "$BACKUP_DIR" ]; then
        log "Update detected - performing restoration"
        perform_restoration
    elif [ -f "$UPDATE_MARKER" ]; then
        rm -f "$UPDATE_MARKER"
    elif [ -d "$BACKUP_DIR" ]; then
        rm -rf "$BACKUP_DIR"
    fi
}

case "$1" in
    "update") perform_update ;;
    "restore") perform_restoration ;;
    "check-restore") check_and_restore ;;
    "backup") create_backup ;;
    "cleanup") rm -rf "$BACKUP_DIR"; rm -f "$UPDATE_MARKER"; log "Cleanup completed" ;;
    *) echo "Usage: $0 [update firmware.bin|restore|check-restore|backup|cleanup]" ;;
esac
