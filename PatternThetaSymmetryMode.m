function [mode, tolerance] = PatternThetaSymmetryMode(theta_deg, enabled)
%PATTERNTHETASYMMETRYMODE Classify a theta grid for optional mirroring.

if nargin < 2
    enabled = true;
end

theta_deg = theta_deg(:);
theta_deg = theta_deg(isfinite(theta_deg));
mode = 'none';
scale = max([abs(theta_deg); 1]);
tolerance = max(1e-9, 64 * eps(scale));
if ~enabled || isempty(theta_deg)
    return;
end

has_negative = any(theta_deg < -tolerance);
has_positive = any(theta_deg > tolerance);
if has_positive && ~has_negative
    mode = 'positive';
elseif has_negative && ~has_positive
    mode = 'negative';
end
end
