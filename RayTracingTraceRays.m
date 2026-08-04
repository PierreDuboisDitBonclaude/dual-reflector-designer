function [trace, diagnostics] = RayTracingTraceRays(model, theta, options)
%RAYTRACINGTRACERAYS Execute and merge the selected intersection backend.

    theta = theta(:);
    ray_count = numel(theta);
    use_parallel = strcmp(options.mode, 'optimized_cpu_parallel');

    if use_parallel
        block_count = min(ray_count, max(1, 3 * options.worker_count));
        theta_cells = contiguous_cells(theta, block_count);
        if strcmp(options.environment, 'octave')
            blocks = RayTracingExecuteOctave( ...
                model, theta_cells, options.worker_count);
        else
            blocks = RayTracingExecuteMATLAB( ...
                model, theta_cells, options.worker_count);
        end
        intersection_backend = sprintf('CPU Parallel (%d workers)', ...
            options.worker_count);
        workers_used = options.worker_count;
    else
        blocks = {RayTracingIntersectBlock(model, theta)};
        intersection_backend = 'CPU Serial';
        workers_used = 1;
    end

    trace = struct();
    trace.theta = concatenate_field(blocks, 'theta');
    trace.incident_direction = concatenate_field( ...
        blocks, 'incident_direction');
    trace.reflected_direction = concatenate_field( ...
        blocks, 'reflected_direction');
    trace.main_outgoing_direction = concatenate_field( ...
        blocks, 'main_outgoing_direction');
    trace.sub = concatenate_hits(blocks, 'sub');
    trace.main = concatenate_hits(blocks, 'main');

    diagnostics = struct();
    diagnostics.fzero_calls = sum(cellfun( ...
        @(item) item.fzero_calls, blocks));
    diagnostics.continuation_hits = sum(cellfun( ...
        @(item) item.continuation_hits, blocks));
    diagnostics.newton_iterations = sum(cellfun( ...
        @(item) item.newton_iterations, blocks));
    diagnostics.intersection_backend = intersection_backend;
    diagnostics.worker_count = workers_used;
    diagnostics.block_count = numel(blocks);
end

function cells = contiguous_cells(values, block_count)
    value_count = numel(values);
    edges = round(linspace(0, value_count, block_count + 1));
    cells = cell(block_count, 1);
    for block_index = 1:block_count
        rows = (edges(block_index) + 1):edges(block_index + 1);
        cells{block_index} = values(rows);
    end
end

function values = concatenate_field(blocks, field_name)
    values = [];
    for block_index = 1:numel(blocks)
        values = [values; blocks{block_index}.(field_name)]; %#ok<AGROW>
    end
end

function arrays = concatenate_hits(blocks, field_name)
    array_fields = fieldnames(blocks{1}.(field_name));
    arrays = struct();
    for field_index = 1:numel(array_fields)
        name = array_fields{field_index};
        values = blocks{1}.(field_name).(name);
        for block_index = 2:numel(blocks)
            values = [values; blocks{block_index}.(field_name).(name)]; %#ok<AGROW>
        end
        arrays.(name) = values;
    end
end
