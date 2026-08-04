function E = POFarFieldGPUOctave(directions, patch_points, ...
        weighted_currents, k, common_factor, plan)
%POFARFIELDGPUOCTAVE Evaluate direction blocks with Octave OpenCL.

    pkg load ocl;
    % Coordinate vectors avoid non-contiguous submatrix indexing in OCL.
    direction_x_gpu = gpuArray(directions(:, 1));
    direction_y_gpu = gpuArray(directions(:, 2));
    direction_z_gpu = gpuArray(directions(:, 3));
    point_x_gpu = gpuArray(patch_points(:, 1));
    point_y_gpu = gpuArray(patch_points(:, 2));
    point_z_gpu = gpuArray(patch_points(:, 3));
    current_x_gpu = gpuArray(weighted_currents(:, 1));
    current_y_gpu = gpuArray(weighted_currents(:, 2));
    current_z_gpu = gpuArray(weighted_currents(:, 3));
    E = complex(zeros(size(directions, 1), 3));

    for block_index = 1:plan.block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        direction_x = direction_x_gpu(rows);
        direction_y = direction_y_gpu(rows);
        direction_z = direction_z_gpu(rows);
        phase_argument = direction_x * point_x_gpu.' + ...
            direction_y * point_y_gpu.' + ...
            direction_z * point_z_gpu.';
        phase_matrix = exp(complex(0, k) .* phase_argument);
        current_sum_x = phase_matrix * current_x_gpu;
        current_sum_y = phase_matrix * current_y_gpu;
        current_sum_z = phase_matrix * current_z_gpu;
        radial_current = direction_x .* current_sum_x + ...
            direction_y .* current_sum_y + ...
            direction_z .* current_sum_z;
        E(rows, 1) = gather(common_factor .* ...
            (current_sum_x - radial_current .* direction_x));
        E(rows, 2) = gather(common_factor .* ...
            (current_sum_y - radial_current .* direction_y));
        E(rows, 3) = gather(common_factor .* ...
            (current_sum_z - radial_current .* direction_z));
    end
end
