function DRDResponsiveConicTableLayout(source, ~)
%DRDRESPONSIVECONICTABLELAYOUT Align full-width and compact table values.

    if isempty(source) || ~ishandle(source)
        return;
    end
    if strcmp(get(source, 'Type'), 'figure')
        fig = source;
    else
        fig = ancestor(source, 'figure');
    end
    if isempty(fig) || ~ishandle(fig)
        return;
    end

    wrappers = getappdata(fig, 'DRDConicLongValueWrappers');
    if isempty(wrappers)
        tags = {'conic_parabola_e', 'conic_hyperbola_e', ...
            'conic_ellipse_e', 'conic_parabola_2c_f1', ...
            'conic_hyperbola_2c_f1', 'conic_ellipse_2c_f1'};
        wrappers = cell(0, 1);
        for index = 1:numel(tags)
            control = findobj(fig, 'Tag', tags{index});
            if isscalar(control)
                wrappers{end + 1, 1} = get(control, 'Parent'); %#ok<AGROW>
            end
        end
        if isempty(wrappers)
            return;
        end
        setappdata(fig, 'DRDConicLongValueWrappers', wrappers);
    end

    compact_layout = false;
    try
        figure_position = get(fig, 'Position');
        screen_size = get(0, 'ScreenSize');
        if screen_size(3) > 0
            compact_layout = figure_position(3) < 0.72 * screen_size(3);
        end
    catch
    end

    target_width = 0.160;
    if compact_layout
        target_width = 0.200;
    end
    for index = 1:numel(wrappers)
        wrapper = wrappers{index};
        if isempty(wrapper) || ~ishandle(wrapper)
            continue;
        end
        position = get(wrapper, 'Position');
        if abs(position(3) - target_width) > 1e-12
            position(3) = target_width;
            set(wrapper, 'Position', position);
        end
    end
end
