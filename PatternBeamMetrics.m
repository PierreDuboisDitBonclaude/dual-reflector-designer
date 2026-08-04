function metrics = PatternBeamMetrics(theta_deg, magnitude_db, beam_drop_db)
%PATTERNBEAMMETRICS Measure beam width and adjacent first sidelobes.
%
%   The global finite maximum defines the main-beam peak. Beam width is
%   measured at beam_drop_db below that peak using linear interpolation
%   between the original theta samples. A first sidelobe is accepted only
%   after a local minimum and a following local maximum on that side.

    if nargin < 3
        beam_drop_db = 3;
    end
    require_positive_scalar(beam_drop_db, 'beam_drop_db');
    theta_deg = theta_deg(:);
    magnitude_db = magnitude_db(:);
    if numel(theta_deg) ~= numel(magnitude_db)
        error('theta_deg and magnitude_db must have equal lengths.');
    end

    finite = isfinite(theta_deg) & isfinite(magnitude_db);
    theta_deg = theta_deg(finite);
    magnitude_db = magnitude_db(finite);
    if isempty(theta_deg)
        metrics = empty_metrics(beam_drop_db);
        return;
    end

    [theta_deg, order] = sort(theta_deg);
    magnitude_db = magnitude_db(order);
    [theta_deg, unique_indices] = unique(theta_deg, 'stable');
    magnitude_db = magnitude_db(unique_indices);
    if numel(theta_deg) < 3
        metrics = empty_metrics(beam_drop_db);
        return;
    end

    [peak_db, peak_index] = max(magnitude_db);
    peak_theta_deg = theta_deg(peak_index);
    target_db = peak_db - beam_drop_db;
    left_crossing = crossing_left( ...
        theta_deg, magnitude_db, peak_index, target_db);
    right_crossing = crossing_right( ...
        theta_deg, magnitude_db, peak_index, target_db);

    metrics = empty_metrics(beam_drop_db);
    metrics.valid = true;
    metrics.peak_index = peak_index;
    metrics.peak_theta_deg = peak_theta_deg;
    metrics.peak_db = peak_db;
    metrics.beam_target_db = target_db;
    metrics.beam_left_theta_deg = left_crossing;
    metrics.beam_right_theta_deg = right_crossing;
    metrics.beam_width_available = ...
        isfinite(left_crossing) && isfinite(right_crossing);
    if metrics.beam_width_available
        metrics.beam_width_deg = right_crossing - left_crossing;
    end

    [minimum_indices, maximum_indices] = local_extrema(magnitude_db);
    metrics.left_sidelobe = first_sidelobe( ...
        theta_deg, magnitude_db, peak_index, minimum_indices, ...
        maximum_indices, -1, peak_db);
    metrics.right_sidelobe = first_sidelobe( ...
        theta_deg, magnitude_db, peak_index, minimum_indices, ...
        maximum_indices, 1, peak_db);
end

function crossing = crossing_left(theta, value, peak_index, target)
    crossing = NaN;
    for index = peak_index - 1:-1:1
        if brackets_target(value(index), value(index + 1), target)
            crossing = interpolate_crossing( ...
                theta(index), value(index), ...
                theta(index + 1), value(index + 1), target);
            return;
        end
    end
end

function crossing = crossing_right(theta, value, peak_index, target)
    crossing = NaN;
    for index = peak_index:numel(theta) - 1
        if brackets_target(value(index), value(index + 1), target)
            crossing = interpolate_crossing( ...
                theta(index), value(index), ...
                theta(index + 1), value(index + 1), target);
            return;
        end
    end
end

function value = brackets_target(first, second, target)
    value = (first - target) * (second - target) <= 0 && ...
        first ~= second;
end

function theta = interpolate_crossing( ...
        theta_first, value_first, theta_second, value_second, target)
    fraction = (target - value_first) / (value_second - value_first);
    fraction = min(max(fraction, 0), 1);
    theta = theta_first + fraction * (theta_second - theta_first);
end

function [minimum_indices, maximum_indices] = local_extrema(value)
    previous = value(1:end - 2);
    current = value(2:end - 1);
    following = value(3:end);
    maximum_mask = (current >= previous & current > following) | ...
        (current > previous & current >= following);
    minimum_mask = (current <= previous & current < following) | ...
        (current < previous & current <= following);
    maximum_indices = find(maximum_mask) + 1;
    minimum_indices = find(minimum_mask) + 1;
end

function sidelobe = first_sidelobe( ...
        theta, value, peak_index, minimum_indices, maximum_indices, ...
        direction, peak_db)
    sidelobe = empty_sidelobe();
    if direction < 0
        first_minimum = find(minimum_indices < peak_index, 1, 'last');
        if isempty(first_minimum)
            return;
        end
        minimum_index = minimum_indices(first_minimum);
        first_maximum = find(maximum_indices < minimum_index, 1, 'last');
    else
        first_minimum = find(minimum_indices > peak_index, 1, 'first');
        if isempty(first_minimum)
            return;
        end
        minimum_index = minimum_indices(first_minimum);
        first_maximum = find(maximum_indices > minimum_index, 1, 'first');
    end
    if isempty(first_maximum)
        return;
    end
    maximum_index = maximum_indices(first_maximum);
    sidelobe.exists = true;
    sidelobe.index = maximum_index;
    sidelobe.theta_deg = theta(maximum_index);
    sidelobe.value_db = value(maximum_index);
    sidelobe.suppression_db = peak_db - value(maximum_index);
end

function metrics = empty_metrics(beam_drop_db)
    metrics = struct( ...
        'valid', false, ...
        'peak_index', NaN, ...
        'peak_theta_deg', NaN, ...
        'peak_db', NaN, ...
        'beam_drop_db', beam_drop_db, ...
        'beam_target_db', NaN, ...
        'beam_width_available', false, ...
        'beam_left_theta_deg', NaN, ...
        'beam_right_theta_deg', NaN, ...
        'beam_width_deg', NaN, ...
        'left_sidelobe', empty_sidelobe(), ...
        'right_sidelobe', empty_sidelobe());
end

function sidelobe = empty_sidelobe()
    sidelobe = struct( ...
        'exists', false, ...
        'index', NaN, ...
        'theta_deg', NaN, ...
        'value_db', NaN, ...
        'suppression_db', NaN);
end

function require_positive_scalar(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('%s must be a positive finite scalar.', name);
    end
end
