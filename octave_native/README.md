# Native GNU Octave CUDA and cuFINUFFT bridge

This directory contains the GNU Octave backend for the isolated
`CUDA Green + NUFFT + PTD (tol 1e-9)` execution path.

## Calculation path

When CUDA acceleration is enabled in Octave:

1. `POGreenCUDABlockedOctave.m` divides the Main-reflector observation points
   into launch blocks.
2. `po_cuda_bridge_oct.oct` passes Double matrices from Octave to the native
   bridge.
3. `po_octave_cuda_bridge.dll` runs the same direct CUDA Green kernel used by
   the MATLAB experiment.
4. `POFarFieldNUFFTOctave.m` groups the far-field directions by constant phi
   cut and rotates each cut into its local x-z plane.
5. The native bridge runs one three-dimensional cuFINUFFT type-3 transform
   for every Cartesian current component and every phi cut.
6. Octave applies the transverse far-field projection and the unchanged
   Physical Optics prefactor.

Coordinates, currents, weights, Green fields, NUFFT data and returned fields
remain Double Precision. The large native CUDA calculations do not fall
back to CPU. Only the small Main-edge E/H excitation prerequisite uses CPU
Serial in Octave because the existing native Green and OCL PO kernels are
H-only; the subsequent PTD sums remain on the selected backend.


## PTD path in Revision 18

Independent PTD Variant 3 is exposed through the native bridge operation
`ptd`. One Double-CUDA thread processes one target, loops over all prepared
edge sources, and accumulates complex E and H directly. No target-by-source
matrix is stored. The CUDA PTD kernel is independent of the PO Green and
cuFINUFFT kernels; their results are combined only by the MATLAB/Octave
orchestration layer.

The ordinary Octave GPU mode remains a separate OCL implementation in
`PTDShoreYaghjianGPUOctave.m`. The native CUDA path does not require OCL.

## Build

The current Windows build script supports:

- GNU Octave 9.2 or newer with Qt 6, 64 bit
- GNU Octave 10.3.0 as the primary validated build target
- CUDA Toolkit 12.8 or newer for a release build with native Blackwell (`sm_120`) support
- Microsoft Visual Studio 2022 with the Desktop development with C++ workload
- bundled FINUFFT/cuFINUFFT 2.5.1 runtime

The script uses the Octave process that launches it and discovers the newest
standard CUDA installation, Visual Studio, and Octave automatically. Set
`DRD_OCTAVE_ROOT`, `DRD_CUDA_ROOT`, or `VSINSTALLDIR` only when a non-standard
installation must be selected explicitly. No user-specific path is stored in
the source tree.

The CUDA bridge is built as a multi-architecture binary for NVIDIA compute
capabilities 7.5, 8.0, 8.6, 8.9, 9.0, and 12.0, with compute 12.0 PTX as a
forward-compatible fallback. CUDA 12.8 or newer is therefore required.

Run from GNU Octave:

```matlab
cd octave_native
build_octave_cuda_bridge
```

The build creates:

- `build/po_cuda_bridge_oct.oct`
- `build/po_octave_cuda_bridge.dll`
- `build/cufinufft.dll`

The bridge DLL loads `cufinufft.dll` from its own directory. Rebuild the
native module when the Octave ABI, CUDA Toolkit or compiler toolchain changes.

The native Octave CUDA path does not require the OCL package. The ordinary
GPU mode remains the separate OCL implementation.

## Qt 6 user-interface helper

GNU Octave's Qt 6 combo boxes normally use a native roll animation. On some
Windows systems this makes popup menus appear to stutter even when their
callbacks are idle. `drd_set_combo_animation.oct` disables only that animation
for the current Octave process. It does not alter Windows settings or MATLAB.

Build the helper with the target Octave version:

```matlab
cd octave_native
build_octave_qt_ui_bridge
```

The version-bound module is written to
`build/octave-<version>/drd_set_combo_animation.oct`.

## Verification

From the experiment root:

```matlab
test_octave_experimental_cuda_nufft
test_ptd_rev18_backends
```

The tests compare the native CUDA Green result with the direct CPU Green sum
and the cut-wise cuFINUFFT result with the direct CPU far-field sum.
They also compare native CUDA PTD E/H fields with the unchanged CPU
Variant-3 reference.
