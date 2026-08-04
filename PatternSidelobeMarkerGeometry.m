function geometry = PatternSidelobeMarkerGeometry( ...
        peak_theta_deg, direction, theta_limits, gap_deg, length_deg)
%PATTERNSIDELOBEMARKERGEOMETRY Build an outward one-sided marker segment.

    if ~isscalar(peak_theta_deg) || ~isfinite(peak_theta_deg)
        error('peak_theta_deg must be a finite scalar.');
    end
    if ~isscalar(direction) || ~ismember(direction, [-1, 1])
        error('direction must be -1 for left or +1 for right.');
    end
    theta_limits = double(theta_limits(:).');
    if numel(theta_limits) ~= 2 || any(~isfinite(theta_limits)) || ...
            theta_limits(2) <= theta_limits(1)
        error('theta_limits must contain two increasing finite values.');
    end
    if ~isscalar(gap_deg) || ~isfinite(gap_deg) || gap_deg < 0 || ...
            ~isscalar(length_deg) || ~isfinite(length_deg) || ...
            length_deg < 0
        error('Marker gap and length must be finite and nonnegative.');
    end

    marker_start = peak_theta_deg + direction * gap_deg;
    marker_end = marker_start + direction * length_deg;
    marker_start = min(max(marker_start, theta_limits(1)), ...
        theta_limits(2));
    marker_end = min(max(marker_end, theta_limits(1)), ...
        theta_limits(2));

    geometry = struct();
    geometry.peak_theta_deg = peak_theta_deg;
    geometry.direction = direction;
    geometry.x_data = [marker_start marker_end];
    geometry.outer_theta_deg = marker_end;
    geometry.visible_length_deg = abs(marker_end - marker_start);
end
