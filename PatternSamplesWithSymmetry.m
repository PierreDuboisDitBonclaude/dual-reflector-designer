function [theta_out, value_out, details] = PatternSamplesWithSymmetry( ...
        theta_deg, values, enabled, break_gap)
%PATTERNSAMPLESWITHSYMMETRY Mirror only genuinely one-sided theta grids.

if nargin < 3
    enabled = true;
end
if nargin < 4
    break_gap = true;
end

theta_out = theta_deg(:);
value_out = values(:);
if numel(theta_out) ~= numel(value_out)
    error('Theta and pattern values must contain the same number of samples.');
end

[mode, tolerance] = PatternThetaSymmetryMode(theta_out, enabled);
details = struct('applied', false, 'mode', mode, ...
    'inserted_gap', false, 'tolerance_deg', tolerance);
if strcmp(mode, 'none') || isempty(theta_out)
    return;
end

[theta_sorted, order] = sort(theta_out);
value_sorted = value_out(order);
touches_zero = any(abs(theta_sorted) <= tolerance);

if strcmp(mode, 'positive')
    mirror_indices = find(theta_sorted > tolerance);
    mirrored_theta = -flipud(theta_sorted(mirror_indices));
    mirrored_value = flipud(value_sorted(mirror_indices));
    if break_gap && ~touches_zero
        theta_out = [mirrored_theta; NaN; theta_sorted];
        value_out = [mirrored_value; NaN; value_sorted];
        details.inserted_gap = true;
    else
        theta_out = [mirrored_theta; theta_sorted];
        value_out = [mirrored_value; value_sorted];
    end
else
    mirror_indices = find(theta_sorted < -tolerance);
    mirrored_theta = -flipud(theta_sorted(mirror_indices));
    mirrored_value = flipud(value_sorted(mirror_indices));
    if break_gap && ~touches_zero
        theta_out = [theta_sorted; NaN; mirrored_theta];
        value_out = [value_sorted; NaN; mirrored_value];
        details.inserted_gap = true;
    else
        theta_out = [theta_sorted; mirrored_theta];
        value_out = [value_sorted; mirrored_value];
    end
end
details.applied = true;
end
