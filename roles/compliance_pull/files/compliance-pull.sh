#!/bin/bash
PYTHONUNBUFFERED=1 \
  ANSIBLE_NO_TARGET_SYSLOG=true \
  ANSIBLE_HOST_PATTERN_MISMATCH=ignore \
  ANSIBLE_DISPLAY_OK_HOSTS=false \
  ANSIBLE_DISPLAY_SKIPPED_HOSTS=false \
  ansible-pull \
  -C main \
  -U https://github.com/VictorGhosh/shiva-nas.git \
  -d /opt/compliance-pull \
  -i /opt/compliance-pull/inventory.ini \
  -e @/etc/compliance-pull.yml \
  --skip-tags no-compliance \
  --check \
  --diff \
  playbooks/site.yml
