function [E, timing, diagnostics] = POFarFieldNUFFTCPUOctave( ...
        directions, source_points, weighted_currents, k, common_factor, ...
        tolerance, upsampling_factor, cut_group_ids, thread_count)
%POFARFIELDNUFFTCPUOCTAVE Native Double-Precision CPU FINUFFT far field.

    if nargin < 6 || isempty(tolerance)
        tolerance = 1e-12;
    end
    if nargin < 7 || isempty(upsampling_factor)
        upsampling_factor = 2.0;
    end
    if nargin < 8 || isempty(cut_group_ids)
        cut_group_ids = ones(size(directions, 1), 1);
    end
    if nargin < 9 || isempty(thread_count)
        thread_count = 1;
    end
    validate_inputs(directions, source_points, weighted_currents, k, ...
        common_factor, tolerance, upsampling_factor, cut_group_ids, ...
        thread_count);

    [available, runtime_file, message] = DRDCPUFINUFFTAvailable();
    if ~available
        error('%s', message);
    end

    target_frequencies = double(k) .* directions;
    group_values = unique(cut_group_ids(:), 'stable');
    group_count = numel(group_values);
    raw_field = complex(zeros(size(directions, 1), 3, 'double'));
    group_seconds = zeros(group_count, 1);
    grid_estimate_cells = cell(group_count, 1);
    group_azimuth_rad = zeros(group_count, 1);

    transform_timer = tic;
    for group_index = 1:group_count
        rows = cut_group_ids == group_values(group_index);
        [rotated_source_points, rotated_target_frequencies, azimuth] = ...
            rotate_cut_to_xz_plane( ...
            source_points, target_frequencies(rows, :));
        group_azimuth_rad(group_index) = azimuth;
        grid_estimate_cells{group_index} = EstimateFINUFFTType3Grid( ...
            rotated_source_points, rotated_target_frequencies, ...
            tolerance, upsampling_factor, 'cpu');

        group_timer = tic;
        raw_field(rows, :) = DRDNativeCPU('nufft3', ...
            double(rotated_source_points), double(weighted_currents), ...
            double(rotated_target_frequencies), double(tolerance), ...
            double(upsampling_factor), double(thread_count), runtime_file);
        group_seconds(group_index) = toc(group_timer);
    end
    transform_seconds = toc(transform_timer);

    projection_timer = tic;
    radial_component = sum(raw_field .* directions, 2);
    E = common_factor .* (raw_field - directions .* radial_component);
    projection_seconds = toc(projection_timer);

    timing = struct();
    timing.backend = 'cpu';
    timing.runtime = 'octave_native_finufft';
    timing.precision = 'double';
    timing.thread_count = thread_count;
    timing.group_seconds = group_seconds;
    timing.transform_seconds = transform_seconds;
    timing.projection_seconds = projection_seconds;
    timing.total_seconds = transform_seconds + projection_seconds;

    diagnostics = struct();
    diagnostics.algorithm = '3D type-3 CPU FINUFFT';
    diagnostics.runtime = 'Octave native FINUFFT';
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
        azimuth = atan2(target_frequencies(reference_index, 2), ...
            target_frequencies(reference_index, 1));
    end

    cosine_phi = cos(azimuth);
    sine_phi = sin(azimuth);
    rotation = [cosine_phi, sine_phi, 0; ...
        -sine_phi, cosine_phi, 0; 0, 0, 1];
    rotated_source_points = source_points * rotation.';
    rotated_target_frequencies = target_frequencies * rotation.';

    transverse_scale = max(1, max(abs(target_frequencies(:))));
    if max(abs(rotated_target_frequencies(:, 2))) > ...
            1e-11 * transverse_scale
        error('Every NUFFT cut group must contain one constant azimuth angle.');
    end
    rotated_target_frequencies(:, 2) = 0;
end

function validate_inputs(directions, source_points, weighted_currents, ...
        k, common_factor, tolerance, upsampling_factor, cut_group_ids, ...
        thread_count)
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
        error('weighted_currents must match source_points as complex Double values.');
    end
    if ~isa(k, 'double') || ~isscalar(k) || ~isfinite(k) || ...
            ~isa(common_factor, 'double') || ~isscalar(common_factor) || ...
            ~isfinite(common_factor)
        error('k and common_factor must be finite Double scalars.');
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
    if ~isnumeric(thread_count) || ~isscalar(thread_count) || ...
            ~isfinite(thread_count) || thread_count < 1 || ...
            thread_count ~= round(thread_count)
        error('thread_count must be a positive integer.');
    end
end
