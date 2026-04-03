# Vaultwarden Restore Procedure

This documents how to restore a Vaultwarden backup from the Hetzner S3-compatible bucket
to a local machine for verification or disaster recovery.

## Prerequisites

Install the following on the local machine:

```bash
# Debian/Ubuntu
apt install borgbackup rclone docker.io

# Fedora
dnf install borgbackup rclone docker
```

## 1. Configure rclone for Hetzner S3

If not already configured:

```bash
rclone config
```

Create a new remote (e.g. `hetzner-s3`) with:
- Type: `s3`
- Provider: `Other`
- Endpoint: `<your-hetzner-s3-endpoint>` (e.g. `fsn1.your-objectstorage.com`)
- Access key ID and secret: from your Hetzner S3 credentials

Verify access:

```bash
rclone ls hetzner-s3:<bucket-name>
```

## 2. Mount the S3 Bucket

Do not mount as read-only — borg requires write access to create a lock file even for
read operations. The lock is ephemeral and does not modify any backup data.

```bash
mkdir -p /tmp/vw-s3-mount
rclone mount hetzner-s3:<bucket-name> /tmp/vw-s3-mount \
    --vfs-cache-mode full \
    --daemon
```

The borg repository will be at `/tmp/vw-s3-mount/vaultwarden-backup` (matching
`REPOSITORY_DIR` in the backup script).

## 3. List Available Archives

```bash
export BORG_PASSPHRASE=$(cat /etc/borg/vaultwarden_borg.key)  # or enter manually
borg list /tmp/vw-s3-mount/vaultwarden-backup
# If you get a lock error despite a writable mount, add: --bypass-lock
```

This shows all available archives by date, e.g.:

```
2026-04-03_12:10    Fri, 2026-04-03 12:10:00
2026-04-02_00:00    Thu, 2026-04-02 00:00:00
```

## 4. Extract the Archive

Pick the archive you want to restore (e.g. `2026-04-03_12:10`):

```bash
mkdir -p /tmp/vw-restore
cd /tmp/vw-restore

borg extract \
    /tmp/vw-s3-mount/vaultwarden-backup::2026-04-03_12:10
```

Borg extracts preserving the original path structure, so the data will be under:

```
/tmp/vw-restore/home/vivo/vaultwarden/vaultwarden_data/
```

## 5. Start a Local Vaultwarden Instance

```bash
docker run -d \
    --name vw-restore-test \
    -p 8080:80 \
    -v /tmp/vw-restore/home/vivo/vaultwarden/vaultwarden_data:/data \
    vaultwarden/server:latest
```

## 6. Verify

Open `http://localhost:8080` in a browser and log in with your Vaultwarden credentials.
Confirm your vault entries, attachments, and organisation data are intact.

## 7. Clean Up

```bash
docker stop vw-restore-test && docker rm vw-restore-test
rm -rf /tmp/vw-restore
fusermount -u /tmp/vw-s3-mount   # or: umount /tmp/vw-s3-mount
rm -rf /tmp/vw-s3-mount
```

## Notes

- The backup contains `db_backup.sqlite3` (not `db.sqlite3`). Vaultwarden expects `db.sqlite3`,
  so rename it before starting the container:
  ```bash
  mv /tmp/vw-restore/.../vaultwarden_data/db_backup.sqlite3 \
     /tmp/vw-restore/.../vaultwarden_data/db.sqlite3
  ```
- `config.json` contains your admin token and SMTP credentials in plaintext — handle with care.
- `icon_cache/` is not included in the backup; it will be regenerated automatically.
- Run this procedure periodically (e.g. monthly) to confirm backups are valid.
