function blocks = RayTracingExecuteMATLAB(model, theta_cells, worker_count)
%RAYTRACINGEXECUTEMATLAB Trace contiguous ray blocks with MATLAB parfor.

    pool = gcp('nocreate');
    if ~isempty(pool) && pool.NumWorkers ~= worker_count
        delete(pool);
        pool = [];
    end
    if isempty(pool)
        pool = parpool('Processes', worker_count);
    end
    workers_used = pool.NumWorkers;

    block_count = numel(theta_cells);
    blocks = cell(block_count, 1);
    parfor (block_index = 1:block_count, workers_used)
        blocks{block_index} = RayTracingIntersectBlock( ...
            model, theta_cells{block_index});
    end
end
