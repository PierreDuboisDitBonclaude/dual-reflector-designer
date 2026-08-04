function [H_total, timing, plan] = POGreenCUDABlockedMATLAB( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, maximum_observations_per_launch, kernel_variant)
%POGREENCUDABLOCKEDMATLAB Run a blocked MATLAB CUDA Green kernel.
%
%   Main-reflector observation points are divided into launch blocks. Every
%   launch still sums over every Subreflector source point.

    if nargin < 6 || isempty(maximum_observations_per_launch)
        maximum_observations_per_launch = 160000;
    end
    if nargin < 7 || isempty(kernel_variant)
        kernel_variant = 'direct';
    end
    validate_double_inputs(observation_points, source_points, ...
        source_current, source_weight, phys, ...
        maximum_observations_per_launch);

    observation_count = size(observation_points, 1);
    block_count = ceil(observation_count / ...
        maximum_observations_per_launch);
    ranges = zeros(block_count, 2);
    H_total = complex(zeros(observation_count, 3, 'double'));
    block_timing = repmat(empty_block_timing(), block_count, 1);

    total_timer = tic;
    for block_index = 1:block_count
        first_row = (block_index - 1) * ...
            maximum_observations_per_launch + 1;
        last_row = min(observation_count, block_index * ...
            maximum_observations_per_launch);
        ranges(block_index, :) = [first_row, last_row];
        [H_total(first_row:last_row, :), block_timing(block_index)] = ...
            POGreenCUDAMATLAB( ...
            observation_points(first_row:last_row, :), ...
            source_points, source_current, source_weight, phys, ...
            kernel_variant, 64);
    end
    wall_seconds = toc(total_timer);

    timing = struct();
    if strcmpi(kernel_variant, 'mixed')
        timing.precision = 'mixed';
    else
        timing.precision = 'double';
    end
    timing.kernel_variant = lower(kernel_variant);
    timing.thread_count = 64;
    timing.source_count = size(source_points, 1);
    timing.observation_count = observation_count;
    timing.block_count = block_count;
    timing.transfer_to_gpu_seconds = sum([ ...
        block_timing.transfer_to_gpu_seconds]);
    timing.kernel_seconds = sum([block_timing.kernel_seconds]);
    timing.gather_seconds = sum([block_timing.gather_seconds]);
    timing.total_seconds = sum([block_timing.total_seconds]);
    timing.wall_seconds = wall_seconds;
    timing.blocks = block_timing;

    plan = struct();
    if strcmpi(kernel_variant, 'mixed')
        plan.method = 'cuda_green_mixed';
    else
        plan.method = 'cuda_green_direct';
    end
    plan.block_count = block_count;
    plan.block_size = maximum_observations_per_launch;
    plan.ranges = ranges;
    plan.thread_count = 64;
    plan.precision = timing.precision;
end

function timing = empty_block_timing()
    timing = struct( ...
        'kernel_variant', '', ...
        'thread_count', 0, ...
        'source_count', 0, ...
        'observation_count', 0, ...
        'transfer_to_gpu_seconds', 0, ...
        'kernel_seconds', 0, ...
        'gather_seconds', 0, ...
        'total_seconds', 0);
end

function validate_double_inputs(observation_points, source_points, ...
        source_current, source_weight, phys, block_size)
    values = {observation_points, source_points, source_current, ...
        source_weight};
    names = {'observation_points', 'source_points', ...
        'source_current', 'source_weight'};
    for value_index = 1:numel(values)
        if ~isa(values{value_index}, 'double')
            error('%s must use Double Precision.', names{value_index});
        end
    end
    if ~isstruct(phys) || ~isfield(phys, 'k') || ...
            ~isa(phys.k, 'double')
        error('phys.k must use Double Precision.');
    end
    if ~isscalar(block_size) || ~isfinite(block_size) || ...
            block_size < 1 || block_size ~= round(block_size)
        error('The CUDA Green launch block size must be a positive integer.');
    end
end
