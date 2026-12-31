# Privacy and security

Read this before installing.

## Sign-ins it reads
- The **Claude usage** widget reads your Claude Code sign-in (`%USERPROFILE%\.claude\.credentials.json`) and sends its token to `api.anthropic.com` to ask for your limits.
- `claude_renew.ps1` renews an expired sign-in by sending one very short message through the `claude` command, at most once an hour. It uses a little of your allowance. **Delete the file to turn this off.**
- ChatGPT limits are asked from the Codex program; its sign-in files are not read.

To have none of this, remove `AiUsage` from `config.yaml`.

## Secrets you add
Calendar links (`calendar-urls.txt`) and the Nexus token (`nexus-token.txt`) live in `%LOCALAPPDATA%\YASB`. Never commit them.

The icon editor keeps your choices in `shortcuts.json` beside the config, including any addresses and folders you add. Do not share or commit it. It reads your installed apps on your PC and sends nothing.

## Backups
The Settings page's backup is a zip in `Documents\YASB backups`, which OneDrive syncs if it syncs your Documents. It holds your settings, including `shortcuts.json` and your screen names. Logs, programs, pictures and `.env` files are left out. Do not share it.

## Network
Weather service, your calendar links, Anthropic (usage and status), the file server you name, and the links you click. Launcher sources marked as online on the Settings page send what you type to their service. Frame and YASB have their own behaviour.

## What changes Windows
- The taskbar is hidden if you ask for it.
- **Windows follows** writes accent and theme values under `HKCU`; turning it off restores what was there.
- Wallpapers are set through Windows' own wallpaper settings.
