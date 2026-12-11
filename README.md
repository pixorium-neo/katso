# Katso

A small Windows helpdesk toolkit with a Windows 95 look in cream vintage colours (and a dark mode). One PowerShell script plus a module, no install, no server, no agent on the targets.

![Katso main window](docs/katso-main-window.png)

| Dark mode | Settings and Install |
|---|---|
| ![Dark mode](docs/katso-main-window-dark.png) | ![Settings](docs/katso-settings-install.png) |

> Screenshots are mockups with sample data.

## What it does

| Area | What you get |
|---|---|
| Computer library | Scan your networks (ping, plus an SMB/RPC probe for PCs that block ping), then **Get PC details** for model, serial, signed-in user, OS build, MAC and Intel AMT. Search box and CSV export. |
| Scan services | Read-only look at every online host: which common ports answer (SSH, Telnet, HTTP/S, SMB, RDP, WinRM, SQL, MySQL, VNC, printers, AMT), whether an IPMI/BMC answers the standard RMCP presence ping, and the title / Server header of its web pages. Hosts get a best-guess **Kind** such as *Windows server*, *BMC / IPMI*, *Printer* or *Linux / Unix server*. |
| Overview | One-click diagnostic: uptime, CPU, memory, disks, disk health, pending restart, Defender, last update, network, System-log errors. Copy the report. |
| Task Manager | Remote process list. End Process (falls back to `taskkill /f`) and Restart App (relaunches in the user's own session). |
| Services / Users / Disks / Software | Start, stop, restart services. `quser`, log off, pop-up message. Free space per drive. Installed programs, updates, printers. |
| Intel AMT | Power state and power actions over WS-Management. |
| Install | Run a `.bat`, `.cmd` or `.msi` from a share on the target over SSH. |
| Tools | RDP, Remote Assistance, Computer Management, Event Viewer, browse C$, gpupdate, restart with warning, Wake-on-LAN, connectivity check. |
| Run as... | Opens a second Katso window as another account (`runas /netonly`). Windows asks for that password, not Katso. |

## Getting started

1. Download the repo (or a release zip), right-click the zip > Properties > **Unblock**, then extract it.
2. Double-click `Katso.cmd` (`Katso-Debug.cmd` keeps a console open if something goes wrong).
3. The first time, Settings opens. Add the networks Katso may work in, for example `Office` = `10.0.5.2-254` or `Servers` = `10.0.6.0/24`. Up to 8 networks, each a /19 or smaller.
4. Optional: in Settings, **Set password...** if other people can reach your PC. With no password set, Katso just opens.

Requires Windows 10 22H2 or later (Windows 11 is fine) and Windows PowerShell 5.1, which Windows already has.

## Ground rules built in

- **Only your networks.** Every action resolves the name to an IP and refuses it if it is outside the networks in Settings. With no networks set up, Katso does nothing remote.
- **Never deletes.** There is no delete, uninstall or remove function anywhere. Hosts that vanish from a scan are marked offline, not removed.
- **Your rights only.** Katso runs as the Windows account that started it and passes no other credentials. If you can't do it in Computer Management, Katso can't either.
- **Scans are read-only.** The service scan only opens TCP connections, sends the standard RMCP presence ping and reads web page headers. It never logs in or sends a password.
- **No saved passwords.** The AMT password is typed per use and never stored. SSH and runas passwords go to Windows / ssh, never to Katso.
- Dangerous actions ask first and refuse core Windows processes. Everything is written to `%LOCALAPPDATA%\Katso\katso.log`.

## Settings and where things live

Everything is per Windows user in `%LOCALAPPDATA%\Katso\`:

| File | What |
|---|---|
| `settings.json` | Networks, AMT user name (default `admin`), TLS choice, the optional password hash |
| `prefs.json` | Small UI preferences, such as dark mode and the last Run as account name |
| `library.json` | The computer library |
| `katso.log` | Activity log |

`katso.config.json` next to the script only holds timeouts and AMT TLS defaults. Nothing in the repo is specific to any company.

## What the targets need

- You are a local admin on the target (usually via a domain group).
- Firewall: *Windows Management Instrumentation (WMI-In)* or *Windows Remote Management*, plus *File and Printer Sharing*.
- `quser`, log off and messages need `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server\AllowRemoteRPC = 1`.
- Intel AMT must be provisioned (port 16992, or 16993 with TLS on in Settings).
- Install over SSH needs the *OpenSSH Server* feature on the target and a password logon (so the session can reach the share).
- Wake-on-LAN needs WoL on in the BIOS.

## About the app password

It is stored only as a salted PBKDF2-SHA256 hash (200,000 rounds) and five wrong tries close the app. It keeps casual users out, but it is not a security boundary: anyone can read a PowerShell script. The real protection is that Katso can only do what your Windows account is already allowed to do. Forgot it? Remove the `PasswordHash` and `PasswordSalt` entries from `settings.json` (your own file, on your own PC).

## Execution policy

The launchers use `-ExecutionPolicy Bypass` for this process only, and the background workers do the same. Katso does not run PowerShell on the targets (it uses WMI/CIM), so targets need no policy change. If your organisation enforces a policy by GPO, sign the scripts or allow the folder.

## License

MIT, see [LICENSE](LICENSE). Made by CD.
