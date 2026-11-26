#!/bin/bash
# Retour arriere : arrete l'annexe et retire tout ce qu'elle a pose sur l'hote.
# CONSERVE l'image disque (les donnees de l'equipe) : la supprimer est une decision humaine.
# Usage : retirer.sh --simuler | --faire
. "$(dirname "$0")/commun.sh"
mode=${1:-}
case "$mode" in --simuler) f() { echo "  [simulation] $*"; } ;; --faire) f() { echo "  $*"; eval "$@" || true; } ;; *) echo "usage : $0 --simuler | --faire" >&2; exit 1 ;; esac
etape "retrait de l'annexe $NOM ($mode)"
f "systemctl disable --now systemd-nspawn@$NOM.service"
f "rm -rf /etc/systemd/system/systemd-nspawn@$NOM.service.d"
f "rm -f /etc/systemd/nspawn/$NOM.nspawn /var/lib/machines/$NOM"
f "iptables -D DOCKER-USER -j $CHAINE 2>/dev/null; iptables -D FORWARD -j $CHAINE; iptables -F $CHAINE; iptables -X $CHAINE"
f "iptables -D INPUT -i $IFACE -j $CHAINE-IN; iptables -F $CHAINE-IN; iptables -X $CHAINE-IN"
f "ip6tables -D FORWARD -j ${CHAINE}6; ip6tables -D INPUT -i $IFACE -j ${CHAINE}6; ip6tables -F ${CHAINE}6; ip6tables -X ${CHAINE}6"
f "rm -f /usr/local/sbin/annexe-$NOM-murs /etc/systemd/network/05-annexe-$NOM.network"
for s in $SERVICES_PRIORITAIRES; do f "rm -f /etc/systemd/system/$s.service.d/annexe-priorite.conf"; done
f "systemctl disable --now annexe-$NOM-sauvegarde.timer annexe-$NOM-veille.timer"
f "rm -f /etc/systemd/system/annexe-$NOM-sauvegarde.service /etc/systemd/system/annexe-$NOM-sauvegarde.timer /etc/systemd/system/annexe-$NOM-veille.service /etc/systemd/system/annexe-$NOM-veille.timer"
f "rm -f /etc/annexe/$NOM.conf"
f "systemctl daemon-reload; networkctl reload"
f "umount $MONT"
f "sed -i '\\| $MONT |d' /etc/fstab"
init=$(cat /root/annexe-$NOM-etat-initial.txt 2>/dev/null || echo "")
if [ -n "$init" ] && grep -q disabled "$init/networkd-etat.txt" 2>/dev/null; then
  f "systemctl disable --now systemd-networkd systemd-networkd.socket"
fi
echo
if [ -n "${DISQUE:-}" ]; then
  echo "  CONSERVES (decision humaine) : le disque $DISQUE et son contenu, sauvegardes dans $SAUV_DIR"
else
  echo "  CONSERVES (decision humaine) : $IMAGE ($(du -h "$IMAGE" 2>/dev/null | cut -f1)), sauvegardes dans $SAUV_DIR"
fi
echo "  LAISSES (inoffensifs) : paquets systemd-container et debootstrap, service systemd-machined"
echo "                          (apt remove systemd-container debootstrap si plus aucune annexe)"
echo "  etat initial pour comparaison : ${init:-inconnu}"
