#!/usr/bin/env bash

LOG='/var/log/borg/paperless-borg-backup.log'

# paths
# the export and consume folders as defnied in docker-compose.yml
# e.g.
# volumes:
#  - /home/steph/paperless-ngx/export:/usr/src/paperless/export
#  - /home/steph/paperless-ngx/consume:/usr/src/paperless/consume
EXPORT_LOCATION="/home/vivo/paperless-data/export"
CONSUME_LOCATION="/home/vivo/paperless-data/consume"

# backup location and repository
export BACKUP_USER='u123456'
export REPOSITORY_DIR='paperless-backup'
#export REPOSITORY="ssh://${BACKUP_USER}@${BACKUP_USER}.your-storagebox.de:23/./${REPOSITORY_DIR}"
export REPOSITORY="/home/vivo/backup-buckets/${REPOSITORY_DIR}"

## if you don't use the standard SSH key,
## you have to specify the path to the key like this
export BORG_RSH='ssh -i /home/vivo/.ssh/hetzner'

## You can save your borg passphrase in an environment
## variable, so you don't need to type it in when using borg
# export BORG_PASSPHRASE='top_secret_passphrase'
export BORG_PASSPHRASE=$(cat /etc/borg/paperless_borg.key)

## paperless webserver container name
## to find, use: docker container ls
export CONTAINER='paperless-webserver-1'

##
## Output to a logfile
##

exec > >(tee -i ${LOG})
exec 2>&1

## Wait until the consume folder is empty
counter=0
max_attempts=60

while [ -n "$(find "$CONSUME_LOCATION" -mindepth 1 -print -quit)" ]; do
  echo "The consume folder is not empty. Waiting..."
  sleep 60

  counter=$((counter + 1))

  if [ $counter -ge $max_attempts ]; then
    echo "Timeout reached. Empty consume folder at $CONSUME_LOCATION before creating a backup."
    exit 1
  fi
done

echo "###### Backup started: $(date) ######"

# Use paperless's document exporter for full export of all data (including settings and database contents)
docker exec -t "$CONTAINER" document_exporter ../export -p

### Append to local Borg repository
BORG_EXIT=0

borg create -v --stats \
    $REPOSITORY::'{now:%Y-%m-%d_%H:%M}' \
    "$EXPORT_LOCATION"
(( BORG_EXIT = BORG_EXIT > $? ? BORG_EXIT : $? ))

borg prune --keep-daily=7 --keep-weekly=4 --keep-monthly=12 --keep-yearly=10 --save-space $REPOSITORY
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
/usr/local/bin/shoutrrr send $MATRIX_URL --message "Paperless backup at $(date): ${STATUS}"

echo "###### Backup ended: $(date) ######"

