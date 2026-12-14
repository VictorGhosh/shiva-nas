#!/bin/bash
ansible-pull -C main \
  -U https://github.com/VictorGhosh/shiva-nas.git \
-d /opt/compliance-pull \
-i /opt/compliance-pull/inventory.ini \
  playbooks/compliance.yml
