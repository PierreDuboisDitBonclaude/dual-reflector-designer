function [model, ray_data] = RayData(model)
%RAYDATA Transform active PO points and evaluate feed-to-sub ray data.
%
%   [model, ray_data] = RayData(model)
%
%   The active data can originate from real patches or direct quadrature.
%   Both remain stored separately and share only this downstream contract.

    require_ray_fields(model);
    feed = model.feed;
    main = model.main;
    sub = model.sub;
    main_geometry = conic_construct(model, 'main');
    sub_geometry = conic_construct(model, 'sub');

    [main_surface, main_storage] = POGetIntegrationSurface(main, 'main');
    [sub_surface, sub_storage] = POGetIntegrationSurface(sub, 'sub');

    main_surface = transform_surface_to_global(main_surface, ...
        main_geometry.origin, main_geometry.rotation);

    sub_surface = transform_surface_to_global(sub_surface, ...
        sub_geometry.origin, sub_geometry.rotation);

    feed_position = feed.position(:).';
    sub_points = sub_surface.x_global;

    ray_vectors = sub_points - feed_position;
    ray_length_r = sqrt(sum(abs(ray_vectors) .^ 2, 2));
    ray_directions = ray_vectors ./ ray_length_r;

    theta = acos(max(-1, min(1, ray_directions(:, 3))));
    phi = atan2(ray_directions(:, 2), ray_directions(:, 1));
    ray_points = [ray_length_r, theta, phi];

    phys = model.phys;
    gb = gaussian_beam(feed, ray_points, phys, 'source');

    sub_surface.ray = struct();
    sub_surface.ray.vector = ray_vectors;
    sub_surface.ray.direction = ray_directions;
    sub_surface.ray.length_r = ray_length_r;
    sub_surface.ray.theta = theta;
    sub_surface.ray.phi = phi;

    sub_surface.field = struct();
    sub_surface.field.E_xyz = gb.E_xyz;
    sub_surface.field.H_xyz = gb.H_xyz;

    ray_data = struct();
    ray_data.gaussian = gb;
    ray_data.feed_position = feed_position;
    ray_data.sub_points = sub_points;
    ray_data.vectors = ray_vectors;
    ray_data.directions = ray_directions;
    ray_data.length_r = ray_length_r;
    ray_data.theta = theta;
    ray_data.phi = phi;
    ray_data.E_xyz = gb.E_xyz;
    ray_data.H_xyz = gb.H_xyz;

    main.(main_storage) = main_surface;
    sub.(sub_storage) = sub_surface;
    model.main = main;
    model.sub = sub;
end

function surface = transform_surface_to_global(surface, origin, rotation)
    origin = origin(:).';

    surface.x_global = bsxfun(@plus, surface.x_local * rotation.', origin);
    surface.normal_global = surface.normal_local * rotation.';
    normal_length = sqrt(sum(abs(surface.normal_global) .^ 2, 2));
    surface.normal_global = bsxfun(@rdivide, ...
        surface.normal_global, normal_length);
end

function require_ray_fields(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ~isfield(model, 'feed') || ...
            ~isfield(model, 'main') || ...
            ~isfield(model, 'sub')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    feed = model.feed;
    main = model.main;
    sub = model.sub;
    required_feed = {'position', 'axis', 'taper_db', 'deg'};
    for i = 1:numel(required_feed)
        if ~isfield(feed, required_feed{i})
            error('feed.%s is required for RayData.', required_feed{i});
        end
    end

    require_reflector_fields('main', main);
    require_reflector_fields('sub', sub);
end

function require_reflector_fields(name, reflector)
    if ~isfield(reflector, 'conic') || ~isstruct(reflector.conic)
        error('model.%s.conic is required for RayData.', name);
    end
    surface = POGetIntegrationSurface(reflector, name);
    required_surface = {'x_local', 'normal_local', 'integration_weight'};
    for i = 1:numel(required_surface)
        if ~isfield(surface, required_surface{i})
            error('model.%s integration data requires %s.', ...
                name, required_surface{i});
        end
    end
end
