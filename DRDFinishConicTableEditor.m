function DRDFinishConicTableEditor(editor, ~)
%DRDFINISHCONICTABLEEDITOR Restore the borderless table display.

    if isempty(editor) || ~ishandle(editor)
        return;
    end
    display_control = getappdata(editor, 'conic_table_display');
    if isempty(display_control) || ~ishandle(display_control)
        set(editor, 'Visible', 'off');
        return;
    end
    value = getappdata(display_control, 'conic_table_value');
    if isempty(value)
        value = '';
    end
    setappdata(editor, 'conic_table_value', value);
    set(editor, 'String', value, 'Visible', 'off');
    set(display_control, 'String', value, 'Visible', 'on');
end
