function [surface, diagnostics] = PTDBuildFringeSources( ...
        model, reflector_name, edges, incident, settings)
%PTDBUILDFRINGESOURCES Build Sommerfeld fringe-current surface quadrature.
%
%   Each sampled circular edge launches a canonical half-plane fringe
%   current. The distance normal to the edge is integrated with a squared
%   Gauss-Legendre coordinate so that the integrable 1/sqrt(s) edge
%   singularity is resolved without evaluating the endpoint itself.

    if nargin < 5 || isempty(settings)
        settings = PTDSettings(model);
    end
    if isempty(edges)
        surface = empty_surface(reflector_name);
        diagnostics = struct('edges', struct([]));
        return;
    end
    if ~iscell(incident) || numel(incident) ~= numel(edges)
        error('incident must be one cell entry per PTD edge.');
    end

    geometry = conic_construct(model, reflector_name);
    [rho_grid, geodesic_grid] = geodesic_coordinate(geometry, settings);
    total_geodesic_span = geodesic_grid(end) - geodesic_grid(1);
    [unit_node, unit_weight] = lgwt(settings.transverse_points, 0, 1);
    [unit_node, order] = sort(unit_node(:), 'ascend');
    unit_weight = unit_weight(order);

    all_points = cell(numel(edges), 1);
    all_normals = cell(numel(edges), 1);
    all_weights = cell(numel(edges), 1);
    all_currents = cell(numel(edges), 1);
    edge_diagnostics = repmat(struct(), numel(edges), 1);

    for edge_index = 1:numel(edges)
        edge = edges(edge_index);
        edge_incident = incident{edge_index};
        require_incident(edge_incident, edge);
        edge_basis = PTDEdgePolarizationBasis( ...
            edge, edge_incident.H_xyz, edge_incident.direction);

        safe_sin_beta = max(edge_basis.sin_beta, ...
            settings.minimum_sin_beta);
        strip_length = settings.strip_fraction .* ...
            settings.strip_extent_factor .* ...
            total_geodesic_span ./ safe_sin_beta;
        distance_matrix = bsxfun(@times, ...
            strip_length, (unit_node .^ 2).');
        distance_weight_matrix = bsxfun(@times, ...
            2 .* strip_length, (unit_node .* unit_weight).');

        sin_beta_matrix = repmat(edge_basis.sin_beta, ...
            1, settings.transverse_points);
        cos_beta_matrix = repmat(edge_basis.cos_beta, ...
            1, settings.transverse_points);
        if strcmp(settings.strip_geometry, 'surface')
            if settings.strip_extent_factor > 1
                error(['Surface PTD strips cannot extend beyond the ', ...
                    'opposite physical reflector edge.']);
            end
            geodesic_distance = distance_matrix .* sin_beta_matrix;
            if strcmp(edge.kind, 'outer')
                target_geodesic = geodesic_grid(end) - geodesic_distance;
            else
                target_geodesic = geodesic_grid(1) + geodesic_distance;
            end
            target_geodesic = max(geodesic_grid(1), ...
                min(geodesic_grid(end), target_geodesic));
            rho = interp1(geodesic_grid, rho_grid, ...
                target_geodesic(:), 'linear');

            tangent_sign_matrix = repmat(edge.t_phi_sign, ...
                1, settings.transverse_points);
            phi_edge_matrix = repmat(edge.phi, ...
                1, settings.transverse_points);
            phi = phi_edge_matrix + ...
                distance_matrix .* cos_beta_matrix .* ...
                tangent_sign_matrix ./ max(edge.rho, eps);
            phi = mod(phi(:), 2 * pi);
            points = geometry.point_global(rho, phi);
            normals = geometry.normal_global(rho, phi);
            [source_x_hat, source_t_hat] = source_tangent_basis( ...
                geometry, rho, phi, normals, edge.inward_sign);
            area_radius = rho;
        else
            propagation_direction = ...
                bsxfun(@times, edge_basis.cos_beta, edge.t_hat) + ...
                bsxfun(@times, edge_basis.sin_beta, edge.x_hat);
            edge_points = repmat(edge.point, ...
                settings.transverse_points, 1);
            repeated_direction = repmat(propagation_direction, ...
                settings.transverse_points, 1);
            points = edge_points + bsxfun(@times, ...
                distance_matrix(:), repeated_direction);
            normals = repmat(edge.normal, settings.transverse_points, 1);
            source_x_hat = repmat(edge.x_hat, ...
                settings.transverse_points, 1);
            source_t_hat = repmat(edge.t_hat, ...
                settings.transverse_points, 1);
            area_radius = repmat(edge.rho, numel(distance_matrix), 1);
        end

        repeated_basis = repeat_basis(edge_basis, ...
            settings.transverse_points);
        [current, current_diagnostics] = PTDCanonicalFringeCurrent( ...
            distance_matrix(:), repeated_basis, source_x_hat, ...
            source_t_hat, model.phys.k);

        area_weight = area_radius .* sin_beta_matrix(:) .* edge.delta_phi .* ...
            distance_weight_matrix(:);
        all_points{edge_index} = points;
        all_normals{edge_index} = normals;
        all_weights{edge_index} = area_weight;
        all_currents{edge_index} = current;

        edge_diagnostics(edge_index).name = edge.name;
        edge_diagnostics(edge_index).kind = edge.kind;
        edge_diagnostics(edge_index).edge_point_count = edge.point_count;
        edge_diagnostics(edge_index).transverse_point_count = ...
            settings.transverse_points;
        edge_diagnostics(edge_index).source_point_count = numel(area_weight);
        edge_diagnostics(edge_index).beta = edge_basis.beta;
        edge_diagnostics(edge_index).phi = edge_basis.phi;
        edge_diagnostics(edge_index).strip_length = strip_length;
        edge_diagnostics(edge_index).sigma_min = ...
            min(current_diagnostics.sigma);
        edge_diagnostics(edge_index).sigma_max = ...
            max(current_diagnostics.sigma);
        edge_diagnostics(edge_index).area_weight_sum = sum(area_weight);
    end

    surface = struct();
    surface.kind = 'ptd_sommerfeld_fringe';
    surface.reflector = reflector_name;
    surface.x_global = vertcat(all_points{:});
    surface.normal_global = vertcat(all_normals{:});
    surface.integration_weight = vertcat(all_weights{:});
    surface.current = struct('j_xyz', vertcat(all_currents{:}));
    surface.count = numel(surface.integration_weight);
    surface.edge_count = numel(edges);
    surface.settings = settings;

    diagnostics = struct();
    diagnostics.edges = edge_diagnostics;
    diagnostics.total_source_points = surface.count;
    diagnostics.integration_weight_sum = ...
        sum(surface.integration_weight);
end

function [rho, geodesic] = geodesic_coordinate(geometry, settings)
    rho = linspace(geometry.rho_min, geometry.rho_max, ...
        settings.geodesic_grid_points).';
    factor = geometry.surface_factor(rho);
    geodesic = cumtrapz(rho, factor);
    if geodesic(end) <= geodesic(1)
        error('PTD reflector geodesic span must be positive.');
    end
end

function [x_hat, t_hat] = source_tangent_basis( ...
        geometry, rho, phi, normal, inward_sign)
    dz = geometry.dz_drho(rho);
    radial_local = [cos(phi), sin(phi), dz];
    radial_local = normalize_rows(radial_local);
    radial_global = radial_local * geometry.rotation.';
    x_hat = inward_sign .* radial_global;
    x_hat = x_hat - bsxfun(@times, sum(x_hat .* normal, 2), normal);
    x_hat = normalize_rows(x_hat);
    t_hat = cross_rows(x_hat, normal);
    t_hat = normalize_rows(t_hat);
end

function repeated = repeat_basis(basis, transverse_count)
    names = {'beta', 'phi', 'sin_beta', 'cos_beta', 'H_beta', 'H_phi'};
    repeated = struct();
    for index = 1:numel(names)
        value = basis.(names{index});
        repeated.(names{index}) = repmat(value(:), transverse_count, 1);
    end
end

function require_incident(incident, edge)
    if ~isstruct(incident) || ~isfield(incident, 'H_xyz') || ...
            ~isfield(incident, 'direction')
        error('PTD incident data requires H_xyz and direction.');
    end
    if size(incident.H_xyz, 1) ~= edge.point_count || ...
            size(incident.direction, 1) ~= edge.point_count
        error('PTD incident data must contain one row per edge point.');
    end
end

function surface = empty_surface(reflector_name)
    surface = struct( ...
        'kind', 'ptd_sommerfeld_fringe', ...
        'reflector', reflector_name, ...
        'x_global', zeros(0, 3), ...
        'normal_global', zeros(0, 3), ...
        'integration_weight', zeros(0, 1), ...
        'current', struct('j_xyz', zeros(0, 3)), ...
        'count', 0, ...
        'edge_count', 0);
end

function rows = normalize_rows(rows)
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD source basis vector has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
