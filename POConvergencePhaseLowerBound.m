function [counts, details] = POConvergencePhaseLowerBound( ...
        model, theta_values_deg, phi_values_deg, requested_counts, options)
%POCONVERGENCEPHASELOWERBOUND Geometry-driven lower PO count estimate.
%
%   The estimate never certifies convergence. It supplies a lower search
%   bound derived from actual surface coordinates and observation
%   directions. For a circular rim, the general azimuthal phase derivative
%   reduces to k*rho*sin(zeta), but no antenna type is inspected here.

    if nargin < 5 || isempty(options)
        options = struct();
    end
    requested_counts = validate_counts(requested_counts);
    require_model(model);

    radial_scale = option_value(options, ...
        'phase_radial_samples_per_wavelength', 2.5);
    phi_scale = option_value(options, 'phase_phi_mode_margin', 1.015);
    phi_guard = option_value(options, 'phase_phi_guard_points', 9);
    sample_count = option_value(options, 'phase_geometry_sample_count', 97);
    direction_count = option_value(options, ...
        'phase_direction_sample_count', 721);
    require_positive_scalar('phase_radial_samples_per_wavelength', ...
        radial_scale);
    require_positive_scalar('phase_phi_mode_margin', phi_scale);
    require_nonnegative_integer('phase_phi_guard_points', phi_guard);
    require_positive_integer('phase_geometry_sample_count', sample_count);
    require_positive_integer('phase_direction_sample_count', ...
        direction_count);

    wavelength = model.phys.lambda;
    wave_number = model.phys.k;
    if ~isfinite(wavelength) || wavelength <= 0 || ...
            ~isfinite(wave_number) || wave_number <= 0
        error('A positive wavelength and wave number are required.');
    end

    sub_geometry = sample_geometry(model, 'sub', sample_count);
    main_geometry = sample_geometry(model, 'main', sample_count);
    directions = observation_directions(theta_values_deg, ...
        phi_values_deg, direction_count);

    sub_radial = ceil(radial_scale * ...
        sub_geometry.meridian_arc_length_m / wavelength + 5);
    main_radial = ceil(radial_scale * ...
        main_geometry.meridian_arc_length_m / wavelength + 5);

    % The Sub-to-Main propagation can use the complete Sub rim even for a
    % narrow final far-field cut. Its conservative lower mode is therefore
    % based on the full geometric azimuthal tangent.
    sub_mode = wave_number * sub_geometry.maximum_phi_tangent_m;

    % The Main far-field kernel uses the requested observation directions.
    % A rigid surface rotation is handled automatically because the actual
    % global rim tangent is used.
    main_mode = maximum_projected_mode( ...
        wave_number, main_geometry.rim_phi_tangent, directions);

    sub_phi = ceil(phi_scale * sub_mode + phi_guard);
    main_phi = ceil(phi_scale * main_mode + phi_guard);
    if strcmp(model.sub.integration_settings.phi_rule, ...
            'sqrt_azimuth_rule')
        sub_phi = max(10, sub_phi);
    end
    if strcmp(model.main.integration_settings.phi_rule, ...
            'sqrt_azimuth_rule')
        main_phi = max(10, main_phi);
    end

    estimated_counts = max(1, ...
        [sub_radial, sub_phi, main_radial, main_phi]);
    counts = max(requested_counts, estimated_counts);

    details = struct();
    details.used = true;
    details.method = ...
        'global_surface_phase_derivative_lower_bound';
    details.is_convergence_certificate = false;
    details.requested_counts = requested_counts;
    details.estimated_counts = estimated_counts;
    details.search_counts = counts;
    details.wavelength_m = wavelength;
    details.wave_number_rad_per_m = wave_number;
    details.radial_scale = radial_scale;
    details.phi_mode_margin = phi_scale;
    details.phi_guard_points = phi_guard;
    details.sub = sub_geometry;
    details.main = main_geometry;
    details.sub.maximum_propagation_mode = sub_mode;
    details.main.maximum_propagation_mode = main_mode;
    details.observation_direction_count = size(directions, 1);
    details.note = [ ...
        'Surface-current asymmetry is deliberately not assumed to be ', ...
        'bounded by this estimate; the field search may only increase ', ...
        'the four counts from this lower bound.'];
end

function sampled = sample_geometry(model, reflector_name, sample_count)
    geometry = conic_construct(model, reflector_name);
    rho = linspace(geometry.rho_min, geometry.rho_max, sample_count).';
    meridian = geometry.point_global(rho, zeros(size(rho)));
    meridian_delta = diff(meridian, 1, 1);
    meridian_arc_length = sum(sqrt(sum(meridian_delta .^ 2, 2)));

    phi = (0:(sample_count - 1)).' * (2 * pi / sample_count);
    rim_rho = repmat(geometry.rho_max, sample_count, 1);
    rim = geometry.point_global(rim_rho, phi);
    delta_phi = 2 * pi / sample_count;
    tangent = (circshift(rim, -1, 1) - circshift(rim, 1, 1)) ./ ...
        (2 * delta_phi);
    tangent_norm = sqrt(sum(tangent .^ 2, 2));

    sampled = struct();
    sampled.reflector = reflector_name;
    sampled.rho_min_m = geometry.rho_min;
    sampled.rho_max_m = geometry.rho_max;
    sampled.meridian_arc_length_m = meridian_arc_length;
    sampled.maximum_phi_tangent_m = max(tangent_norm);
    sampled.rim_phi_tangent = tangent;
    sampled.geometry_sample_count = sample_count;
end

function directions = observation_directions( ...
        theta_values_deg, phi_values_deg, requested_count)
    theta_values_deg = theta_values_deg(:);
    phi_values_deg = phi_values_deg(:);
    if isempty(theta_values_deg) || isempty(phi_values_deg) || ...
            any(~isfinite(theta_values_deg)) || ...
            any(~isfinite(phi_values_deg))
        error('Finite nonempty Theta and Phi grids are required.');
    end
    theta_probe = POConvergenceProbeTheta( ...
        theta_values_deg, min(numel(theta_values_deg), requested_count));
    [theta_grid, phi_grid] = ndgrid( ...
        theta_probe * pi / 180, phi_values_deg * pi / 180);
    directions = [ ...
        sin(theta_grid(:)) .* cos(phi_grid(:)), ...
        sin(theta_grid(:)) .* sin(phi_grid(:)), ...
        cos(theta_grid(:))];
end

function value = maximum_projected_mode( ...
        wave_number, tangent, directions)
    maximum_projection = 0;
    direction_block = 512;
    for first_index = 1:direction_block:size(directions, 1)
        last_index = min(size(directions, 1), ...
            first_index + direction_block - 1);
        projection = tangent * ...
            directions(first_index:last_index, :).';
        maximum_projection = max( ...
            maximum_projection, max(abs(projection(:))));
    end
    value = wave_number * maximum_projection;
end

function value = option_value(options, name, default_value)
    if isfield(options, name)
        value = options.(name);
    else
        value = default_value;
    end
end

function value = validate_counts(value)
    if ~isnumeric(value) || numel(value) ~= 4 || ...
            any(~isfinite(value(:))) || any(value(:) < 1) || ...
            any(value(:) ~= round(value(:)))
        error('PO convergence counts must be four positive integers.');
    end
    value = reshape(value, 1, 4);
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'phys') || ...
            ~isfield(model.phys, 'lambda') || ...
            ~isfield(model.phys, 'k') || ...
            ~isfield(model, 'sub') || ~isfield(model, 'main') || ...
            ~isfield(model.sub, 'integration_settings') || ...
            ~isfield(model.main, 'integration_settings')
        error('A complete PO model is required for the phase lower bound.');
    end
end

function require_positive_scalar(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('%s must be a positive finite scalar.', name);
    end
end

function require_positive_integer(name, value)
    require_positive_scalar(name, value);
    if value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end

function require_nonnegative_integer(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value < 0 || value ~= round(value)
        error('%s must be a nonnegative integer.', name);
    end
end
