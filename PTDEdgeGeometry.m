function edges = PTDEdgeGeometry(model, reflector_name, settings)
%PTDEDGEGEOMETRY Sample circular reflector edges and local edge frames.
%
%   For every edge point the local basis obeys
%
%       x_hat x n_hat = t_hat
%
%   t_hat : tangent along the edge
%   x_hat : tangent to the metal surface and directed into the reflector
%   n_hat : reflector surface normal used by the PO model

    if nargin < 3 || isempty(settings)
        settings = PTDSettings(model);
    end
    reflector_name = lower(strtrim(char(reflector_name)));
    if ~any(strcmp(reflector_name, {'sub', 'main'}))
        error('reflector_name must be sub or main.');
    end

    geometry = conic_construct(model, reflector_name);
    edge_specs = edge_specifications(geometry, reflector_name, settings);
    edges = struct([]);
    for edge_index = 1:numel(edge_specs)
        spec = edge_specs(edge_index);
        count = spec.point_count;
        phi = (0:(count - 1)).' .* (2 * pi / count);
        rho = repmat(spec.rho, count, 1);
        point = geometry.point_global(rho, phi);
        normal = geometry.normal_global(rho, phi);

        dz = geometry.dz_drho(rho);
        radial_local = [cos(phi), sin(phi), dz];
        radial_local = normalize_rows(radial_local);
        radial_global = radial_local * geometry.rotation.';
        x_hat = spec.inward_sign .* radial_global;
        x_hat = orthogonalize_rows(x_hat, normal);
        t_hat = cross_rows(x_hat, normal);
        t_hat = normalize_rows(t_hat);

        e_phi_local = [-sin(phi), cos(phi), zeros(size(phi))];
        e_phi_global = e_phi_local * geometry.rotation.';
        t_phi_sign = sign(sum(t_hat .* e_phi_global, 2));
        t_phi_sign(t_phi_sign == 0) = 1;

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
        edge.t_phi_sign = t_phi_sign;
        edge.inward_sign = spec.inward_sign;
        edge.delta_phi = 2 * pi / count;
        edge.line_weight = spec.rho * edge.delta_phi .* ones(count, 1);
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
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD edge basis vector has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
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
