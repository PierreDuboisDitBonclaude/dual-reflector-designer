function DRDActivateConicTableCell(source, ~)
%DRDACTIVATECONICTABLECELL Show one temporary MATLAB value editor.

    if isempty(source) || ~ishandle(source)
        return;
    end

    figure_handle = ancestor(source, 'figure');
    active_editors = findall(figure_handle, ...
        'Type', 'uicontrol', ...
        'Tag', 'conic_table_value_editor', ...
        'Visible', 'on');
    for editor_index = 1:numel(active_editors)
        DRDFinishConicTableEditor(active_editors(editor_index), []);
    end

    editor = getappdata(source, 'conic_table_editor');
    if isempty(editor) || ~ishandle(editor)
        return;
    end
    value = getappdata(source, 'conic_table_value');
    if isempty(value)
        value = '';
    end
    setappdata(editor, 'conic_table_value', value);
    set(editor, 'String', value, 'Visible', 'on');
    set(source, 'Visible', 'off');
    uicontrol(editor);
end
