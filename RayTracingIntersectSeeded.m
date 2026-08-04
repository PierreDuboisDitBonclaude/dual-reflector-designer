function [hit, used_fzero, iteration_count] = RayTracingIntersectSeeded( ...
        geometry, ray_origin, ray_direction, seed_t)
%RAYTRACINGINTERSECTSEEDED Continue a nearby root with robust fzero fallback.
%
%   No conic-specific closed form is used. Newton steps act only on the
%   general sagitta and slope interface. Any unsafe or failed continuation
%   is delegated to the original geometry.intersect_ray implementation.

    ray_origin = double(ray_origin(:));
    ray_direction = double(ray_direction(:));
    ray_direction = ray_direction ./ norm(ray_direction);
    used_fzero = false;
    iteration_count = 0;

    if nargin < 4 || isempty(seed_t) || ~isfinite(seed_t)
        hit = geometry.intersect_ray(ray_origin, ray_direction);
        used_fzero = true;
        return;
    end

    local_origin = geometry.rotation.' * ...
        (ray_origin - geometry.origin(:));
    local_direction = geometry.rotation.' * ray_direction;
    z_edge = geometry.sagitta(geometry.rho_max);
    scale = max([norm(local_origin), abs(z_edge), geometry.rho_max, 1]);
    residual_tolerance = 1e-11 * max(1, abs(z_edge));
    aperture_tolerance = 1e-9 * max(1, geometry.rho_max);
    t_max = 8 * scale + 10;
    t = double(seed_t);
    converged = false;

    if ~isfinite(t) || t <= 1e-12 || t >= t_max
        hit = geometry.intersect_ray(ray_origin, ray_direction);
        used_fzero = true;
        return;
    end

    for iteration_count = 1:12
        local_point = local_origin + t .* local_direction;
        rho = hypot(local_point(1), local_point(2));
        if ~isfinite(rho) || ~isreal(rho) || ...
                rho > geometry.rho_max + 0.25 * max(1, geometry.rho_max)
            break;
        end

        try
            sagitta = geometry.sagitta(rho);
            slope = geometry.dz_drho(rho);
        catch
            break;
        end
        residual = local_point(3) - sagitta;
        if ~isfinite(residual) || ~isreal(residual) || ...
                ~isfinite(slope) || ~isreal(slope)
            break;
        end
        if abs(residual) <= residual_tolerance
            converged = true;
            break;
        end

        if rho <= sqrt(eps) * max(1, geometry.rho_max)
            radial_rate = 0;
        else
            radial_rate = (local_point(1) * local_direction(1) + ...
                local_point(2) * local_direction(2)) / rho;
        end
        derivative = local_direction(3) - slope .* radial_rate;
        if ~isfinite(derivative) || abs(derivative) <= ...
                100 * eps * max(1, abs(local_direction(3)))
            break;
        end

        step = residual ./ derivative;
        maximum_step = 0.5 * max(1, abs(t));
        if abs(step) > maximum_step
            step = sign(step) .* maximum_step;
        end
        candidate = t - step;
        if ~isfinite(candidate) || candidate <= 1e-12 || candidate >= t_max
            break;
        end
        t = candidate;
    end

    if converged
        local_point = local_origin + t .* local_direction;
        rho = hypot(local_point(1), local_point(2));
        if rho >= geometry.rho_min - aperture_tolerance && ...
                rho <= geometry.rho_max + aperture_tolerance
            phi = atan2(local_point(2), local_point(1));
            if phi < 0
                phi = phi + 2 * pi;
            end
            global_point = ray_origin + t .* ray_direction;
            normal = geometry.normal_global(rho, phi);
            hit = empty_hit();
            hit.valid = true;
            hit.t = t;
            hit.rho = rho;
            hit.phi = phi;
            hit.point = global_point(:).';
            hit.point_local = local_point(:).';
            hit.normal = normal(1, :);
            return;
        end
    end

    hit = geometry.intersect_ray(ray_origin, ray_direction);
    used_fzero = true;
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
