function status = DRDConfigureNativeRuntime(project_dir)
%DRDCONFIGURENATIVERUNTIME Expose application-local native DLL directories.
%
%   This changes PATH only for the current MATLAB/Octave process. It does
%   not modify the Windows user or system environment.

    if nargin < 1 || isempty(project_dir)
        project_dir = fileparts(mfilename('fullpath'));
    end
    project_dir = char(project_dir);
    native_dir = fullfile(project_dir, ...
        'runtime', 'native', 'windows-x64');
    nvidia_dir = fullfile(project_dir, ...
        'runtime', 'nvidia', 'windows-x64');
    matlab_finufft_dir = fullfile(project_dir, ...
        'third_party', 'finufft_runtime', 'matlab');

    requested_dirs = {nvidia_dir, native_dir, matlab_finufft_dir};
    active_dirs = {};
    for directory_index = 1:numel(requested_dirs)
        if exist(requested_dirs{directory_index}, 'dir') ~= 0
            active_dirs{end + 1} = requested_dirs{directory_index}; %#ok<AGROW>
        end
    end

    original_path = getenv('PATH');
    original_parts = regexp(original_path, pathsep, 'split');
    retained_parts = {};
    for part_index = 1:numel(original_parts)
        current_part = original_parts{part_index};
        if isempty(current_part)
            continue;
        end
        duplicate = false;
        for directory_index = 1:numel(active_dirs)
            if strcmpi(strip_trailing_separator(current_part), ...
                    strip_trailing_separator(active_dirs{directory_index}))
                duplicate = true;
                break;
            end
        end
        if ~duplicate
            retained_parts{end + 1} = current_part; %#ok<AGROW>
        end
    end
    combined_parts = [active_dirs, retained_parts];
    if isempty(combined_parts)
        configured_path = '';
    else
        configured_path = combined_parts{1};
        for part_index = 2:numel(combined_parts)
            configured_path = [configured_path, pathsep, ...
                combined_parts{part_index}]; %#ok<AGROW>
        end
    end
    setenv('PATH', configured_path);

    status = struct();
    status.project_dir = project_dir;
    status.native_dir = native_dir;
    status.nvidia_dir = nvidia_dir;
    status.active_dirs = active_dirs;
    status.nvidia_runtime_complete = ...
        exist(fullfile(nvidia_dir, 'cudart64_12.dll'), 'file') ~= 0 && ...
        exist(fullfile(nvidia_dir, 'cufft64_11.dll'), 'file') ~= 0;
end

function value = strip_trailing_separator(value)
    value = char(value);
    while numel(value) > 3 && ...
            (value(end) == '/' || value(end) == '\')
        value(end) = [];
    end
end
