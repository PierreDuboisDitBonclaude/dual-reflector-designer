function block = RayTracingIntersectBlock(model, theta)
%RAYTRACINGINTERSECTBLOCK Trace one contiguous block of launch angles.

    theta = double(theta(:));
    ray_count = numel(theta);
    feed_position = model.feed.position(:).';
    sub_geometry = conic_construct(model, 'sub');
    main_geometry = conic_construct(model, 'main');
    main_trace_geometry = main_geometry;
    if main_geometry.rho_min > 0
        trace_model = model;
        trace_model.main.conic.rho_min = 0;
        main_trace_geometry = conic_construct(trace_model, 'main');
    end

    sub_hits = repmat(empty_hit(), ray_count, 1);
    main_hits = repmat(empty_hit(), ray_count, 1);
    incident_direction = zeros(ray_count, 3);
    reflected_direction = zeros(ray_count, 3);
    main_outgoing_direction = NaN(ray_count, 3);
    sub_t_history = NaN(ray_count, 1);
    main_t_history = NaN(ray_count, 1);
    fzero_calls = 0;
    continuation_hits = 0;
    newton_iterations = 0;

    for ray_index = 1:ray_count
        direction = [sin(theta(ray_index)), 0, cos(theta(ray_index))];
        incident_direction(ray_index, :) = direction;

        sub_seed = predictor(sub_t_history, ray_index);
        [sub_hit, used_fzero, iterations] = RayTracingIntersectSeeded( ...
            sub_geometry, feed_position, direction, sub_seed);
        fzero_calls = fzero_calls + double(used_fzero);
        continuation_hits = continuation_hits + double(~used_fzero);
        newton_iterations = newton_iterations + iterations;
        if ~sub_hit.valid
            error('Ray block index %d did not intersect the subreflector.', ...
                ray_index);
        end
        sub_hits(ray_index) = sub_hit;
        sub_t_history(ray_index) = sub_hit.t;

        normal = sub_hit.normal;
        reflected = direction - 2 * dot(direction, normal) * normal;
        reflected = reflected ./ norm(reflected);
        reflected_direction(ray_index, :) = reflected;

        main_seed = predictor(main_t_history, ray_index);
        [main_hit, used_fzero, iterations] = RayTracingIntersectSeeded( ...
            main_trace_geometry, sub_hit.point, reflected, main_seed);
        fzero_calls = fzero_calls + double(used_fzero);
        continuation_hits = continuation_hits + double(~used_fzero);
        newton_iterations = newton_iterations + iterations;
        if ~main_hit.valid
            error('Ray block index %d did not intersect the main reflector.', ...
                ray_index);
        end
        main_t_history(ray_index) = main_hit.t;

        aperture_tolerance = 1e-8 * max(1, main_geometry.rho_max);
        if main_hit.rho < main_geometry.rho_min - aperture_tolerance
            main_hit.valid = false;
            main_hit.blocked_by_hole = true;
        elseif main_hit.rho > main_geometry.rho_max + aperture_tolerance
            error('Ray block index %d intersects outside the main rim.', ...
                ray_index);
        end
        if main_hit.valid
            outgoing = reflected - ...
                2 * dot(reflected, main_hit.normal) * main_hit.normal;
            main_outgoing_direction(ray_index, :) = ...
                outgoing ./ norm(outgoing);
        end
        main_hits(ray_index) = main_hit;
    end

    block = struct();
    block.theta = theta;
    block.incident_direction = incident_direction;
    block.reflected_direction = reflected_direction;
    block.main_outgoing_direction = main_outgoing_direction;
    block.sub = hit_arrays(sub_hits);
    block.main = hit_arrays(main_hits);
    block.fzero_calls = fzero_calls;
    block.continuation_hits = continuation_hits;
    block.newton_iterations = newton_iterations;
end

function seed = predictor(history, index)
    if index <= 1 || ~isfinite(history(index - 1))
        seed = [];
    elseif index >= 3 && isfinite(history(index - 2))
        seed = 2 .* history(index - 1) - history(index - 2);
    else
        seed = history(index - 1);
    end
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
