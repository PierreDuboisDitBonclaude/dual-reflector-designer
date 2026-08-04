function [available, runtime_file, message] = DRDCPUFINUFFTAvailable()
%DRDCPUFINUFFTAVAILABLE Locate the bundled Double CPU FINUFFT runtime.

    root_dir = fileparts(mfilename('fullpath'));
    runtime_dir = fullfile(root_dir, 'runtime', 'native', ...
        'windows-x64');
    runtime_file = fullfile(runtime_dir, 'finufft.dll');
    if exist(runtime_file, 'file') == 0
        runtime_dir = fullfile(root_dir, 'third_party', ...
            'finufft_runtime', 'matlab');
        runtime_file = fullfile(runtime_dir, 'finufft.dll');
    end
    available = exist(runtime_file, 'file') ~= 0;

    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        [native_available, ~, native_message] = DRDNativeCPUAvailable();
        available = available && native_available;
        if ~native_available
            message = native_message;
            return;
        end
    else
        matlab_runtime_dir = fullfile(root_dir, 'third_party', ...
            'finufft_runtime', 'matlab');
        mex_file = fullfile(matlab_runtime_dir, ['finufft.', mexext]);
        available = available && exist(mex_file, 'file') ~= 0;
        if available && ...
                isempty(strfind(path, matlab_runtime_dir)) %#ok<STREMP>
            addpath(matlab_runtime_dir);
        end
    end

    if available
        message = 'Bundled Double CPU FINUFFT runtime available.';
    else
        message = sprintf('CPU FINUFFT runtime is missing: %s', runtime_file);
    end
end
