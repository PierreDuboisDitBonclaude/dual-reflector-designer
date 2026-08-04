function [E, H, execution] = PTDEdgeFieldPropagation( ...
        edges, incident, target_points, phys, settings, mode, ...
        observation_radius)
%PTDEDGEFIELDPROPAGATION Field of PTD equivalent edge currents.
%
%   mode = 'near' evaluates the exact edge-to-target distance.
%   mode = 'far' uses the usual far-zone phase expansion. In far mode,
%   target_points contains unit observation directions.

    if nargin < 6 || isempty(mode)
        mode = 'near';
    end
    if nargin < 7 || isempty(observation_radius)
        observation_radius = 1;
    end
    mode = lower(strtrim(char(mode)));
    if ~any(strcmp(mode, {'near', 'far'}))
        error('PTD propagation mode must be near or far.');
    end
    target_points = ensure_n_by_3(target_points, 'target_points');
    if numel(edges) ~= numel(incident)
        error('PTD needs one incident-field entry for every edge.');
    end

    target_count = size(target_points, 1);
    E = complex(zeros(target_count, 3));
    H = complex(zeros(target_count, 3));
    block_size = choose_target_block_size(edges, settings);
    block_count = ceil(target_count / block_size);
    regularized_count = 0;

    for block_index = 1:block_count
        first_row = (block_index - 1) * block_size + 1;
        last_row = min(target_count, block_index * block_size);
        rows = first_row:last_row;
        block_targets = target_points(rows, :);
        E_block = complex(zeros(numel(rows), 3));
        H_block = complex(zeros(numel(rows), 3));

        for edge_index = 1:numel(edges)
            edge = edges(edge_index);
            if strcmp(mode, 'far')
                directions = normalize_rows(block_targets);
                distance = [];
            else
                [directions, distance] = target_directions( ...
                    block_targets, edge.point);
            end

            if strcmp(settings.formulation, 'shore_yaghjian_1987')
                [I_fw, M_fw, diagnostics] = ...
                    PTDShoreYaghjianEquivalentCurrents( ...
                        edge, incident{edge_index}, directions, phys, ...
                        settings);
            else
                [I_fw, M_fw, diagnostics] = ...
                    PTDHalfPlaneEquivalentCurrents( ...
                        edge, incident{edge_index}, directions, phys, ...
                        settings);
            end
            regularized_count = regularized_count + ...
                diagnostic_invalid_count(diagnostics);

            if strcmp(mode, 'far')
                phase = exp(-1j * phys.k * observation_radius) ./ ...
                    (4 * pi * observation_radius);
                phase = phase .* exp( ...
                    1j * phys.k .* (directions * edge.point.'));
                weighted_phase = bsxfun(@times, phase, ...
                    edge.line_weight.');
                [edge_E, edge_H] = radiate_edge_block( ...
                    directions, edge.t_hat, I_fw, M_fw, ...
                    weighted_phase, phys);
            else
                [edge_E, edge_H] = radiate_edge_near_block( ...
                    directions, distance, edge.t_hat, I_fw, M_fw, ...
                    edge.line_weight, phys);
            end
            E_block = E_block + edge_E;
            H_block = H_block + edge_H;
        end
        E(rows, :) = E_block;
        H(rows, :) = H_block;
    end

    execution = struct( ...
        'method', 'analytical_half_plane_eec', ...
        'mode', mode, ...
        'target_count', target_count, ...
        'edge_count', numel(edges), ...
        'edge_point_count', sum([edges.point_count]), ...
        'target_block_size', block_size, ...
        'block_count', block_count, ...
        'regularized_entry_count', regularized_count);
end

function count = diagnostic_invalid_count(diagnostics)
    if isfield(diagnostics, 'regularized_entry_count')
        count = diagnostics.regularized_entry_count;
    elseif isfield(diagnostics, 'invalid_entry_count')
        count = diagnostics.invalid_entry_count;
    else
        count = 0;
    end
end

function [E, H] = radiate_edge_near_block( ...
        direction, distance, tangent, I_edge, M_edge, line_weight, phys)
    sx = direction{1};
    sy = direction{2};
    sz = direction{3};
    tx = tangent(:, 1).';
    ty = tangent(:, 2).';
    tz = tangent(:, 3).';
    weight = line_weight(:).';

    phase_kernel = exp(-1j .* phys.k .* distance) ./ (4 .* pi);
    G = phase_kernel ./ distance;
    G1 = -phase_kernel .* (1 + 1j .* phys.k .* distance) ./ ...
        distance .^ 2;
    G2 = phase_kernel .* (2 + 2j .* phys.k .* distance - ...
        phys.k .^ 2 .* distance .^ 2) ./ distance .^ 3;
    radial_derivative = G1 ./ distance;

    Jx = I_edge .* tx;
    Jy = I_edge .* ty;
    Jz = I_edge .* tz;
    Mx = M_edge .* tx;
    My = M_edge .* ty;
    Mz = M_edge .* tz;

    [D_Jx, D_Jy, D_Jz] = dyadic_current_components( ...
        Jx, Jy, Jz, sx, sy, sz, G, G2, radial_derivative, phys.k);
    [D_Mx, D_My, D_Mz] = dyadic_current_components( ...
        Mx, My, Mz, sx, sy, sz, G, G2, radial_derivative, phys.k);

    curl_Jx = G1 .* (sy .* Jz - sz .* Jy);
    curl_Jy = G1 .* (sz .* Jx - sx .* Jz);
    curl_Jz = G1 .* (sx .* Jy - sy .* Jx);
    curl_Mx = G1 .* (sy .* Mz - sz .* My);
    curl_My = G1 .* (sz .* Mx - sx .* Mz);
    curl_Mz = G1 .* (sx .* My - sy .* Mx);

    omega = 2 .* pi .* phys.f;
    electric_factor = -1j .* omega .* phys.mu_0;
    magnetic_factor = -1j .* omega .* phys.eps_0;
    E = [ ...
        weighted_pair_sum(electric_factor .* D_Jx - curl_Mx, weight), ...
        weighted_pair_sum(electric_factor .* D_Jy - curl_My, weight), ...
        weighted_pair_sum(electric_factor .* D_Jz - curl_Mz, weight)];
    H = [ ...
        weighted_pair_sum(curl_Jx + magnetic_factor .* D_Mx, weight), ...
        weighted_pair_sum(curl_Jy + magnetic_factor .* D_My, weight), ...
        weighted_pair_sum(curl_Jz + magnetic_factor .* D_Mz, weight)];
end

function [Dx, Dy, Dz] = dyadic_current_components( ...
        Jx, Jy, Jz, sx, sy, sz, G, G2, radial_derivative, k)
    radial_current = sx .* Jx + sy .* Jy + sz .* Jz;
    radial_x = sx .* radial_current;
    radial_y = sy .* radial_current;
    radial_z = sz .* radial_current;
    Dx = G .* Jx + (G2 .* radial_x + ...
        radial_derivative .* (Jx - radial_x)) ./ k .^ 2;
    Dy = G .* Jy + (G2 .* radial_y + ...
        radial_derivative .* (Jy - radial_y)) ./ k .^ 2;
    Dz = G .* Jz + (G2 .* radial_z + ...
        radial_derivative .* (Jz - radial_z)) ./ k .^ 2;
end

function value = weighted_pair_sum(pair_values, weight)
    value = sum(bsxfun(@times, pair_values, weight), 2);
end
function [E, H] = radiate_edge_block( ...
        direction, tangent, I_fw, M_fw, weighted_phase, phys)
    if iscell(direction)
        sx = direction{1};
        sy = direction{2};
        sz = direction{3};
    else
        sx = direction(:, 1);
        sy = direction(:, 2);
        sz = direction(:, 3);
    end
    tx = tangent(:, 1).';
    ty = tangent(:, 2).';
    tz = tangent(:, 3).';

    s_dot_t = ...
        bsxfun(@times, sx, tx) + ...
        bsxfun(@times, sy, ty) + ...
        bsxfun(@times, sz, tz);
    cross_x = bsxfun(@times, sy, tz) - bsxfun(@times, sz, ty);
    cross_y = bsxfun(@times, sz, tx) - bsxfun(@times, sx, tz);
    cross_z = bsxfun(@times, sx, ty) - bsxfun(@times, sy, tx);
    double_x = bsxfun(@times, sx, s_dot_t) - tx;
    double_y = bsxfun(@times, sy, s_dot_t) - ty;
    double_z = bsxfun(@times, sz, s_dot_t) - tz;

    electric_I = phys.eta_0_imp .* I_fw;
    magnetic_M = M_fw;
    factor = 1j * phys.k;
    E = factor .* [ ...
        sum(weighted_phase .* ...
            (double_x .* electric_I + cross_x .* magnetic_M), 2), ...
        sum(weighted_phase .* ...
            (double_y .* electric_I + cross_y .* magnetic_M), 2), ...
        sum(weighted_phase .* ...
            (double_z .* electric_I + cross_z .* magnetic_M), 2)];

    H = factor .* [ ...
        sum(weighted_phase .* ...
            (-cross_x .* I_fw + ...
                double_x .* magnetic_M ./ phys.eta_0_imp), 2), ...
        sum(weighted_phase .* ...
            (-cross_y .* I_fw + ...
                double_y .* magnetic_M ./ phys.eta_0_imp), 2), ...
        sum(weighted_phase .* ...
            (-cross_z .* I_fw + ...
                double_z .* magnetic_M ./ phys.eta_0_imp), 2)];
end

function [direction, distance] = target_directions(targets, sources)
    dx = bsxfun(@minus, targets(:, 1), sources(:, 1).');
    dy = bsxfun(@minus, targets(:, 2), sources(:, 2).');
    dz = bsxfun(@minus, targets(:, 3), sources(:, 3).');
    distance = sqrt(dx .^ 2 + dy .^ 2 + dz .^ 2);
    distance = max(distance, eps);
    direction = {dx ./ distance, dy ./ distance, dz ./ distance};
end

function block_size = choose_target_block_size(edges, settings)
    source_count = max(1, sum([edges.point_count]));
    bytes_per_pair = 30 * 16;
    available = settings.eec_block_memory_mb * 1024 ^ 2;
    block_size = floor(available / (bytes_per_pair * source_count));
    block_size = max(1, min(settings.eec_target_block_max, block_size));
end

function value = ensure_n_by_3(value, name)
    if isvector(value) && numel(value) == 3
        value = value(:).';
    end
    if ~isnumeric(value) || size(value, 2) ~= 3
        error('%s must be an Nx3 numeric array.', name);
    end
end

function rows = normalize_rows(rows)
    if iscell(rows)
        lengths = sqrt(rows{1} .^ 2 + rows{2} .^ 2 + rows{3} .^ 2);
        rows = [rows{1} ./ lengths, rows{2} ./ lengths, ...
            rows{3} ./ lengths];
        return;
    end
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD propagation direction has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
end
