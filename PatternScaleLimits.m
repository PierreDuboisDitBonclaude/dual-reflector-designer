function [limits, details] = PatternScaleLimits(values, lower_percentile, ...
        add_peak_headroom)
%PATTERNSCALELIMITS Robust one-sided limits for far-field pattern plots.
%
%   The lower limit starts at the requested empirical percentile and is
%   rounded down to a readable 1-2-5 tick boundary. If ADD_PEAK_HEADROOM is
%   true, the upper display limit is floor(maximum) + 2 dB. Thus peaks from
%   45.00 through 45.99 use 47 dB as the upper display boundary. Data are
%   not modified or clipped.

    if nargin < 2 || isempty(lower_percentile)
        lower_percentile = 1;
    end
    if nargin < 3 || isempty(add_peak_headroom)
        add_peak_headroom = false;
    end
    if ~isscalar(lower_percentile) || ~isfinite(lower_percentile) || ...
            lower_percentile < 0 || lower_percentile >= 100
        error('Lower percentile clipping must be in the range [0, 100).');
    end

    values = values(:);
    values = values(isfinite(values));
    if isempty(values)
        error('At least one finite magnitude value is required.');
    end

    values = sort(values);
    value_count = numel(values);
    position = 1 + (value_count - 1) * lower_percentile / 100;
    lower_index = floor(position);
    upper_index = ceil(position);
    fraction = position - lower_index;
    quantile_value = values(lower_index) + fraction * ...
        (values(upper_index) - values(lower_index));
    maximum_value = values(end);
    if add_peak_headroom
        display_maximum = floor(maximum_value) + 2;
    else
        display_maximum = maximum_value;
    end

    raw_span = display_maximum - quantile_value;
    if raw_span <= 0
        tick_step = nice_scale_step(max(1, abs(maximum_value)) / 10);
    else
        tick_step = nice_scale_step(raw_span / 7);
    end
    display_minimum = floor(quantile_value / tick_step) * tick_step;
    if display_minimum >= display_maximum
        display_minimum = display_maximum - tick_step;
    end

    limits = [display_minimum display_maximum];
    details = struct( ...
        'lower_percentile', lower_percentile, ...
        'quantile_value', quantile_value, ...
        'display_minimum', display_minimum, ...
        'display_maximum', display_maximum, ...
        'maximum_value', maximum_value, ...
        'tick_step', tick_step, ...
        'sample_count', value_count);
end

function step = nice_scale_step(raw_step)
    if ~isfinite(raw_step) || raw_step <= 0
        step = 1;
        return;
    end

    exponent = floor(log10(raw_step));
    scale = 10 ^ exponent;
    fraction = raw_step / scale;
    candidates = [1 2 5 10];
    candidate_index = find(candidates >= fraction, 1, 'first');
    step = candidates(candidate_index) * scale;
end
