# Contributing

Contributions are welcome for bug fixes, numerical validation,
documentation, portability, and new antenna models.

## Ground Rules

- Keep MATLAB and GNU Octave behavior aligned where practical.
- Preserve CPU Serial as a dependency-free fallback.
- Use double precision by default unless a mode explicitly documents and
  validates a different precision policy.
- Add focused tests for numerical or GUI behavior changes.
- Cite public scientific sources for implemented equations.
- Do not submit private datasets, confidential documents, generated
  simulation archives, or material that cannot be redistributed.
- Do not add generated DLL, OCT, MEX, PTX, result, or benchmark files
  unless they belong to a reviewed release artifact.

## Local Checks

Run the core suite:

```matlab
addpath('tests')
run_core_tests
```

Run the release audit from PowerShell:

```powershell
.\release\Invoke-ReleaseAudit.ps1
```

Please describe the runtime, operating system, and numerical comparison
used to validate a change.
