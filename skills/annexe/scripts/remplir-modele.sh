#!/bin/bash
# Remplit un modele avec la configuration. Usage : remplir-modele.sh modele.md > sortie.md
. "$(dirname "$0")/commun.sh"
m=${1:?modele}
sed -e "s|{{CLIENT}}|$CLIENT|g" -e "s|{{ADRESSE_PUBLIQUE}}|$ADRESSE_PUBLIQUE|g" -e "s|{{PORT_SSH}}|$PORT_SSH|g" \
    -e "s|{{NOM}}|$NOM|g" -e "s|{{TAILLE_GO}}|$TAILLE_GO|g" -e "s|{{MEM_MAX}}|$MEM_MAX|g" \
    -e "s|{{CONTACT}}|$CONTACT|g" -e "s|{{DATE}}|$(date +%d/%m/%Y)|g" "$m"
