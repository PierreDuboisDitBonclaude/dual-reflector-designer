function feature = PTDConvergenceExperimentalConfig()
%PTDCONVERGENCEEXPERIMENTALCONFIG Single switch for the PTD search.

    feature = struct();
    feature.enabled = true;
    feature.experimental = true;
    feature.warning = [ ...
        'Experimental PTD edge convergence. Verify accepted counts ', ...
        'independently for publication work.'];
end
