function state = DRDDesignControlState(fig, state)
%DRDDESIGNCONTROLSTATE Capture form values or restore a saved form.
    if nargin < 2
        state = capture_design_control_state(fig);
    else
        restore_design_control_state(fig, state);
    end
end

function state = capture_design_control_state(fig)
    controls = findall(fig, 'Type', 'uicontrol');
    state = struct('tag', {}, 'style', {}, 'string', {}, ...
        'value', {}, 'selected_string', {});
    supported_styles = {'edit', 'popupmenu', 'checkbox', ...
        'radiobutton', 'togglebutton'};
    for control_index = 1:numel(controls)
        tag = char(get(controls(control_index), 'Tag'));
        style = lower(char(get(controls(control_index), 'Style')));
        if isempty(tag) || ~any(strcmp(style, supported_styles)) || ...
                excluded_design_control_tag(tag)
            continue;
        end
        entry = struct();
        entry.tag = tag;
        entry.style = style;
        entry.string = get(controls(control_index), 'String');
        entry.value = get(controls(control_index), 'Value');
        entry.selected_string = selected_control_string( ...
            controls(control_index));
        state(end + 1) = entry; %#ok<AGROW>
    end
    if ~isempty(state)
        [~, order] = sort({state.tag});
        state = state(order);
    end
end

function excluded = excluded_design_control_tag(tag)
    excluded = strncmp(tag, 'po_compare_enabled_', 19) || ...
        strncmp(tag, 'po_compare_dataset_', 19) || ...
        strcmp(tag, 'po_phi_cut_selector') || ...
        strcmp(tag, 'po_zoom_toggle');
end

function text_value = selected_control_string(control)
    style = lower(char(get(control, 'Style')));
    strings = get(control, 'String');
    if strcmp(style, 'popupmenu')
        index = round(get(control, 'Value'));
        if iscell(strings)
            index = min(max(1, index), numel(strings));
            text_value = char(strings{index});
        else
            index = min(max(1, index), size(strings, 1));
            text_value = strtrim(strings(index, :));
        end
    elseif ischar(strings)
        text_value = strings;
    else
        text_value = '';
    end
end

function restore_design_control_state(fig, state)
    for state_index = 1:numel(state)
        target = findall(fig, 'Type', 'uicontrol', ...
            'Tag', state(state_index).tag);
        if isempty(target)
            continue;
        end
        target = target(1);
        style = lower(char(get(target, 'Style')));
        if strcmp(style, 'edit')
            set(target, 'String', state(state_index).string);
        elseif strcmp(style, 'popupmenu')
            strings = get(target, 'String');
            selected = state(state_index).selected_string;
            match = popup_string_index(strings, selected);
            if isempty(match)
                maximum = popup_string_count(strings);
                match = min(max(1, round(state(state_index).value)), ...
                    maximum);
            end
            set(target, 'Value', match);
        elseif any(strcmp(style, ...
                {'checkbox', 'radiobutton', 'togglebutton'}))
            set(target, 'Value', logical(state(state_index).value));
        end
    end
end

function index = popup_string_index(strings, selected)
    index = [];
    if iscell(strings)
        matches = find(strcmp(strings, selected), 1);
    else
        matches = find(strcmp(cellstr(strings), selected), 1);
    end
    if ~isempty(matches)
        index = matches;
    end
end

function count = popup_string_count(strings)
    if iscell(strings)
        count = numel(strings);
    else
        count = size(strings, 1);
    end
    count = max(1, count);
end
