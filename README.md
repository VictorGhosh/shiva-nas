# shiva-nas

## Notes
### Encryption
Full root disk encryption would be a lot more complicated then I want to deal with right now and encryption on puddle pool would be kind of pointless without it as the key would have to be on the same drive and not particualy secret. So only tank is encrypted right now.

## Usage
For my memory, these are the usages and DR steps I have tested.

### Restore SSD from most recent backup
For if the ssd is wiped, replaced, or destroyed
'''
# Good practice
docker stop $(docker ps -q)

ansible-playbook recover.yml

# Log on and check on datasets
zfs list -r puddle/data

# Run the main playbook to setup and start containers etc.
ansible-playbook site.yml
'''
### Clone snapshot
Really just for if a single file is needed
'''
# Spin up and mount tank pool and datasets
tank-open

# Choose snapshot
zfs list -t snapshot -o name,creation tank/backups/puddle/appdata/grafana

# Clone snapshot
zfs clone -o mountpoint/mnt/restore tank/backups/puddle/appdata/grafana@<snapshot> tank/restore

# Go to mount point and find needed files. Then clean up
zfs destroy tank/restore
rmdir /mnt/restore
tank-close
'''

### Restore data set from backups
Restore full dataset
'''
# Spin up tank
tank-open

# Find what you want to restore
zfs list -r tank/backups/puddle
zfs list -t snapshot -o name,creation tank/backups/puddle/<path>

# Restore to temp path
syncoid --recursive --no-sync-snap tank/backups/puddle/appdata/grafana puddle/nobackup/restore-test

# Check restore properties
zfs get -r readonly,canmount,mountpoint puddle/nobackup/restore-test

# Chose what to move (stop docker containers if needed). Then cleanup
zfs destroy -r puddle/nobackup/restore-test
rmdir /mnt/puddle/nobackup/restore-test
tank-close
'''
