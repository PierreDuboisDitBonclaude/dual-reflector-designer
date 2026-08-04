function [module_dir, shared_dir, native_runtime_dir] = DRDOctaveNativeDir()
%DRDOCTAVENATIVEDIR Resolve ABI-specific Octave modules and shared DLLs.

    project_dir = fileparts(mfilename('fullpath'));
    shared_dir = fullfile(project_dir, 'octave_native', 'build');
    native_runtime_dir = fullfile(project_dir, ...
        'runtime', 'native', 'windows-x64');
    module_dir = shared_dir;
    if exist('OCTAVE_VERSION', 'builtin') == 0
        return;
    end
    version_dir = fullfile(shared_dir, ['octave-', char(OCTAVE_VERSION)]);
    solver_modules = {'po_cuda_bridge_oct.oct', ...
        'po_finufft_bridge_oct.oct'};
    if directory_contains_any(version_dir, solver_modules)
        module_dir = version_dir;
    elseif strcmp(char(OCTAVE_VERSION), '10.3.0') && ...
            directory_contains_any(shared_dir, solver_modules)
        % The validated 10.3 solver bridge predates the ABI subdirectory.
        module_dir = shared_dir;
    else
        % Keep unsupported ABIs isolated. Capability detection will then
        % reject missing native modules and select a validated CPU fallback.
        module_dir = version_dir;
    end
end

function tf = directory_contains_any(directory, file_names)
    tf = false;
    for file_index = 1:numel(file_names)
        if exist(fullfile(directory, file_names{file_index}), 'file') ~= 0
            tf = true;
            return;
        end
    end
end
