function incident = PTDFeedEdgeIncident(model, edges, settings)
%PTDFEEDEDGEINCIDENT Evaluate the Gaussian feed field on Sub edge points.

    if nargin < 3 || isempty(settings)
        settings = PTDSettings(model);
    end
    if ~isstruct(model) || ~isfield(model, 'feed') || ...
            ~isfield(model, 'phys')
        error('PTDFeedEdgeIncident requires model.feed and model.phys.');
    end
    feed = model.feed;
    feed_position = feed.position(:).';
    incident = cell(numel(edges), 1);

    for edge_index = 1:numel(edges)
        edge = edges(edge_index);
        ray_vector = bsxfun(@minus, edge.point, feed_position);
        ray_length = sqrt(sum(abs(ray_vector) .^ 2, 2));
        geometric_direction = bsxfun(@rdivide, ray_vector, ray_length);
        theta = acos(max(-1, min(1, geometric_direction(:, 3))));
        phi = atan2(geometric_direction(:, 2), geometric_direction(:, 1));
        ray_points = [ray_length, theta, phi];
        gaussian = gaussian_beam(feed, ray_points, model.phys, 'source');
        complex_poynting = cross_rows(gaussian.E_xyz, conj(gaussian.H_xyz));
        poynting = 0.5 .* real(complex_poynting);
        poynting_magnitude = sqrt(sum(poynting .^ 2, 2));
        poynting_floor = 100 .* eps .* max(1, max(poynting_magnitude));
        poynting_direction = geometric_direction;
        valid = isfinite(poynting_magnitude) & ...
            poynting_magnitude > poynting_floor;
        poynting_direction(valid, :) = bsxfun(@rdivide, ...
            poynting(valid, :), poynting_magnitude(valid));
        if strcmp(settings.sub_incident_direction, 'poynting')
            direction = poynting_direction;
        else
            direction = geometric_direction;
        end

        incident{edge_index} = struct( ...
            'E_xyz', gaussian.E_xyz, ...
            'H_xyz', gaussian.H_xyz, ...
            'direction', direction, ...
            'direction_mode', settings.sub_incident_direction, ...
            'geometric_direction', geometric_direction, ...
            'poynting_direction', poynting_direction, ...
            'poynting_magnitude', poynting_magnitude, ...
            'poynting_fallback_count', nnz(~valid), ...
            'ray_length', ray_length);
    end
end

function c = cross_rows(a, b)
    c = [ ...
        a(:, 2) .* b(:, 3) - a(:, 3) .* b(:, 2), ...
        a(:, 3) .* b(:, 1) - a(:, 1) .* b(:, 3), ...
        a(:, 1) .* b(:, 2) - a(:, 2) .* b(:, 1)];
end
