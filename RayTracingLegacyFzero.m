function raytrace = RayTracingLegacyFzero(model, ray_count)
%RAYTRACINGLEGACYFZERO Legacy fzero ray-tube implementation.
%
%   raytrace = raytracing(model, ray_count)
%
%   The function traces ray_count boundary rays from the feed to the
%   subreflector and then by the reflection law to the main reflector.
%   Adjacent boundary rays form raytubes. Each raytube carries the power
%   obtained by integrating the feed Poynting vector over the true
%   subreflector surface between the two sub hit radii. Geometrical
%   raytracing always evaluates the Gaussian far-field angular model;
%   callers may therefore use a near-field feed model for PO while this
%   diagnostic deliberately applies its corresponding far-field pattern.

    if nargin < 2 || isempty(ray_count)
        ray_count = 100;
    end

    validate_inputs(model, ray_count);

    feed = model.feed;
    main_geometry = conic_construct(model, 'main');
    sub_geometry = conic_construct(model, 'sub');
    main_trace_geometry = main_geometry;
    if main_geometry.rho_min > 0
        trace_model = model;
        trace_model.main.conic.rho_min = 0;
        main_trace_geometry = conic_construct(trace_model, 'main');
    end
    phys = model.phys;
    theta = linspace(0, feed.deg * pi / 180, ray_count).';
    phi = zeros(size(theta));
    feed_position = feed.position(:).';

    sub_hits = repmat(empty_hit(), ray_count, 1);
    main_hits = repmat(empty_hit(), ray_count, 1);
    incident_direction = zeros(ray_count, 3);
    reflected_direction = zeros(ray_count, 3);
    main_outgoing_direction = NaN(ray_count, 3);

    for i = 1:ray_count
        direction = [sin(theta(i)), 0, cos(theta(i))];
        incident_direction(i, :) = direction;

        sub_hits(i) = sub_geometry.intersect_ray(feed_position, direction);
        if ~sub_hits(i).valid
            error('Ray %d did not intersect the subreflector.', i);
        end

        normal = sub_hits(i).normal;
        reflected = direction - 2 * dot(direction, normal) * normal;
        reflected = reflected / norm(reflected);
        reflected_direction(i, :) = reflected;

        traced_main_hit = main_trace_geometry.intersect_ray( ...
            sub_hits(i).point, reflected);
        if ~traced_main_hit.valid
            error('Ray %d did not intersect the main reflector.', i);
        end

        aperture_tolerance = 1e-8 * max(1, main_geometry.rho_max);
        if traced_main_hit.rho < main_geometry.rho_min - aperture_tolerance
            traced_main_hit.valid = false;
            traced_main_hit.blocked_by_hole = true;
        elseif traced_main_hit.rho > ...
                main_geometry.rho_max + aperture_tolerance
            error('Ray %d intersects outside the main-reflector rim.', i);
        end
        if traced_main_hit.valid
            outgoing = reflected - 2 * ...
                dot(reflected, traced_main_hit.normal) * ...
                traced_main_hit.normal;
            main_outgoing_direction(i, :) = outgoing ./ norm(outgoing);
        end
        main_hits(i) = traced_main_hit;
    end

    tube_count = ray_count - 1;
    tube_reaches_main = [main_hits(1:end - 1).valid].' & ...
        [main_hits(2:end).valid].';
    delta_power = integrate_all_sub_raytube_power( ...
        sub_geometry, feed, phys, sub_hits);
    delta_power_on_main = delta_power;
    delta_power_on_main(~tube_reaches_main) = NaN;
    sub_rho_a_all = [sub_hits(1:end-1).rho].';
    sub_rho_b_all = [sub_hits(2:end).rho].';
    main_rho_a_all = [main_hits(1:end-1).rho].';
    main_rho_b_all = [main_hits(2:end).rho].';
    sub_area = area_between_many( ...
        sub_geometry, sub_rho_a_all, sub_rho_b_all, 2 * pi, 64);
    main_area = area_between_many( ...
        main_geometry, main_rho_a_all, main_rho_b_all, 2 * pi, 64);
    main_area(~tube_reaches_main) = NaN;
    aperture_area = NaN(tube_count, 1);
    sub_power_density = NaN(tube_count, 1);
    main_power_density = NaN(tube_count, 1);
    aperture_power_density = NaN(tube_count, 1);
    sub_rho_mid = NaN(tube_count, 1);
    main_rho_mid = NaN(tube_count, 1);
    aperture_rho_mid = NaN(tube_count, 1);
    main_mid_point = NaN(tube_count, 3);

    for i = 1:tube_count
        sub_power_density(i) = safe_divide(delta_power(i), sub_area(i));
        sub_rho_mid(i) = 0.5 * (sub_rho_a_all(i) + sub_rho_b_all(i));

        if ~tube_reaches_main(i)
            continue;
        end

        aperture_rho_a = hypot(main_hits(i).point(1), main_hits(i).point(2));
        aperture_rho_b = hypot(main_hits(i + 1).point(1), main_hits(i + 1).point(2));
        aperture_area(i) = pi * abs(aperture_rho_b ^ 2 - aperture_rho_a ^ 2);

        main_power_density(i) = safe_divide( ...
            delta_power_on_main(i), main_area(i));
        aperture_power_density(i) = safe_divide( ...
            delta_power_on_main(i), aperture_area(i));

        main_rho_mid(i) = 0.5 * (main_rho_a_all(i) + main_rho_b_all(i));
        aperture_rho_mid(i) = 0.5 * (aperture_rho_a + aperture_rho_b);
        main_mid_point(i, :) = main_geometry.point_global(main_rho_mid(i), 0);
    end

    raytrace = struct();
    raytrace.ray_count = ray_count;
    raytrace.tube_count = tube_count;
    raytrace.theta = theta;
    raytrace.theta_deg = theta * 180 / pi;
    raytrace.phi = phi;
    raytrace.feed_position = feed_position;
    raytrace.incident_direction = incident_direction;
    raytrace.reflected_direction = reflected_direction;
    raytrace.main_outgoing_direction = main_outgoing_direction;
    raytrace.sub = hit_arrays(sub_hits);
    raytrace.main = hit_arrays(main_hits);
    raytrace.tubes = struct();
    raytrace.tubes.delta_power = delta_power;
    raytrace.tubes.delta_power_on_main = delta_power_on_main;
    raytrace.tubes.reaches_main = tube_reaches_main;
    raytrace.tubes.sub_area = sub_area;
    raytrace.tubes.main_area = main_area;
    raytrace.tubes.aperture_area = aperture_area;
    raytrace.tubes.sub_power_density = sub_power_density;
    raytrace.tubes.main_power_density = main_power_density;
    raytrace.tubes.aperture_power_density = aperture_power_density;
    raytrace.tubes.sub_rho_mid = sub_rho_mid;
    raytrace.tubes.main_rho_mid = main_rho_mid;
    raytrace.tubes.aperture_rho_mid = aperture_rho_mid;
    raytrace.tubes.main_mid_point = main_mid_point;
    raytrace.monotonic_main_mapping = is_monotonic( ...
        raytrace.main.rho(raytrace.main.valid));
    raytrace.total_power_on_sub = sum(delta_power);
    raytrace.total_power_on_main = sum( ...
        delta_power_on_main(isfinite(delta_power_on_main)));
    raytrace.total_power_through_main_hole = ...
        raytrace.total_power_on_sub - raytrace.total_power_on_main;
    raytrace.execution = struct( ...
        'requested_mode', 'legacy_fzero', ...
        'actual_mode', 'legacy_fzero', ...
        'backend_label', 'Legacy fzero', ...
        'fzero_calls', 2 * ray_count, ...
        'continuation_hits', 0, ...
        'worker_count', 1);
    raytrace.integration = struct( ...
        'mode', 'fixed', ...
        'fixed_order', 64, ...
        'backend', 'cpu', ...
        'accepted_at_15', 0, ...
        'accepted_at_32', 0, ...
        'used_fixed_64', raytrace.tube_count, ...
        'maximum_estimated_relative_error', NaN);
end

function area = area_between_many(geometry, rho_a, rho_b, delta_phi, order)
    if nargin < 5 || isempty(order)
        order = 64;
    end

    rho_a = rho_a(:);
    rho_b = rho_b(:);
    area = zeros(size(rho_a));

    [base_nodes, base_weights] = lgwt(order, -1, 1);

    for i = 1:numel(rho_a)
        if ~isfinite(rho_a(i)) || ~isfinite(rho_b(i))
            area(i) = NaN;
            continue;
        end

        lower_limit = min(rho_a(i), rho_b(i));
        upper_limit = max(rho_a(i), rho_b(i));

        if abs(upper_limit - lower_limit) < eps
            area(i) = 0;
            continue;
        end

        interval_center = 0.5 * (upper_limit + lower_limit);
        interval_half_width = 0.5 * (upper_limit - lower_limit);
        nodes = interval_center + interval_half_width * base_nodes;
        weights = interval_half_width * base_weights;
        radial_integrand = nodes .* geometry.surface_factor(nodes);
        area(i) = abs(delta_phi) * sum(weights .* radial_integrand);
    end
end

function delta_power = integrate_all_sub_raytube_power( ...
    sub_geometry, feed, phys, sub_hits)
    tube_count = numel(sub_hits) - 1;
    delta_power = zeros(tube_count, 1);

    integration_order = 64;
    [base_nodes, base_weights] = lgwt(integration_order, -1, 1);

    all_nodes = zeros(tube_count * integration_order, 1);
    all_weights = zeros(tube_count * integration_order, 1);
    tube_indices = zeros(tube_count * integration_order, 1);

    write_index = 0;
    for i = 1:tube_count
        lower_limit = min(sub_hits(i).rho, sub_hits(i + 1).rho);
        upper_limit = max(sub_hits(i).rho, sub_hits(i + 1).rho);

        if abs(upper_limit - lower_limit) < eps
            continue;
        end

        interval_center = 0.5 * (upper_limit + lower_limit);
        interval_half_width = 0.5 * (upper_limit - lower_limit);
        mapped_nodes = interval_center + interval_half_width * base_nodes;
        mapped_weights = interval_half_width * base_weights;

        target = write_index + (1:integration_order);
        all_nodes(target) = mapped_nodes;
        all_weights(target) = mapped_weights;
        tube_indices(target) = i;
        write_index = write_index + integration_order;
    end

    if write_index == 0
        return;
    end

    all_nodes = all_nodes(1:write_index);
    all_weights = all_weights(1:write_index);
    tube_indices = tube_indices(1:write_index);

    density = sub_power_density(sub_geometry, feed, phys, all_nodes);
    radial_integrand = density .* all_nodes .* ...
        sub_geometry.surface_factor(all_nodes);
    contributions = 2 * pi * all_weights .* radial_integrand;

    for i = 1:tube_count
        delta_power(i) = sum(contributions(tube_indices == i));
    end
end

function density = sub_power_density(sub_geometry, feed, phys, rho)
    phi = zeros(size(rho));
    points = sub_geometry.point_global(rho, phi);
    normals = sub_geometry.normal_global(rho, phi);

    feed_position = feed.position(:).';
    ray_vectors = points - repmat(feed_position, size(points, 1), 1);
    ray_length = sqrt(sum(ray_vectors .^ 2, 2));
    ray_direction = ray_vectors ./ ray_length;

    theta = acos(max(-1, min(1, ray_direction(:, 3))));
    azimuth = atan2(ray_direction(:, 2), ray_direction(:, 1));
    ray_points = [ray_length, theta, azimuth];

    gb = gaussian_beam(feed, ray_points, phys, 'farfield');
    poynting = 0.5 * real(cross_rows(gb.E_xyz, conj(gb.H_xyz)));
    density = abs(sum(poynting .* normals, 2));
end

function arrays = hit_arrays(hits)
    arrays = struct();
    arrays.valid = [hits.valid].';
    arrays.t = [hits.t].';
    arrays.rho = [hits.rho].';
    arrays.phi = [hits.phi].';
    arrays.point = reshape([hits.point], 3, []).';
    arrays.point_local = reshape([hits.point_local], 3, []).';
    arrays.normal = reshape([hits.normal], 3, []).';
    arrays.blocked_by_hole = [hits.blocked_by_hole].';
end

function value = safe_divide(numerator, denominator)
    if abs(denominator) < eps
        value = NaN;
    else
        value = numerator / denominator;
    end
end

function value = is_monotonic(x)
    x = x(isfinite(x));
    if numel(x) < 2
        value = true;
        return;
    end
    dx = diff(x(:));
    tolerance = 1e-10 * max(1, max(abs(x(:))));
    value = all(dx >= -tolerance) || all(dx <= tolerance);
end

function result = cross_rows(a, b)
    result = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end

function validate_inputs(model, ray_count)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'feed') || ...
            ~isfield(model, 'sub') || ...
            ~isfield(model, 'main')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    if ~isnumeric(ray_count) || ~isscalar(ray_count) || ...
            ~isfinite(ray_count) || ray_count < 2 || ray_count ~= round(ray_count)
        error('ray_count must be an integer greater than or equal to 2.');
    end

end

function hit = empty_hit()
    hit = struct( ...
        'valid', false, ...
        't', NaN, ...
        'rho', NaN, ...
        'phi', NaN, ...
        'point', [NaN, NaN, NaN], ...
        'point_local', [NaN, NaN, NaN], ...
        'normal', [NaN, NaN, NaN], ...
        'blocked_by_hole', false);
end
