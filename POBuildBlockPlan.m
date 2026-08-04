function plan = POBuildBlockPlan( ...
        observation_count, source_count, kernel_name, options)
%POBUILDBLOCKPLAN Build hardware-aware observation-side PO blocks.
%
%   Source patches are never divided. Every result row therefore retains
%   its complete source sum. Only Main observation patches or far-field
%   directions are split into consecutive blocks.

    if observation_count < 1 || source_count < 1
        error('Block dimensions must be positive.');
    end
    if ~isstruct(options) || ~isfield(options, 'block_memory_mb')
        options = POExecutionOptions(options);
    end

    bytes_per_pair = estimated_bytes_per_pair(kernel_name, options.mode);
    memory_bytes = options.block_memory_mb * 2^20;
    rows_from_memory = floor(memory_bytes / ...
        (bytes_per_pair * double(source_count)));
    rows_from_memory = max(1, min(observation_count, rows_from_memory));

    block_rows = rows_from_memory;
    if strcmp(options.mode, 'cpu_parallel')
        % More blocks than workers improve load balancing and keep every
        % process below its individual memory budget.
        balanced_rows = ceil(observation_count / ...
            max(1, options.blocks_per_worker * options.worker_count));
        block_rows = min(block_rows, max(1, balanced_rows));
    end

    block_count = ceil(observation_count / block_rows);
    ranges = zeros(block_count, 2);
    for block_index = 1:block_count
        ranges(block_index, 1) = (block_index - 1) * block_rows + 1;
        ranges(block_index, 2) = min( ...
            block_index * block_rows, observation_count);
    end

    plan = struct();
    plan.kernel_name = kernel_name;
    plan.observation_count = observation_count;
    plan.source_count = source_count;
    plan.block_rows = block_rows;
    plan.block_count = block_count;
    plan.ranges = ranges;
    plan.bytes_per_pair = bytes_per_pair;
    plan.estimated_block_memory_mb = ...
        block_rows * source_count * bytes_per_pair / 2^20;
end

function bytes = estimated_bytes_per_pair(kernel_name, mode)
    if strcmpi(kernel_name, 'green_h')
        % Distances, directions, complex phase/gradient arrays and
        % expression temporaries. The estimate deliberately includes
        % headroom for MATLAB and Octave allocation differences.
        bytes = 192;
    elseif strcmpi(kernel_name, 'green_eh')
        bytes = 352;
    elseif strcmpi(kernel_name, 'far_field')
        bytes = 48;
    else
        error('Unknown PO block kernel: %s.', kernel_name);
    end

    if strcmp(mode, 'gpu')
        % GPU expressions can temporarily retain asynchronous operands.
        bytes = ceil(1.15 * bytes);
    end
end
