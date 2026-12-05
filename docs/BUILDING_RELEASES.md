# Building Releases

Release artifacts are generated from explicit positive lists. The working revision itself is never used as the GitHub repository.

## Prerequisites

- Windows PowerShell 5.1 or newer.
- Inno Setup 6 for the Setup executable.
- The licensed third-party files listed in `THIRD_PARTY_COMPONENTS.json`.
- Exact GNU Octave package source archives listed in `config/octave_packages_manifest.json` whenever their application-local package copies are distributed.

## Build

From the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\release\build_release.ps1
```

The builder creates only:

- `release/out/GitHub-Repository`;
- `release/out/DualReflectorDesigner-0.1.0-beta.6-Source.zip`;
- `release/out/DualReflectorDesigner-0.1.0-beta.6-Windows-x64-Setup.exe`;
- checksums and a validation report.

The Setup executable is intended as a GitHub Release asset, not as a regular repository file.

## Publishing

Initialize and commit only the curated directory `release/out/GitHub-Repository`. Do not initialize Git in the development revision and do not add the Setup executable to the repository history.

After the repository exists on GitHub and `gh auth login` has been completed interactively, create the release from the repository checkout:

```powershell
gh release create v0.1.0-beta.6 `
  ..\DualReflectorDesigner-0.1.0-beta.6-Windows-x64-Setup.exe `
  ..\DualReflectorDesigner-0.1.0-beta.6-Source.zip `
  ..\SHA256SUMS.txt `
  ..\VALIDATION_REPORT.md `
  --title "Dual Reflector Designer 0.1.0-beta.6" `
  --generate-notes `
  --prerelease
```

This keeps the source repository small while preserving the installer, source archive, checksums and validation evidence as versioned release assets.

## Public Boundary

Application M-files are selected by `release/product-files.txt`. Runtime and native files are copied by narrowly scoped groups in the build script. No historical revisions, local results, screenshots, private documents, ad hoc benchmark scripts or test directories are copied.

`release/Invoke-ReleaseAudit.ps1` audits the curated output, not the development workspace.

## Local Acceptance of the Shipping Installer

Use the actual release EXE for acceptance. For a side-by-side installation,
pass `/VERYSILENT /QUALIFICATION=1`, an absolute `/DIR` that does not
exist yet, a fresh absolute `/CONFIGPATH`, and
`/GROUP="Dual Reflector Designer - Local Qualification"`. It uses the
normal file installation, runtime probes, shortcuts and uninstaller. The
separate Start menu group and launcher profile protect an existing
installation. No desktop shortcut or Apps and Features registry entry is
created in this mode; the separate directory contains a normal uninstaller.
Uninstall the qualification copy before repeating a fresh installation.
Without that explicit switch, the existing public upgrade identity is used.

