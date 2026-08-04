function [major_ticks, minor_ticks, labels, major_step, minor_step] = ...
        DRDDecimalTicks(limits, pixel_length, orientation)
%DRDDECIMALTICKS Select readable ticks from the DRD decimal interval ladder.

    if nargin < 3 || isempty(orientation)
        orientation = 'horizontal';
    end

    limits = double(limits(:).');
    pixel_length = double(pixel_length);
    if numel(limits) ~= 2 || ~all(isfinite(limits)) || ...
            limits(2) <= limits(1) || ~isfinite(pixel_length) || ...
            pixel_length <= 0
        major_ticks = limits;
        minor_ticks = [];
        labels = tick_labels(major_ticks, 1);
        major_step = 1;
        minor_step = NaN;
        return;
    end

    candidates = decimal_ladder();
    span = limits(2) - limits(1);
    if strcmpi(orientation, 'vertical')
        target_pixels = 38;
        minimum_pixels = 27;
        maximum_pixels = 72;
        minimum_intervals = 4;
        maximum_intervals = 28;
        minor_target_pixels = 7;
        minor_minimum_pixels = 4;
    else
        target_pixels = 78;
        minimum_pixels = 58;
        maximum_pixels = 125;
        minimum_intervals = 4;
        maximum_intervals = 20;
        minor_target_pixels = 17;
        minor_minimum_pixels = 8;
    end

    score = inf(size(candidates));
    for index = 1:numel(candidates)
        step = candidates(index);
        interval_count = span / step;
        spacing = pixel_length / interval_count;
        value = abs(log(max(spacing, eps) / target_pixels));
        if spacing < minimum_pixels
            value = value + 8 * (minimum_pixels - spacing) / minimum_pixels;
        elseif spacing > maximum_pixels
            value = value + 2 * (spacing - maximum_pixels) / maximum_pixels;
        end
        if interval_count < minimum_intervals
            value = value + 3 * (minimum_intervals - interval_count);
        elseif interval_count > maximum_intervals
            value = value + 5 * ...
                (interval_count - maximum_intervals) / maximum_intervals;
        end
        score(index) = value;
    end
    [~, best_index] = min(score);
    major_step = candidates(best_index);
    major_ticks = ticks_for_step(limits, major_step);

    if numel(major_ticks) < 2
        smaller = candidates(candidates < major_step);
        while numel(major_ticks) < 2 && ~isempty(smaller)
            major_step = smaller(end);
            smaller(end) = [];
            major_ticks = ticks_for_step(limits, major_step);
        end
    end

    minor_step = NaN;
    minor_score = inf;
    smaller = candidates(candidates < major_step);
    for index = 1:numel(smaller)
        candidate = smaller(index);
        ratio = major_step / candidate;
        spacing = pixel_length * candidate / span;
        if ratio < 1.9 || ratio > 5.1 || spacing < minor_minimum_pixels
            continue;
        end
        value = abs(log(max(spacing, eps) / minor_target_pixels));
        if value < minor_score
            minor_score = value;
            minor_step = candidate;
        end
    end

    if isfinite(minor_step)
        minor_ticks = ticks_for_step(limits, minor_step);
        tolerance = 1e-10 * max(1, max(abs([limits major_ticks])));
        keep = true(size(minor_ticks));
        for index = 1:numel(major_ticks)
            keep = keep & abs(minor_ticks - major_ticks(index)) > tolerance;
        end
        minor_ticks = minor_ticks(keep);
    else
        minor_ticks = [];
    end
    labels = tick_labels(major_ticks, major_step);
end

function candidates = decimal_ladder()
    candidates = [];
    for exponent = -12:12
        if exponent <= 0
            multipliers = [1 5];
        else
            multipliers = [1 2 5];
        end
        candidates = [candidates multipliers * 10 ^ exponent]; %#ok<AGROW>
    end
    candidates = unique(candidates);
end

function ticks = ticks_for_step(limits, step)
    tolerance = 1e-11 * max(1, max(abs(limits)) / max(step, eps));
    first_index = ceil(limits(1) / step - tolerance);
    last_index = floor(limits(2) / step + tolerance);
    if last_index < first_index
        ticks = [];
        return;
    end
    ticks = (first_index:last_index) * step;
    ticks(abs(ticks) < 1e-12 * max(1, step)) = 0;
end

function labels = tick_labels(ticks, step)
    if step >= 1
        decimal_places = 0;
    else
        decimal_places = max(0, ceil(-log10(step) - 1e-12));
    end
    format_text = sprintf('%%.%df', decimal_places);
    labels = cell(size(ticks));
    for index = 1:numel(ticks)
        value = ticks(index);
        if abs(value) < 0.5 * 10 ^ (-decimal_places)
            value = 0;
        end
        labels{index} = sprintf(format_text, value);
    end
end
