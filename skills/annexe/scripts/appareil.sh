#!/bin/bash
# annexe <nom> appareil liste | ajouter <appareil> "<cle publique>" | retirer <appareil>
# Ecrit DANS le conteneur : ses identites sont decalees.
. "$(dirname "$0")/commun.sh"
AK=/home/dev/.ssh/authorized_keys
[ "$(machinectl show "$NOM" -p State --value 2>/dev/null)" = running ] || { echo "conteneur $NOM arrete : machinectl start $NOM" >&2; exit 1; }
case "${1:-}" in
  liste)
    echo "Appareils autorises dans l'annexe $NOM :"
    n=0
    while IFS= read -r l; do
      case "$l" in ""|\#*) continue ;; esac
      n=$((n+1)); printf "  %d. %s\n" "$n" "$(printf "%s\n" "$l" | ssh-keygen -lf - 2>/dev/null || echo "CLE INVALIDE")"
    done <<< "$(dans "cat $AK 2>/dev/null || true")"
    [ "$n" = 0 ] && echo "  (aucun : l'annexe est fermee)"
    ;;
  ajouter)
    a="${2:-}"; cle="${3:-}"
    [ -n "$a" ] && [ -n "$cle" ] || { echo "usage : ajouter <appareil> \"<cle publique>\"" >&2; exit 1; }
    echo "$a" | grep -qE '^[a-zA-Z0-9_-]+$' || { echo "REFUS : nom d'appareil (lettres, chiffres, - _)" >&2; exit 1; }
    case "$cle" in *PRIVATE*) echo "REFUS : cle PRIVEE. Elle ne doit jamais etre transmise." >&2; exit 1 ;; esac
    printf "%s\n" "$cle" | ssh-keygen -lf - >/dev/null 2>&1 || { echo "REFUS : cle publique invalide (tronquee ?)" >&2; exit 1; }
    t=$(printf "%s" "$cle" | awk '{print $1}'); c=$(printf "%s" "$cle" | awk '{print $2}')
    dans "grep -qF '$c' $AK" && { echo "deja autorisee"; exit 0; }
    dans "cp -a $AK $AK.avant-$(date +%Y%m%d%H%M%S) && printf '%s %s %s\n' '$t' '$c' 'annexe-$a' >> $AK && chown dev:dev $AK && chmod 600 $AK"
    echo "Appareil « $a » autorise : $(printf "%s\n" "$cle" | ssh-keygen -lf -)"
    echo "Connexion : ssh dev@$ADRESSE_PUBLIQUE -p $PORT_SSH"
    ;;
  retirer)
    a="${2:-}"; echo "$a" | grep -qE '^[a-zA-Z0-9_-]+$' || { echo "usage : retirer <appareil>" >&2; exit 1; }
    dans "grep -q 'annexe-$a\$' $AK" || { echo "aucun appareil « $a »" >&2; exit 1; }
    # grep -v renvoie 1 quand il ne garde aucune ligne : ne jamais chainer en &&
    dans "cp -a $AK $AK.avant-$(date +%Y%m%d%H%M%S); grep -v 'annexe-$a\$' $AK > $AK.tmp || true; mv $AK.tmp $AK; chown dev:dev $AK; chmod 600 $AK"
    dans "grep -q 'annexe-$a\$' $AK" && { echo "ECHEC : la cle est toujours la" >&2; exit 1; }
    echo "Appareil « $a » retire."
    ;;
  *) echo "usage : appareil liste | ajouter <appareil> \"<cle publique>\" | retirer <appareil>" >&2; exit 1 ;;
esac
