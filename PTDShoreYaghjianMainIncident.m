function incident = PTDShoreYaghjianMainIncident( ...
        edges, ranges, E, H, edge_points, source_points, settings, ...
        feed_polarization, source_path_length, eta_0)
%PTDSHOREYAGHJIANMAININCIDENT Local plane-wave direction on Main edges.
%
%   Shore and Yaghjian treat the incident field locally as a plane wave.
%   For the extended Sub-reflector source, its propagation direction is
%   reconstructed independently from the real time-average Poynting vector
%
%       S = 0.5 * real(E x conj(H)).
%
%   If the local energy flux vanishes numerically, the vector from the
%   source-point centroid to the Main edge is used as a geometric fallback.

    if nargin < 7 || isempty(settings)
        settings = struct( ...
            'main_incident_direction', 'poynting', ...
            'shore_main_polarization_convention', 'project');
    end
    if nargin < 8 || isempty(feed_polarization)
        feed_polarization = '';
    end
    if nargin < 9
        source_path_length = [];
    end
    if nargin < 10 || isempty(eta_0)
        eta_0 = 376.730313668;
    end
    source_center = mean(source_points, 1);
    fallback = normalize_rows(bsxfun(@minus, edge_points, source_center));
    invalid = false(size(edge_points, 1), 1);
    if strcmp(settings.main_incident_direction, 'stationary_path')
        propagation_direction = stationary_path_direction( ...
            edge_points, source_points, source_path_length);
    elseif strcmp(settings.main_incident_direction, 'geometric')
        propagation_direction = fallback;
    else
        poynting = 0.5 .* real(cross_rows(E, conj(H)));
        magnitude = sqrt(sum(poynting .^ 2, 2));
        threshold = 1e-12 .* max(1, max(magnitude));
        invalid = ~isfinite(magnitude) | magnitude <= threshold;
        propagation_direction = poynting;
        propagation_direction(invalid, :) = fallback(invalid, :);
        propagation_direction = normalize_rows(propagation_direction);
    end
    direction_to_source = -propagation_direction;
    [E, H] = reduce_to_local_plane_wave( ...
        E, H, propagation_direction, eta_0, ...
        settings.shore_main_plane_wave_projection);
    [E, H] = convert_incident_polarization_convention( ...
        E, H, edge_points, settings, feed_polarization);

    incident = cell(numel(edges), 1);
    for edge_index = 1:numel(edges)
        rows_for_edge = ranges(edge_index, 1):ranges(edge_index, 2);
        incident{edge_index} = struct( ...
            'E_xyz', E(rows_for_edge, :), ...
            'H_xyz', H(rows_for_edge, :), ...
            'direction', propagation_direction(rows_for_edge, :), ...
            'direction_to_source', ...
                direction_to_source(rows_for_edge, :), ...
            'propagation_direction', ...
                propagation_direction(rows_for_edge, :), ...
            'direction_method', settings.main_incident_direction, ...
            'poynting_fallback_count', nnz(invalid(rows_for_edge)));
    end
end

function [E, H] = reduce_to_local_plane_wave(E, H, direction, eta_0, mode)
    mode = lower(strtrim(char(mode)));
    if strcmp(mode, 'raw')
        return;
    end
    E_transverse = E - sum(E .* direction, 2) .* direction;
    H_transverse = H - sum(H .* direction, 2) .* direction;
    if strcmp(mode, 'transverse')
        E = E_transverse;
        H = H_transverse;
    elseif strcmp(mode, 'from_h')
        H = H_transverse;
        E = -eta_0 .* cross_rows(direction, H);
    elseif strcmp(mode, 'from_e')
        E = E_transverse;
        H = cross_rows(direction, E) ./ eta_0;
    else
        E_from_h = -eta_0 .* cross_rows(direction, H_transverse);
        E = 0.5 .* (E_transverse + E_from_h);
        H = cross_rows(direction, E) ./ eta_0;
    end
end

function [E, H] = convert_incident_polarization_convention( ...
        E, H, points, settings, feed_polarization)
    if ~strcmp(settings.shore_main_polarization_convention, ...
            'opposite_circular')
        return;
    end
    feed_polarization = lower(strtrim(char(feed_polarization)));
    if ~any(strcmp(feed_polarization, {'rhcp', 'lhcp'}))
        return;
    end
    azimuth = atan2(points(:, 2), points(:, 1));
    e_phi = [-sin(azimuth), cos(azimuth), zeros(size(azimuth))];
    phase = exp(2j .* azimuth);
    E = phase .* (E - 2 .* sum(E .* e_phi, 2) .* e_phi);
    H = -phase .* (H - 2 .* sum(H .* e_phi, 2) .* e_phi);
end

function direction = stationary_path_direction( ...
        edge_points, source_points, source_path_length)
    source_path_length = source_path_length(:);
    if numel(source_path_length) ~= size(source_points, 1) || ...
            any(~isfinite(source_path_length))
        error(['stationary_path requires one finite Feed-to-Sub path ', ...
            'length per source point.']);
    end
    direction = zeros(size(edge_points));
    for target_index = 1:size(edge_points, 1)
        displacement = bsxfun(@minus, ...
            edge_points(target_index, :), source_points);
        distance = sqrt(sum(displacement .^ 2, 2));
        optical_path = source_path_length + distance;
        [~, source_index] = min(optical_path);
        direction(target_index, :) = displacement(source_index, :) ./ ...
            distance(source_index);
    end
    direction = normalize_rows(direction);
end

function rows = normalize_rows(rows)
    magnitude = sqrt(sum(rows .^ 2, 2));
    if any(~isfinite(magnitude) | magnitude <= 0)
        error('A Shore-Yaghjian incidence direction has zero length.');
    end
    rows = bsxfun(@rdivide, rows, magnitude);
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end


