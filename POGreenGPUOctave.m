function [E_total, H_total] = POGreenGPUOctave( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, calculate_electric, plan)
%POGREENGPUOCTAVE Evaluate Green blocks through Octave's OpenCL package.

    pkg load ocl;
    % OCL only permits indexing that maps to one contiguous memory range.
    % Separate coordinate vectors keep every observation block contiguous.
    observation_x_gpu = gpuArray(observation_points(:, 1));
    observation_y_gpu = gpuArray(observation_points(:, 2));
    observation_z_gpu = gpuArray(observation_points(:, 3));
    source_x_gpu = gpuArray(source_points(:, 1));
    source_y_gpu = gpuArray(source_points(:, 2));
    source_z_gpu = gpuArray(source_points(:, 3));
    weight_gpu = gpuArray(source_weight(:));
    weighted_current_x = gpuArray(source_current(:, 1)) .* weight_gpu;
    weighted_current_y = gpuArray(source_current(:, 2)) .* weight_gpu;
    weighted_current_z = gpuArray(source_current(:, 3)) .* weight_gpu;

    H_total = complex(zeros(size(observation_points, 1), 3));
    if calculate_electric
        error(['Octave OCL currently supports the active H-only PO path. ', ...
            'Use CPU Serial for diagnostic dyadic E-field evaluation.']);
    end
    E_total = [];

    source_count = size(source_points, 1);
    for block_index = 1:plan.block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        observation_x = observation_x_gpu(rows);
        observation_y = observation_y_gpu(rows);
        observation_z = observation_z_gpu(rows);
        block_count = numel(rows);

        delta_x = repmat(observation_x, 1, source_count) - ...
            repmat(source_x_gpu.', block_count, 1);
        delta_y = repmat(observation_y, 1, source_count) - ...
            repmat(source_y_gpu.', block_count, 1);
        delta_z = repmat(observation_z, 1, source_count) - ...
            repmat(source_z_gpu.', block_count, 1);
        distance = sqrt(delta_x .^ 2 + delta_y .^ 2 + delta_z .^ 2);
        direction_x = delta_x ./ distance;
        direction_y = delta_y ./ distance;
        direction_z = delta_z ./ distance;
        clear delta_x delta_y delta_z

        phase_kernel = exp(complex(0, -phys.k) .* distance) ./ (4 * pi);
        G1 = -phase_kernel .* (1 + complex(0, phys.k) .* distance) ./ ...
            distance .^ 2;
        gradient_x = G1 .* direction_x;
        gradient_y = G1 .* direction_y;
        gradient_z = G1 .* direction_z;
        H_x = gradient_y * weighted_current_z - ...
            gradient_z * weighted_current_y;
        H_y = gradient_z * weighted_current_x - ...
            gradient_x * weighted_current_z;
        H_z = gradient_x * weighted_current_y - ...
            gradient_y * weighted_current_x;
        H_total(rows, 1) = gather(H_x);
        H_total(rows, 2) = gather(H_y);
        H_total(rows, 3) = gather(H_z);
    end
end
