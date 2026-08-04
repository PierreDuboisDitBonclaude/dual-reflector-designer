# Security Policy

## Supported Version

Security fixes target the current beta release line.

## Reporting

Report security-sensitive findings privately to the repository owner
before opening a public issue. Include:

- affected version;
- operating system and runtime;
- minimal reproduction steps;
- expected impact;
- whether optional native or NVIDIA components are involved.

Do not attach private antenna designs, user files, access tokens, or
personal diagnostic data. The diagnostic exporter is intended to contain
system capability data only.

## Installer Principles

- per-user installation by default;
- no silent driver installation;
- no global PATH modification;
- official HTTPS sources and pinned SHA-256 hashes for optional downloads;
- CPU Serial fallback after optional component failures.
