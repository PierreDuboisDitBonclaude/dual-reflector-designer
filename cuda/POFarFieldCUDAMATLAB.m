function [E, timing] = POFarFieldCUDAMATLAB( ...
        directions, patch_points, weighted_currents, k, common_factor, ...
        kernel_variant, thread_count)
%POFARFIELDCUDAMATLAB Experimental direct-summation CUDA far field.

    if nargin < 6 || isempty(kernel_variant)
        kernel_variant = 'tiled';
    end
    if nargin < 7 || isempty(thread_count)
        thread_count = 128;
    end
    validate_inputs(directions, patch_points, weighted_currents, ...
        kernel_variant, thread_count);

    cuda_dir = fileparts(mfilename('fullpath'));
    ptx_file = fullfile(cuda_dir, 'build', 'po_farfield_kernels.ptx');
    cu_file = fullfile(cuda_dir, 'po_farfield_kernels.cu');
    if ~exist(ptx_file, 'file')
        error(['CUDA PTX is missing. Run build_po_cuda_kernels ', ...
            'before this function.']);
    end

    if strcmpi(kernel_variant, 'direct')
        entry_point = 'po_farfield_direct_f64';
    elseif strcmpi(kernel_variant, 'tiled')
        entry_point = 'po_farfield_tiled_f64';
    else
        error('kernel_variant must be direct or tiled.');
    end

    device = gpuDevice;
    wait(device);
    transfer_timer = tic;
    direction_x = gpuArray(directions(:, 1));
    direction_y = gpuArray(directions(:, 2));
    direction_z = gpuArray(directions(:, 3));
    point_x = gpuArray(patch_points(:, 1));
    point_y = gpuArray(patch_points(:, 2));
    point_z = gpuArray(patch_points(:, 3));
    current_x_real = gpuArray(real(weighted_currents(:, 1)));
    current_x_imag = gpuArray(imag(weighted_currents(:, 1)));
    current_y_real = gpuArray(real(weighted_currents(:, 2)));
    current_y_imag = gpuArray(imag(weighted_currents(:, 2)));
    current_z_real = gpuArray(real(weighted_currents(:, 3)));
    current_z_imag = gpuArray(imag(weighted_currents(:, 3)));
    direction_count = size(directions, 1);
    source_count = size(patch_points, 1);
    zero_output = gpuArray.zeros(direction_count, 1, 'double');
    wait(device);
    transfer_to_gpu_seconds = toc(transfer_timer);

    kernel_prototype = [ ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'const double *, const double *, const double *, ', ...
        'double, double, double, int, int, ', ...
        'double *, double *, double *, double *, double *, double *'];
    kernel = parallel.gpu.CUDAKernel( ...
        ptx_file, kernel_prototype, entry_point);
    kernel.ThreadBlockSize = thread_count;
    kernel.GridSize = ceil(direction_count / thread_count);
    if strcmpi(kernel_variant, 'tiled')
        kernel.SharedMemorySize = 9 * thread_count * 8;
    end

    wait(device);
    kernel_timer = tic;
    [field_x_real, field_x_imag, field_y_real, field_y_imag, ...
        field_z_real, field_z_imag] = feval( ...
        kernel, ...
        direction_x, direction_y, direction_z, ...
        point_x, point_y, point_z, ...
        current_x_real, current_x_imag, ...
        current_y_real, current_y_imag, ...
        current_z_real, current_z_imag, ...
        double(k), double(real(common_factor)), ...
        double(imag(common_factor)), ...
        int32(source_count), int32(direction_count), ...
        zero_output, zero_output, zero_output, ...
        zero_output, zero_output, zero_output);
    wait(device);
    kernel_seconds = toc(kernel_timer);

    gather_timer = tic;
    E = [ ...
        complex(gather(field_x_real), gather(field_x_imag)), ...
        complex(gather(field_y_real), gather(field_y_imag)), ...
        complex(gather(field_z_real), gather(field_z_imag))];
    gather_seconds = toc(gather_timer);

    timing = struct();
    timing.kernel_variant = lower(kernel_variant);
    timing.thread_count = thread_count;
    timing.source_count = source_count;
    timing.direction_count = direction_count;
    timing.transfer_to_gpu_seconds = transfer_to_gpu_seconds;
    timing.kernel_seconds = kernel_seconds;
    timing.gather_seconds = gather_seconds;
    timing.total_seconds = transfer_to_gpu_seconds + ...
        kernel_seconds + gather_seconds;
end

function validate_inputs(directions, patch_points, weighted_currents, ...
        kernel_variant, thread_count)
    if ~isnumeric(directions) || size(directions, 2) ~= 3 || ...
            any(~isfinite(directions(:)))
        error('directions must be a finite N-by-3 numeric matrix.');
    end
    if ~isnumeric(patch_points) || size(patch_points, 2) ~= 3 || ...
            any(~isfinite(patch_points(:)))
        error('patch_points must be a finite M-by-3 numeric matrix.');
    end
    if ~isnumeric(weighted_currents) || ...
            ~isequal(size(weighted_currents), size(patch_points)) || ...
            any(~isfinite(weighted_currents(:)))
        error('weighted_currents must match patch_points.');
    end
    if ~(ischar(kernel_variant) || isstring(kernel_variant))
        error('kernel_variant must be text.');
    end
    if ~isscalar(thread_count) || ~isfinite(thread_count) || ...
            thread_count < 1 || thread_count ~= round(thread_count)
        error('thread_count must be a positive integer.');
    end
end
