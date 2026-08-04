function [power_w, diagnostics] = GaussianFeedSurfacePower( ...
        model, reflector_name, options)
%GAUSSIANFEEDSURFACEPOWER Integrate Gaussian-feed power on a reflector.
%
%   power_w = GaussianFeedSurfacePower(model, 'sub')
%
%   The time-average incident power is obtained directly from the selected
%   Gaussian source model:
%
%       S = 0.5 * real(E x conj(H))
%       P = integral_A max(-S dot n, 0) dA
%
%   Radial Gauss-Legendre and periodic azimuthal quadrature are independent
%   of the PO discretization shown in the GUI. This keeps the displayed
%   feed interception value stable when PO ring counts are edited.

    if nargin < 2 || isempty(reflector_name)
        reflector_name = 'sub';
    end
    if nargin < 3 || isempty(options)
        options = struct();
    end

    reflector_name = lower(strtrim(char(reflector_name)));
    if ~any(strcmp(reflector_name, {'sub', 'main'}))
        error('reflector_name must be ''sub'' or ''main''.');
    end
    require_model(model);

    radial_orders = option_value(options, ...
        'radial_orders', [8, 16, 32, 64]);
    phi_count = option_value(options, 'phi_count', 32);
    relative_tolerance = option_value(options, ...
        'relative_tolerance', 1e-10);
    validate_orders(radial_orders);
    validate_positive_integer(phi_count, 'phi_count');
    if ~isscalar(relative_tolerance) || ~isfinite(relative_tolerance) || ...
            relative_tolerance <= 0
        error('relative_tolerance must be a positive finite scalar.');
    end

    geometry = conic_construct(model, reflector_name);
    history = zeros(numel(radial_orders), 1);
    converged = false;

    for order_index = 1:numel(radial_orders)
        history(order_index) = integrate_order( ...
            model, geometry, radial_orders(order_index), phi_count);
        if order_index > 1
            scale = max(abs(history(order_index)), realmin);
            relative_change = abs(history(order_index) - ...
                history(order_index - 1)) / scale;
            if relative_change <= relative_tolerance
                converged = true;
                history = history(1:order_index);
                break;
            end
        end
    end

    power_w = history(end);
    diagnostics = struct();
    diagnostics.method = ...
        'surface Poynting flux / Gauss-Legendre x periodic trapezoid';
    diagnostics.reflector = reflector_name;
    diagnostics.radial_orders = radial_orders(1:numel(history));
    diagnostics.phi_count = phi_count;
    diagnostics.power_history_w = history;
    diagnostics.converged = converged;
    diagnostics.relative_tolerance = relative_tolerance;
    diagnostics.target_feed_power_w = 4 * pi;
    diagnostics.power_fraction = power_w / diagnostics.target_feed_power_w;
end

function power_w = integrate_order(model, geometry, radial_order, phi_count)
    [rho, radial_weight] = lgwt( ...
        radial_order, geometry.rho_min, geometry.rho_max);
    rho = rho(:);
    radial_weight = radial_weight(:);
    delta_phi = 2 * pi / phi_count;
    phi = (0:(phi_count - 1)).' * delta_phi;

    rho_point = kron(rho, ones(phi_count, 1));
    phi_point = repmat(phi, radial_order, 1);
    radial_weight_point = kron(radial_weight, ones(phi_count, 1));
    integration_weight = radial_weight_point .* delta_phi .* ...
        rho_point .* geometry.surface_factor(rho_point);

    points = geometry.point_global(rho_point, phi_point);
    normals = geometry.normal_global(rho_point, phi_point);
    feed_position = model.feed.position(:).';
    ray_vector = bsxfun(@minus, points, feed_position);
    ray_radius = sqrt(sum(ray_vector .^ 2, 2));
    ray_direction = bsxfun(@rdivide, ray_vector, ray_radius);

    % Current conic designs use the global +Z feed frame. Keeping this
    % check explicit prevents a silently wrong result when arbitrary feed
    % rotations are introduced later.
    feed_axis = model.feed.axis(:).' / norm(model.feed.axis);
    if norm(feed_axis - [0, 0, 1]) > 1e-12
        error(['GaussianFeedSurfacePower currently requires the feed ', ...
            'axis to coincide with global +Z.']);
    end

    theta = acos(max(-1, min(1, ray_direction(:, 3))));
    phi_ray = atan2(ray_direction(:, 2), ray_direction(:, 1));
    ray_points = [ray_radius, theta, phi_ray];
    field = gaussian_beam( ...
        model.feed, ray_points, model.phys, 'source', 4 * pi);

    poynting = 0.5 * real(cross_rows( ...
        field.E_xyz, conj(field.H_xyz)));
    outward_flux_density = sum(poynting .* normals, 2);
    incident_flux_density = max(-outward_flux_density, 0);
    power_w = sum(incident_flux_density .* integration_weight);
end

function result = cross_rows(a, b)
    result = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end

function value = option_value(options, field_name, default_value)
    if isfield(options, field_name)
        value = options.(field_name);
    else
        value = default_value;
    end
end

function validate_orders(values)
    if ~isnumeric(values) || isempty(values) || ...
            any(~isfinite(values(:))) || any(values(:) < 1) || ...
            any(values(:) ~= round(values(:))) || ...
            any(diff(values(:)) <= 0)
        error('radial_orders must contain increasing positive integers.');
    end
    values = values(:); %#ok<NASGU>
end

function validate_positive_integer(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || ...
            value < 1 || value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end

function require_model(model)
    required = {'design', 'phys', 'feed', 'main', 'sub'};
    if ~isstruct(model)
        error('model must be a struct.');
    end
    for index = 1:numel(required)
        if ~isfield(model, required{index})
            error('model.%s is required.', required{index});
        end
    end
end
