# Security

Katso is an admin tool, so please only point it at networks you are allowed to manage.

## Reporting a problem

Please use GitHub's **Report a vulnerability** button (Security tab) instead of a public issue, so it can be fixed before it's public.

## Design notes

- No credentials, keys or company details live in this repo. Your networks, the optional app password hash and your library are written to `%LOCALAPPDATA%\Katso\` on your own PC, and `.gitignore` keeps those file names out of commits in case you copy them next to the script.
- Every remote action is checked against the networks you configured.
- Katso never stores the AMT, SSH or runas passwords.
- The service scan is read-only: TCP connects, the standard RMCP presence ping and HTTP(S) GETs of the home page, no logins.
- The app password is a convenience lock, not a security boundary. Windows permissions are the real control.
