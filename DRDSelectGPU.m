function selected_index = DRDSelectGPU(options)
%DRDSELECTGPU Select the requested device for MATLAB and native CUDA paths.

    selected_index = 1;
    if nargin >= 1 && isstruct(options) && isfield(options, 'gpu_index')
        selected_index = max(1, round(double(options.gpu_index)));
    end
    % Native CUDA uses zero-based indexing and reads this value before
    % every calculation. It is harmless when no native backend is used.
    setenv('DRD_CUDA_DEVICE', num2str(selected_index - 1));
    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        % The Octave ocl package reads this preference while creating its
        % context. Existing contexts remain valid and safe on device zero.
        setenv('OCL_DEFAULT_DEVICE', num2str(selected_index - 1));
    else
        gpuDevice(selected_index);
    end
end
