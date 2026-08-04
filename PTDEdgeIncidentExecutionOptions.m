function options = PTDEdgeIncidentExecutionOptions(execution_options)
%PTDEDGEINCIDENTEXECUTIONOPTIONS Select backend for PO edge excitation.
%
%   Main-edge PTD needs both E and H from the preceding PO surface. CPU
%   serial, CPU parallel, and MATLAB's generic GPU backend provide both
%   fields. Native CUDA Green intentionally calculates H only, so MATLAB
%   CUDA+NUFFT uses its generic GPU E/H kernel for this small prerequisite.
%   Octave OCL likewise supports only the active H-only PO path; therefore
%   only this small PO edge prerequisite falls back to CPU serial there.
%   The independent PTD propagation still uses the selected OCL or native
%   CUDA backend.

    if nargin < 1 || isempty(execution_options)
        execution_options = struct();
    end
    if ~isstruct(execution_options)
        error('PTD edge-incident execution options must be a struct.');
    end
    options = execution_options;
    cuda_requested = isfield(options, ...
        'use_cuda_nufft_acceleration') && ...
        logical(options.use_cuda_nufft_acceleration);
    octave_runtime = exist('OCTAVE_VERSION', 'builtin') ~= 0;
    requested_mode = '';
    if isfield(options, 'mode')
        requested_mode = lower(strtrim(char(options.mode)));
    end

    if octave_runtime && ...
            (cuda_requested || strcmp(requested_mode, 'gpu'))
        options.mode = 'cpu_serial';
        options.worker_count = 1;
        options.use_cuda_nufft_acceleration = false;
    elseif cuda_requested
        options.mode = 'gpu';
        options.use_cuda_nufft_acceleration = false;
    end
end