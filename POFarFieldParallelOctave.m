function blocks = POFarFieldParallelOctave(directions, patch_points, ...
        weighted_currents, k, common_factor, plan, worker_count)
%POFARFIELDPARALLELOCTAVE Distribute explicit direction blocks in Octave.

    pkg load parallel;
    block_count = plan.block_count;
    direction_cells = cell(block_count, 1);
    for block_index = 1:block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        direction_cells{block_index} = directions(rows, :);
    end
    point_cells = repmat({patch_points}, block_count, 1);
    current_cells = repmat({weighted_currents}, block_count, 1);
    k_cells = repmat({k}, block_count, 1);
    factor_cells = repmat({common_factor}, block_count, 1);
    chunks_per_process = max(1, ceil(block_count / worker_count));

    blocks = parcellfun(worker_count, @POFarFieldBlockCPU, ...
        direction_cells, point_cells, current_cells, k_cells, factor_cells, ...
        'UniformOutput', false, 'ChunksPerProc', chunks_per_process);
    blocks = blocks(:);
end
