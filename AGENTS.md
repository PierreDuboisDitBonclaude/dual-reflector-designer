# DRD Hardware Adaptation Contract

This file is the entry point for Codex, Claude Code and comparable coding agents when a user chooses the source installation route.

## Objective

Prepare this exact Dual Reflector Designer source tree for the user's Windows hardware and preferred MATLAB or GNU Octave runtime. Qualify available acceleration backends, benchmark the passing choices and persist the fastest suitable local profile.

## Non-Negotiable Boundaries

Do not change:

- physical equations or electromagnetic models;
- geometry calculations or design formulas;
- quadrature rules, convergence criteria or requested numerical tolerances;
- PTD, PO, Green-function or far-field definitions;
- displayed scientific quantities or their units;
- GUI layout, labels, defaults or workflows;
- reference-mask logic;
- source data to make a backend appear to pass.

Permitted changes are limited to hardware integration:

- compile version-specific native modules from the included source;
- locate installed runtimes, compilers, drivers and redistributable libraries;
- place required DLL, MEX or OCT files in application-local runtime folders;
- select runtime and backend paths;
- persist a hardware profile below `%LOCALAPPDATA%\DualReflectorDesigner`;
- create a Windows shortcut that launches `Start Dual Reflector Designer.cmd`.

If a requested backend cannot be made to pass without changing scientific behavior, leave it disabled and explain why.

## Required Conversation With The User

Before making changes:

1. Report detected Windows version, CPU, memory, NVIDIA GPU and driver, MATLAB releases, GNU Octave versions and relevant toolboxes/compilers.
2. Ask whether the preferred runtime is GNU Octave or MATLAB when both are available.
3. Ask for a qualification depth: Quick, Standard or Extended. Recommend Standard.
4. Explain that generated qualification artifacts are temporary and will be removed.

## Runtime Policy

- Windows 10 or Windows 11, 64 bit.
- GNU Octave 9.2 or newer is required because DRD relies on the Qt 6 GUI branch.
- GNU Octave 10.3 is the primary validated Octave runtime for this release.
- The complete clean-Setup workflow was validated with MATLAB R2025b.
- Treat every version-specific native module as untrusted until it passes local qualification.
- MATLAB Parallel Computing Toolbox is required for MATLAB GPU and MATLAB parallel modes.
- Do not install, copy or redistribute MATLAB.
- Do not bundle or silently install an NVIDIA display driver.
- Prefer an official runtime download when software is missing.

## Adaptation Workflow

1. Keep the downloaded source tree intact. Work in a copy if source edits are required for a native build path.
2. Run `DRDSystemCapabilities('refresh', true)` in each candidate runtime.
3. Build only native components whose shipped source and license allow local compilation.
4. Run `DRDBackendQualification` for each optional backend. CPU Serial is the numerical reference, not a target to be modified.
5. Reject a backend on initialization failure, non-finite values, shape mismatch or numerical disagreement beyond the backend's declared tolerance.
6. Run `DRDHardwareBenchmark` only across passing backends and with the user-selected depth.
7. Save the winning mode and memory/worker settings in the normal local DRD profile. Never hard-code one user's hardware into public M-files.
8. Launch `start_drd`, confirm that the saved mode is selected and perform one ordinary application calculation.
9. Create a desktop shortcut if the user requested one.
10. Delete every temporary script, log, result, benchmark export and build scratch directory created for qualification. Keep only required native binaries and the local hardware profile.

## Optional Extended Hardware Tuning

After the ordinary qualification succeeds, explicitly offer the user a deeper hardware-tuning run. Run it only with the user's approval and explain that it can take substantially longer.

For this optional run:

- warm up every candidate backend before measuring it and use multiple timed repetitions;
- test all numerically passing GPU and native CPU backends;
- compare several safe block-memory sizes derived from detected system RAM and GPU VRAM;
- compare sensible CPU-worker counts without oversubscribing the machine;
- include medium and large representative workloads with varied source, observation and far-field point counts;
- keep all physical equations, discretization rules, requested tolerances and scientific outputs unchanged;
- persist the winning runtime, backend, block-memory and worker settings only in the normal local hardware profile, never as machine-specific constants in public source files;
- report the measured candidates, repeat variability and selected settings to the user.

This tuning may adapt build artifacts and hardware configuration only. It must never tune scientific parameters merely to improve benchmark time.

## Temporary Work

Do not add permanent test or benchmark scripts to this repository. Create temporary qualification code below the operating system temporary directory or an agent-owned scratch folder, run it, record the result for the user, and remove it before finishing.

Do not upload personal designs, CUT files, screenshots, reports, proprietary manuals, private spreadsheets or locally generated result folders.

## Completion Report

Report:

- selected runtime and exact version;
- passing and rejected computation modes;
- benchmark depth and measured times;
- chosen default mode, block memory and worker count;
- native artifacts built or reused;
- shortcut location;
- any remaining fallback or compatibility limitation.

The work is complete only when DRD launches from the shortcut, the saved runtime is used, and the selected backend has passed numerical qualification.
