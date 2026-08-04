function incident = PTDShoreYaghjianFeedIncident(model, edges, settings)
%PTDSHOREYAGHJIANFEEDINCIDENT Feed field and local plane-wave direction.
%
%   Shore and Yaghjian define the incident ray by the vector from the
%   differential rim element back towards the source. For their focal
%   far-field illumination this is the geometric edge-to-feed ray. For
%   the Gaussian near field used by this project, the local plane-wave
%   propagation direction is obtained from the time-average energy flux
%
%       S = 0.5 * real(E x conj(H)).
%
%   This is the direct electromagnetic extension of the public plane-wave
%   construction; no external software incidence convention is used.

    if ~isstruct(model) || ~isfield(model, 'feed') || ...
            ~isfield(model, 'phys')
        error('Feed-edge evaluation requires model.feed and model.phys.');
    end
    if nargin < 3 || isempty(settings)
        settings = PTDSettings(model);
    end
    physical_feed = model.feed;
    coefficient_feed = physical_feed;
    if strcmp(settings.shore_feed_polarization_convention, ...
            'opposite_circular')
        coefficient_feed.polarization = opposite_circular_polarization( ...
            coefficient_feed.polarization);
    end
    feed_position = physical_feed.position(:).';
    incident = cell(numel(edges), 1);

    for edge_index = 1:numel(edges)
        edge = edges(edge_index);
        propagation_vector = bsxfun(@minus, edge.point, feed_position);
        ray_length = sqrt(sum(propagation_vector .^ 2, 2));
        propagation_direction = bsxfun(@rdivide, ...
            propagation_vector, ray_length);
        theta = acos(max(-1, min(1, propagation_direction(:, 3))));
        phi = atan2(propagation_direction(:, 2), ...
            propagation_direction(:, 1));
        ray_points = [ray_length, theta, phi];
        field = gaussian_beam( ...
            coefficient_feed, ray_points, model.phys, 'source');
        invalid = false(size(ray_length));
        if strcmp(settings.sub_incident_direction, 'poynting')
            direction_field = field;
            if strcmp(settings.shore_feed_polarization_convention, ...
                    'opposite_circular')
                direction_field = gaussian_beam( ...
                    physical_feed, ray_points, model.phys, 'source');
            end
            poynting = 0.5 .* real(cross_rows( ...
                direction_field.E_xyz, conj(direction_field.H_xyz)));
            poynting_length = sqrt(sum(poynting .^ 2, 2));
            threshold = 1e-12 .* max(1, max(poynting_length));
            invalid = ~isfinite(poynting_length) | ...
                poynting_length <= threshold;
            poynting(invalid, :) = propagation_direction(invalid, :);
            propagation_direction = normalize_rows(poynting);
        end
        direction_to_source = -propagation_direction;
        [field.E_xyz, field.H_xyz] = reduce_to_local_plane_wave( ...
            field.E_xyz, field.H_xyz, propagation_direction, ...
            model.phys.eta_0_imp, ...
            settings.shore_sub_plane_wave_projection);

        incident{edge_index} = struct( ...
            'E_xyz', field.E_xyz, ...
            'H_xyz', field.H_xyz, ...
            'direction', propagation_direction, ...
            'direction_to_source', direction_to_source, ...
            'propagation_direction', propagation_direction, ...
            'direction_method', settings.sub_incident_direction, ...
            'poynting_fallback_count', nnz(invalid), ...
            'ray_length', ray_length);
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
    elseif strcmp(mode, 'balanced')
        E_from_h = -eta_0 .* cross_rows(direction, H_transverse);
        E = 0.5 .* (E_transverse + E_from_h);
        H = cross_rows(direction, E) ./ eta_0;
    else
        error('Unknown Sub local plane-wave projection: %s.', mode);
    end
end

function polarization = opposite_circular_polarization(polarization)
    polarization = lower(strtrim(char(polarization)));
    if strcmp(polarization, 'rhcp')
        polarization = 'lhcp';
    elseif strcmp(polarization, 'lhcp')
        polarization = 'rhcp';
    end
end

function rows = normalize_rows(rows)
    magnitude = sqrt(sum(rows .^ 2, 2));
    if any(~isfinite(magnitude) | magnitude <= 0)
        error('A Shore-Yaghjian feed direction has zero length.');
    end
    rows = bsxfun(@rdivide, rows, magnitude);
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
