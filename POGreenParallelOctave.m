function block_results = POGreenParallelOctave( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, calculate_electric, plan, worker_count)
%POGREENPARALLELOCTAVE Distribute explicit Green blocks with parcellfun.
%
%   Octave process workers receive ordinary named functions and explicit
%   argument cells. No MATLAB-style captured workspace is required.

    pkg load parallel;
    block_count = plan.block_count;
    observation_cells = cell(block_count, 1);
    for block_index = 1:block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        observation_cells{block_index} = observation_points(rows, :);
    end
    source_point_cells = repmat({source_points}, block_count, 1);
    source_current_cells = repmat({source_current}, block_count, 1);
    source_weight_cells = repmat({source_weight}, block_count, 1);
    phys_cells = repmat({phys}, block_count, 1);
    electric_cells = repmat({calculate_electric}, block_count, 1);
    chunks_per_process = max(1, ceil(block_count / worker_count));

    block_results = parcellfun(worker_count, @POGreenBlockCPU, ...
        observation_cells, source_point_cells, source_current_cells, ...
        source_weight_cells, phys_cells, electric_cells, ...
        'UniformOutput', false, 'ChunksPerProc', chunks_per_process);
    block_results = block_results(:);
end
