#!/bin/bash
set -uo pipefail

# Source Telegram notification helper
source /usr/local/bin/telegram.sh

# ── Configuration ────────────────────────────────────────────────────────────
CONTAINER_NAME="your-mysql-container-name"
DB_NAME="your-database-name"
DB_USER="your-database-user"
DB_PASSWORD="your-database-password"

BACKUP_DIR="/var/lib/automysqlcontainerbackup"
LOG_FILE="/var/log/your-app-name/db-backup.log"

DRIVE_ID="your-google-drive-folder-id"

LOCAL_RETENTION=7   # Number of local backup files to keep
GDRIVE_RETENTION=5  # Number of Google Drive backup files to keep
# ─────────────────────────────────────────────────────────────────────────────

mkdir -p "$BACKUP_DIR"
mkdir -p "$(dirname "$LOG_FILE")"

TIMESTAMP=$(date +%F_%H-%M-%S)
BACKUP_FILE="$BACKUP_DIR/${DB_NAME}_${TIMESTAMP}.sql.gz"

echo "========== BACKUP daily process started at $(date) ==========" >> "$LOG_FILE"

# Step 1: Dump MySQL from Docker container and compress
if docker exec -i "$CONTAINER_NAME" sh -lc \
    "MYSQL_PWD='$DB_PASSWORD' mysqldump --no-tablespaces -u'$DB_USER' '$DB_NAME'" \
    | gzip > "$BACKUP_FILE"; then
    EXPORT_STATUS="Success"
else
    EXPORT_STATUS="Failed"
fi

UPLOAD_STATUS="-"
REMOTE_ROTATION_STATUS="-"

# Step 2: Upload to Google Drive (only if export succeeded)
if [ "$EXPORT_STATUS" = "Success" ]; then
    if gdrive files upload --parent "$DRIVE_ID" "$BACKUP_FILE" >> "$LOG_FILE" 2>&1; then
        UPLOAD_STATUS="Success"
    else
        UPLOAD_STATUS="Failed"
    fi

    # Step 3: Rotate old backups on Google Drive
    if [ "$UPLOAD_STATUS" = "Success" ]; then
        REMOTE_ROTATION_STATUS="Success"
        while [ "$(gdrive files list --parent "$DRIVE_ID" | tail -n +2 | wc -l)" -gt "$GDRIVE_RETENTION" ]; do
            OLDEST_FILE_ID=$(gdrive files list --parent "$DRIVE_ID" \
                --order-by 'createdTime' --max 1 | tail -n +2 | awk '{print $1}')
            if [ -z "$OLDEST_FILE_ID" ]; then
                break
            fi
            if ! gdrive files delete "$OLDEST_FILE_ID" >> "$LOG_FILE" 2>&1; then
                REMOTE_ROTATION_STATUS="Failed"
                break
            fi
        done
    fi
fi

# Step 4: Clean up old local backups, keep only LOCAL_RETENTION most recent
ls -1t "$BACKUP_DIR"/*.sql.gz 2>/dev/null \
    | tail -n +$((LOCAL_RETENTION + 1)) \
    | xargs -r rm -f

# Step 5: Send Telegram report
send_telegram_message \
"📦 *Container MySQL Backup Report*
*Filename:* $(basename "$BACKUP_FILE")
*Export:* $EXPORT_STATUS
*Upload:* $UPLOAD_STATUS
*GDrive Rotation:* $REMOTE_ROTATION_STATUS
*Local Retention:* keep last $LOCAL_RETENTION
*GDrive Retention:* keep last $GDRIVE_RETENTION"

echo "========== BACKUP daily process ended at $(date) ==========" >> "$LOG_FILE"
