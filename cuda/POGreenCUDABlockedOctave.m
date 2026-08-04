function [H_total, timing, plan] = POGreenCUDABlockedOctave( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, maximum_observations_per_launch, kernel_variant)
%POGREENCUDABLOCKEDOCTAVE Run a native blocked CUDA Green kernel in Octave.

    if nargin < 6 || isempty(maximum_observations_per_launch)
        maximum_observations_per_launch = 160000;
    end
    if nargin < 7 || isempty(kernel_variant)
        kernel_variant = 'direct';
    end
    if strcmpi(kernel_variant, 'mixed')
        bridge_operation = 'green_mixed';
        precision = 'mixed';
        plan_method = 'cuda_green_mixed';
    elseif strcmpi(kernel_variant, 'direct')
        bridge_operation = 'green';
        precision = 'double';
        plan_method = 'cuda_green_direct';
    else
        error('kernel_variant must be direct or mixed.');
    end
    validate_double_inputs(observation_points, source_points, ...
        source_current, source_weight, phys, ...
        maximum_observations_per_launch);

    DRDConfigureNativeRuntime();
    [module_dir, ~, native_runtime_dir] = DRDOctaveNativeDir();
    bridge_oct = fullfile(module_dir, 'po_cuda_bridge_oct.oct');
    bridge_dll = fullfile(native_runtime_dir, ...
        'po_octave_cuda_bridge.dll');
    if ~exist(bridge_oct, 'file') || ~exist(bridge_dll, 'file')
        error(['The native Octave CUDA bridge is missing. Run ', ...
            'octave_native/build_octave_cuda_bridge.m with Octave.']);
    end
    addpath(module_dir);

    weighted_current = bsxfun(@times, ...
        source_current, source_weight(:));
    observation_count = size(observation_points, 1);
    block_count = ceil(observation_count / ...
        maximum_observations_per_launch);
    ranges = zeros(block_count, 2);
    H_total = complex(zeros(observation_count, 3, 'double'));
    block_seconds = zeros(block_count, 1);

    total_timer = tic;
    for block_index = 1:block_count
        first_row = (block_index - 1) * ...
            maximum_observations_per_launch + 1;
        last_row = min(observation_count, block_index * ...
            maximum_observations_per_launch);
        ranges(block_index, :) = [first_row, last_row];
        block_timer = tic;
        H_total(first_row:last_row, :) = po_cuda_bridge_oct( ...
            bridge_operation, bridge_dll, ...
            double(observation_points(first_row:last_row, :)), ...
            double(source_points), double(weighted_current), ...
            double(phys.k));
        block_seconds(block_index) = toc(block_timer);
    end
    wall_seconds = toc(total_timer);

    timing = struct();
    timing.backend = 'gpu';
    timing.runtime = 'octave_native';
    timing.precision = precision;
    timing.kernel_variant = lower(kernel_variant);
    timing.thread_count = 64;
    timing.source_count = size(source_points, 1);
    timing.observation_count = observation_count;
    timing.block_count = block_count;
    timing.native_call_seconds = sum(block_seconds);
    timing.block_seconds = block_seconds;
    timing.total_seconds = wall_seconds;
    timing.wall_seconds = wall_seconds;

    plan = struct();
    plan.method = plan_method;
    plan.backend = 'gpu';
    plan.runtime = 'octave_native';
    plan.block_count = block_count;
    plan.block_size = maximum_observations_per_launch;
    plan.ranges = ranges;
    plan.thread_count = 64;
    plan.precision = precision;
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
