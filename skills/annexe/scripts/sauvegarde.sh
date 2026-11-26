#!/bin/bash
# Sauvegarde ce qui ne se reconstruit pas : depots et espace de travail.
. "$(dirname "$0")/commun.sh"
LOG=$LOG_DIR/annexe-$NOM-sauvegarde.log
exec >>"$LOG" 2>&1
echo "=== $(date '+%F %T') debut ==="
findmnt -M "$MONT" >/dev/null || { echo "ARRET : $MONT non monte"; exit 1; }
mkdir -p "$SAUV_DIR"
libre=$(df -m "$SAUV_DIR" | awk 'NR==2 {print $4}')
[ "${libre:-0}" -ge 5120 ] || { echo "ARRET : ${libre} Mo libres pour la sauvegarde"; exit 1; }
mkdir -p "$SAUV_DIR"
a="$SAUV_DIR/annexe-$NOM-$(date +%Y%m%d-%H%M).tar.gz"
tar -czf "$a" --warning=no-file-changed \
  --exclude='*/node_modules' --exclude='*/.next' --exclude='*/dist' --exclude='*/build' \
  --exclude='*/.cache' --exclude='*/.npm' \
  -C "$RACINE" srv/depots home/dev 2>/dev/null
rc=$?
# tar : 1 = fichier modifie pendant la lecture (pas un echec), 2 = erreur
{ [ "$rc" -le 1 ] && [ -s "$a" ]; } || { echo "ECHEC (code $rc)"; rm -f "$a"; exit 1; }
echo "OK : $a ($(du -h "$a" | cut -f1))"
ls -1t "$SAUV_DIR"/annexe-"$NOM"-*.tar.gz | tail -n +$((GARDE_SAUVEGARDES+1)) | while read -r v; do rm -f "$v" && echo "  purge $(basename "$v")"; done
echo "=== fin ==="
