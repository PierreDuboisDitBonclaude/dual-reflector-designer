function [delta_power, sub_area, main_area, diagnostics] = ...
        RayTracingTubeIntegrals(sub_geometry, main_geometry, feed, phys, ...
        sub_rho_a, sub_rho_b, main_rho_a, main_rho_b, ...
        main_valid, options)
%RAYTRACINGTUBEINTEGRALS Integrate all tubes as dense matrices.

    sub_rho_a = sub_rho_a(:);
    sub_rho_b = sub_rho_b(:);
    main_rho_a = main_rho_a(:);
    main_rho_b = main_rho_b(:);
    main_valid = logical(main_valid(:));
    tube_count = numel(sub_rho_a);

    if strcmp(options.quadrature_mode, 'fixed')
        rule = RayTracingQuadratureRule(options.fixed_quadrature_order);
        [delta_power, sub_area] = evaluate_sub( ...
            sub_geometry, feed, phys, sub_rho_a, sub_rho_b, ...
            rule.nodes, rule.high_weights);
        main_area = evaluate_area(main_geometry, main_rho_a, main_rho_b, ...
            rule.nodes, rule.high_weights);
        main_area(~main_valid) = NaN;
        diagnostics = fixed_diagnostics( ...
            tube_count, options.fixed_quadrature_order);
        return;
    end

    embedded = RayTracingQuadratureRule('gk15');
    [power_15, sub_area_15, power_7, sub_area_7] = evaluate_sub_embedded( ...
        sub_geometry, feed, phys, sub_rho_a, sub_rho_b, embedded);
    [main_area_15, main_area_7] = evaluate_area_embedded( ...
        main_geometry, main_rho_a, main_rho_b, embedded);

    power_scale = average_nonzero_scale(power_15);
    sub_area_scale = average_nonzero_scale(sub_area_15);
    main_area_scale = average_nonzero_scale(main_area_15(main_valid));
    [power_failed, power_relative_error] = failed_error_test( ...
        power_15, power_7, power_scale, options);
    [sub_area_failed, sub_area_relative_error] = failed_error_test( ...
        sub_area_15, sub_area_7, sub_area_scale, options);
    [main_area_failed, main_area_relative_error] = failed_error_test( ...
        main_area_15, main_area_7, main_area_scale, options);
    main_area_failed(~main_valid) = false;

    needs_32 = power_failed | sub_area_failed | main_area_failed;
    delta_power = power_15;
    sub_area = sub_area_15;
    main_area = main_area_15;
    order_per_tube = 15 .* ones(tube_count, 1);
    maximum_relative_error = max_finite([ ...
        power_relative_error; sub_area_relative_error; ...
        main_area_relative_error(main_valid)]);

    needs_64 = false(tube_count, 1);
    if any(needs_32)
        indices = find(needs_32);
        rule_32 = RayTracingQuadratureRule(32);
        [power_32, sub_area_32] = evaluate_sub( ...
            sub_geometry, feed, phys, sub_rho_a(indices), ...
            sub_rho_b(indices), rule_32.nodes, rule_32.high_weights);
        main_area_32 = evaluate_area(main_geometry, ...
            main_rho_a(indices), main_rho_b(indices), ...
            rule_32.nodes, rule_32.high_weights);

        [failed_power_32, relative_power_32] = failed_error_test( ...
            power_32, power_15(indices), power_scale, options);
        [failed_sub_32, relative_sub_32] = failed_error_test( ...
            sub_area_32, sub_area_15(indices), sub_area_scale, options);
        [failed_main_32, relative_main_32] = failed_error_test( ...
            main_area_32, main_area_15(indices), main_area_scale, options);
        failed_main_32(~main_valid(indices)) = false;
        needs_64(indices) = failed_power_32 | failed_sub_32 | failed_main_32;

        delta_power(indices) = power_32;
        sub_area(indices) = sub_area_32;
        main_area(indices) = main_area_32;
        order_per_tube(indices) = 32;
        maximum_relative_error = max(maximum_relative_error, max_finite([ ...
            relative_power_32; relative_sub_32; ...
            relative_main_32(main_valid(indices))]));
    end

    if any(needs_64)
        indices = find(needs_64);
        rule_64 = RayTracingQuadratureRule(64);
        [power_64, sub_area_64] = evaluate_sub( ...
            sub_geometry, feed, phys, sub_rho_a(indices), ...
            sub_rho_b(indices), rule_64.nodes, rule_64.high_weights);
        main_area_64 = evaluate_area(main_geometry, ...
            main_rho_a(indices), main_rho_b(indices), ...
            rule_64.nodes, rule_64.high_weights);
        delta_power(indices) = power_64;
        sub_area(indices) = sub_area_64;
        main_area(indices) = main_area_64;
        order_per_tube(indices) = 64;
    end

    main_area(~main_valid) = NaN;
    diagnostics = struct();
    diagnostics.mode = 'adaptive_gk15';
    diagnostics.fixed_order = NaN;
    diagnostics.backend = 'cpu';
    diagnostics.relative_tolerance = options.relative_tolerance;
    diagnostics.absolute_tolerance = options.absolute_tolerance;
    diagnostics.accepted_at_15 = sum(order_per_tube == 15);
    diagnostics.accepted_at_32 = sum(order_per_tube == 32);
    diagnostics.used_fixed_64 = sum(order_per_tube == 64);
    diagnostics.order_per_tube = order_per_tube;
    diagnostics.maximum_estimated_relative_error = maximum_relative_error;
end

function [high_power, high_area, low_power, low_area] = ...
        evaluate_sub_embedded(geometry, feed, phys, rho_a, rho_b, ...
        rule)

    [nodes, half_width] = mapped_nodes(rho_a, rho_b, rule.nodes);
    density = reshape(RayTracingPowerDensity( ...
        geometry, feed, phys, nodes(:)), size(nodes));
    surface_factor = reshape( ...
        geometry.surface_factor(nodes(:)), size(nodes));
    surface_integrand = nodes .* surface_factor;
    power_integrand = density .* surface_integrand;
    high_power = weighted_rows(power_integrand, half_width, ...
        rule.high_weights, 2 * pi);
    low_power = weighted_rows(power_integrand, half_width, ...
        rule.low_weights, 2 * pi);
    high_area = weighted_rows(surface_integrand, half_width, ...
        rule.high_weights, 2 * pi);
    low_area = weighted_rows(surface_integrand, half_width, ...
        rule.low_weights, 2 * pi);
end

function [power, area] = evaluate_sub(geometry, feed, phys, ...
        rho_a, rho_b, nodes_base, weights_base)

    [nodes, half_width] = mapped_nodes(rho_a, rho_b, nodes_base);
    density = reshape(RayTracingPowerDensity( ...
        geometry, feed, phys, nodes(:)), size(nodes));
    surface_factor = reshape( ...
        geometry.surface_factor(nodes(:)), size(nodes));
    surface_integrand = nodes .* surface_factor;
    power = weighted_rows(density .* surface_integrand, ...
        half_width, weights_base, 2 * pi);
    area = weighted_rows(surface_integrand, ...
        half_width, weights_base, 2 * pi);
end

function [high_area, low_area] = evaluate_area_embedded( ...
        geometry, rho_a, rho_b, rule)

    [nodes, half_width] = mapped_nodes(rho_a, rho_b, rule.nodes);
    surface_factor = reshape( ...
        geometry.surface_factor(nodes(:)), size(nodes));
    integrand = nodes .* surface_factor;
    high_area = weighted_rows(integrand, half_width, ...
        rule.high_weights, 2 * pi);
    low_area = weighted_rows(integrand, half_width, ...
        rule.low_weights, 2 * pi);
end

function area = evaluate_area(geometry, rho_a, rho_b, ...
        nodes_base, weights_base)

    [nodes, half_width] = mapped_nodes(rho_a, rho_b, nodes_base);
    surface_factor = reshape( ...
        geometry.surface_factor(nodes(:)), size(nodes));
    integrand = nodes .* surface_factor;
    area = weighted_rows(integrand, half_width, weights_base, 2 * pi);
end

function [nodes, half_width] = mapped_nodes(rho_a, rho_b, base_nodes)
    lower_limit = min(rho_a(:), rho_b(:));
    upper_limit = max(rho_a(:), rho_b(:));
    center = 0.5 .* (upper_limit + lower_limit);
    half_width = 0.5 .* (upper_limit - lower_limit);
    nodes = bsxfun(@plus, center, ...
        bsxfun(@times, half_width, base_nodes(:).'));
end

function integral = weighted_rows(integrand, half_width, weights, scale)
    weighted = bsxfun(@times, integrand, weights(:).');
    integral = scale .* half_width .* sum(weighted, 2);
end

function [failed, relative_error] = failed_error_test( ...
        high_value, low_value, absolute_scale, options)

    absolute_error = abs(high_value - low_value);
    threshold = options.relative_tolerance .* abs(high_value) + ...
        options.absolute_tolerance .* absolute_scale;
    failed = absolute_error > threshold;
    relative_error = absolute_error ./ max( ...
        abs(high_value), absolute_scale .* options.absolute_tolerance);
    failed(~isfinite(absolute_error)) = true;
end

function scale = average_nonzero_scale(values)
    values = abs(values(isfinite(values)));
    if isempty(values)
        scale = 1;
    else
        scale = max(mean(values), realmin);
    end
end

function value = max_finite(values)
    values = values(isfinite(values));
    if isempty(values)
        value = NaN;
    else
        value = max(values);
    end
end

function diagnostics = fixed_diagnostics(tube_count, order)
    diagnostics = struct();
    diagnostics.mode = 'fixed';
    diagnostics.fixed_order = order;
    diagnostics.backend = 'cpu';
    diagnostics.relative_tolerance = NaN;
    diagnostics.absolute_tolerance = NaN;
    diagnostics.accepted_at_15 = 0;
    diagnostics.accepted_at_32 = 0;
    diagnostics.used_fixed_64 = double(order == 64) .* tube_count;
    diagnostics.order_per_tube = order .* ones(tube_count, 1);
    diagnostics.maximum_estimated_relative_error = NaN;
end
