# Licensing and Provenance

## Public release boundary

The release is assembled only from the current source tree and the
public dependencies listed in `THIRD_PARTY_COMPONENTS.json`.

The packaging audit rejects:

- private source documents and implementation notes;
- local absolute paths and user-profile data;
- simulation result archives, MAT data, figures, logs, and temporary
  output;
- historical revision folders and private documentation;
- unlisted native binaries;
- product or source references outside the approved public provenance
  list.

## Project license

Original Dual Reflector Designer source is licensed under Apache-2.0.
Third-party files retain their own licenses as documented in
`THIRD_PARTY_NOTICES.md` and `licenses/`.

The application-local GNU Octave packages are GPL-3.0-or-later
components. Their exact source archives, checksums, and license texts
accompany every distribution that contains their generated binaries.
The project license does not replace those package licenses.

## Native binary policy

Every native binary included in Setup must:

1. be listed in `config/accelerator_manifest.json`;
2. have a reproducible public source and version;
3. pass an import/dependency scan;
4. be covered by a license file in the release;
5. pass numerical backend qualification on a supported runtime.

The source archive excludes generated DLL, OCT, MEX, PTX, LIB, and EXP
files. Build scripts, native source files, and the complete source
archives for the bundled GNU Octave packages remain available.

The Microsoft Visual C++ Redistributable is intentionally not bundled;
Microsoft limits redistribution under its own Visual Studio license
terms. Optional native modules are selected only after a successful
runtime self-test.

## Standards

The project implements mathematical reference formulas and cites the
relevant standards. It does not redistribute standards documents,
claim certification, or replace the full applicability conditions in
those documents.

## Audit limitation

This is a technical provenance and packaging audit, not legal advice.
Before a public release, the copyright owner should review the selected
project license and any jurisdiction-specific patent obligations.
