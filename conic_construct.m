function geometry = conic_construct(model, reflector_name)
%CONIC_CONSTRUCT Build a transient evaluator for one model reflector.
%
%   geometry = conic_construct(model, 'main')
%   geometry = conic_construct(model, 'sub')
%
%   The returned function handles are runtime helpers only. They are not
%   written into model and therefore never enter a saved MAT design.

    require_model(model);

    if nargin < 2 || ...
            (~strcmpi(reflector_name, 'main') && ~strcmpi(reflector_name, 'sub'))
        error('Use conic_construct(model, ''main'') or conic_construct(model, ''sub'').');
    end

    reflector_name = lower(char(reflector_name));
    reflector = model.(reflector_name);
    conic = reflector.conic;
    required_fields = {'type', 'roc', 'k', 'origin', 'rotation', 'rho_min', 'rho_max'};
    for i = 1:numel(required_fields)
        if ~isfield(conic, required_fields{i})
            error('model.%s.conic.%s is required.', reflector_name, required_fields{i});
        end
    end

    if isempty(conic.origin) || isempty(conic.rotation)
        error(['Global reflector placement is not available for ', ...
            'model.design = %s and reflector = %s.'], ...
            model.design, reflector_name);
    end

    roc = conic.roc;
    k = conic.k;
    origin = conic.origin(:).';
    rotation = conic.rotation;
    rho_min = conic.rho_min;
    rho_max = conic.rho_max;
    profile = axisymmetric_profile(conic);
    normal_sign = reflector_normal_sign(model.design, reflector_name, conic.type);

    geometry = struct();
    geometry.type = conic.type;
    geometry.roc = roc;
    geometry.k = k;
    geometry.origin = origin;
    geometry.rotation = rotation;
    geometry.rho_min = rho_min;
    geometry.rho_max = rho_max;
    geometry.profile_kind = profile.kind;
    geometry.sagitta = profile.sagitta;
    geometry.dz_drho = profile.dz_drho;
    geometry.surface_factor = profile.surface_factor;
    geometry.point_local = @(rho, phi) point_local(rho, phi, profile);
    geometry.normal_local = @(rho, phi) normal_local( ...
        rho, phi, profile, normal_sign);
    geometry.point_global = @(rho, phi) point_global( ...
        rho, phi, profile, origin, rotation);
    geometry.normal_global = @(rho, phi) normal_global( ...
        rho, phi, profile, origin, rotation, normal_sign);
    geometry.area_between = @(rho_a, rho_b, delta_phi, order) ...
        area_between(rho_a, rho_b, delta_phi, order, profile);
    geometry.intersect_ray = @(ray_origin, ray_direction) ...
        intersect_ray(ray_origin, ray_direction, origin, rotation, ...
        rho_min, rho_max, profile, normal_sign);
end

function points = point_local(rho, phi, profile)
    [rho, phi] = compatible_vectors(rho, phi);
    points = [ ...
        rho .* cos(phi), ...
        rho .* sin(phi), ...
        profile.sagitta(rho)];
end

function normals = normal_local(rho, phi, profile, normal_sign)
    [rho, phi] = compatible_vectors(rho, phi);
    dz = profile.dz_drho(rho);
    normals = [ ...
        -dz .* cos(phi), ...
        -dz .* sin(phi), ...
        ones(size(rho))];
    normals = normals ./ sqrt(1 + dz .^ 2);

    normals = normal_sign * normals;
end

function points = point_global(rho, phi, profile, origin, rotation)
    local_points = point_local(rho, phi, profile);
    points = local_to_global(local_points, origin, rotation);
end

function normals = normal_global(rho, phi, profile, origin, rotation, normal_sign)
    local_normals = normal_local(rho, phi, profile, normal_sign);
    normals = (rotation * local_normals.').';
    normals = normalize_rows(normals);
end

function points = local_to_global(local_points, origin, rotation)
    points = (rotation * local_points.').';
    points = points + repmat(origin(:).', size(points, 1), 1);
end

function value = area_between(rho_a, rho_b, delta_phi, order, profile)
    if nargin < 4 || isempty(order)
        order = 64;
    end

    lower_limit = min(rho_a, rho_b);
    upper_limit = max(rho_a, rho_b);

    if abs(upper_limit - lower_limit) < eps
        value = 0;
        return;
    end

    [nodes, weights] = lgwt(order, lower_limit, upper_limit);
    radial_integrand = nodes .* profile.surface_factor(nodes);
    value = abs(delta_phi) * sum(weights .* radial_integrand);
end

function hit = intersect_ray(ray_origin, ray_direction, origin, rotation, ...
    rho_min, rho_max, profile, normal_sign)

    ray_origin = ray_origin(:);
    ray_direction = ray_direction(:);
    ray_direction = ray_direction / norm(ray_direction);

    local_origin = rotation.' * (ray_origin - origin(:));
    local_direction = rotation.' * ray_direction;

    z_edge = profile.sagitta(rho_max);
    scale = max([norm(local_origin), abs(z_edge), rho_max, 1]);
    t_max = 8 * scale + 10;
    aperture_tolerance = 1e-7 * max(1, rho_max);
    residual_tolerance = 1e-7 * max(1, abs(z_edge));

    hit = empty_hit();

    boundary_t = aperture_boundary_candidates( ...
        local_origin, local_direction, rho_min, rho_max);
    t_values = sort([0, boundary_t(boundary_t > 0 & boundary_t < t_max), t_max]);
    t_values = unique_tolerant(t_values);
    t_hit = [];

    for i = 1:numel(t_values)
        t_candidate = t_values(i);
        if t_candidate <= 1e-12 || ~ray_is_inside_aperture( ...
                t_candidate, local_origin, local_direction, ...
                rho_min, rho_max, aperture_tolerance)
            continue;
        end

        residual = ray_surface_residual( ...
            t_candidate, local_origin, local_direction, profile);
        if abs(residual) < residual_tolerance
            t_hit = t_candidate;
            break;
        end
    end

    if isempty(t_hit)
        for i = 1:(numel(t_values) - 1)
            t_a = t_values(i);
            t_b = t_values(i + 1);

            if t_b <= 1e-12 || t_b <= t_a
                continue;
            end

            t_mid = 0.5 * (t_a + t_b);
            if ~ray_is_inside_aperture(t_mid, local_origin, local_direction, ...
                    rho_min, rho_max, aperture_tolerance)
                continue;
            end

            f_a = ray_surface_residual(t_a, local_origin, local_direction, profile);
            f_b = ray_surface_residual(t_b, local_origin, local_direction, profile);

            if f_a * f_b <= 0
                t_hit = fzero(@(t) ray_surface_residual( ...
                    t, local_origin, local_direction, profile), [t_a, t_b]);
                break;
            end
        end
    end

    if isempty(t_hit) || ~isfinite(t_hit)
        return;
    end

    local_point = local_origin + t_hit * local_direction;
    rho = hypot(local_point(1), local_point(2));

    if rho < rho_min - 1e-8 || rho > rho_max + 1e-8
        return;
    end

    phi = atan2(local_point(2), local_point(1));
    if phi < 0
        phi = phi + 2 * pi;
    end

    global_point = ray_origin + t_hit * ray_direction;
    global_normal = normal_global( ...
        rho, phi, profile, origin, rotation, normal_sign);

    hit.valid = true;
    hit.t = t_hit;
    hit.rho = rho;
    hit.phi = phi;
    hit.point = global_point(:).';
    hit.point_local = local_point(:).';
    hit.normal = global_normal(1, :);
end

function value = ray_surface_residual(t, local_origin, local_direction, profile)
    local_point = local_origin + t * local_direction;
    rho = hypot(local_point(1), local_point(2));
    value = local_point(3) - profile.sagitta(rho);
end

function value = ray_is_inside_aperture(t, local_origin, local_direction, ...
    rho_min, rho_max, tolerance)

    local_point = local_origin + t * local_direction;
    rho = hypot(local_point(1), local_point(2));
    value = rho >= rho_min - tolerance && rho <= rho_max + tolerance;
end

function values = unique_tolerant(values)
    values = sort(values(:).');
    if isempty(values)
        return;
    end

    tolerance = 1e-10 * max(1, max(abs(values)));
    keep = [true, abs(diff(values)) > tolerance];
    values = values(keep);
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

function candidates = aperture_boundary_candidates(local_origin, local_direction, ...
    rho_min, rho_max)

    candidates = [];
    radii = unique([rho_min, rho_max]);

    for i_radius = 1:numel(radii)
        radius = radii(i_radius);
        a = local_direction(1)^2 + local_direction(2)^2;
        b = 2 * (local_origin(1) * local_direction(1) + ...
            local_origin(2) * local_direction(2));
        c = local_origin(1)^2 + local_origin(2)^2 - radius^2;

        if abs(a) < eps
            continue;
        end

        discriminant = b^2 - 4 * a * c;
        if discriminant < -1e-12
            continue;
        end

        discriminant = max(discriminant, 0);
        roots_t = [ ...
            (-b - sqrt(discriminant)) / (2 * a), ...
            (-b + sqrt(discriminant)) / (2 * a)];
        candidates = [candidates, roots_t]; %#ok<AGROW>
    end

    candidates = sort(candidates);
end

function [rho, phi] = compatible_vectors(rho, phi)
    rho = rho(:);
    phi = phi(:);

    if numel(phi) == 1 && numel(rho) > 1
        phi = repmat(phi, size(rho));
    elseif numel(rho) == 1 && numel(phi) > 1
        rho = repmat(rho, size(phi));
    elseif numel(rho) ~= numel(phi)
        error('rho and phi must be scalar or have the same number of elements.');
    end
end

function rows = normalize_rows(rows)
    row_norms = sqrt(sum(rows .^ 2, 2));
    rows = rows ./ row_norms;
end

function sign_value = reflector_normal_sign(design, reflector_name, conic_type)
    sign_value = 1;
    if strcmpi(design, 'cassegrain') && ...
            strcmpi(reflector_name, 'sub') && strcmpi(conic_type, 'hyperbola')
        sign_value = -1;
    elseif strcmpi(design, 'ringfocus') && strcmpi(reflector_name, 'sub')
        sign_value = -1;
    end
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'design') || ...
            ~isfield(model, 'phys') || ...
            ~isfield(model, 'feed') || ~isfield(model, 'main') || ...
            ~isfield(model, 'sub')
        error('Input must be a model struct with design, feed, main and sub.');
    end

    valid_designs = {'cassegrain', 'gregorian', 'ringfocus'};
    if ~ischar(model.design) || ~any(strcmpi(model.design, valid_designs))
        error('model.design must be cassegrain, gregorian or ringfocus.');
    end

    if ~isfield(model.main, 'conic') || ~isstruct(model.main.conic) || ...
            ~isfield(model.sub, 'conic') || ~isstruct(model.sub.conic)
        error('model.main.conic and model.sub.conic must be structs.');
    end
end
