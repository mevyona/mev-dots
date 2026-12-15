# mev-dots

My Arch Linux setup: **Hyprland** + a custom **Quickshell** desktop shell, system tweaks and apps,
installable on any Arch machine with a single command.

```bash
git clone https://github.com/mevyona/mev-dots ~/mev-dots && ~/mev-dots/install.sh
```

## Highlights

- **Lock screen & login (SDDM)**: blurred, animated album-art background, Spotify player,
  glass effect, Material shapes for the password field.
- **Notifications**: swipe to dismiss (mouse or touchpad), click to open the app,
  one-click copy for 2FA codes.
- **Phone integration (KDE Connect)**: SMS/MMS conversations, contacts, file sharing and battery alerts.
- **Earbuds tab**: battery, noise-cancelling modes and "find my earbuds" ring for QCY earbuds.
- **Audio**: volume remembered per output device, separate volume for notification sounds.
- **Hardware**: hybrid GPU handling, external display menu, 144 Hz laptop panel,
  80% battery charge limit, Plymouth boot and shutdown animations.
- **Keyboard-driven workflow**: workspace management, window moving and resizing, OCR, color picker,
  emoji picker.

## Installer

`install.sh` is **resumable**: if it is interrupted (reboot, Ctrl+C…), it picks up where it left off on
the next run; `./install.sh --restart` starts from scratch.

- Everything is logged to `~/.cache/archrice/install-<date>.log`.
- Critical steps (system update, AUR helper, base packages) stop the script.
  Other failures are recorded and summarized at the end.
- Hardware is detected automatically (GPU drivers, laptop tools).
- Optional apps can be picked from a menu: install all, choose one by one, or skip.

## Self-contained

Nothing is downloaded from other dotfiles repositories: everything that gets installed lives here, pinned
exactly as it runs. Only Arch packages (Hyprland, etc.) and their updates come from outside.

| Path | Contents |
|---|---|
| `config/` | Copied as-is to `~/.config` by `install.sh` |
| `packages/` | Dependency lists (PKGBUILD); Quickshell is built from a pinned commit |
| `scripts/` | System setup: Plymouth, SDDM, GPU, battery limit |

## Credits & licenses

- Originally forked from [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (GPL-3.0),
  so this repository is licensed under **GPL-3.0** (see `LICENSE`).
- Google Sans Flex font (`fonts/google-sans-flex`): SIL Open Font License 1.1.
- Lagtrain shutdown animation (`config/plymouth/lagtrain`): MIT, see its `LICENSE`.
- QCY earbuds protocol: documented by MelobudsNext and QCYKit (MIT).
