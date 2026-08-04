function fig = Graph(model, output_file)
%GRAPH Plot the final radial segmentation of main and sub reflectors.
%
%   fig = Graph(model)
%   fig = Graph(model, output_file)
%
%   The plot is a temporary design-check figure. It shows the final
%   ring/segment layout that was selected before the Physical-Optics steps.

    if nargin < 2
        output_file = '';
    end

    if ~isstruct(model) || ~isfield(model, 'main') || ~isfield(model, 'sub')
        error('Input must be a model struct with main and sub.');
    end

    visible_state = 'on';
    if ~isempty(output_file)
        visible_state = 'off';
        try
            graphics_toolkit('gnuplot');
        catch
        end
    end

    fig = figure( ...
        'Name', 'Final Reflector Segmentation', ...
        'NumberTitle', 'off', ...
        'Color', 'w', ...
        'Visible', visible_state);

    if ~isempty(output_file)
        try
            graphics_toolkit(fig, 'gnuplot');
        catch
        end
    end

    subplot(1, 2, 1);
    plot_one_reflector(model.main, 'Main Reflector');

    subplot(1, 2, 2);
    plot_one_reflector(model.sub, 'Subreflector');

    if ~isempty(output_file)
        print(fig, output_file, '-dpng', '-r150');
    end
end

function plot_one_reflector(reflector, title_text)
    if ~isfield(reflector, 'patch') || ...
            ~isfield(reflector.patch, 'segmentation')
        title([title_text, ' - no patch data']);
        axis equal;
        grid on;
        return;
    end

    segmentation = reflector.patch.segmentation;
    theta = linspace(0, 2 * pi, 720);
    hold on;

    for ring_index = 1:numel(segmentation.rho_max)
        radius = segmentation.rho_max(ring_index);
        plot(radius * cos(theta), radius * sin(theta), ...
            'Color', [0.20 0.20 0.20], 'LineWidth', 0.8);
    end

    radial_x = [];
    radial_y = [];

    for ring_index = 1:numel(segmentation.rho_max)
        rho_min = segmentation.rho_min(ring_index);
        rho_max = segmentation.rho_max(ring_index);
        segment_count = segmentation.segment_count(ring_index);
        angles = (0:segment_count - 1) * 2 * pi / segment_count;

        x_pair = [rho_min * cos(angles); rho_max * cos(angles); ...
            NaN(1, numel(angles))];
        y_pair = [rho_min * sin(angles); rho_max * sin(angles); ...
            NaN(1, numel(angles))];

        radial_x = [radial_x; x_pair(:)]; %#ok<AGROW>
        radial_y = [radial_y; y_pair(:)]; %#ok<AGROW>
    end

    plot(radial_x, radial_y, ...
        'Color', [0.55 0.55 0.55], 'LineWidth', 0.35);

    plot(0, 0, 'k+', 'LineWidth', 1.2, 'MarkerSize', 7);

    hold off;
    axis equal;
    grid on;
    xlabel('x [m]');
    ylabel('y [m]');
    title(title_text);

    if isfield(reflector.patch, 'radial_parts') && ...
            isfield(reflector.patch, 'center_segments')
        subtitle_text = sprintf('%d rings, %d center segments', ...
            reflector.patch.radial_parts, reflector.patch.center_segments);
        text(0.02, 0.98, subtitle_text, ...
            'Units', 'normalized', ...
            'HorizontalAlignment', 'left', ...
            'VerticalAlignment', 'top', ...
            'BackgroundColor', 'w');
    end

    if isfield(reflector.patch, 'phase_variation_feed_to_sub')
        phase_report = reflector.patch.phase_variation_feed_to_sub;
        phase_text = sprintf('max feed-sub phase: %.3f %%', ...
            phase_report.max_percent);
        text(0.02, 0.90, phase_text, ...
            'Units', 'normalized', ...
            'HorizontalAlignment', 'left', ...
            'VerticalAlignment', 'top', ...
            'BackgroundColor', 'w');
    end
end
