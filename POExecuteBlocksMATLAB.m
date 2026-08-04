function outputs = POExecuteBlocksMATLAB(block_function, plan, worker_count)
%POEXECUTEBLOCKSMATLAB Execute PO blocks with MATLAB parfor.
%
%   This file intentionally contains the MATLAB-specific parfor syntax and
%   is never called by GNU Octave.

    pool = gcp('nocreate');
    if ~isempty(pool) && pool.NumWorkers ~= worker_count
        delete(pool);
        pool = [];
    end
    if isempty(pool)
        pool = parpool('Processes', worker_count);
    end
    workers_used = pool.NumWorkers;

    outputs = cell(plan.block_count, 1);
    parfor (block_index = 1:plan.block_count, workers_used)
        outputs{block_index} = block_function( ...
            plan.ranges(block_index, :));
    end
end
