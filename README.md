# Security

A daily security check in the Omarchy bar, with fixes that ask first, and an
optional walk-away lock that locks the screen when your phone leaves Bluetooth
range.

Plugin id: `rajshimpi.security`

This is a handful of local checks, not a security audit. A panel with no
problems in it does not mean the computer is secure.

## Install

```bash
omarchy plugin add https://github.com/RajShimpi/omarchy-security --enable
```

That is the whole installation: the plugin is enabled, the shield icon is put
on the right side of the bar, and the first check runs by itself. Nothing is
installed outside the plugin's folder, no package is installed and nothing is
set to start with the system. No sudo or pkexec is required to install or use
it; see [Fixes](#fixes) for the two optional terminal actions that ask for your
password.

If you would rather have the icon somewhere else, move it afterwards, for
example `omarchy bar move rajshimpi.security --section left`.

## What it checks

| Check | What it looks at | Button |
| --- | --- | --- |
| Firewall | Whether a `ufw`, `firewalld` or `nftables` service is active (for ufw, also that `/etc/ufw/ufw.conf` does not say `ENABLED=no`). It does not read the rules. | **Enable ufw**, in a terminal, when ufw is installed |
| `.env` files in git | Whether git tracks `.env`, `.env.local`, `.env.production`, `.env.prod`, `.env.staging`, `.env.development` or `.env.dev` in the repositories found up to three folder levels below your project folders | none |
| `.env` file permissions | `.env` and `.env.*` files you own that group or others can access, up to 12 folder levels below your project folders. Example, sample, template and dist files, symlinks, and the folders `node_modules`, `.git`, `vendor`, `.venv`, `venv`, `__pycache__`, `dist`, `build`, `.next` and `.cache` are skipped. | **Make them private** |
| SSH keys | Permissions of `~/.ssh` and of private keys in it; keys without a passphrase | **Fix permissions**, or instructions |
| Tokens in shell config | Known token formats (GitLab, GitHub, OpenAI/Anthropic, AWS, Slack, Shopify, Plane, Stripe) in the first 1 MiB of `.bashrc`, `.bash_profile`, `.profile`, `.zshrc`, `config.fish`, `.npmrc` and `.gitconfig` | Opens the first file in `$EDITOR` |
| Open to the network | TCP listeners (from `ss`) that are not on loopback only: those bound to all interfaces and those bound to one network address (LAN, VPN, container bridge, link-local, IPv6), each with its address, port and the process name when visible. Only `127.0.0.0/8`, `::1` and `localhost` are left out; an address that can't be read is listed as printed. Firewall rules are not read, so whether a listener can be reached from outside is not checked. | none |
| Screen lock | The shell's idle lock: `idle.lock` in `~/.config/omarchy/shell.json`, read the way the shell reads it (missing means 5 minutes; `0`, `null`, `false` and an empty value mean off), and whether Stay Awake is on. Apps that keep the screen awake are not seen. | none |
| Disk encryption | Whether `lsblk` shows any dm-crypt volume. Which folders are on it is not checked. | none |
| System updates | `checkupdates` | **Update now**, in a terminal |

Token **values are never shown or saved**: a finding names the file, line number
and kind of token.

The check runs when the last report is more than a day old (looked at when the
shell starts and every hour), or when you click **Run now**. If it finds
problems or warnings, a notification shows how many, without details. The bar
icon shows the count.

### Results

Each check ends as a problem (red), a warning (orange), a note (blue), passed
(green) or **not checked** (grey). A check that could not be carried out is
shown as not checked, with the reason, and never as passed: a command that is
missing, fails or does not answer in time, a file or folder that can't be read,
a settings file that is not valid, or a limit below that was reached. The
heading counts the checks that were not done, and the tooltip of the bar icon
says "no problems found" only when there is a report and every check in it was
done.

Two things are noted in the text of a result without changing it: folders below
a project folder that could not be read, and folders more than 12 levels down.

**Open to the network** says only what was seen: which services listen on a
network address. It is a warning whenever there is one, whether or not a
firewall service is active, because the plugin does not read firewall rules:
whether outside connections can reach a listener is not checked, and the result
says so. It passes only when nothing listens on a network address. In the same
way, **Firewall** passing means that a firewall service is active, not that its
rules stop anything.

### Limits

The check is built to end, whatever it finds. The limits are in the helper
scripts themselves, so they hold however a helper is started, and do not depend
on the panel:

- The first thing a run does is set an alarm that the kernel acts on: the
  process is ended 170 seconds after it started, whatever it is doing. Before
  that, no new work is started after 150 seconds.
- Every command it runs has a timeout of its own (5 to 90 seconds) and is
  stopped together with anything it started, with `SIGKILL` if it ignores
  `SIGTERM`. Each one is also run under `timeout --kill-after`, so it ends a
  few seconds after that limit even if the helper is no longer there to stop it.
- One search of the project folders enters at most 100,000 folders, lists at
  most 1,000,000 entries and goes 12 levels down. Symlinked folders are not
  entered. At most 32 project folders, and 2,000 files or repositories per
  check, are taken.
- At most 1 MiB of a settings or config file is read, and 4 MiB of the output of
  one command.
- The saved report is at most 256 KiB: 16 checks, 50 lines per check, 300
  characters per line. The panel takes the report from the helper, which reads
  the file with that limit, and cuts what it keeps to the same sizes again.

The one thing without a time limit is a terminal action (**Enable ufw**,
**Update now**, the editor for a token, the passphrase instructions). It runs in
a terminal in front of you, waits for your answer and then runs what you agreed
to, and an update or an editing session takes as long as it takes. It holds no
lock and writes none of the plugin's files, and it ends when you close the
terminal.

### Fixes

Nothing is changed without a second step:

- **Make them private** and **Fix permissions** need a second click. They remove
  group and other access from files you own and leave your own permission bits
  alone. They look again when you click, so they act on the files that group or
  others can access at that moment: every one of them, not only the 15 listed,
  and none that you have made private in the meantime. Symlinked `.env` files
  are never touched. If something else (a container or a web server user) reads
  a `.env` file, it will lose access.
- **Enable ufw** and **Update now** open your terminal, show what will run and
  wait for `y`. **Update now** runs `omarchy update`, Omarchy's own command,
  which asks for your password itself. The firewall commands are the only ones
  the plugin itself runs as root; they ask for your password in that terminal:

  ```bash
  sudo ufw default deny incoming
  sudo ufw enable
  sudo systemctl enable --now ufw
  ```

  They set ufw's default policy for incoming connections to deny, replacing the
  one you have, and switch ufw on. Connections that have no allow rule,
  including SSH, can stop working. If one of the commands fails, the rest are
  not run.

## Walk-away lock

Off until you choose a paired Bluetooth device in the panel; choosing one turns
it on. While it is on, every 20 seconds the plugin checks whether that device is
connected. If it is not, it scans for about 6 seconds and treats the device as
nearby when its signal is at least `minRssi`. When it has not been nearby for
`awayAfterSeconds`, the screen is locked with `omarchy system lock`, and the
shell is then asked whether the screen is locked. If it is not, the panel says
that the last attempt failed, and the next check tries again.

- It only locks. It never unlocks.
- While it is off, nothing is checked: the 20-second timer is stopped and no
  scan is made.
- It does nothing while Bluetooth is off or does not answer, before the device
  has been seen at least once since you chose it, or when the screen is already
  locked. The panel shows the first two.
- It is a convenience, not a security control. Many phones do not advertise in a
  way that can be seen while idle, which causes unwanted locks; and a Bluetooth
  signal can be faked, which can prevent a lock. Keep the idle lock on.
- While the device stays away, it can lock again every 5 minutes after you
  unlock. After a restart or suspend it can lock at the first check if the
  device is not there. Switch it off in the panel if you leave the device
  somewhere else.
- The periodic scans use the radio and can affect Bluetooth audio or battery
  life.
- Nothing stays running between checks: each check is one short run of the
  helper, which normally takes a fraction of a second, or about 6 seconds when
  it has to scan. The kernel ends a run 60 seconds after it started, whatever
  it is doing, and every command it runs has a timeout of its own (5 to 20
  seconds) and is also run under `timeout --kill-after`.

## Settings

Project folders for the two `.env` checks. The defaults are `~/Projects`,
`~/projects`, `~/Code`, `~/code`, `~/src`, `~/dev`, `~/Work` and `~/work`;
folders that do not exist are skipped. To change them, create
`~/.config/omarchy/security.json`:

```json
{ "roots": ["~/Projects", "~/clients"] }
```

If that file is not valid JSON, or `roots` is not a list of at most 32 folders,
the two checks say so and look at nothing.

Walk-away lock values are in `~/.config/omarchy/walkaway.json`, written when you
choose a device:

| Key | Default | Meaning |
| --- | --- | --- |
| `enabled` | `false` | The switch in the panel |
| `device`, `name` | empty | The chosen device |
| `awayAfterSeconds` | `60` | How long it must be away before locking |
| `minRssi` | `-90` | Weakest signal that counts as nearby |

Other keys you add are kept. If the file is not a JSON object of at most 64 KiB,
the lock stays off, the panel says so, and the file is left as it is until you
fix or delete it.

## Files

| File | Use |
| --- | --- |
| `~/.cache/omarchy/seccheck.json` | Written: the last report (file paths, ports, process and package names; no secret values). Mode 0600. |
| `~/.config/omarchy/walkaway.json` | Written: the lock settings, including the device address and name. Mode 0600. |
| `~/.local/state/omarchy/walkaway.json` | Written: when the device was last seen. Mode 0600. `$XDG_STATE_HOME` is honoured. |
| `$XDG_RUNTIME_DIR/omarchy-walkaway.lock` | An empty file, mode 0600, held while the two files above are read and saved, so that the panel and the 20-second check never overwrite each other. It is only ever opened read-only. It is held for at most 5 seconds (the kernel ends a holder that takes longer, which frees it), no command is run while it is held and none can inherit it, and it is let go before the screen is locked. Next to the state file when `$XDG_RUNTIME_DIR` is not a private folder of yours. Never in `/tmp`. |
| `~/.config/omarchy/security.json` | Read only; its mode is set to 0600. |
| `~/.config/omarchy/shell.json`, `/etc/ufw/ufw.conf` | Read only. |
| The files listed under "What it checks" | Read only, except permission changes you confirm. |

The scripts set their files to 0600, including ones left by earlier versions,
every time they run: when the shell starts, every hour, at every check, while
the panel is open and, while the walk-away lock is on, every 20 seconds.

A file is saved by writing a new private file beside it and renaming that over
it, so a saved file is never half written and an existing file is never opened
for writing. A symlink at one of these paths is not followed, neither for
saving nor for the mode change: saving replaces the link with a regular file and
leaves its target alone. The folder a file is saved in has to be a real folder
that you own. If `~/.cache/omarchy`, `~/.config/omarchy` or the state folder is
itself a symlink, the plugin writes nothing there: the check then reports that
it did not finish, and the walk-away lock can't be switched on or keep track of
the device.

## Remove

```bash
omarchy plugin remove rajshimpi.security
```

This disables the plugin, which takes the icon off the bar and stops its timers,
and removes its folder. It has no background service and nothing that starts
with the system, so nothing keeps running; a check that is under way ends by
itself within the limits above.

To also remove what it saved:

```bash
rm -f ~/.cache/omarchy/seccheck.json ~/.cache/omarchy/.seccheck.json.* \
      ~/.config/omarchy/security.json \
      ~/.config/omarchy/walkaway.json ~/.config/omarchy/.walkaway.json.*
state="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"
rm -f "$state/walkaway.json" "$state"/.walkaway.json.* "$state/omarchy-walkaway.lock"
[ -n "$XDG_RUNTIME_DIR" ] && rm -f "$XDG_RUNTIME_DIR/omarchy-walkaway.lock"
```

The names starting with a dot are temporary files that exist only if a save was
interrupted. A firewall you enabled and permissions you changed stay as they
are.

## Commands it runs and dependencies

Everything runs as you, without a password, except two of the terminal actions:
the firewall fix above asks for your password, and so does `omarchy update`,
which is Omarchy's own command. Both run in a terminal after you confirm.

- Python 3 (standard library only), `timeout` (coreutils), `git`, `ssh-keygen`
  (openssh), `ss` (iproute2), `lsblk` (util-linux) and `busctl` (systemd)
- `systemctl is-active` (systemd), which only asks whether a firewall service is
  running
- `checkupdates` from `pacman-contrib` for the update check; it downloads
  package databases from your mirrors. Without it the check is shown as not
  checked.
- `ufw`, optional, for the firewall fix
- `bluetoothctl` (bluez-utils) and a Bluetooth adapter for the walk-away lock
- `omarchy-notification-send`, `omarchy system lock`, `omarchy-shell lock
  isLocked`, `omarchy update`, `uwsm-app` and `xdg-terminal-exec`

Omarchy's base package list includes `git`, `pacman-contrib`, `ufw`,
`bluez-utils`, `uwsm` and `xdg-terminal-exec`, and the others are core Arch
packages, so on a standard Omarchy system there is nothing to install. A check
whose command is missing is shown as not checked.

Apart from `checkupdates` and an update you start, nothing uses the network, and
no results are sent anywhere.

`git ls-files` is run with `core.fsmonitor` disabled, so a repository's own
configuration cannot start a program during the check. Device addresses and
names are read from BlueZ over D-Bus and passed to the helper on standard input,
never as process arguments.

## License

MIT. See [LICENSE](LICENSE).
