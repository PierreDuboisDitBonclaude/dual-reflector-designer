# Gaussian feed update in 0.1.0-beta.6

This revision fixes normalization for narrow tapers and specifies the absolute
complex phase of new Gaussian sources. It does not change reflector geometry,
the PO/PTD and Green operators, or native CPU or GPU propagation kernels.

## What users will see

- **Existing designs:** Open a beta.5 design MAT file with **Load Design**.
  Its schema is 1. Both the near and far Gaussian models receive the numerical
  fix but retain their original phase. Saving again records `drd_legacy`
  explicitly in schema 2. File times and filenames are never used. The
  design summary states the phase reference. Old software cannot read the
  new schema; retain the old MAT file when sharing with a beta.5 user.
- **New designs:** The phase reference is `standard_180`. Against the beta.5 feed
  both E and H acquire one common factor of -1, in near field and far field.
  Magnitudes, Poynting flux and gain of a consistently driven linear system
  are unchanged. Do not mix individual contributions with different phase
  references in a coherent sum. Previously exported CUT files are not changed.
- **Scripts:** New calls to `gaussian_beam` default to `standard_180`. For an old
  unversioned feed struct used directly in a script, set
  `feed.phase_reference = 'drd_legacy'` to reproduce its absolute complex
  fields. Raw arrays and arbitrary workspace variables carry no project schema.
- **Domain:** A taper is specified at a strictly positive angle below 180
  degrees. A nonzero drop exactly on boresight does not define a beam.
  The Gaussian CSP source ring remains singular, as before. Genuinely
  unrepresentable *unnormalized* fields or cap powers report a range error;
  pass a positive finite target power to obtain a normalized physical field.
  The optional ninth argument of `GetPowerInAngle` is this power in watts;
  the old signature still returns raw watts where representable.

## Numerical change

For a taper parameter a = k b and direction cosine mu, the original
intensity is proportional to (1 + mu)^2 exp(2 a mu). Its integral used to
overflow before multiplication by the normalizer. The new evaluation takes
out the common exp(2 |a|) analytically. It uses the original 128-point rule
for moderate |a| and the elementary antiderivative of the same integrand
for |a| >= 32. For highly concentrated illumination (|a| > 128), cone power
uses the incomplete moments of this analytic integrand; a fixed full-sphere
grid is not used to estimate the concentrated lobe. The near-field CSP
retains its complex distance, phase and longitudinal fields. Only the
order in which the real exponential and power scale are evaluated changes.

For legacy diagnostics, `norm_const` and `unnormalized_power` still denote
the *unscaled* quantities. These diagnostics alone can round to zero or
infinity. Use `log_norm_const` and `log_unnormalized_power` for their natural
logarithms; the normalized fields do not depend on these under/overflowed
diagnostic values.

## Qualification

Revision 32 also corrects the project loader: it now applies the existing
convergence-controls state, clears the previous result displays, and only
then confirms that the project loaded. Invalid geometry in a saved design
is reported without replacing the previous design. Invalid form values
cannot be saved or used to start a new calculation. The suggested new MAT
filename uses the current revision; existing filenames are not changed.
In GNU Octave, closing the designer
detaches queued plot-layout listeners before their axes are destroyed.
Neither correction changes a field formula or the project format.

An independent 85-decimal-digit calculation checked complex E and H in both
field models and cone powers, including taper angles from 0.00001 to 120
degrees, boresight, off-axis and back directions. At -12 dB taper the
normalized axial far-field magnitude is 38.1082343345 at 5 degrees and
63.5008358384 at 3 degrees (4*pi W, field expressed in normalized far-field units).
The older release gave zero and NaN respectively.

The direct feed was also compared, without fitting amplitude or phase,
against an independently archived Gaussian feed tutorial: 401 near-field
samples with three complex components and 181 far-field samples with two.
Relative field-norm errors were 8.7e-11 and 7.8e-11 respectively against
the exported text. No vendor project or reference fields are redistributed.

Ordinary-angle regression cases compared beta.6 with the actual beta.5
installer payload in both MATLAB and GNU Octave. Cases comprised Cassegrain,
Gregorian and ring-focus designs at 2 GHz, including ray density, feed,
main, secondary, PO, PTD and the coherent total fields. These are software
regressions on the same grids, not claims of independent mesh convergence.
