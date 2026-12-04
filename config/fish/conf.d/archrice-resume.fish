# ArchRice : si l'installation a été interrompue (redémarrage…), proposer de la reprendre
if status is-interactive; and test -f ~/.local/state/archrice/install-resume; and not set -q ARCHRICE_INSTALLING
    read -l -P "L'installation ArchRice a été interrompue. La reprendre ? [O/n] " reponse
    if not string match -qi 'n*' -- $reponse
        bash (cat ~/.local/state/archrice/install-resume)/install.sh
    end
end
