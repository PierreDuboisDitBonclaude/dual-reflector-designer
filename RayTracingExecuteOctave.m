function blocks = RayTracingExecuteOctave(model, theta_cells, worker_count)
%RAYTRACINGEXECUTEOCTAVE Trace contiguous ray blocks with parcellfun.

    pkg load parallel;
    block_count = numel(theta_cells);
    model_cells = repmat({model}, block_count, 1);
    chunks_per_process = max(1, ceil(block_count ./ worker_count));
    blocks = parcellfun(worker_count, @RayTracingIntersectBlock, ...
        model_cells, theta_cells(:), 'UniformOutput', false, ...
        'ChunksPerProc', chunks_per_process);
    blocks = blocks(:);
end
