function blocks = PTDShoreYaghjianParallelOctave( ...
        targets, prepared, phys, settings, mode, observation_radius, ...
        calculate_electric, calculate_magnetic, plan, worker_count)
%PTDSHOREYAGHJIANPARALLELOCTAVE Execute PTD target blocks with parcellfun.

    pkg load parallel;
    block_count = plan.block_count;
    target_cells = cell(block_count, 1);
    for block_index = 1:block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        target_cells{block_index} = targets(rows, :);
    end
    prepared_cells = repmat({prepared}, block_count, 1);
    phys_cells = repmat({phys}, block_count, 1);
    settings_cells = repmat({settings}, block_count, 1);
    mode_cells = repmat({mode}, block_count, 1);
    radius_cells = repmat({observation_radius}, block_count, 1);
    electric_cells = repmat({calculate_electric}, block_count, 1);
    magnetic_cells = repmat({calculate_magnetic}, block_count, 1);
    chunks_per_process = max(1, ceil(block_count ./ worker_count));

    blocks = parcellfun(worker_count, @PTDShoreYaghjianBlock, ...
        target_cells, prepared_cells, phys_cells, settings_cells, ...
        mode_cells, radius_cells, electric_cells, magnetic_cells, ...
        'UniformOutput', false, 'ChunksPerProc', chunks_per_process);
    blocks = blocks(:);
end