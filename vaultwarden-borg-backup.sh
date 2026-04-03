#!/usr/bin/env bash

LOG='/var/log/borg/vaultwarden-borg-backup.log'

# Paths
UPLOAD_LOCATION="/home/vivo/vaultwarden/vaultwarden_data"

export BACKUP_USER='u123456'
export REPOSITORY_DIR='vaultwarden-backup'
# export REPOSITORY="ssh://${BACKUP_USER}@${BACKUP_USER}.your-storagebox.de:23/./${REPOSITORY_DIR}"
export REPOSITORY="/home/vivo/backup-buckets/${REPOSITORY_DIR}"
#export REPOSITORY="/home/vivo/${REPOSITORY_DIR}"

## if you don't use the standard SSH key,
## you have to specify the path to the key like this
export BORG_RSH='ssh -i /home/vivo/.ssh/hetzner -o Compression=no'

## You can save your borg passphrase in an environment
## variable, so you don't need to type it in when using borg
# export BORG_PASSPHRASE='top_secret_passphrase
export BORG_PASSPHRASE=$(cat /etc/borg/vaultwarden_borg.key)

##
## Output to a logfile
##

exec > >(tee -i ${LOG})
exec 2>&1

echo "###### Backup started: $(date) ######"

# Backup sqlite3 database
docker exec vaultwarden /vaultwarden backup
docker exec vaultwarden sh -c "mv /data/db_[0-9]*.sqlite3 /data/db_backup.sqlite3 2>/dev/null || true"

## Append to local Borg repository
BORG_EXIT=0

borg create -v --stats \
    $REPOSITORY::'{now:%Y-%m-%d_%H:%M}' \
    "$UPLOAD_LOCATION" \
    --exclude "$UPLOAD_LOCATION"/tmp/ \
    --exclude "$UPLOAD_LOCATION/db.sqlite3*" \
    --exclude "$UPLOAD_LOCATION"/icon_cache/
(( BORG_EXIT = BORG_EXIT > $? ? BORG_EXIT : $? ))

borg prune --keep-daily=7 --keep-weekly=4 --keep-monthly=12 --keep-yearly=2 $REPOSITORY
(( BORG_EXIT = BORG_EXIT > $? ? BORG_EXIT : $? ))

borg compact $REPOSITORY
(( BORG_EXIT = BORG_EXIT > $? ? BORG_EXIT : $? ))

if [ $BORG_EXIT -eq 0 ]; then
    STATUS="SUCCESS - Backup completed without issues."
elif [ $BORG_EXIT -eq 1 ]; then
    STATUS="WARNING - Backup completed but some files may have changed during backup."
else
    STATUS="ERROR - Backup failed (exit code: $BORG_EXIT). Check the log at ${LOG}."
fi

MATRIX_URL=$(cat /etc/borg/matrix.url)
/usr/local/bin/shoutrrr send $MATRIX_URL --message "Vaultwarden backup at $(date): ${STATUS}"

echo "###### Backup ended: $(date) ######"
