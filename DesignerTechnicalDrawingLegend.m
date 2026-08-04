function DesignerTechnicalDrawingLegend(axis_handle, result, section)
%DESIGNERTECHNICALDRAWINGLEGEND Key for the coded technical drawings.

% Values are deliberately kept outside the geometry axes. Color identifies
% each solid dimension, while dashed lines are reserved for angle rays.

    if nargin < 3 || isempty(section)
        section = 'overview';
    end

    palette = legend_palette();
    prepare_legend_axis(axis_handle, palette);

    switch lower(strtrim(section))
        case 'overview'
            draw_overview_key(axis_handle, result, palette);
        case 'main'
            draw_main_key(axis_handle, result, palette);
        case 'secondary'
            draw_secondary_key(axis_handle, result, palette);
        otherwise
            error('Unknown drawing-key section: %s', section);
    end
    hold(axis_handle, 'off');
end

function palette = legend_palette()
    palette = DesignerTechnicalDrawingPalette();
end

function prepare_legend_axis(axis_handle, palette)
    cla(axis_handle);
    hold(axis_handle, 'on');
    set(axis_handle, 'Color', palette.background, 'Box', 'on', ...
        'XColor', palette.frame, 'YColor', palette.frame, ...
        'LineWidth', 0.75, 'XTick', [], 'YTick', [], ...
        'XLim', [0 1], 'YLim', [0 1]);
end

function draw_overview_key(axis_handle, result, palette)
    angle_items = {
        palette.angle_phi1, '--', ...
        sprintf('\\phi_1 = %.2f^\\circ   focus-to-main-rim edge ray', ...
        result.antenna.phi1);
        palette.angle_phi2, '--', ...
        sprintf('\\phi_2 = %.2f^\\circ   feed-to-secondary-rim edge ray', ...
        result.antenna.phi2)
    };
    feed_point_color = palette.feed;
    if strcmp(result.system_type, 'ringfocus')
        % O_G, F_2 and Feed are the same physical point in this geometry.
        feed_point_color = palette.coordinate;
    end
    point_items = {
        palette.coordinate, 'O_G   global Cartesian origin';
        palette.coordinate, 'P_1   main-reflector vertex';
        palette.main, 'P_2   main-reflector rim';
        palette.secondary, 'P_3   secondary vertex / tip';
        palette.secondary, 'P_4   secondary-reflector rim';
        palette.focus, 'F_1   main-reflector focus';
        feed_point_color, 'F_2   feed / second focus'
    };

    if strcmp(result.system_type, 'ringfocus')
        feed_text = sprintf('Feed plane = %.3f m   from main vertex', ...
            abs(result.inputs.focus_distance));
    else
        feed_text = sprintf('Feed position = %.3f m', ...
            abs(result.geometry.output_focus_y));
    end
    dimension_items = {
        palette.dim_d1, '-', ...
        sprintf('D_1 = %.3f m   main diameter', result.inputs.D1);
        palette.dim_d2, '-', ...
        sprintf('D_2 = %.3f m   secondary diameter', result.inputs.D2);
        palette.dim_f1, '-', ...
        sprintf('f_1 = %.3f m   main focal length', result.parabola.F1);
        palette.dim_2c, '-', ...
        sprintf('2c = %.3f m   distance between foci', result.secondary.two_c);
        palette.dim_feed, '-', feed_text;
        palette.dim_p1, '-', ...
        sprintf('h_1 = %.3f m   main-reflector height', result.parabola.P1)
    };
    if has_main_opening(result)
        dimension_items(end + 1, :) = {palette.dim_hole, '-', ...
            sprintf('D_h = %.3f m   main opening', result.inputs.D2)};
    end
    if ~strcmp(result.system_type, 'ringfocus')
        dimension_items(end + 1, :) = {palette.dim_p2, '-', ...
            sprintf('h_2 = %.3f m   secondary height', ...
            abs(result.geometry.secondary_edge_y - ...
            result.geometry.secondary_vertex_y))};
    end

    draw_heading(axis_handle, 0.035, 0.89, 'Angles', palette);
    draw_items_column(axis_handle, angle_items, 0.035, 0.090, 0.105, ...
        0.78, 0.145, palette.text, scaled_font(palette, 10.0));
    draw_heading(axis_handle, 0.035, 0.53, 'Point References', palette);
    draw_point_items_column(axis_handle, point_items, 0.050, 0.105, ...
        0.45, 0.060, palette.text, scaled_font(palette, 9.6));
    draw_heading(axis_handle, 0.505, 0.89, 'Dimensions', palette);
    draw_items_column(axis_handle, dimension_items, 0.505, 0.560, 0.575, ...
        0.78, 0.090, palette.text, scaled_font(palette, 9.4));
    if isfinite(result.antenna.M)
        derived_text = sprintf('M = %.3f    2c/f_1 = %.6f', ...
            result.antenna.M, result.secondary.two_c / result.parabola.F1);
    else
        derived_text = sprintf('2c/f_1 = %.6f', ...
            result.secondary.two_c / result.parabola.F1);
    end
    text(axis_handle, 0.505, 0.055, derived_text, ...
        'FontSize', scaled_font(palette, 10.2), 'FontWeight', 'bold', ...
        'Color', palette.secondary, 'Interpreter', 'tex');
end

function draw_main_key(axis_handle, result, palette)
    draw_legend_title(axis_handle, 'Main Conic Key', palette);

    profile_items = {
        palette.main, '-', 'Physical aperture';
        palette.main_light, '--', 'Parent parabola';
        palette.construction, '--', 'Directrix / construction'
    };
    dimension_items = {
        palette.dim_d1, '-', sprintf('D_1 = %.3f m', result.inputs.D1);
        palette.dim_f1, '-', sprintf('f_1 = %.3f m', result.parabola.F1);
        palette.dim_p1, '-', sprintf('h_1 = %.3f m', result.parabola.P1)
    };
    if has_main_opening(result)
        dimension_items(end + 1, :) = {palette.dim_hole, '-', ...
            sprintf('D_h = %.3f m', result.inputs.D2)};
    end
    if strcmp(result.system_type, 'ringfocus')
        dimension_items(end + 1, :) = {palette.dim_radial, '-', ...
            sprintf('R-r = %.3f m', ...
            result.geometry.R - result.geometry.r)};
        point_items = { ...
            'O_{para}   local parabola origin'; ...
            'P_1^-, P_1^+   main-reflector inner vertices'; ...
            'P_2^-, P_2^+   physical main-reflector rims'; ...
            'F_1^-, F_1^+   main-reflector foci'};
    else
        point_items = { ...
            'O_{para}   local parabola origin'; ...
            'P_1   main-reflector vertex'; ...
            'P_2   physical main-reflector rim'; ...
            'F_1   main-reflector focus'};
    end

    draw_heading(axis_handle, 0.035, 0.88, 'Geometry', palette);
    draw_items_column(axis_handle, profile_items, 0.035, 0.090, 0.105, ...
        0.76, 0.19, palette.text, scaled_font(palette, 10.0));
    draw_heading(axis_handle, 0.035, 0.31, 'Point References', palette);
    draw_text_items_column(axis_handle, point_items, ...
        0.035, 0.23, 0.060, palette.text, scaled_font(palette, 9.3));
    draw_heading(axis_handle, 0.365, 0.88, 'Dimensions', palette);
    draw_items_column(axis_handle, dimension_items, 0.365, 0.420, 0.435, ...
        0.76, 0.135, palette.text, scaled_font(palette, 9.9));
    parameter_text = sprintf(['e_1 = %.6f\nK_1 = %.6f\n' ...
        'R_{OC,1} = %.3f m\nf_1/D_1 = %.6f'], ...
        result.parabola.E, result.parabola.K, result.parabola.RoC1, ...
        result.inputs.f1_over_D1);
    draw_parameter_block(axis_handle, 0.735, 0.88, ...
        'Conic Parameters', parameter_text, palette, ...
        scaled_font(palette, 10.0), 0.135);
end

function answer = has_main_opening(result)
    answer = strcmp(result.system_type, 'ringfocus');
    if ~answer && isfield(result, 'inputs') && ...
            isfield(result.inputs, 'hole_in_main')
        answer = logical(result.inputs.hole_in_main);
    end
end

function draw_secondary_key(axis_handle, result, palette)
    draw_legend_title(axis_handle, 'Secondary Conic Key', palette);

    profile_items = {
        palette.secondary, '-', 'Physical secondary segment';
        palette.secondary_light, '--', 'Parent conic'
    };
    dimension_items = {
        palette.dim_a, '-', sprintf('2a = %.3f m', result.secondary.two_a);
        palette.dim_b, '-', sprintf('2b = %.3f m', 2 * result.secondary.b);
        palette.dim_c, '-', sprintf('2c = %.3f m', result.secondary.two_c);
        palette.dim_f2, '-', sprintf('f_2 = %.3f m', result.secondary.f2)
    };
    if ~strcmp(result.system_type, 'ringfocus')
        dimension_items(end + 1, :) = {palette.dim_d2, '-', ...
            sprintf('D_2 = %.3f m', result.secondary.D2)};
        dimension_items(end + 1, :) = {palette.dim_p2, '-', ...
            sprintf('h_2 = %.3f m', abs(result.secondary.P2))};
    end
    dimension_items(end + 1, :) = {palette.coordinate, '-', ...
        sprintf('\\alpha_z = %.2f^\\circ', result.secondary.axis_angle_deg)};

    draw_heading(axis_handle, 0.035, 0.88, 'Geometry', palette);
    draw_items_column(axis_handle, profile_items, 0.035, 0.090, 0.105, ...
        0.76, 0.20, palette.text, scaled_font(palette, 10.0));
    if strcmp(result.secondary_kind, 'Hyperbel')
        local_origin_text = 'O_{hyp}   local hyperbola origin';
    else
        local_origin_text = 'O_{elli}   local ellipse origin';
    end
    draw_heading(axis_handle, 0.035, 0.38, 'Point References', palette);
    draw_text_items_column(axis_handle, { ...
        local_origin_text; ...
        'F_1   main-reflector focus'; ...
        'F_2   feed / second focus'; ...
        'V_1, V_2   parent-conic vertices'}, ...
        0.035, 0.30, 0.070, palette.text, scaled_font(palette, 9.1));
    draw_heading(axis_handle, 0.365, 0.88, 'Dimensions', palette);
    draw_items_column(axis_handle, dimension_items, 0.365, 0.420, 0.435, ...
        0.76, 0.105, palette.text, scaled_font(palette, 9.7));

    parameter_text = sprintf(['e_2 = %.8f\nK_2 = %.8f\n' ...
        'R_{OC,2} = %.3f m'], result.secondary.E, ...
        result.secondary.K, result.secondary.RoC2);
    draw_parameter_block(axis_handle, 0.735, 0.88, ...
        'Conic Parameters', parameter_text, palette, ...
        scaled_font(palette, 9.8), 0.105);
end

function draw_heading(axis_handle, x, y, label, palette)
    text(axis_handle, x, y, label, 'FontWeight', 'bold', ...
        'FontSize', scaled_font(palette, 9.8), ...
        'Color', palette.text, 'Interpreter', 'none');
end

function draw_legend_title(axis_handle, label, palette)
    text(axis_handle, 0.5, 0.995, label, ...
        'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'top', ...
        'FontWeight', 'bold', ...
        'FontSize', scaled_font(palette, 12), ...
        'Color', palette.title, 'Interpreter', 'none', ...
        'Tag', 'technical_legend_title');
end

function font_size = scaled_font(palette, base_size)
    font_size = base_size * palette.font_scale;
end

function draw_items(axis_handle, items, start_y, step_y, text_color, font_size)
    for item_index = 1:size(items, 1)
        y = start_y - (item_index - 1) * step_y;
        plot(axis_handle, [0.06 0.20], [y y], items{item_index, 2}, ...
            'Color', items{item_index, 1}, 'LineWidth', 1.70);
        text(axis_handle, 0.235, y, items{item_index, 3}, ...
            'VerticalAlignment', 'middle', 'FontSize', font_size, ...
            'Color', text_color, 'Interpreter', 'tex');
    end
end

function draw_items_column(axis_handle, items, line_start_x, line_end_x, ...
        text_x, start_y, step_y, text_color, font_size)
    for item_index = 1:size(items, 1)
        y = start_y - (item_index - 1) * step_y;
        plot(axis_handle, [line_start_x line_end_x], [y y], ...
            items{item_index, 2}, 'Color', items{item_index, 1}, ...
            'LineWidth', 1.90);
        text(axis_handle, text_x, y, items{item_index, 3}, ...
            'VerticalAlignment', 'middle', 'FontSize', font_size, ...
            'Color', text_color, 'Interpreter', 'tex');
    end
end

function draw_point_items_column(axis_handle, items, marker_x, text_x, ...
        start_y, step_y, text_color, font_size)
    for item_index = 1:size(items, 1)
        y = start_y - (item_index - 1) * step_y;
        marker_handle = plot(axis_handle, marker_x, y, 'o', ...
            'MarkerSize', 4.5, 'MarkerFaceColor', palette_background(), ...
            'MarkerEdgeColor', items{item_index, 1}, 'LineWidth', 1.2, ...
            'Tag', 'technical_legend_point_marker');
        setappdata(marker_handle, 'TechnicalLegendPointText', ...
            items{item_index, 2});
        text(axis_handle, text_x, y, items{item_index, 2}, ...
            'VerticalAlignment', 'middle', 'FontSize', font_size, ...
            'Color', text_color, 'Interpreter', 'tex');
    end
end

function draw_text_items_column(axis_handle, items, text_x, start_y, ...
        step_y, text_color, font_size)
    for item_index = 1:numel(items)
        y = start_y - (item_index - 1) * step_y;
        text(axis_handle, text_x, y, items{item_index}, ...
            'VerticalAlignment', 'middle', 'FontSize', font_size, ...
            'Color', text_color, 'Interpreter', 'tex');
    end
end

function color_value = palette_background()
    palette = DesignerTechnicalDrawingPalette();
    color_value = palette.background;
end

function draw_parameter_block(axis_handle, x, y, heading, body, palette, ...
        font_size, line_step)
    if nargin < 7
        font_size = 7.7;
    end
    if nargin < 8
        line_step = 0.075;
    end
    text(axis_handle, x, y, heading, 'FontWeight', 'bold', ...
        'FontSize', font_size + 0.6, 'Color', palette.text, ...
        'Interpreter', 'none', ...
        'VerticalAlignment', 'top');
    lines = regexp(body, '\n', 'split');
    first_line_y = y - 0.12;
    for line_index = 1:numel(lines)
        text(axis_handle, x, ...
            first_line_y - (line_index - 1) * line_step, ...
            lines{line_index}, 'FontSize', font_size, ...
            'Color', palette.text, 'Interpreter', 'tex', ...
            'VerticalAlignment', 'top');
    end
end
