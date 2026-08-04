function E = POFarFieldGPUMATLAB(directions, patch_points, ...
        weighted_currents, k, common_factor, plan)
%POFARFIELDGPUMATLAB Evaluate direction blocks on one MATLAB GPU.

    directions_gpu = gpuArray(directions);
    points_gpu = gpuArray(patch_points);
    currents_gpu = gpuArray(weighted_currents);
    E_gpu = complex(zeros(size(directions, 1), 3, 'gpuArray'));

    for block_index = 1:plan.block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        direction_block = directions_gpu(rows, :);
        phase_matrix = exp(1j * k .* (direction_block * points_gpu.'));
        current_sum = phase_matrix * currents_gpu;
        radial_current = sum(direction_block .* current_sum, 2);
        transverse_current = current_sum - ...
            bsxfun(@times, radial_current, direction_block);
        E_gpu(rows, :) = common_factor .* transverse_current;
    end
    E = gather(E_gpu);
end
