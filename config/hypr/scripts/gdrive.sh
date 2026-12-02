#!/usr/bin/env bash
# Monte Google Drive dans ~/GoogleDrive (remote rclone nommé "gdrive")
mkdir -p "$HOME/GoogleDrive"
rclone --vfs-cache-mode writes mount gdrive: "$HOME/GoogleDrive" &
