# Native CPU Backend

This directory contains the optional C++ Double backend for the Physical
Optics solver. It implements four operations behind one small adapter:

- direct Green-field propagation;
- direct PO far-field propagation;
- Double-Precision type-3 CPU FINUFFT propagation;
- direct PTD-field propagation.

The same `drd_native_cpu_core.hpp` is compiled for MATLAB and GNU Octave.
No CPU-specific instruction set is required. Parallel execution uses standard
C++ threads and assigns complete target points to workers. Every target keeps
the same sequential source order as the native serial mode, making serial and
parallel direct output bit-identical. On Octave, the `nufft3` adapter loads
the bundled FINUFFT DLL dynamically. MATLAB uses the bundled official
FINUFFT MEX interface directly.

## Build

From MATLAB:

```matlab
addpath('native_cpu');
build_native_cpu_matlab
```

From the exact GNU Octave version that will load the binary:

```matlab
addpath('native_cpu');
build_native_cpu_octave
```

MATLAB writes `native_cpu/build/matlab/drd_native_cpu_mex.<mexext>`. Octave
writes a version-specific binary below `native_cpu/build/octave-X.Y.Z` to
avoid ABI mixing.

## Runtime behavior

`DRDNativeCPUAvailable` locates the matching binary and
`DRDCPUFINUFFTAvailable` locates the CPU FINUFFT runtime. If either optional
component is absent, only the modes that require it are unavailable and all
existing solver modes remain usable. `Native CPU Serial` and its NUFFT
variant always request one thread. On Windows, the two native parallel modes
use the selected worker count, which defaults to the logical processor count.

Compilation deliberately avoids fast-math options. The minimum regression
gate is `1e-12` on normalized complex-field output, but the implementation
targets the closest result attainable with deterministic Double arithmetic.
