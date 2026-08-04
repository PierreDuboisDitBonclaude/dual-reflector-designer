# Third-Party Notices

Dual Reflector Designer is licensed under Apache-2.0. Individual
third-party components remain under their own licenses.

## Included source adaptations

### HERAS

- Component: complex-source-point Gaussian near-field formulation in
  `gaussian_beam.m`
- Project: HERAS, Heriot-Watt Reflector Antenna Solver
- Author of the cited source file: Francesco Lisi
- Source: <https://github.com/Microwave-Antenna-Engineering-Group-HWU/HERAS>
- Reviewed commit: `3d5bf68ae55e629b1dd018781d5e8fe2d5beb13e`
- License: Apache-2.0
- License text: `licenses/HERAS-Apache-2.0.txt`

The project implementation is adapted and vectorized for the local
coordinate, polarization, phase-reference, and power-normalization
conventions. It is not a verbatim copy of the HERAS class.

### Legendre-Gauss quadrature

- Component: `lgwt.m`
- Original author: Greg von Winckel
- Source: <https://www.mathworks.com/matlabcentral/fileexchange/4540>
- License: BSD-2-Clause-style
- License text: `licenses/LGWT-BSD-2-Clause.txt`

## Included native libraries

### FINUFFT and cuFINUFFT

- Version: `2.5.1`
- Commit: `679d9ae59fe0146c50da360e5a3fee70ae3aa646`
- Source: <https://github.com/flatironinstitute/finufft>
- License: Apache-2.0
- License text: `licenses/FINUFFT-Apache-2.0.txt`
- Upstream notice: `licenses/FINUFFT-NOTICE.txt`

The Windows CPU library uses the DUCC0 FFT backend. Its dependency scan
does not list an external FFTW library.

### XSIMD

- Version selected by FINUFFT 2.5.1: commit prefix `6842624`
- Source: <https://github.com/xtensor-stack/xsimd>
- License: BSD-3-Clause
- License text: `licenses/XSIMD-BSD-3-Clause.txt`

### DUCC0 FFT

- Version selected by FINUFFT 2.5.1: `ducc0_0_39_1`
- Commit: `0c0525521bc56d1b7bef8eb97a6debb6a3bfd33c`
- Source: <https://github.com/mreineck/ducc>
- License option used: BSD-3-Clause
- License text: `licenses/DUCC0-FFT-BSD-3-Clause.txt`

DUCC0 offers the relevant FFT components under
`BSD-3-Clause OR GPL-2.0-or-later`; this distribution uses the
BSD-3-Clause option.

## Application-local GNU Octave packages

Setup contains version-pinned copies of
three GNU Octave packages for the primary tested GNU Octave 10.3.0
Windows x64 runtime. They are loaded only in the current application
process. The user's global Octave package registry is not modified.

Each package is licensed under `GPL-3.0-or-later`:

- `struct 1.0.18`
- `parallel 4.0.2`
- `ocl 1.2.4`

The complete, unmodified source archives, upstream SHA-256 checksums,
and corresponding license texts are included under
`third_party/octave_packages/`, `config/octave_packages_manifest.json`,
and `licenses/`.

The Source package contains the same source archives but omits the
generated package binaries.

## Optional proprietary runtime

### NVIDIA CUDA Runtime and cuFFT

Setup contains version-pinned redistributable NVIDIA runtime
files, but does not enable them unless the user explicitly selects the
NVIDIA acceleration task. The files remain application-local and are
subject to the NVIDIA CUDA Toolkit EULA. The Source package does not
contain them.

- Redistributable release: CUDA `12.8.1`
- Components: CUDA Runtime and cuFFT runtime
- Official manifest:
  <https://developer.download.nvidia.com/compute/cuda/redist/redistrib_12.8.1.json>
- License:
  <https://docs.nvidia.com/cuda/archive/12.8.1/eula/index.html>
- Archived license copy: `licenses/NVIDIA-CUDA-12.8-EULA.html`

NVIDIA and CUDA are trademarks and/or registered trademarks of NVIDIA
Corporation. Their mention does not imply endorsement.

## Build tool

Windows installers are generated with Inno Setup. Inno Setup is a build
tool and is not shipped as part of the application.

- Source: <https://github.com/jrsoftware/issrc>
- License text: `licenses/INNO-SETUP-LICENSE.txt`

## User-provided runtimes

GNU Octave and MATLAB are not included in the release. Users provide
one compatible runtime themselves. Setup redirects to the
official GNU Octave 10.3.0 release page when neither runtime is found.

The Microsoft Visual C++ Redistributable is not included. Optional
native modules that require it remain disabled unless numerical
qualification succeeds.

## Scientific references

Published equations, standards, and numerical methods used by the
implementation are cited in `docs/SCIENTIFIC_REFERENCES.md`. Citations
are not software dependencies and the referenced publications are not
redistributed.
