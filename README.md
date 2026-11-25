# Security

A daily security check in the Omarchy bar, with fixes that ask first, and an
optional walk-away lock that locks the screen when your phone leaves Bluetooth
range.

Plugin id: `techspawn.security`

This is a handful of local checks, not an audit. An all-green panel does not
mean the computer is secure.

## What it checks

| Check | What it looks at | Button |
| --- | --- | --- |
| Firewall | Whether a `ufw`, `firewalld` or `nftables` service is active. It does not read the rules. | **Enable ufw**, in a terminal, when ufw is installed |
| `.env` files in git | Whether git tracks `.env`, `.env.local`, `.env.production`, `.env.prod`, `.env.staging`, `.env.development` or `.env.dev` in your project folders | none |
| `.env` file permissions | `.env` and `.env.*` files you own that group or others can access (example, sample, template and dist files and symlinks are skipped) | **Make them private** |
| SSH keys | Permissions of `~/.ssh` and of private keys in it; keys without a passphrase | **Fix permissions**, or instructions |
| Tokens in shell config | Known token formats (GitLab, GitHub, OpenAI/Anthropic, AWS, Slack, Shopify, Plane, Stripe) in `.bashrc`, `.bash_profile`, `.profile`, `.zshrc`, `config.fish`, `.npmrc`, `.gitconfig` | Opens the first file in `$EDITOR` |
| Open to the network | TCP ports listening on all interfaces, with the process name when visible | none |
| Screen lock | Whether `idle.lock` is `0` in `~/.config/omarchy/shell.json` | none |
| Disk encryption | Whether `lsblk` shows any dm-crypt volume | none |
| System updates | `checkupdates` | **Update now**, in a terminal |

Token **values are never shown or saved**: a finding names the file, line number
and kind of token.

The check runs when the last report is more than a day old (checked at start and
every hour), or when you click **Run now**. If it finds problems or warnings, a
notification shows how many, without details. The bar icon shows the count.

### Fixes

Nothing is changed without a second step:

- **Make them private** and **Fix permissions** need a second click. They remove
  group and other access from files you own and leave your own permission bits
  alone. The `.env` fix applies to every file counted, not only the 15 listed.
  If something else (a container or a web server user) reads a `.env` file,
  it will lose access.
- **Enable ufw** and **Update now** open your terminal, show what will run and
  wait for `y`. The firewall commands are:

  ```bash
  sudo ufw default deny incoming
  sudo ufw enable
  sudo systemctl enable --now ufw
  ```

  They block incoming connections that have no allow rule, including SSH, and
  replace your default incoming policy.

## Walk-away lock

Off until you choose a paired Bluetooth device in the panel; choosing one turns
it on. Every 20 seconds the plugin checks whether that device is connected. If
it is not, it scans for about 6 seconds and treats the device as nearby when its
signal is at least `minRssi`. When it has not been nearby for
`awayAfterSeconds`, the screen is locked with `omarchy system lock`.

- It only locks. It never unlocks.
- It does nothing while Bluetooth is off, before the device has been seen at
  least once since you chose it, or when the screen is already locked.
- It is a convenience, not a security control. Many phones do not advertise in a
  way that can be seen while idle, which causes unwanted locks; and a Bluetooth
  signal can be faked, which can prevent a lock. Keep the idle lock on.
- While the device stays away, it can lock again every 5 minutes after you
  unlock. After a restart or suspend it can lock at the first check if the
  device is not there. Switch it off in the panel if you leave the device
  somewhere else.
- The periodic scans use the radio and can affect Bluetooth audio or battery
  life.

## Install

```bash
omarchy plugin add https://github.com/RajShimpi/omarchy-security
omarchy bar put techspawn.security
```

You can also use **Install plugin** in the Omarchy menu with the repository URL.
Once enabled, the first security check runs by itself.

## Remove

```bash
omarchy plugin remove techspawn.security
```

To also remove what it saved:

```bash
rm -f ~/.cache/omarchy/seccheck.json ~/.config/omarchy/security.json \
      ~/.config/omarchy/walkaway.json ~/.local/state/omarchy/walkaway.json
```

A firewall you enabled and permissions you fixed stay as they are.

## Settings

Project folders for the two `.env` checks. The defaults are `~/Projects`,
`~/projects`, `~/Code`, `~/code`, `~/src`, `~/dev`, `~/Work` and `~/work`;
folders that do not exist are skipped. To change them, create
`~/.config/omarchy/security.json`:

```json
{ "roots": ["~/Projects", "~/clients"] }
```

Git repositories are found up to three folder levels below each root.

Walk-away lock values are in `~/.config/omarchy/walkaway.json`, written when you
choose a device:

| Key | Default | Meaning |
| --- | --- | --- |
| `enabled` | `false` | The switch in the panel |
| `device`, `name` | empty | The chosen device |
| `awayAfterSeconds` | `60` | How long it must be away before locking |
| `minRssi` | `-90` | Weakest signal that counts as nearby |

## Files

| File | Use |
| --- | --- |
| `~/.cache/omarchy/seccheck.json` | Written: the last report (file paths, ports, process and package names; no secret values). Mode 0600. |
| `~/.config/omarchy/walkaway.json` | Written: the lock settings, including the device address and name. Mode 0600. |
| `~/.local/state/omarchy/walkaway.json` | Written: when the device was last seen. Mode 0600. `$XDG_STATE_HOME` is honoured. |
| `~/.config/omarchy/security.json` | Read only; its mode is set to 0600. |
| `~/.config/omarchy/shell.json` | Read only. |
| The files listed under "What it checks" | Read only, except permission changes you confirm. |

The scripts set these files to 0600, including ones left by earlier versions,
every time they run (at shell start, every 20 seconds and at every check).

## Commands it runs and dependencies

`sudo` is used only by the firewall fix and by `omarchy update`, in a terminal,
after you confirm.

- Python 3 (standard library only), `git`, `ssh-keygen` (openssh), `ss`
  (iproute2), `lsblk` (util-linux), `systemctl` and `busctl` (systemd)
- `checkupdates` from `pacman-contrib` for the update check; it downloads
  package databases from your mirrors. Without it the check says it could not
  look.
- `ufw`, optional, for the firewall fix
- `bluetoothctl` (bluez-utils) and a Bluetooth adapter for the walk-away lock
- `omarchy-notification-send`, `omarchy system lock`, `omarchy update`,
  `uwsm-app`, `xdg-terminal-exec` and the shell's `qs ipc` lock status

Apart from `checkupdates` and an update you start, nothing uses the network, and
no results are sent anywhere.

`git ls-files` is run with `core.fsmonitor` disabled, so a repository's own
configuration cannot start a program during the check.

## License

MIT. See [LICENSE](LICENSE).
