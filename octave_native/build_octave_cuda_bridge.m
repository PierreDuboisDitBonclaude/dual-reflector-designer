function build_octave_cuda_bridge()
%BUILD_OCTAVE_CUDA_BRIDGE Build the native Octave CUDA/cuFINUFFT backend.

    if exist('OCTAVE_VERSION', 'builtin') == 0
        error('Run this build function with GNU Octave.');
    end
    version_parts = sscanf(char(OCTAVE_VERSION), '%d.%d');
    if numel(version_parts) < 2 || version_parts(1) < 9 || ...
            (version_parts(1) == 9 && version_parts(2) < 2)
        error('GNU Octave 9.2 or newer is required.');
    end
    if ~__have_feature__('QT6')
        error('GNU Octave with Qt 6 is required.');
    end

    native_dir = fileparts(mfilename('fullpath'));
    build_dir = fullfile(native_dir, 'build');
    if ~exist(build_dir, 'dir')
        mkdir(build_dir);
    end

    octave_home = getenv('OCTAVE_HOME');
    original_octave_root = getenv('DRD_OCTAVE_ROOT');
    restore_octave_root = onCleanup(@() setenv( ...
        'DRD_OCTAVE_ROOT', original_octave_root));
    if ~isempty(octave_home)
        setenv('DRD_OCTAVE_ROOT', octave_home);
    end

    build_script = fullfile(native_dir, 'build_octave_cuda_bridge.bat');
    run_command(sprintf('"%s"', build_script), ...
        'Native Octave CUDA bridge build');
    clear restore_octave_root

    fprintf('Octave CUDA bridge built in:\n  %s\n', build_dir);
end

function run_command(command, label)
    [status, output] = system(command);
    if status ~= 0
        error('%s failed:\n%s', label, output);
    end
    if ~isempty(strtrim(output))
        fprintf('%s\n', output);
    end
end
