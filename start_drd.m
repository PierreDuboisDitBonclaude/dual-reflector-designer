function start_drd()
%START_DRD Portable MATLAB/Octave entry point.
    project_dir = fileparts(mfilename('fullpath'));
    original_dir = pwd;
    cleanup = onCleanup(@() cd(original_dir)); %#ok<NASGU>
    cd(project_dir);
    addpath(project_dir);
    DRDConfigureNativeRuntime(project_dir);
    DRDConfigureOctavePackages(project_dir);
    % Keep startup independent of hardware probes. Capability checks and
    % backend validation remain available through the diagnostics and
    % benchmark workflow after the GUI is responsive.
    Dual_Reflector_Designer();
end
