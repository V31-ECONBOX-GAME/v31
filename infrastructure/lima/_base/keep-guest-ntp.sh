#!/bin/sh
set -eu

# Lima 2.2.1 periodically steps the guest clock backward, putting Valkey Sentinel in TILT.
# Let Ubuntu's NTP service manage the clock and keep the Lima guest agent running.
drop_in_dir=/etc/systemd/system/lima-guestagent.service.d
drop_in="$drop_in_dir/10-keep-guest-ntp.conf"
install -d -m 755 "$drop_in_dir"
config=$(mktemp)
trap 'rm -f "$config"' EXIT
cat >"$config" <<'EOF'
[Service]
CapabilityBoundingSet=~CAP_SYS_TIME
EOF

if ! cmp -s "$config" "$drop_in"; then
  install -m 644 "$config" "$drop_in"
  systemctl daemon-reload
  systemctl try-restart lima-guestagent.service
fi
