# Runtime And Acceleration

## Runtime Support

DRD targets 64-bit Windows 10 and Windows 11.

| Runtime | Policy |
| --- | --- |
| GNU Octave 10.3 | Primary validated Octave runtime |
| GNU Octave 9.2 or newer | Supported GUI baseline because the Windows branch uses Qt 6; native modules require local qualification |
| MATLAB R2025b | Complete clean-Setup workflow validated |
| Other recent 64-bit MATLAB releases | Editable M-files can run; optional native modules require local qualification |

MATLAB GPU and parallel computation modes require Parallel Computing Toolbox. GNU Octave uses application-local package copies supplied by Setup where permitted.

## Backend Selection

Setup and the source adaptation workflow use the same rule:

1. Discover candidate runtimes and hardware.
2. Initialize each optional backend.
3. Compare it numerically with the serial CPU reference.
4. Benchmark only passing backends.
5. Persist the fastest passing mode for that Windows user.

Unavailable or unqualified acceleration never changes scientific behavior. DRD falls back to a passing portable CPU mode.

## NVIDIA CUDA

DRD can use NVIDIA CUDA on supported GPUs. The NVIDIA display driver is not bundled. Setup can install only the application-local CUDA runtime components named in `config/nvidia_runtime_manifest.json`, after the user accepts NVIDIA's license terms.

Actual GPU availability depends on GPU architecture, display driver, runtime, MATLAB toolbox availability and the version-specific native module. Detection alone is not treated as qualification.

## Local Profile

Runtime choices and benchmark results are stored below `%LOCALAPPDATA%\DualReflectorDesigner`. Removing that folder resets local selection without modifying the application source.
