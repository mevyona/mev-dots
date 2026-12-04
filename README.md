# ArchRice

Ma config Arch Linux : Hyprland + Quickshell, réglages perso et logiciels.

```bash
git clone https://github.com/mevyona/ArchRice ~/ArchRice && ~/ArchRice/install.sh
```

## Autonome

Le dépôt ne dépend d'aucun autre dépôt de dotfiles : tout ce qui est installé est ici, figé
tel que ça tourne. Seuls les paquets d'Arch (Hyprland, etc.) et leurs mises à jour viennent
de l'extérieur.

- `config/` : copié tel quel dans `~/.config` par `install.sh`.
- `packages/` : listes de dépendances (PKGBUILD) ; Quickshell est compilé à un commit précis.
- `scripts/` : réglages système (Plymouth, SDDM, GPU, limite de batterie).

## Crédits et licences

- Base Hyprland + Quickshell (`config/quickshell/ii`, `config/hypr/hyprland`, thèmes, PKGBUILD
  de `packages/`) : [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (illogical-impulse),
  GPL-3.0, modifiée pour ArchRice. Le dépôt est donc sous GPL-3.0 (`LICENSE`).
- Police Google Sans Flex (`fonts/google-sans-flex`) : SIL Open Font License 1.1.
- Animation d'extinction Lagtrain (`config/plymouth/lagtrain`) : MIT, voir son `LICENSE`.
- Protocole des écouteurs QCY : documenté par MelobudsNext et QCYKit (MIT).
