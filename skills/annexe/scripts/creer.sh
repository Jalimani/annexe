#!/bin/bash
# Enchaine toute la creation. S'arrete a la premiere etape en echec.
. "$(dirname "$0")/commun.sh"
for e in sauvegarde-etat creer-volume creer-conteneur reseau murs outillage installer-outils-hote; do
  printf "\n##### %s #####\n" "$e"
  "$ICI/$e.sh" || { echo "ARRET a l'etape $e. Retour arriere : $ICI/retirer.sh --simuler" >&2; exit 1; }
done
printf "\n##### epreuves #####\n"; "$ICI/eprouver.sh"
