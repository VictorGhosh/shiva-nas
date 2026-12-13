# Login cheat sheet added to end of .bashrc
cat <<'EOF'
---
 TANK (hdds)
   tank-open            spin up, unlock, mount /mnt/tank/vault
   tank-close           export + spin down. always run after
 JOBS (manual run, then watch the log)
   systemctl start tank-maintenance    krishna pull, syncoid, scrub/smart if due
   systemctl start mikrotik-backup     router export
   systemctl start offsite-archive     offsite archive (tank-open first)
   ls -lh /mnt/puddle/nobackup/offsite newest archive
   journalctl -u tank-maintenance -f        follow a run (swap the unit name)
   systemctl list-timers                    when things run next
 UPDATES
   apt update && sudo apt full-upgrade
   dkms status               zfs built for new kernel? check BEFORE reboot
 RESTORES: see README "Disaster Recovery"
---
EOF
