function binary_file = build_native_cpu_matlab()
%BUILD_NATIVE_CPU_MATLAB Compile the portable threaded MEX adapter.

    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        error('This build helper must be run from MATLAB.');
    end
    native_dir = fileparts(mfilename('fullpath'));
    output_dir = fullfile(native_dir, 'build', 'matlab');
    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
    source_file = fullfile(native_dir, 'drd_native_cpu_mex.cpp');
    if ispc
        mex('-R2018a', '-O', 'COMPFLAGS=$COMPFLAGS /O2 /fp:precise', ...
            '-outdir', output_dir, '-output', 'drd_native_cpu_mex', ...
            source_file);
    else
        mex('-R2018a', '-O', ...
            'CXXFLAGS=$CXXFLAGS -O3 -std=c++17 -ffp-contract=off', ...
            '-outdir', output_dir, ...
            '-output', 'drd_native_cpu_mex', source_file);
    end
    binary_file = fullfile(output_dir, ...
        ['drd_native_cpu_mex.', mexext]);
    fprintf('Built native MATLAB CPU backend: %s\n', binary_file);
end
