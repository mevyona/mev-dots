# ArchRice : détection du matériel, partagée par install.sh et scripts/system-setup.sh (à sourcer).
# Lit le bus PCI directement : marche même avant l'installation des pilotes.
#   gpu_intel / gpu_amd / gpu_nvidia : 1 si une carte graphique de ce fabricant est présente
#   gpu_hybrid : 1 si NVIDIA + carte intégrée (portable hybride)
#   is_asus    : 1 sur un PC ASUS (asusctl, ROG Control Center)
gpu_intel=0 gpu_amd=0 gpu_nvidia=0
for _dev in /sys/bus/pci/devices/*; do
    [[ "$(cat "$_dev/class" 2>/dev/null)" == 0x03* ]] || continue   # 0x03 : affichage
    case "$(cat "$_dev/vendor" 2>/dev/null)" in
        0x8086) gpu_intel=1 ;;
        0x1002) gpu_amd=1 ;;
        0x10de) gpu_nvidia=1 ;;
    esac
done
unset _dev
gpu_hybrid=0
(( gpu_nvidia && (gpu_intel || gpu_amd) )) && gpu_hybrid=1
is_asus=0
[[ "$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)" == *ASUS* ]] && is_asus=1

hardware_summary() {
    local gpus=()
    (( gpu_intel )) && gpus+=(Intel)
    (( gpu_amd )) && gpus+=(AMD)
    (( gpu_nvidia )) && gpus+=(NVIDIA)
    printf 'GPU : %s%s%s\n' "${gpus[*]:-aucun détecté}" \
        "$( ((gpu_hybrid)) && echo ' (hybride)')" "$( ((is_asus)) && echo ' — PC ASUS')"
}
