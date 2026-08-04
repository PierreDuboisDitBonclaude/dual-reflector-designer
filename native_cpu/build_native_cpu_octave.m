function binary_file = build_native_cpu_octave()
%BUILD_NATIVE_CPU_OCTAVE Compile the portable threaded OCT adapter.

    if exist('OCTAVE_VERSION', 'builtin') == 0
        error('This build helper must be run from GNU Octave.');
    end
    native_dir = fileparts(mfilename('fullpath'));
    output_dir = fullfile(native_dir, 'build', ...
        sprintf('octave-%s', OCTAVE_VERSION));
    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
    source_file = fullfile(native_dir, 'drd_native_cpu_oct.cc');
    binary_file = fullfile(output_dir, 'drd_native_cpu_oct.oct');
    project_dir = fileparts(native_dir);
    finufft_include = fullfile(project_dir, 'third_party', 'finufft', 'include');
    original_path = getenv('PATH');
    octave_bin = fullfile(OCTAVE_HOME, 'bin');
    setenv('PATH', [octave_bin, pathsep, original_path]);
    path_cleanup = onCleanup(@() setenv('PATH', original_path)); %#ok<NASGU>
    mkoctfile('-O3', '-std=c++17', '-ffp-contract=off', ...
        ['-I', finufft_include], ...
        source_file, '-o', binary_file);
    fprintf('Built native Octave CPU backend: %s\n', binary_file);
end
