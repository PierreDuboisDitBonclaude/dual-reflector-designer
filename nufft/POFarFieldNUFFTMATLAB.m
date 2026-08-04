function [E, timing, diagnostics] = POFarFieldNUFFTMATLAB( ...
        directions, source_points, weighted_currents, k, common_factor, ...
        backend, tolerance, upsampling_factor, cut_group_ids, thread_count)
%POFARFIELDNUFFTMATLAB Experimental Double-Precision type-3 NUFFT far field.
%
%   The three Cartesian current components share one FINUFFT/cuFINUFFT plan
%   but are executed sequentially. This limits the dominant 3D FFT work
%   allocation to one complex Double grid at a time.

    if nargin < 6 || isempty(backend)
        backend = 'gpu';
    end
    if nargin < 7 || isempty(tolerance)
        tolerance = 1e-12;
    end
    if nargin < 8 || isempty(upsampling_factor)
        upsampling_factor = 1.25;
    end
    if nargin < 9 || isempty(cut_group_ids)
        cut_group_ids = ones(size(directions, 1), 1);
    end
    if nargin < 10
        thread_count = [];
    end
    validate_inputs(directions, source_points, weighted_currents, k, ...
        common_factor, backend, tolerance, upsampling_factor, ...
        cut_group_ids, thread_count);

    runtime_dir = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
        'third_party', 'finufft_runtime', 'matlab');
    if ~exist(runtime_dir, 'dir')
        error('The local FINUFFT MATLAB runtime is missing.');
    end
    addpath(runtime_dir);
    previous_directory = pwd;
    directory_cleanup = onCleanup( ...
        @() cd(previous_directory));
    cd(runtime_dir);

    target_frequencies = double(k) .* directions;
    group_values = unique(cut_group_ids(:), 'stable');
    group_count = numel(group_values);
    raw_field = complex(zeros(size(directions, 1), 3, 'double'));
    group_timing = repmat(empty_backend_timing(), group_count, 1);
    grid_estimate_cells = cell(group_count, 1);
    group_azimuth_rad = zeros(group_count, 1);

    for group_index = 1:group_count
        rows = cut_group_ids == group_values(group_index);
        [rotated_source_points, rotated_target_frequencies, azimuth] = ...
            rotate_cut_to_xz_plane( ...
            source_points, target_frequencies(rows, :));
        group_azimuth_rad(group_index) = azimuth;
        grid_estimate_cells{group_index} = EstimateFINUFFTType3Grid( ...
            rotated_source_points, rotated_target_frequencies, ...
            tolerance, upsampling_factor, backend);

        if strcmpi(backend, 'gpu')
            [group_field, group_timing(group_index)] = execute_gpu( ...
                rotated_source_points, weighted_currents, ...
                rotated_target_frequencies, tolerance, ...
                upsampling_factor);
        else
            [group_field, group_timing(group_index)] = execute_cpu( ...
                rotated_source_points, weighted_currents, ...
                rotated_target_frequencies, tolerance, ...
                upsampling_factor, thread_count);
        end
        raw_field(rows, :) = group_field;
    end
    backend_timing = combine_group_timing(group_timing);

    projection_timer = tic;
    radial_component = sum(raw_field .* directions, 2);
    E = common_factor .* ...
        (raw_field - directions .* radial_component);
    projection_seconds = toc(projection_timer);

    timing = backend_timing;
    timing.backend = lower(char(backend));
    timing.precision = 'double';
    timing.thread_count = thread_count;
    timing.projection_seconds = projection_seconds;
    timing.total_seconds = backend_timing.total_seconds + ...
        projection_seconds;

    diagnostics = struct();
    diagnostics.algorithm = '3D type-3 NUFFT';
    diagnostics.precision = 'double';
    diagnostics.tolerance = tolerance;
    diagnostics.upsampling_factor = upsampling_factor;
    diagnostics.thread_count = thread_count;
    diagnostics.cut_group_count = group_count;
    diagnostics.cut_group_values = group_values;
    diagnostics.cut_azimuth_rad = group_azimuth_rad;
    grid_estimates = vertcat(grid_estimate_cells{:});
    diagnostics.cut_grids = grid_estimates;
    [~, maximum_grid_index] = max( ...
        [grid_estimates.complex_double_grid_bytes]);
    diagnostics.grid = grid_estimates(maximum_grid_index);
end

function [rotated_source_points, rotated_target_frequencies, azimuth] = ...
        rotate_cut_to_xz_plane(source_points, target_frequencies)
    transverse_size = hypot( ...
        target_frequencies(:, 1), target_frequencies(:, 2));
    [~, reference_index] = max(transverse_size);
    if transverse_size(reference_index) == 0
        azimuth = 0;
    else
        azimuth = atan2( ...
            target_frequencies(reference_index, 2), ...
            target_frequencies(reference_index, 1));
    end

    cosine_phi = cos(azimuth);
    sine_phi = sin(azimuth);
    rotation = [ ...
        cosine_phi, sine_phi, 0; ...
        -sine_phi, cosine_phi, 0; ...
        0, 0, 1];
    rotated_source_points = source_points * rotation.';
    rotated_target_frequencies = target_frequencies * rotation.';

    transverse_scale = max(1, max(abs(target_frequencies(:))));
    if max(abs(rotated_target_frequencies(:, 2))) > ...
            1e-11 * transverse_scale
        error(['Every NUFFT cut group must contain one constant ', ...
            'azimuth angle.']);
    end
    rotated_target_frequencies(:, 2) = 0;
end

function combined = combine_group_timing(group_timing)
    combined = empty_backend_timing();
    combined.transfer_seconds = sum([group_timing.transfer_seconds]);
    combined.planning_seconds = sum([group_timing.planning_seconds]);
    combined.execution_seconds = sum( ...
        vertcat(group_timing.execution_seconds), 1);
    combined.transform_seconds = sum([group_timing.transform_seconds]);
    combined.gather_seconds = sum([group_timing.gather_seconds]);
    combined.total_seconds = sum([group_timing.total_seconds]);
end

function timing = empty_backend_timing()
    timing = struct();
    timing.transfer_seconds = 0;
    timing.planning_seconds = 0;
    timing.execution_seconds = zeros(1, 3);
    timing.transform_seconds = 0;
    timing.gather_seconds = 0;
    timing.total_seconds = 0;
end

function [raw_field, timing] = execute_gpu( ...
        source_points, weighted_currents, target_frequencies, ...
        tolerance, upsampling_factor)
    device = gpuDevice;
    wait(device);

    transfer_timer = tic;
    x = gpuArray(source_points(:, 1));
    y = gpuArray(source_points(:, 2));
    z = gpuArray(source_points(:, 3));
    s = gpuArray(target_frequencies(:, 1));
    t = gpuArray(target_frequencies(:, 2));
    u = gpuArray(target_frequencies(:, 3));
    currents = gpuArray(weighted_currents);
    assert_double_gpu_array(x, 'source coordinates');
    assert_double_gpu_array(currents, 'weighted currents');
    wait(device);
    transfer_seconds = toc(transfer_timer);

    options = struct();
    options.floatprec = 'double';
    options.upsampfac = double(upsampling_factor);
    options.gpu_maxbatchsize = 1;
    options.debug = 0;

    planning_timer = tic;
    plan = cufinufft_plan(3, 3, 1, 1, double(tolerance), options);
    cleanup = onCleanup(@() delete(plan));
    plan.setpts(x, y, z, s, t, u);
    wait(device);
    planning_seconds = toc(planning_timer);

    execution_seconds = zeros(1, 3);
    raw_field_gpu = complex( ...
        gpuArray.zeros(size(target_frequencies, 1), 3, 'double'));
    for component = 1:3
        execution_timer = tic;
        raw_field_gpu(:, component) = plan.execute(currents(:, component));
        wait(device);
        execution_seconds(component) = toc(execution_timer);
    end

    gather_timer = tic;
    raw_field = gather(raw_field_gpu);
    gather_seconds = toc(gather_timer);

    timing = struct();
    timing.transfer_seconds = transfer_seconds;
    timing.planning_seconds = planning_seconds;
    timing.execution_seconds = execution_seconds;
    timing.transform_seconds = sum(execution_seconds);
    timing.gather_seconds = gather_seconds;
    timing.total_seconds = transfer_seconds + planning_seconds + ...
        sum(execution_seconds) + gather_seconds;
end

function [raw_field, timing] = execute_cpu( ...
        source_points, weighted_currents, target_frequencies, ...
        tolerance, upsampling_factor, thread_count)
    options = struct();
    options.floatprec = 'double';
    options.upsampfac = double(upsampling_factor);
    options.maxbatchsize = 1;
    options.debug = 0;
    if ~isempty(thread_count)
        options.nthreads = double(thread_count);
    end

    planning_timer = tic;
    plan = finufft_plan(3, 3, 1, 1, double(tolerance), options);
    cleanup = onCleanup(@() delete(plan));
    plan.setpts( ...
        source_points(:, 1), source_points(:, 2), source_points(:, 3), ...
        target_frequencies(:, 1), target_frequencies(:, 2), ...
        target_frequencies(:, 3));
    planning_seconds = toc(planning_timer);

    execution_seconds = zeros(1, 3);
    raw_field = complex(zeros(size(target_frequencies, 1), 3, 'double'));
    for component = 1:3
        execution_timer = tic;
        raw_field(:, component) = plan.execute( ...
            weighted_currents(:, component));
        execution_seconds(component) = toc(execution_timer);
    end

    timing = struct();
    timing.transfer_seconds = 0;
    timing.planning_seconds = planning_seconds;
    timing.execution_seconds = execution_seconds;
    timing.transform_seconds = sum(execution_seconds);
    timing.gather_seconds = 0;
    timing.total_seconds = planning_seconds + sum(execution_seconds);
end

function assert_double_gpu_array(value, name)
    if ~isa(value, 'gpuArray') || ~strcmp(underlyingType(value), 'double')
        error('%s must use Double Precision on the GPU.', name);
    end
end

function validate_inputs(directions, source_points, weighted_currents, ...
        k, common_factor, backend, tolerance, upsampling_factor, ...
        cut_group_ids, thread_count)
    if ~isa(directions, 'double') || size(directions, 2) ~= 3 || ...
            any(~isfinite(directions(:)))
        error('directions must be a finite N-by-3 Double matrix.');
    end
    if ~isa(source_points, 'double') || size(source_points, 2) ~= 3 || ...
            any(~isfinite(source_points(:)))
        error('source_points must be a finite M-by-3 Double matrix.');
    end
    if ~isa(weighted_currents, 'double') || ...
            ~isequal(size(weighted_currents), size(source_points)) || ...
            any(~isfinite(weighted_currents(:)))
        error(['weighted_currents must match source_points and use ', ...
            'complex Double values.']);
    end
    if ~isa(k, 'double') || ~isscalar(k) || ~isfinite(k)
        error('k must be a finite Double scalar.');
    end
    if ~isa(common_factor, 'double') || ~isscalar(common_factor) || ...
            ~isfinite(common_factor)
        error('common_factor must be a finite complex Double scalar.');
    end
    if ~(ischar(backend) || isstring(backend)) || ...
            ~ismember(lower(char(backend)), {'cpu', 'gpu'})
        error('backend must be cpu or gpu.');
    end
    if ~isa(tolerance, 'double') || ~isscalar(tolerance) || ...
            tolerance <= 0 || tolerance >= 1
        error('tolerance must be a Double scalar between zero and one.');
    end
    if ~isa(upsampling_factor, 'double') || ...
            ~ismember(upsampling_factor, [1.25, 2.0])
        error('upsampling_factor must be the Double value 1.25 or 2.0.');
    end
    if ~isnumeric(cut_group_ids) || ~isvector(cut_group_ids) || ...
            numel(cut_group_ids) ~= size(directions, 1) || ...
            any(~isfinite(cut_group_ids(:)))
        error('cut_group_ids must assign every far-field direction.');
    end
    if ~isempty(thread_count) && (~isnumeric(thread_count) || ...
            ~isscalar(thread_count) || ~isfinite(thread_count) || ...
            thread_count < 1 || thread_count ~= round(thread_count))
        error('thread_count must be empty or a positive integer.');
    end
end
