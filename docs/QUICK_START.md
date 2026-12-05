# Quick Start

For Gaussian feed changes and compatibility with existing design files, see
[Gaussian feed update in beta.6](GAUSSIAN_BETA6.md).

## Setup Route

1. Run `DualReflectorDesigner-0.1.0-beta.6-Windows-x64-Setup.exe`.
2. Select German or English.
3. Select GNU Octave or MATLAB when both are installed. The complete editable source is installed in every case.
4. Leave NVIDIA acceleration selected when a supported NVIDIA GPU and driver are present.
5. Choose the desired hardware qualification depth. Standard is recommended.
6. Keep `Create a desktop shortcut` selected unless no shortcut is wanted.
7. Finish Setup and start Dual Reflector Designer from the shortcut.

When neither runtime is available, Setup offers the official GNU Octave 10.3 download. MATLAB must be installed and licensed separately.

## Source Route

1. Extract the Source ZIP to a writable folder.
2. Open that folder in Codex or another coding agent that follows `AGENTS.md`.
3. Ask the agent to prepare DRD for the local hardware.
4. Review the detected runtimes and choose a benchmark depth.
5. Start DRD through the generated shortcut or `Start Dual Reflector Designer.cmd`.

## Manual Start

Run `start_drd` from the project folder in MATLAB or GNU Octave.
