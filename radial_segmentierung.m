function result = radial_segmentierung(diameter, radial_parts, center_segments, make_plot, output_file, show_summary, segment_count_override, aperture_inner_radius)
%RADIAL_SEGMENTIERUNG Compute symmetric radial segmentation of a reflector.
%
%   result = radial_segmentierung(diameter, radial_parts)
%   result = radial_segmentierung(diameter, radial_parts, center_segments)
%   result = radial_segmentierung(diameter, radial_parts, center_segments, make_plot)
%   result = radial_segmentierung(diameter, radial_parts, center_segments, make_plot, output_file)
%   result = radial_segmentierung(diameter, radial_parts, center_segments, make_plot, output_file, show_summary)
%   result = radial_segmentierung(..., segment_count_override)
%   result = radial_segmentierung(..., segment_count_override, aperture_inner_radius)
%
%   Example:
%       result = radial_segmentierung(5, 5, 4, true, 'segmentierung_5m_5teile.png');
%
%   Default rule:
%       - radial_parts counts the center disk as part 1.
%       - All radial steps are equal.
%       - Every segment in one ring has the same area.
%       - With aperture_inner_radius = 0, all segment areas are exactly
%         equal for this construction.
%       - x/y-axis symmetry is present when center_segments is a multiple of 4.
%
%   With aperture_inner_radius > 0, the same legacy azimuth sequence
%   N_phi(k) = center_segments * (2*k - 1) is retained. The resulting
%   annular patches are no longer exactly equal in area.
%
%   When segment_count_override is supplied, the radial boundaries remain
%   equidistant but the supplied azimuth count is used for every ring.
%   Equal patch areas and fourfold symmetry are then not guaranteed.

    if nargin < 3 || isempty(center_segments)
        center_segments = 4;
    end

    if nargin < 4 || isempty(make_plot)
        make_plot = false;
    end

    if nargin < 5 || isempty(output_file)
        output_file = '';
    end

    if nargin < 6 || isempty(show_summary)
        show_summary = true;
    end

    if nargin < 7
        segment_count_override = [];
    end
    if nargin < 8 || isempty(aperture_inner_radius)
        aperture_inner_radius = 0;
    end

    validate_inputs(diameter, radial_parts, center_segments, ...
        aperture_inner_radius);

    % #####################################################################
    % # WICHTIGER RECHENTEIL: radiale Segmentierung
    % #
    % # Herleitung:
    % # Bei gleicher radialer Schrittweite s liegt Teil k zwischen
    % # r_in = (k-1)*s und r_out = k*s.
    % #
    % # Die Flaeche dieses Rings ist:
    % #   A_k = pi * ((k*s)^2 - ((k-1)*s)^2)
    % #       = pi * s^2 * (k^2 - (k-1)^2)
    % #       = pi * s^2 * (2*k - 1)
    % #
    % # Das Mittelstueck hat A_1 = pi*s^2. Wenn es in N0 Segmente
    % # geteilt wird, ist die Zielflaeche je Segment:
    % #   A_segment = pi*s^2 / N0
    % #
    % # Fuer eine geschlossene Kreisscheibe muss Ring k fuer exakt gleiche
    % # Segmentflaechen
    % # in N0 * (2*k - 1) Segmente geteilt werden.
    % #
    % # Fuer N0 = 4 entsteht also:
    % #   4, 12, 20, 28, 36, 44, ...
    % #
    % # Fuer gleiche Flaechen darf N0 eine beliebige positive ganze Zahl
    % # sein. Ist N0 ein Vielfaches von 4, bleiben alle Ringe zusaetzlich
    % # symmetrisch zur x- und y-Achse.
    % #
    % # Bei einer inneren Aperturgrenze wird diese historische Folge
    % # bewusst beibehalten. Wegen des zusaetzlichen Innenradius sind die
    % # Patchflaechen dann nicht mehr ringuebergreifend identisch.
    % # Ein externer Override kann diese azimutalen Zahlen ersetzen.
    % #####################################################################

    outer_radius = diameter / 2;
    radial_step = (outer_radius - aperture_inner_radius) / radial_parts;
    part_index = (1:radial_parts).';

    inner_radius = aperture_inner_radius + ...
        (part_index - 1) * radial_step;
    outer_radius_each = aperture_inner_radius + part_index * radial_step;
    ring_area = pi .* (outer_radius_each .^ 2 - inner_radius .^ 2);

    if isempty(segment_count_override)
        segment_count = center_segments .* (2 * part_index - 1);
        phi_count_rule = 'legacy_equal_area';
    else
        segment_count = segment_count_override(:);
        validate_segment_count_override(segment_count, radial_parts);
        phi_count_rule = 'external_override';
    end
    segment_area_by_ring = ring_area ./ segment_count;
    segment_area = segment_area_by_ring(1);
    segment_angle_deg = 360 ./ segment_count;
    segment_angle_rad = 2 * pi ./ segment_count;
    relative_error = (segment_area_by_ring - segment_area) ./ segment_area;
    has_xy_axis_symmetry = all(mod(segment_count, 4) == 0);

    % #####################################################################
    % # ENDE WICHTIGER RECHENTEIL
    % #####################################################################

    result = struct();
    result.diameter = diameter;
    result.outer_radius = diameter / 2;
    result.aperture_inner_radius = aperture_inner_radius;
    result.radial_parts = radial_parts;
    result.radial_step = radial_step;
    result.center_segments = center_segments;
    result.phi_count_rule = phi_count_rule;
    result.target_segment_area = segment_area;
    result.part_index = part_index;
    result.inner_radius = inner_radius;
    result.outer_radius_each = outer_radius_each;
    result.ring_area = ring_area;
    result.segment_count = segment_count;
    result.segment_area = segment_area;
    result.segment_area_by_ring = segment_area_by_ring;
    result.segment_angle_deg = segment_angle_deg;
    result.segment_angle_rad = segment_angle_rad;
    result.relative_error = relative_error;
    result.total_segments = sum(segment_count);
    result.has_xy_axis_symmetry = has_xy_axis_symmetry;

    % Canonical ring-wise segmentation vectors used by later calculations.
    result.ring_number = part_index;
    result.rho_min = inner_radius;
    result.rho_max = outer_radius_each;
    result.delta_phi = segment_angle_rad;

    if show_summary
        print_summary(result);
    end

    if make_plot
        plot_segmentation(result, output_file);
    end
end

function validate_segment_count_override(segment_count, radial_parts)
    if ~isnumeric(segment_count) || numel(segment_count) ~= radial_parts || ...
            any(~isfinite(segment_count)) || any(segment_count < 1) || ...
            any(segment_count ~= round(segment_count))
        error(['segment_count_override must contain one positive integer ', ...
            'for every radial part.']);
    end
end

function validate_inputs(diameter, radial_parts, center_segments, ...
        aperture_inner_radius)
    if ~isnumeric(diameter) || ~isscalar(diameter) || ~isfinite(diameter) || diameter <= 0
        error('diameter must be a positive finite number.');
    end

    if ~isnumeric(radial_parts) || ~isscalar(radial_parts) || radial_parts < 1 || radial_parts ~= round(radial_parts)
        error('radial_parts must be a positive integer.');
    end

    if ~isnumeric(center_segments) || ~isscalar(center_segments) || center_segments < 1 || center_segments ~= round(center_segments)
        error('center_segments must be a positive integer.');
    end

    if ~isnumeric(aperture_inner_radius) || ...
            ~isscalar(aperture_inner_radius) || ...
            ~isfinite(aperture_inner_radius) || aperture_inner_radius < 0 || ...
            aperture_inner_radius >= diameter / 2
        error(['aperture_inner_radius must be finite and satisfy ', ...
            '0 <= aperture_inner_radius < diameter/2.']);
    end
end

function print_summary(result)
    fprintf('\nRadiale Segmentierung\n');
    fprintf('Durchmesser: %.6g m\n', result.diameter);
    fprintf('Ringe: %d\n', result.radial_parts);
    fprintf('Radialer Schritt: %.6g m\n', result.radial_step);
    fprintf('Flaeche je Segment: %.6g m^2\n\n', result.segment_area);
    fprintf('x/y-Achsensymmetrie: %s\n\n', yes_no(result.has_xy_axis_symmetry));

    fprintf('%6s %12s %12s %12s %10s %14s %12s %12s\n', ...
        'Teil', 'r_in', 'r_out', 'Ringflaeche', 'Segmente', 'Segmentfl.', 'Winkel', 'Abw.');

    for k = 1:result.radial_parts
        fprintf('%6d %12.6g %12.6g %12.6g %10d %14.6g %11.6g %11.3f%%\n', ...
            result.part_index(k), ...
            result.inner_radius(k), ...
            result.outer_radius_each(k), ...
            result.ring_area(k), ...
            result.segment_count(k), ...
            result.segment_area_by_ring(k), ...
            result.segment_angle_deg(k), ...
            100 * result.relative_error(k));
    end

    fprintf('\nGesamtsegmente: %d\n\n', result.total_segments);
end

function text_value = yes_no(value)
    if value
        text_value = 'ja';
    else
        text_value = 'nein';
    end
end

function plot_segmentation(result, output_file)
    fig = figure();
    set(fig, 'Color', 'w');
    hold on;
    axis equal off;

    colors = [
        0.90 0.96 1.00
        0.78 0.89 0.98
        0.67 0.83 0.95
        0.56 0.77 0.92
        0.45 0.70 0.88
        0.35 0.63 0.83
    ];

    edge_color = [0.05 0.20 0.34];

    for k = 1:result.radial_parts
        n = result.segment_count(k);
        inner_r = result.inner_radius(k);
        outer_r = result.outer_radius_each(k);
        base_color = colors(1 + mod(k - 1, size(colors, 1)), :);

        for s = 1:n
            theta1 = (s - 1) * 2 * pi / n;
            theta2 = s * 2 * pi / n;
            theta = linspace(theta1, theta2, 18);

            if inner_r == 0
                x = [0, outer_r * cos(theta), 0];
                y = [0, outer_r * sin(theta), 0];
            else
                x = [outer_r * cos(theta), inner_r * cos(fliplr(theta))];
                y = [outer_r * sin(theta), inner_r * sin(fliplr(theta))];
            end

            shade = 0.94 + 0.06 * mod(s, 2);
            patch_color = min(base_color * shade, 1);
            patch(x, y, patch_color, 'EdgeColor', edge_color, 'LineWidth', 0.55);
        end
    end

    theta_circle = linspace(0, 2 * pi, 800);
    for k = 2:numel(result.outer_radius_each)
        r = result.outer_radius_each(k - 1);
        plot(r * cos(theta_circle), r * sin(theta_circle), ...
            'Color', edge_color, 'LineWidth', 1.2);
    end

    r_outer = result.outer_radius;
    plot(r_outer * cos(theta_circle), r_outer * sin(theta_circle), ...
        'Color', edge_color, 'LineWidth', 1.6);

    plot([-r_outer r_outer], [0 0], 'k-', 'LineWidth', 1.2);
    plot([0 0], [-r_outer r_outer], 'k-', 'LineWidth', 1.2);
    text(r_outer * 1.05, 0, 'x', 'FontWeight', 'bold');
    text(0, r_outer * 1.08, 'y', 'FontWeight', 'bold', 'HorizontalAlignment', 'center');

    title(sprintf('Radiale Segmentierung: D = %.3g m, %d Teile, %d Segmente', ...
        result.diameter, result.radial_parts, result.total_segments));

    margin = 1.18;
    xlim([-margin * r_outer, margin * r_outer]);
    ylim([-margin * r_outer, margin * r_outer]);

    if ~isempty(output_file)
        print(fig, output_file, '-dpng', '-r160');
    end
end
