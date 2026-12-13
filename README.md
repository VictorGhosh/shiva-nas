# shiva-nas

My home NAS, set up and managed with Ansible on Debian. Moderate storage, low power, low noise, a few containers, and backups I have actually restored from. Everything about the box is described in this repo, so a fresh Debian install and one playbook run brings it back.

## Layout
One NVMe SSD holds the OS and a ZFS pool with all live data. Two HDDs in a ZFS mirror stay spun down. They hold backups of puddle and long-term storage, and I spin them up with `tank-open` when I need them.

The pools, datasets, NFS exports, snapshot retention and schedules are all defined in `group_vars/all/system.yml`. The roles read from that file instead of hardcoding anything.

## Backups
Data moves down three levels:

1. **Snapshots** on puddle, by sanoid. Retention is set per dataset
2. **Weekly to tank.** One timer wakes the HDDs, pulls backups from my other server over ssh, sends puddle's snapshots to tank with syncoid, runs a scrub and SMART tests when they're due, then exports the pool so the drives spin back down.
3. **Weekly offsite archive.** The things I can't lose are tarred from a snapshot, compressed and encrypted with age. I copy the newest archive offiste by hand. The server only has the public key.

## Recovery
SOPs for myself in case of disaster are in the Disaster Recovery section. Most have been tested on a dev vm.

| Broke | Fix | Tested |
|---|---|---|
| One file | Clone a tank snapshot | 2026 |
| One dataset | syncoid it back from tank | 2026 |
| The SSD | `recover.yml`, then `site.yml` | 2026 |
| Everything | Fresh OS, `site.yml`, offsite archive | 2026|
| An HDD | `zpool replace` | not yet |
| The router | Import the config export | not yet |

## Monitoring
Prometheus, Loki + Alloy, and Grafana run on the box. The backup and maintenance scripts write their own metrics (last successful run, SMART data, pool health, archive size)

## Dev box
`shiva-dev` is a VM on its own VLAN with its own domain and certs, built from the same playbooks (`-l dev`)

## Security
**Encryption.** Full root disk encryption is more complexity than I want right now, and encrypting puddle without it would be pointless because the key would have to sit on the same drive. So only tank is encrypted

**Offsite key.** The archive's private key never touches the server

**Pulling, not pushing.** shiva pulls my other servers backups over ssh. router firewall blocks anything besides my PC from accessing the servers vlan. I used tags in the tailned to achive the same thing there.

## Migrated from Unraid
This used to run on Unraid with the same layout, held together by Unraid User Scripts (snapshots, scrubs, spin checks, the krishna pull). Those live in `unraid_archive/` for reference. Moved to Debian so the whole box could be defined in code and rebuilt from scratch. Debian made the drive spin down and zfs features I wanted simpler than NixOs.

## Repo layout
```
playbooks/
  site.yml          full setup (-l prod or -l dev)
  recover.yml       ssd died, restore from tank
  client.yml        nfs mount on the machine running it (Only on fedora, my main OS)
  compliance.yml    drift report
group_vars/all/
  system.yml        the definition: drives, pools, datasets, exports, schedules
  apps.yml          app uid/paths, grafana config
host_vars/
  shiva.yml         prod: ip, domain
  shiva-dev.yml     dev vm
secrets.yml         vault: keys, passwords, IPs
roles/
  base  zfs  nfs  sanoid  syncoid  tailscale  docker
  mikrotik_backup   weekly router config export
  offsite           encrypted archive for iCloud
  compliance        drift report, --tags compliance
  nfs_client        client playbook only
unraid_archive/     old unraid scripts, reference only
```

## Fresh build
- flash os with user and temp password. no root user password so sudo is installed
- log on to accept new fingerprint, update password
- Have tailscale admin site open during the run to approve the login. Also make sure to remove the old session before hand

`ansible-playbook playbooks/site.yml -l prod -e tank_create=true -e tailscale_authkey=tskey-auth-xxxxx`

- When its done `tank-close` one time only, or drives stay spun up until first scheduled maintance service.
- for prod: new tailscale IP wont match split dns. In the admin console, edit the machine's IPv4 back to the one the split DNS entry uses, then rerun site.yml so coredns and nginx bind to it

## Compliance TODO: will ansible-pull
`ansible-playbook playbooks/site.yml -l prod --tags compliance`

Read-only check that the box still matches the definition. Prints `compliant`, or a list of what drifted. Fix by adding it to the definition or removing it by hand. Nothing is changed automatically. `tank-open` before running to check hdds too.

- **undeclared datasets**: not in `zfs_pools`. tank only checked while open
- **stale tank backups**: under `tank/backups/puddle` with no matching puddle dataset
- **not mounted**: should be mounted but isn't, writes would land on the root ssd
- **not a dataset**: plain dirs/files inside datasets that hold child datasets (`data/`, `appdata/`)
- **big on root fs**: `/home`, `/root`, `/srv`, `/opt`, `/mnt`, `/usr/local` over 500 MB
- **unmanaged containers**: not from an app compose project
- **docker volumes**: data in `/var/lib/docker` instead of a dataset
- **unexpected ports**: listeners not in `compliance_ports` (ignores loopback and ports 32768+)

disclaimer: claude wrote most of this role because I didn't feel doing like it. 

## Disaster Recovery
For my own memory, these are the tested/planned DR SOPs.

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

### Complete Loss: Recover from off site archive
Steps below to decrypt and decompress the archive and restore vaultwarden. Other containers would follow a similar process. This can be done on any vaultwarden instance so if the hardware is a complete loss, spin up the dev vm.
```
# After rebuilding using site.yml and downloading the most recent offsite archive
age -d -i </path/to/key> -o <out> <in>.tar.zst.age

zstd -d <in>.tar.zst

scp <in>.tar shiva:/home/sartre/

on shiva

# stop vaultwarden and clear out /data
docker stop vaultwarden
cd /mnt/puddle/data/appdata/vaultwarden/
docker compose down & rm -rf *

# extract, keep uids
tar -x -f /home/sartre/<in>.tar --numeric-owner -C /mnt/puddle

# check owners
ls -ln /mnt/puddle/data/appdata/vaultwarden/data/

cd /mnt/puddle/data/appdata/vaultwarden && docker compose up -d
# remeber to clean up after
```