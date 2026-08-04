function raytrace = RayTracingOptimized(model, ray_count, options)
%RAYTRACINGOPTIMIZED General fzero ray tracing with optimized execution.

    validate_inputs(model, ray_count);
    feed = model.feed;
    phys = model.phys;
    main_geometry = conic_construct(model, 'main');
    sub_geometry = conic_construct(model, 'sub');
    theta = linspace(0, feed.deg * pi / 180, ray_count).';
    phi = zeros(size(theta));
    feed_position = feed.position(:).';

    [trace, trace_diagnostics] = RayTracingTraceRays( ...
        model, theta, options);

    tube_count = ray_count - 1;
    tube_reaches_main = trace.main.valid(1:end - 1) & ...
        trace.main.valid(2:end);
    sub_rho_a = trace.sub.rho(1:end - 1);
    sub_rho_b = trace.sub.rho(2:end);
    main_rho_a = trace.main.rho(1:end - 1);
    main_rho_b = trace.main.rho(2:end);

    [delta_power, sub_area, main_area, integration_diagnostics] = ...
        RayTracingTubeIntegrals( ...
        sub_geometry, main_geometry, feed, phys, ...
        sub_rho_a, sub_rho_b, main_rho_a, main_rho_b, ...
        tube_reaches_main, options);
    delta_power_on_main = delta_power;
    delta_power_on_main(~tube_reaches_main) = NaN;

    sub_rho_mid = 0.5 .* (sub_rho_a + sub_rho_b);
    main_rho_mid = 0.5 .* (main_rho_a + main_rho_b);
    aperture_rho_a = hypot(trace.main.point(1:end - 1, 1), ...
        trace.main.point(1:end - 1, 2));
    aperture_rho_b = hypot(trace.main.point(2:end, 1), ...
        trace.main.point(2:end, 2));
    aperture_area = pi .* abs(aperture_rho_b .^ 2 - aperture_rho_a .^ 2);
    aperture_area(~tube_reaches_main) = NaN;
    aperture_rho_mid = 0.5 .* (aperture_rho_a + aperture_rho_b);
    aperture_rho_mid(~tube_reaches_main) = NaN;
    main_rho_mid(~tube_reaches_main) = NaN;

    sub_power_density = safe_divide_many(delta_power, sub_area);
    main_power_density = safe_divide_many(delta_power_on_main, main_area);
    aperture_power_density = safe_divide_many( ...
        delta_power_on_main, aperture_area);
    main_mid_point = NaN(tube_count, 3);
    valid_midpoints = tube_reaches_main & isfinite(main_rho_mid);
    if any(valid_midpoints)
        main_mid_point(valid_midpoints, :) = main_geometry.point_global( ...
            main_rho_mid(valid_midpoints), zeros(sum(valid_midpoints), 1));
    end

    raytrace = struct();
    raytrace.ray_count = ray_count;
    raytrace.tube_count = tube_count;
    raytrace.theta = theta;
    raytrace.theta_deg = theta * 180 / pi;
    raytrace.phi = phi;
    raytrace.feed_position = feed_position;
    raytrace.incident_direction = trace.incident_direction;
    raytrace.reflected_direction = trace.reflected_direction;
    raytrace.main_outgoing_direction = trace.main_outgoing_direction;
    raytrace.sub = trace.sub;
    raytrace.main = trace.main;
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

    raytrace.execution = struct();
    raytrace.execution.requested_mode = options.mode;
    raytrace.execution.actual_mode = options.mode;
    raytrace.execution.backend_label = options.backend_label;
    raytrace.execution.intersection_backend = ...
        trace_diagnostics.intersection_backend;
    raytrace.execution.fzero_calls = trace_diagnostics.fzero_calls;
    raytrace.execution.continuation_hits = ...
        trace_diagnostics.continuation_hits;
    raytrace.execution.newton_iterations = ...
        trace_diagnostics.newton_iterations;
    raytrace.execution.worker_count = trace_diagnostics.worker_count;
    raytrace.execution.block_count = trace_diagnostics.block_count;
    raytrace.integration = integration_diagnostics;
end

function result = safe_divide_many(numerator, denominator)
    result = NaN(size(numerator));
    valid = isfinite(numerator) & isfinite(denominator) & ...
        abs(denominator) >= eps;
    result(valid) = numerator(valid) ./ denominator(valid);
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

function validate_inputs(model, ray_count)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'feed') || ...
            ~isfield(model, 'sub') || ~isfield(model, 'main')
        error('Input must be a model struct with design, feed, main and sub.');
    end
    if ~isnumeric(ray_count) || ~isscalar(ray_count) || ...
            ~isfinite(ray_count) || ray_count < 2 || ...
            ray_count ~= round(ray_count)
        error('ray_count must be an integer greater than or equal to 2.');
    end
end
