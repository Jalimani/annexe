#!/bin/bash
# Charge la configuration et les chemins communs. Source par chaque script.
set -u
ICI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONF=${ANNEXE_CONF:-$ICI/annexe.conf}
[ -r "$CONF" ] || { echo "configuration introuvable : $CONF (copier annexe.conf.exemple)" >&2; exit 2; }
# shellcheck disable=SC1090
. "$CONF"
case "$NOM" in [a-z]*) ;; *) echo "NOM invalide" >&2; exit 2 ;; esac
echo "$NOM" | grep -qE '^[a-z][a-z0-9-]{1,11}$' || { echo "NOM : 2 a 12 caracteres [a-z0-9-]" >&2; exit 2; }
# surchargeables dans annexe.conf (installation existante)
IMAGE=${IMAGE:-/srv/annexe-$NOM.img}
MONT=${MONT:-/srv/annexe-$NOM}
RACINE=${RACINE:-$MONT/conteneur}
IFACE=ve-$NOM
IP_HOTE=$RESEAU.1
IP_CONT=$RESEAU.2
CHAINE=${CHAINE:-ANNEXE-$(echo "$NOM" | tr a-z A-Z)}
ETAT_DIR=/var/lib/annexe-$NOM
LOG_DIR=/var/log
SAUV_DIR=${SAUV_DIR:-/backup/annexe-$NOM}
PAQUETS_PROD='docker|containerd|runc|nginx|apache2|exim4|postfix|dovecot|postgresql|mariadb|mysql|php|redis|haproxy|caddy|traefik'
[ "$(id -u)" = 0 ] || { echo "a lancer en root sur le serveur" >&2; exit 2; }
dans() { systemd-run -q --machine="$NOM" --pipe --wait -- /bin/bash -c "$1"; }
etape() { printf "\n=== %s ===\n" "$1"; }
