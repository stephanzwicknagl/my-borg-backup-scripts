# VPS Backup Scripts

Borg-based backup scripts for Vaultwarden, Paperless-ngx, and Immich, with notifications via [shoutrrr](https://github.com/containrrr/shoutrrr).

These scripts are primarily written for personal use. Configuration variables are scattered throughout the files rather than consolidated in one place — this may be cleaned up in the future.

Each script backs up to a local Borg repository. The repository can be pointed at a local path or a remote Hetzner storage box over SSH (commented-out lines are included for both options).

## Prerequisites

```bash
# Debian/Ubuntu
apt install borgbackup

# Fedora
dnf install borgbackup
```

[shoutrrr](https://github.com/containrrr/shoutrrr/releases) must be installed at `/usr/local/bin/shoutrrr`.

## Initialising the Borg repositories

Before running the scripts for the first time, initialise each repository:

```bash
borg init --encryption=repokey /path/to/vaultwarden-backup
borg init --encryption=repokey /path/to/paperless-backup
borg init --encryption=repokey /path/to/immich-backup
```

Borg will prompt you to set a passphrase for each repository. Save these passphrases in the secret files described in the next section.

## Secrets and configuration files

The scripts read secrets from files on the server at runtime. Create these after initialising the repositories:

| File | Contents |
|------|----------|
| `/etc/borg/vaultwarden_borg.key` | Borg passphrase for the Vaultwarden repository |
| `/etc/borg/paperless_borg.key` | Borg passphrase for the Paperless repository |
| `/etc/borg/immich_borg.key` | Borg passphrase for the Immich repository |
| `/etc/borg/matrix.url` | shoutrrr URL for notifications |

```bash
# Example: store a repository passphrase
echo 'your-passphrase-here' > /etc/borg/vaultwarden_borg.key
chmod 600 /etc/borg/vaultwarden_borg.key
```

The shoutrrr URL format depends on your notification service. For Matrix it looks like:
`matrix://username:password@matrix.org/!roomid`

See the [shoutrrr docs](https://containrrr.dev/shoutrrr/services/overview/) for all supported services.

## Configuration

Each script has a short configuration block at the top. The variables to change are:

### `vaultwarden-borg-backup.sh`

| Variable | Line | Description |
|----------|------|-------------|
| `UPLOAD_LOCATION` | 6 | Path to the Vaultwarden data directory |
| `REPOSITORY` | 11 | Path (or SSH URL) to the Borg backup repository |

### `paperless-borg-backup.sh`

| Variable | Line | Description |
|----------|------|-------------|
| `EXPORT_LOCATION` | 11 | Path to the Paperless export folder |
| `CONSUME_LOCATION` | 12 | Path to the Paperless consume folder (watched to ensure it is empty before backup) |
| `CONTAINER` | 31 | Name of the Paperless webserver Docker container |
| `REPOSITORY` | 18 | Path (or SSH URL) to the Borg backup repository |

### `immich-borg-backup.sh`

| Variable | Line | Description |
|----------|------|-------------|
| `UPLOAD_LOCATION` | 7 | Path to the Immich data directory (the one set as `UPLOAD_LOCATION` in your Immich `.env`) |
| `REPOSITORY` | 11 | Path (or SSH URL) to the Borg backup repository |

### Remote repository (Hetzner storage box)

Each script includes a commented-out SSH repository URL. To use it instead of a local path:

1. Set `BACKUP_USER` to your Hetzner storage box username
2. Comment out the local `REPOSITORY` line and uncomment the SSH one
3. Set `BORG_RSH` to point to your SSH key

## Notifications

After each run, a message is sent via shoutrrr with the backup status:

- `SUCCESS` — completed without issues
- `WARNING` — completed but some files may have changed during backup (Borg exit code 1)
- `ERROR` — backup failed, includes exit code and log path

The worst exit code across `borg create`, `borg prune`, and `borg compact` is used to determine the status.

## Running with cron

Make the scripts executable:

```bash
chmod +x vaultwarden-borg-backup.sh paperless-borg-backup.sh immich-borg-backup.sh
```

Open your crontab:

```bash
crontab -e
```

Add entries for each script. Example schedule (all run daily at 2am, staggered by 30 minutes):

```
0  2 * * * /path/to/vaultwarden-borg-backup.sh
30 2 * * * /path/to/paperless-borg-backup.sh
0  3 * * * /path/to/immich-borg-backup.sh
```

Cron format: `minute hour day month weekday command`

Staggering the start times is recommended to avoid running resource-intensive backups simultaneously. Immich in particular can be large, so give it its own slot.

The scripts already write their own logs (e.g. `/var/log/borg/immich-borg-backup.log`), so no additional cron output redirection is needed.

## Restoring

See the individual restore guides:

- [Vaultwarden restore](vaultwarden-restore.md)
- [Paperless-ngx restore](paperless-restore.md)
- [Immich restore](immich-restore.md)
