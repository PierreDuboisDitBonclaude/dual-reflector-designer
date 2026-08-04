function DRDCopyConicTableValue(~, ~, source)
%DRDCOPYCONICTABLEVALUE Copy a calculated conic value with decimal comma.

    if isempty(source) || ~ishandle(source)
        return;
    end
    value = getappdata(source, 'conic_table_value');
    if isempty(value)
        value = '';
    end
    clipboard_value = strrep(value, '.', ',');
    try
        DRDClipboardWriteText(clipboard_value);
    catch err
        warning('DRD:ClipboardWriteFailed', ...
            'Could not copy the table value: %s', err.message);
    end
end
