function edges = PTDShoreYaghjianEdgeGeometry( ...
        model, reflector_name, settings)
%PTDSHOREYAGHJIANEDGEGEOMETRY Midpoint quadrature on reflector rims.
%
%   Shore and Yaghjian integrate differential contributions around each
%   reflector rim. A periodic midpoint trapezoidal grid avoids evaluating
%   a canonical half-plane coefficient exactly at a segment boundary or
%   at an isolated coefficient singularity.

    reflector_name = lower(strtrim(char(reflector_name)));
    if ~any(strcmp(reflector_name, {'sub', 'main'}))
        error('reflector_name must be sub or main.');
    end
    geometry = conic_construct(model, reflector_name);
    specs = edge_specifications(geometry, reflector_name, settings);
    edges = struct([]);

    for edge_index = 1:numel(specs)
        spec = specs(edge_index);
        count = spec.point_count;
        delta_phi = 2 * pi / count;
        phi = ((0:(count - 1)).' + ...
            settings.shore_edge_grid_offset) .* delta_phi;
        rho = repmat(spec.rho, count, 1);
        point = geometry.point_global(rho, phi);
        normal = geometry.normal_global(rho, phi);
        dz = geometry.dz_drho(rho);
        radial_local = normalize_rows([cos(phi), sin(phi), dz]);
        radial_global = radial_local * geometry.rotation.';
        x_hat = spec.inward_sign .* radial_global;
        x_hat = orthogonalize_rows(x_hat, normal);
        t_hat = normalize_rows(cross_rows(x_hat, normal));
        positive_phi_local = [-sin(phi), cos(phi), zeros(size(phi))];
        positive_phi_global = positive_phi_local * geometry.rotation.';
        tangent_sign = sign(sum(t_hat .* positive_phi_global, 2));
        tangent_sign(tangent_sign == 0) = 1;

        edge = struct();
        edge.name = spec.name;
        edge.kind = spec.kind;
        edge.rho = spec.rho;
        edge.point_count = count;
        edge.phi = phi;
        edge.point = point;
        edge.normal = normal;
        edge.x_hat = x_hat;
        edge.t_hat = t_hat;
        edge.t_phi_sign = tangent_sign;
        edge.inward_sign = spec.inward_sign;
        edge.delta_phi = delta_phi;
        edge.absolute_line_weight = ...
            spec.rho .* delta_phi .* ones(count, 1);
        if strcmp(settings.shore_line_measure, 'oriented')
            edge.line_weight = tangent_sign .* edge.absolute_line_weight;
        else
            edge.line_weight = edge.absolute_line_weight;
        end
        edge.line_measure = settings.shore_line_measure;
        edge.quadrature = 'periodic_midpoint_trapezoid';
        edges = append_struct(edges, edge);
    end
end

function specs = edge_specifications(geometry, reflector_name, settings)
    specs = struct([]);
    if strcmp(reflector_name, 'sub')
        specs = append_struct(specs, struct( ...
            'name', 'Sub outer edge', ...
            'kind', 'outer', ...
            'rho', geometry.rho_max, ...
            'point_count', settings.sub_outer_edge_points, ...
            'inward_sign', -1));
        return;
    end
    specs = append_struct(specs, struct( ...
        'name', 'Main outer edge', ...
        'kind', 'outer', ...
        'rho', geometry.rho_max, ...
        'point_count', settings.main_outer_edge_points, ...
        'inward_sign', -1));
    tolerance = 100 * eps(max(1, geometry.rho_max));
    if geometry.rho_min > tolerance && settings.main_inner_edge_enabled
        specs = append_struct(specs, struct( ...
            'name', 'Main inner edge', ...
            'kind', 'inner', ...
            'rho', geometry.rho_min, ...
            'point_count', settings.main_inner_edge_points, ...
            'inward_sign', 1));
    end
end

function rows = orthogonalize_rows(rows, normals)
    rows = rows - bsxfun(@times, sum(rows .* normals, 2), normals);
    rows = normalize_rows(rows);
end

function rows = normalize_rows(rows)
    magnitude = sqrt(sum(rows .^ 2, 2));
    if any(~isfinite(magnitude) | magnitude <= 0)
        error('A Shore-Yaghjian edge basis vector has zero length.');
    end
    rows = bsxfun(@rdivide, rows, magnitude);
end

function result = append_struct(result, value)
    if isempty(result)
        result = value;
    else
        result(end + 1) = value;
    end
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
