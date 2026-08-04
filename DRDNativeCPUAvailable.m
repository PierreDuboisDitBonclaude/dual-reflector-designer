function [available, binary_file, message] = DRDNativeCPUAvailable()
%DRDNATIVECPUAVAILABLE Locate the compiled native Double CPU backend.

    root_dir = fileparts(mfilename('fullpath'));
    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        version_dir = sprintf('octave-%s', OCTAVE_VERSION);
        build_dir = fullfile(root_dir, 'native_cpu', 'build', version_dir);
        binary_file = fullfile(build_dir, 'drd_native_cpu_oct.oct');
        function_name = 'drd_native_cpu_oct';
    else
        build_dir = fullfile(root_dir, 'native_cpu', 'build', 'matlab');
        binary_file = fullfile(build_dir, ...
            ['drd_native_cpu_mex.', mexext]);
        function_name = 'drd_native_cpu_mex';
    end
    available = exist(binary_file, 'file') ~= 0;
    if available
        if isempty(strfind(path, build_dir)) %#ok<STREMP>
            addpath(build_dir);
        end
        available = exist(function_name, 'file') ~= 0;
    end
    if available
        message = 'Native Double CPU backend available.';
    else
        message = sprintf('Native CPU binary is missing: %s', binary_file);
    end
end
