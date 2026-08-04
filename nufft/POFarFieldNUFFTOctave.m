function [E, timing, diagnostics] = POFarFieldNUFFTOctave( ...
        directions, source_points, weighted_currents, k, common_factor, ...
        tolerance, upsampling_factor, cut_group_ids)
%POFARFIELDNUFFTOCTAVE Native Double-Precision cuFINUFFT far field.
%
%   Every constant-phi cut uses one three-dimensional type-3 NUFFT plan.
%   The same direct quadrature weights and transverse projection are used
%   as in the MATLAB experimental implementation.

    if nargin < 6 || isempty(tolerance)
        tolerance = 1e-9;
    end
    if nargin < 7 || isempty(upsampling_factor)
        upsampling_factor = 1.25;
    end
    if nargin < 8 || isempty(cut_group_ids)
        cut_group_ids = ones(size(directions, 1), 1);
    end
    validate_inputs(directions, source_points, weighted_currents, k, ...
        common_factor, tolerance, upsampling_factor, cut_group_ids);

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
            tolerance, upsampling_factor, 'gpu');

        group_timer = tic;
        raw_field(rows, :) = po_cuda_bridge_oct( ...
            'nufft3', bridge_dll, ...
            double(rotated_source_points), ...
            double(weighted_currents), ...
            double(rotated_target_frequencies), ...
            double(tolerance), double(upsampling_factor));
        group_seconds(group_index) = toc(group_timer);
    end
    transform_seconds = toc(transform_timer);

    projection_timer = tic;
    radial_component = sum(raw_field .* directions, 2);
    E = common_factor .* ...
        (raw_field - directions .* radial_component);
    projection_seconds = toc(projection_timer);

    timing = struct();
    timing.backend = 'gpu';
    timing.runtime = 'octave_native';
    timing.precision = 'double';
    timing.group_seconds = group_seconds;
    timing.transform_seconds = transform_seconds;
    timing.projection_seconds = projection_seconds;
    timing.total_seconds = transform_seconds + projection_seconds;

    diagnostics = struct();
    diagnostics.algorithm = '3D type-3 NUFFT';
    diagnostics.runtime = 'Octave native cuFINUFFT';
    diagnostics.precision = 'double';
    diagnostics.tolerance = tolerance;
    diagnostics.upsampling_factor = upsampling_factor;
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

function validate_inputs(directions, source_points, weighted_currents, ...
        k, common_factor, tolerance, upsampling_factor, cut_group_ids)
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
end
