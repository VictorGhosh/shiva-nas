# shiva-nas

My personal NAS. The goals are moderate storage, low power, low noise, and a few basic containers. One NVMe SSD holds all live data, and two mirrored HDDs (RAID 1) stay spun down. I can spin them up on demand to reach long term storage ("vault"). Otherwise they wake once a week to back up the SSD and run maintenance: ZFS scrub (bit rot repair) and SMART tests.

I am aware that HDDs in the same box aren't technically a full backup, but it's realistically as close as a home lab gets.

## How it works
Declarative: `host_vars/nas/system.yml` describes the box (drives, pools, datasets, exports, schedules)

```
site.yml          shiva, full setup
client.yml        nfs mount on the machine running it (-K)
recover.yml       ssd died, restore from tank
secrets.yml       vault: keys, passwords, IPs
host_vars/nas/
  system.yml      the definition
  apps.yml        app uid/paths, grafana config
roles/
    base/
    zfs/
    nfs/
    sanoid/
    syncoid/
    tailscale/
    docker/
    mikrotik_backup/
    compliance/   drift report, `--tags compliance`
    nfs_client/   only client playbook
unraid_archive/   old unraid scripts, reference only
```

## Highlights
- **Storage**: ZFS. nvme pool for live data, encrypted hdd mirror (tank) kept spun down
- **Weekly maintenance**: one timer wakes tank for syncoid backup, scrub, SMART tests, then exports it
- **Snapshots**: sanoid, retention set per dataset in the definition
- **Tested DR**: full ssd wipe restored from tank with `recover.yml`
- **Monitoring**: Prometheus, Loki + Alloy, Grafana. Custom metrics for SMART, pool health and last successful backup
- **Apps**: Docker compose (nginx, certbot, vaultwarden, coredns), remote access over Tailscale
- **Off-box backups**: pulls another server's backups over ssh into the same snapshot/backup chain
- **Router config**: weekly read-only export from the MikroTik (no secrets, locked-down user, one firewall rule), kept for years
- **Guard rails**: idempotent, secrets in Ansible Vault, asserts before anything destructive, compliance report for drift from the definition

## Inactive: Unraid_archive
This used to run on Unraid with the same layout, held together by Unraid User Scripts (snapshots, scrubs, spin checks, the krishna pull). Those live in `unraid_archive/` for reference. I moved to Debian so the whole box could be defined in code and rebuilt from scratch.

## Notes
### Encryption
Full root disk encryption is more complexity than I want right now, and encrypting puddle without it would be pointless: the key would sit on the same drive. So only tank is encrypted. That covers the case that matters, HDDs leaving the house (RMA, resale).

### Fresh build
- flash os with user and temp password. no root user password so sudo is installed
- log on to accept new fingerprint, update password
- Have tailscale admin site open during the run to approve the login. Also make sure to remove the old session before hand

`ansible-playbook site.yml -e tank_create=true -e tailscale_authkey=tskey-auth-xxxxx`

- as root `tank-close'

## Compliance
`ansible-playbook site.yml --tags compliance`

Read-only check that the box still matches the definition. Prints `compliant`, or a list of what drifted. Fix by adding it to the definition or removing it by hand. Nothing is changed automatically. `tank-open` before running to check hdds too.

- **undeclared datasets**: not in `zfs_pools`. tank only checked while open
- **stale tank backups**: under `tank/backups/puddle` with no matching puddle dataset
- **not mounted**: should be mounted but isn't, writes would land on the root ssd
- **not a dataset**: plain dirs/files inside datasets that hold child datasets (`data/`, `appdata/`)
- **big on root fs**: `/home`, `/root`, `/srv`, `/opt`, `/mnt`, `/usr/local` over 500 MB
- **unmanaged containers**: not from an app compose project
- **docker volumes**: data in `/var/lib/docker` instead of a dataset
- **unexpected ports**: listeners not in `compliance_ports` (ignores loopback and ports 32768+)

## Disaster Recovery
For my own memory, these are the tested/planned DR steps.

### Dead HDD: Drives are a zpool mirror (RAID 1)
Not tested yet, should be a simple `zpool replace`

### Dead SSD: Restore from most recent tank backup
For if the ssd is wiped, replaced, or destroyed
```
# Good practice
docker stop $(docker ps -q)

ansible-playbook recover.yml

# Log on and check on datasets
zfs list -r puddle/data

# Run the main playbook to set up and start containers etc.
ansible-playbook site.yml
```

### Single bad file: Clone snapshot
```
# Spin up and mount tank pool and datasets
tank-open

# Choose snapshot
zfs list -t snapshot -o name,creation tank/backups/puddle/appdata/grafana

# Clone snapshot
zfs clone -o mountpoint=/mnt/restore tank/backups/puddle/appdata/grafana@<snapshot> tank/restore

# Go to mount point and find needed files. Then clean up
zfs destroy tank/restore
rmdir /mnt/restore
tank-close
```

### Full bad dataset: Restore dataset from backups
```
# Spin up tank
tank-open

# Find what you want to restore
zfs list -r tank/backups/puddle
zfs list -t snapshot -o name,creation tank/backups/puddle/<path>

# Restore to temp path
syncoid --recursive --no-sync-snap tank/backups/puddle/appdata/grafana puddle/nobackup/restore-test

# Check restore properties
zfs get -r readonly,canmount,mountpoint puddle/nobackup/restore-test

# Choose what to move (stop docker containers if needed). Then cleanup
zfs destroy -r puddle/nobackup/restore-test
rmdir /mnt/puddle/nobackup/restore-test
tank-close
```

### Dead router: Rebuild from config export
Same model, same or newer RouterOS. Export has no secrets, users or ssh keys
```
# Find the export /mnt/puddle/data/backups/mikrotik/router.rsc, older in snapshots
ls /mnt/puddle/data/backups/mikrotik/.zfs/snapshot/

# On the new router: blank config
/system reset-configuration no-defaults=yes skip-backup=yes

# Upload router.rsc then import. stops at first error
/import file-name=router.rsc

# Redo admin password, backup user + group + keys
```
