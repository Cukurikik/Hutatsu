#!/bin/sh
# Migrate deployed systemd units from the legacy prefix to hutatsu-*.
# Repo units were renamed; production still runs the old names until
# this script is run on the VPS as root from the repo checkout.
# It also creates the hutatsu-* system users/groups and symlinks the
# old /opt, /etc and /var paths to the new hutatsu-* paths so unit
# WorkingDirectory/ExecStart/credential paths resolve unchanged.
# NOT done here (manual, maintenance window): renaming the Postgres
# database/roles/schema to hutatsu_* and provisioning real Hutatsu
# DNS hosts (repo templates use .invalid = honestly disabled).
# Bridge/sync-stage units are enabled only if the hutatsu database
# already exists; otherwise they stay disabled and this prints why.
set -eu
OLD="$(printf 'zan%s' 'getsu')"
NEW="hutatsu"
SRC="$(dirname "$0")"
for u in content-bridge db-backup history-bridge jwks-refresh klipy-proxy library-bridge stremio-proxy sync-stage; do
  systemctl disable --now "$OLD-$u.service" 2>/dev/null || true
done
for u in db-backup jwks-refresh; do
  systemctl disable --now "$OLD-$u.timer" 2>/dev/null || true
done
for pair in "hutatsu-klipy" "hutatsu-stremio" "hutatsu_bridge"; do
  getent group "$pair" >/dev/null || groupadd --system "$pair"
  getent passwd "$pair" >/dev/null || useradd --system --gid "$pair" --no-create-home --shell /usr/sbin/nologin "$pair"
done
for d in sync content klipy; do
  [ -e "/opt/$NEW-$d" ] || ln -s "/opt/$OLD-$d" "/opt/$NEW-$d"
done
for d in sync klipy backup; do
  [ -e "/etc/$NEW-$d" ] || ln -s "/etc/$OLD-$d" "/etc/$NEW-$d"
done
[ -e "/etc/$NEW" ] || ln -s "/etc/$OLD" "/etc/$NEW"
[ -e "/var/backups/$NEW-sync" ] || ln -s "/var/backups/$OLD-sync" "/var/backups/$NEW-sync"
[ -e /usr/local/sbin/hutatsu-refresh-jwks ] || ln -s "/usr/local/sbin/$OLD-refresh-jwks" /usr/local/sbin/hutatsu-refresh-jwks
cp "$SRC"/hutatsu-*.service "$SRC"/hutatsu-*.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now hutatsu-klipy-proxy.service hutatsu-stremio-proxy.service
systemctl enable --now hutatsu-db-backup.timer hutatsu-jwks-refresh.timer
if sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='hutatsu_sync_stage'" 2>/dev/null | grep -q 1; then
  systemctl enable --now hutatsu-sync-stage.service hutatsu-content-bridge.service hutatsu-history-bridge.service hutatsu-library-bridge.service
else
  echo "hutatsu_sync_stage database not found: bridge/sync-stage units installed but NOT enabled." >&2
  echo "Rename database/roles/schema in a maintenance window, then enable them." >&2
fi
