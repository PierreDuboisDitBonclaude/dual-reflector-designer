function config = POConvergenceExperimentalConfig()
%POCONVERGENCEEXPERIMENTALCONFIG Single switch for experimental PO search.
%
%   Set enabled to false to gray out the GUI controls and reject direct
%   programmatic convergence-test calls. The production PO calculation is
%   independent of this file and remains available.

    config = struct();
    config.enabled = true;
    config.default_algorithm = 'experimental_phase_4d';
    config.gui_label = 'Experimental 4D Phase Bound';
    config.warning = [ ...
        'Experimental PO convergence controller. Always validate the ', ...
        'accepted grid against an independently refined calculation.'];
end
