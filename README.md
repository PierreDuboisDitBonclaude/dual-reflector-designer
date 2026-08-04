# Dual Reflector Designer

Dual Reflector Designer (DRD) is an open MATLAB/GNU Octave application for the design, ray tracing and Physical Optics analysis of axisymmetric dual-reflector antennas.

![Dual Reflector Designer Physical Optics interface](assets/drd-physical-optics-preview.png)

## Download

- [**Download Windows Setup (.exe)**](https://github.com/PierreDuboisDitBonclaude/dual-reflector-designer/releases/download/v0.1.0-beta.5/DualReflectorDesigner-0.1.0-beta.5-Windows-x64-Setup.exe)
- [**Download Source Code (.zip)**](https://github.com/PierreDuboisDitBonclaude/dual-reflector-designer/releases/download/v0.1.0-beta.5/DualReflectorDesigner-0.1.0-beta.5-Source.zip)

The download starts immediately. Open the downloaded Setup file to begin installation, or extract the Source Code package for use with MATLAB, GNU Octave or a coding agent.

This beta release targets 64-bit Windows 10 and Windows 11. The same editable M-files are used by MATLAB and GNU Octave.

## Installation

Two installation paths are supported.

### Setup

Use the [direct Windows Setup download](https://github.com/PierreDuboisDitBonclaude/dual-reflector-designer/releases/download/v0.1.0-beta.5/DualReflectorDesigner-0.1.0-beta.5-Windows-x64-Setup.exe) and run the downloaded file.

Setup:

- detects installed GNU Octave and MATLAB runtimes;
- allows manual runtime selection when automatic discovery is insufficient;
- installs the complete editable source tree;
- qualifies available CPU and GPU backends on the selected runtime;
- can create a desktop shortcut;
- can install the redistributable NVIDIA CUDA runtime components used by DRD after explicit license acceptance;
- stores the fastest passing computation mode as the local default.

MATLAB itself is never distributed. If no compatible runtime is found, Setup offers the official GNU Octave download.

### Source With A Coding Agent

Use the [direct Source Code download](https://github.com/PierreDuboisDitBonclaude/dual-reflector-designer/releases/download/v0.1.0-beta.5/DualReflectorDesigner-0.1.0-beta.5-Source.zip), extract it, and open the folder in Codex, Claude Code or another coding agent that follows [`AGENTS.md`](AGENTS.md).

The agent should only adapt build products and runtime selection to the local hardware. It must not alter physical equations, numerical algorithms, user-visible results or the GUI.

## Requirements

- Windows 10 or Windows 11, 64 bit.
- GNU Octave 9.2 or newer with Qt 6, or a compatible 64-bit MATLAB installation.
- GNU Octave 10.3 is the primary validated Octave runtime for this release.
- The complete clean-Setup workflow was validated with MATLAB R2025b.
- Version-specific native modules are always enabled only after local qualification.
- MATLAB Parallel Computing Toolbox is required for MATLAB GPU and MATLAB parallel modes.
- An NVIDIA display driver is required for CUDA acceleration. DRD does not redistribute the display driver.

Other recent 64-bit MATLAB and GNU Octave versions can run the editable M-files. Version-specific native modules are enabled only after local qualification. DRD falls back to a passing portable backend when an optional accelerator is unavailable.

## Start

Use the shortcut created by Setup, or run:

```powershell
.\Start Dual Reflector Designer.cmd
```

From MATLAB or GNU Octave, change to the application folder and run:

```matlab
start_drd
```

## Local Data

Hardware profiles and runtime choices are stored below `%LOCALAPPDATA%\DualReflectorDesigner`. They are local to the Windows user and are not written into the source tree.

## Open Source And Licenses

DRD source code is provided under the license in [`LICENSE`](LICENSE). Third-party notices, source locations and redistribution terms are documented in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md), [`THIRD_PARTY_COMPONENTS.json`](THIRD_PARTY_COMPONENTS.json) and the [`licenses`](licenses) directory.

The Setup release may contain redistributable runtime binaries that remain governed by their respective third-party licenses. The corresponding source archives required for bundled GNU Octave packages are included with the release.

## Documentation

- [`docs/QUICK_START.md`](docs/QUICK_START.md)
- [`docs/RUNTIME_AND_ACCELERATION.md`](docs/RUNTIME_AND_ACCELERATION.md)
- [`docs/BUILDING_RELEASES.md`](docs/BUILDING_RELEASES.md)
- [`docs/LICENSING_AND_PROVENANCE.md`](docs/LICENSING_AND_PROVENANCE.md)
- [`SUPPORT.md`](SUPPORT.md)

## Beta Status

This is a beta release. Validate important engineering results independently and report reproducible issues through the GitHub issue tracker.
