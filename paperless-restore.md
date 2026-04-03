# Paperless-ngx Restore Procedure

This documents how to restore a Paperless-ngx backup from the Hetzner S3-compatible bucket
to a local machine for verification or disaster recovery.

The backup is created using paperless's built-in `document_exporter`, which produces a
self-contained export of all documents, metadata, settings, and database contents. Restore
uses the matching `document_importer` command.

## Prerequisites

Install the following on the local machine:

```bash
# Debian/Ubuntu
apt install borgbackup rclone docker.io docker-compose-plugin

# Fedora
dnf install borgbackup rclone docker docker-compose-plugin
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
mkdir -p /tmp/paperless-s3-mount
rclone mount hetzner-s3:<bucket-name> /tmp/paperless-s3-mount \
    --vfs-cache-mode full \
    --daemon
```

The borg repository will be at `/tmp/paperless-s3-mount/paperless-backup`.

## 3. List Available Archives

```bash
export BORG_PASSPHRASE=$(cat /etc/borg/paperless_borg.key)  # or enter manually
borg list /tmp/paperless-s3-mount/paperless-backup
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
mkdir -p /tmp/paperless-restore
cd /tmp/paperless-restore

borg extract \
    /tmp/paperless-s3-mount/paperless-backup::2026-04-03_12:10
```

Borg extracts preserving the original path structure, so the export will be under:

```
/tmp/paperless-restore/home/vivo/paperless-data/export/
```

## 5. Start a Local Paperless-ngx Instance

Download the official docker-compose setup:

```bash
mkdir -p /tmp/paperless-test && cd /tmp/paperless-test
curl -Lo docker-compose.yml https://raw.githubusercontent.com/paperless-ngx/paperless-ngx/main/docker/compose/docker-compose.postgres.yml
curl -Lo .env https://raw.githubusercontent.com/paperless-ngx/paperless-ngx/main/docker/compose/.env.example
```

Mount the extracted export directory into the container by adding a volume to the
`webserver` service in `docker-compose.yml`:

```yaml
volumes:
  - /tmp/paperless-restore/home/vivo/paperless-data/export:/usr/src/paperless/export
```

Start the stack:

```bash
docker compose up -d
```

Wait for the containers to be ready (check with `docker compose logs -f webserver`).

## 6. Import the Data

```bash
docker compose exec webserver document_importer ../export
```

This imports all documents, metadata, tags, correspondents, document types, and settings
from the export. It may take a while depending on the number of documents.

## 7. Verify

Open `http://localhost:8000` in a browser (or whichever port is configured in `.env`).
Log in and confirm:
- Documents and their metadata are present
- Tags, correspondents, and document types are intact
- Settings look correct

## 8. Clean Up

```bash
cd /tmp/paperless-test && docker compose down -v
rm -rf /tmp/paperless-test
rm -rf /tmp/paperless-restore
fusermount -u /tmp/paperless-s3-mount   # or: umount /tmp/paperless-s3-mount
rm -rf /tmp/paperless-s3-mount
```

## Notes

- The `consume` folder is intentionally not backed up — the backup script waits for it
  to be empty before running, ensuring no documents are in mid-processing.
- The export is fully self-contained: no separate database dump is needed, regardless
  of whether the live instance uses SQLite or PostgreSQL.
- Run this procedure periodically (e.g. monthly) to confirm backups are valid.
