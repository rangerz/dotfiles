# Remote Access from a Phone

Use the Mac's terminal sessions from an iPhone: Tailscale for the network, SSH or Mosh for the
connection, and tmux so both devices share the same session.

## What the dotfiles install

- `brew/Brewfile`: `tmux`, `mosh`, and on macOS `tailscale-app` and `termius`
- `brew/install.sh`: on macOS, writes the Homebrew `shellenv` line to `~/.zshenv` as well as `~/.zprofile`
- `shell/zshenv.sh`: sourced from `~/.zshenv`; sets a UTF-8 locale
- `tmux/tmux.conf`: sourced from `~/.tmux.conf`; mouse, history, resize to the active client
- `t` in `shell/shell.sh`: attach to (or create) a tmux session

## Mac setup (manual)

1. Tailscale: sign in, check the Mac is online, note its MagicDNS name or `100.x` IP.
   Then turn off key expiry for the Mac, or it drops off the tailnet when its key expires
   (180 days by default). Only the web admin console has this setting, not the app:
   <https://login.tailscale.com/admin/machines> > the Mac's `...` menu > "Disable key expiry".
2. System Settings > General > Sharing > Remote Login: on, only your own user.
3. Keep it awake on power: System Settings > Battery > Options > "Prevent automatic sleeping on
   power adapter when the display is off".
4. If the macOS firewall is on, allow `mosh-server` (Mosh uses UDP 60000-61000).
5. After key login works from the phone, turn off password login. sshd keeps the first value it
   reads and loads drop-ins in name order, so `000-` stays ahead of `100-macos.conf`:

   ```bash
   printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' |
       sudo tee /etc/ssh/sshd_config.d/000-no-password.conf
   ```

   Check it from the Mac (expect `Permission denied (publickey)`):

   ```bash
   ssh -o PubkeyAuthentication=no <user>@<tailscale-ip> true
   ```

## iPhone setup

1. Install Tailscale and sign in to the same account.
2. Install Termius, create an ED25519 key, and use "Export to Host" to put it on the Mac.
3. Termius host:
   - Address: the Mac's MagicDNS name or Tailscale IP
   - Auth: the key, no password
   - Mosh: on; server command `/opt/homebrew/bin/mosh-server`

## Daily use

Run `t` on both devices (or `t <name>` for another session):

- In iTerm2 on the Mac it runs `tmux -CC new -A -s dev` (iTerm2 control mode: native tabs and panes;
  see the tmux settings in [iterm2.md](iterm2.md)).
- Over SSH or Mosh it runs `tmux new -A -s dev`.

Only what runs inside the tmux session is visible from the phone. The session keeps running when
either side disconnects (quitting iTerm2 only detaches); run `t` again to reattach.

To manage sessions, use the aliases from the oh-my-zsh `tmux` plugin (`oh-my-zsh/plugins.sh`):

| Alias | Runs | Use |
| --- | --- | --- |
| `tl` | `tmux list-sessions` | List sessions |
| `tad <name>` | `tmux attach -d -t <name>` | Attach and detach every other client |
| `tkss <name>` | `tmux kill-session -t <name>` | End a session and what runs in it |
| `tksv` | `tmux kill-server` | End every session |

Keep `ZSH_TMUX_AUTOSTART` and `ZSH_TMUX_ITERM2` off: `t` already picks `-CC` only for local iTerm2,
while `ZSH_TMUX_ITERM2` would add it over SSH too and break the phone.

## Troubleshooting

`no response from mosh server` while plain SSH works:

- Mosh starts `mosh-server` through a non-interactive SSH command, which reads `~/.zshenv` only,
  not `~/.zshrc`. Without Homebrew on `PATH` there, `mosh-server` is not found and the SSH session
  ends at once. Without a UTF-8 locale, `mosh-server` exits.
- Check from the Mac: `env -i HOME="$HOME" zsh -c 'command -v mosh-server; echo $LANG'` should
  print the `mosh-server` path and a `UTF-8` locale.
- `~/.zshenv` runs for every zsh: keep it fast and never print anything, or Mosh, scp and rsync break.
