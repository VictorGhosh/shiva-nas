# Login cheat sheet added to end of .bashrc
cat <<'EOF'
---
 TANK (hdds)
   sudo tank-open            spin up, unlock, mount /mnt/tank/vault
   sudo tank-close           export + spin down. always run after
 JOBS (manual run, then watch the log)
   sudo systemctl start tank-maintenance    krishna pull, syncoid, scrub/smart if due
   sudo systemctl start mikrotik-backup     router export
   journalctl -u tank-maintenance -f        follow a run (swap the unit name)
   systemctl list-timers                    when things run next
 UPDATES
   sudo apt update && sudo apt full-upgrade
   dkms status               zfs built for new kernel? check BEFORE reboot
 RESTORES: see README "Disaster Recovery"
---
EOF
