# Scientific References

This file records public scientific and standards sources used to select
or verify algorithms. It does not redistribute the referenced works.

## Gaussian source

- HERAS public source repository:
  <https://github.com/Microwave-Antenna-Engineering-Group-HWU/HERAS>
- The near-field source adaptation is identified directly in
  `gaussian_beam.m` and covered by the HERAS Apache-2.0 license.

## Physical optics and diffraction

- R. A. Shore and A. D. Yaghjian, "Incremental diffraction
  coefficients for planar surfaces," IEEE Transactions on Antennas and
  Propagation, vol. 36, no. 1, pp. 55-70, 1988.
  DOI: <https://doi.org/10.1109/8.1075>
- P. M. Johansen, "Uniform physical theory of diffraction equivalent
  edge currents for truncated wedge strips," IEEE Transactions on
  Antennas and Propagation, vol. 44, no. 7, pp. 989-995, 1996.
  DOI: <https://doi.org/10.1109/8.504306>

The implementation uses independently written code and local coordinate
conventions derived from these public scientific descriptions. No
publication text or figure is included.

## Nonuniform FFT

- A. H. Barnett, J. F. Magland, and L. af Klinteberg, "A parallel
  non-uniform fast Fourier transform library based on an exponential of
  semicircle kernel," SIAM Journal on Scientific Computing, 41(5),
  C479-C504, 2019.
- Y. Shih, G. Wright, J. Anden, J. Blaschke, and A. H. Barnett,
  "cuFINUFFT: a load-balanced GPU library for general-purpose nonuniform
  FFTs," PDSEC/IPDPS, 2021. <https://arxiv.org/abs/2102.08463>

## ITU-R reference formulas

The optional comparison curves implement formulas identified by these
Recommendation numbers:

- ITU-R S.465-6
- ITU-R S.524-9
- ITU-R S.580-6
- ITU-R S.732-1
- ITU-R S.1844-0
- ITU-R S.1855-0

The GUI deliberately labels these functions as reference formulas.
Applicability depends on service, orbit, frequency, polarization,
antenna size, emission conditions, and the complete Recommendation.
The software is not an ITU conformity or certification tool. Users must
consult the current official Recommendation before regulatory use:
<https://www.itu.int/rec/R-REC-S/en>
