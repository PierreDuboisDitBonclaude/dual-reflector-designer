function [H, timing] = POGreenCUDAMATLAB( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, kernel_variant, thread_count)
%POGREENCUDAMATLAB Experimental direct-summation CUDA Green kernel.

    if nargin < 6 || isempty(kernel_variant)
        kernel_variant = 'direct';
    end
    if nargin < 7 || isempty(thread_count)
        thread_count = 64;
    end
    validate_inputs(observation_points, source_points, ...
        source_current, source_weight, phys, kernel_variant, thread_count);

    cuda_dir = fileparts(mfilename('fullpath'));
    ptx_file = fullfile(cuda_dir, 'build', 'po_green_kernels.ptx');
    if ~exist(ptx_file, 'file')
        error(['CUDA PTX is missing. Run build_po_cuda_kernels ', ...
            'before this function.']);
    end
    if strcmpi(kernel_variant, 'direct')
        entry_point = 'po_green_direct_f64';
    elseif strcmpi(kernel_variant, 'tiled')
        entry_point = 'po_green_tiled_f64';
    elseif strcmpi(kernel_variant, 'mixed')
        entry_point = 'po_green_mixed_tiles_f64';
    else
        error('kernel_variant must be direct, tiled, or mixed.');
    end

    weighted_current = bsxfun(@times, ...
        source_current, source_weight(:));
    observation_count = size(observation_points, 1);
    source_count = size(source_points, 1);
    device = gpuDevice;
    wait(device);
    transfer_timer = tic;
    observation_x = gpuArray(observation_points(:, 1));
    observation_y = gpuArray(observation_points(:, 2));
    observation_z = gpuArray(observation_points(:, 3));
    source_x = gpuArray(source_points(:, 1));
    source_y = gpuArray(source_points(:, 2));
    source_z = gpuArray(source_points(:, 3));
    current_x_real = gpuArray(real(weighted_current(:, 1)));
    current_x_imag = gpuArray(imag(weighted_current(:, 1)));
    current_y_real = gpuArray(real(weighted_current(:, 2)));
    current_y_imag = gpuArray(imag(weighted_current(:, 2)));
    current_z_real = gpuArray(real(weighted_current(:, 3)));
    current_z_imag = gpuArray(imag(weighted_current(:, 3)));
    zero_output = gpuArray.zeros(observation_count, 1, 'double');
    wait(device);
    transfer_to_gpu_seconds = toc(transfer_timer);

    kernel_prototype = [ ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'double, int, int, ', ...
        'double *, double *, double *, double *, double *, double *'];
    kernel = parallel.gpu.CUDAKernel( ...
        ptx_file, kernel_prototype, entry_point);
    kernel.ThreadBlockSize = thread_count;
    kernel.GridSize = ceil(observation_count / thread_count);
    if strcmpi(kernel_variant, 'tiled')
        kernel.SharedMemorySize = 9 * thread_count * 8;
    end

    wait(device);
    kernel_timer = tic;
    [field_x_real, field_x_imag, field_y_real, field_y_imag, ...
        field_z_real, field_z_imag] = feval( ...
        kernel, ...
        observation_x, observation_y, observation_z, ...
        source_x, source_y, source_z, ...
        current_x_real, current_x_imag, ...
        current_y_real, current_y_imag, ...
        current_z_real, current_z_imag, ...
        double(phys.k), int32(source_count), int32(observation_count), ...
        zero_output, zero_output, zero_output, ...
        zero_output, zero_output, zero_output);
    wait(device);
    kernel_seconds = toc(kernel_timer);

    gather_timer = tic;
    H = [ ...
        complex(gather(field_x_real), gather(field_x_imag)), ...
        complex(gather(field_y_real), gather(field_y_imag)), ...
        complex(gather(field_z_real), gather(field_z_imag))];
    gather_seconds = toc(gather_timer);

    timing = struct();
    timing.kernel_variant = lower(kernel_variant);
    timing.thread_count = thread_count;
    timing.source_count = source_count;
    timing.observation_count = observation_count;
    timing.transfer_to_gpu_seconds = transfer_to_gpu_seconds;
    timing.kernel_seconds = kernel_seconds;
    timing.gather_seconds = gather_seconds;
    timing.total_seconds = transfer_to_gpu_seconds + ...
        kernel_seconds + gather_seconds;
end

function validate_inputs(observation_points, source_points, ...
        source_current, source_weight, phys, kernel_variant, thread_count)
    if ~isnumeric(observation_points) || ...
            size(observation_points, 2) ~= 3 || ...
            any(~isfinite(observation_points(:)))
        error('observation_points must be a finite N-by-3 matrix.');
    end
    if ~isnumeric(source_points) || size(source_points, 2) ~= 3 || ...
            any(~isfinite(source_points(:)))
        error('source_points must be a finite M-by-3 matrix.');
    end
    if ~isnumeric(source_current) || ...
            ~isequal(size(source_current), size(source_points)) || ...
            any(~isfinite(source_current(:)))
        error('source_current must match source_points.');
    end
    if ~isnumeric(source_weight) || ...
            numel(source_weight) ~= size(source_points, 1) || ...
            any(~isfinite(source_weight(:)))
        error('source_weight must have one finite value per source.');
    end
    if ~isstruct(phys) || ~isfield(phys, 'k') || ...
            ~isscalar(phys.k) || ~isfinite(phys.k)
        error('phys.k must be a finite scalar.');
    end
    if ~(ischar(kernel_variant) || isstring(kernel_variant))
        error('kernel_variant must be text.');
    end
    if ~isscalar(thread_count) || ~isfinite(thread_count) || ...
            thread_count < 1 || thread_count ~= round(thread_count)
        error('thread_count must be a positive integer.');
    end
end
