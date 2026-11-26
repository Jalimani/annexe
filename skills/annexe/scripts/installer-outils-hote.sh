#!/bin/bash
# Pose la commande « annexe », la configuration et les minuteries systemd sur l'hote.
# systemd et pas cron : une Debian minimale n'a pas cron, systemd est toujours la.
. "$(dirname "$0")/commun.sh"
set -e
install -d /usr/local/lib/annexe /etc/annexe
install -m 700 "$ICI"/*.sh /usr/local/lib/annexe/
install -m 600 "$CONF" "/etc/annexe/$NOM.conf"
cat > /usr/local/sbin/annexe <<'CMD'
#!/bin/bash
# annexe <nom> appareil|veille|sauvegarde|eprouver|etat|retirer ...
set -u
n=${1:-}; a=${2:-}
[ -n "$n" ] && [ -r "/etc/annexe/$n.conf" ] || { echo "usage : annexe <nom> appareil|veille|sauvegarde|eprouver|etat|retirer" >&2; ls /etc/annexe/ 2>/dev/null | sed 's/\.conf$//; s/^/  annexe : /' >&2; exit 1; }
shift 2 || true
export ANNEXE_CONF=/etc/annexe/$n.conf
case "$a" in
  appareil|veille|sauvegarde|eprouver|retirer) exec /usr/local/lib/annexe/$a.sh "$@" ;;
  etat) cat "/var/lib/annexe-$n/etat.txt" ;;
  *) echo "action inconnue : $a" >&2; exit 1 ;;
esac
CMD
chmod 755 /usr/local/sbin/annexe
for t in sauvegarde veille; do
  cat > "/etc/systemd/system/annexe-$NOM-$t.service" <<UNIT
[Unit]
Description=Annexe $NOM : $t
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/annexe $NOM $t
UNIT
done
cat > "/etc/systemd/system/annexe-$NOM-sauvegarde.timer" <<UNIT
[Unit]
Description=Annexe $NOM : sauvegarde nocturne
[Timer]
OnCalendar=*-*-* 03:45
RandomizedDelaySec=10min
Persistent=true
[Install]
WantedBy=timers.target
UNIT
cat > "/etc/systemd/system/annexe-$NOM-veille.timer" <<UNIT
[Unit]
Description=Annexe $NOM : veille horaire
[Timer]
OnCalendar=hourly
RandomizedDelaySec=5min
Persistent=true
[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now "annexe-$NOM-sauvegarde.timer" "annexe-$NOM-veille.timer" >/dev/null 2>&1
mkdir -p "$ETAT_DIR"; [ -s "$ETAT_DIR/pente-initiale" ] || echo "${PENTE_INITIALE:-3}" > "$ETAT_DIR/pente-initiale"
etape "preuve"
echo "  commande : annexe $NOM appareil|veille|sauvegarde|eprouver|etat"
for t in sauvegarde veille; do
  systemctl is-active -q "annexe-$NOM-$t.timer" || { echo "ECHEC : minuterie $t inactive" >&2; exit 1; }
  printf "  minuterie %-10s : prochaine %s\n" "$t" "$(systemctl show "annexe-$NOM-$t.timer" -p NextElapseUSecRealtime --value)"
done
