#!/bin/bash
# Veille : ce qui menace la PRODUCTION de l'hote, et la disponibilite de l'annexe.
# Mesure la pente reelle de remplissage du disque et calcule le preavis en mois.
. "$(dirname "$0")/commun.sh"
mkdir -p "$ETAT_DIR"
ETAT=$ETAT_DIR/etat.txt; HIST=$ETAT_DIR/historique.csv
soucis=()
monte=oui; findmnt -M "$MONT" >/dev/null || { monte=non; soucis+=("Volume $MONT NON MONTE : l'annexe ecrirait sur le disque de l'hote."); }
ec=$(machinectl show "$NOM" -p State --value 2>/dev/null || echo absent)
[ "$ec" = running ] || soucis+=("Conteneur $NOM non demarre (etat : $ec).")
if [ "$ec" = running ]; then
  { ! command -v dockerd >/dev/null || iptables -C DOCKER-USER -j "$CHAINE" 2>/dev/null; } && \
  iptables -C FORWARD -j "$CHAINE" 2>/dev/null && iptables -C INPUT -i "$IFACE" -j "$CHAINE-IN" 2>/dev/null \
    || soucis+=("MURS RESEAU ABSENTS alors que le conteneur tourne : l'annexe peut joindre la production.")
fi
libre=$(df -B1G / | awk 'NR==2 {print $4}')
[ -f "$HIST" ] || echo "date,libre_go" > "$HIST"
grep -q "^$(date +%F)," "$HIST" || echo "$(date +%F),$libre" >> "$HIST"
tail -401 "$HIST" > "$HIST.tmp" && mv "$HIST.tmp" "$HIST"
pente=$(awk -F, 'NR>1 {if(!d0){d0=$1;v0=$2} d1=$1;v1=$2}
  END { if(!d0||d0==d1){print "";exit}
        c="date -d "d0" +%s"; c|getline t0; close(c); c="date -d "d1" +%s"; c|getline t1; close(c)
        j=(t1-t0)/86400; if(j<7){print "";exit}
        p=(v0-v1)/j*30.44; if(p<=0.2){print "";exit} printf "%.1f",p }' "$HIST")
source_pente=mesuree
[ -z "$pente" ] && { pente=$(cat "$ETAT_DIR/pente-initiale" 2>/dev/null || echo 3); source_pente="initiale (moins de 7 j d'historique)"; }
preavis=$(awk -v l="$libre" -v p="$pente" 'BEGIN{printf "%.1f", l/p}')
awk -v a="$preavis" -v s="$SEUIL_PREAVIS_MOIS" 'BEGIN{exit !(a<s)}' && soucis+=("Disque de l'hote plein dans $preavis mois ($pente Go/mois, $libre Go libres).")
if [ "$monte" = oui ]; then pc=$(df --output=pcent "$MONT" | tail -1 | tr -dc 0-9); [ "$pc" -ge 85 ] && soucis+=("Annexe pleine a $pc%."); fi
d=$(ls -1t "$SAUV_DIR"/annexe-"$NOM"-*.tar.gz 2>/dev/null | head -1)
if [ -z "$d" ]; then soucis+=("Aucune sauvegarde de l'annexe."); else
  h=$(( ($(date +%s) - $(stat -c %Y "$d")) / 3600 )); [ "$h" -gt 30 ] && soucis+=("Derniere sauvegarde il y a $h h."); fi
ev=/sys/fs/cgroup/machine.slice/systemd-nspawn@$NOM.service/memory.events
[ -r "$ev" ] && { o=$(awk '/^oom_kill /{print $2}' "$ev"); [ "${o:-0}" -gt 0 ] && soucis+=("Plafond memoire atteint $o fois (processus arretes, l'hote protege)."); }
{
  echo "releve        : $(date '+%F %T')"
  echo "conteneur     : $ec"
  echo "hote libre    : $libre Go | $pente Go/mois ($source_pente) | preavis $preavis mois"
  [ "$monte" = oui ] && df -h "$MONT" | awk 'NR==2 {print "annexe        : " $3 " / " $2 " (" $5 ")"}'
  echo "sauvegarde    : ${d:-aucune}"
  if [ ${#soucis[@]} -gt 0 ]; then echo "ETAT          : SOUCI"; printf -- "- %s\n" "${soucis[@]}"; else echo "ETAT          : OK"; fi
} > "$ETAT"
cat "$ETAT"
if [ ${#soucis[@]} -gt 0 ] && [ -n "${NTFY_URL:-}" ]; then
  printf -- "- %s\n" "${soucis[@]}" | curl -sS -m 10 -H "Title: Annexe $NOM ($(hostname))" -H "Priority: high" --data-binary @- "$NTFY_URL" >/dev/null 2>&1 || true
fi
[ ${#soucis[@]} -eq 0 ]
