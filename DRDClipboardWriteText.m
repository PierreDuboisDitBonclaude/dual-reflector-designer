function DRDClipboardWriteText(text_value)
%DRDCLIPBOARDWRITETEXT Write one plain-text value to the system clipboard.

    if isa(text_value, 'string')
        if ~isscalar(text_value)
            error('DRDClipboardWriteText:TextShape', ...
                'The clipboard value must be scalar text.');
        end
        text_value = char(text_value);
    end
    if ~ischar(text_value)
        error('DRDClipboardWriteText:NotText', ...
            'The clipboard value must be plain text.');
    end

    native_error = '';
    if exist('clipboard', 'file') || exist('clipboard', 'builtin')
        try
            clipboard('copy', text_value);
            return;
        catch err
            native_error = err.message;
        end
    end

    try
        toolkit = javaMethod('getDefaultToolkit', 'java.awt.Toolkit');
        system_clipboard = toolkit.getSystemClipboard();
        selection = javaObject( ...
            'java.awt.datatransfer.StringSelection', text_value);
        system_clipboard.setContents(selection, selection);
        return;
    catch err
        java_error = err.message;
    end

    system_error = '';
    if ispc
        [success, system_error] = write_windows_clipboard(text_value);
        if success
            return;
        end
    end

    details = strtrim([native_error, ' ', java_error, ' ', system_error]);
    if isempty(details)
        details = 'No supported clipboard interface was found.';
    end
    error('DRDClipboardWriteText:Unavailable', ...
        'Clipboard access is unavailable. %s', details);
end

function [success, error_text] = write_windows_clipboard(text_value)
    success = false;
    error_text = '';
    temporary_file = [tempname(), '.txt'];
    cleanup = onCleanup(@() delete_if_present(temporary_file)); %#ok<NASGU>
    file_id = fopen(temporary_file, 'wb');
    if file_id < 0
        error_text = 'Could not create a temporary clipboard file.';
        return;
    end
    file_cleanup = onCleanup(@() close_if_open(file_id)); %#ok<NASGU>
    fwrite(file_id, uint8(text_value), 'uint8');
    fclose(file_id);
    clear file_cleanup;

    quoted_path = strrep(temporary_file, '''', '''''');
    command = sprintf([ ...
        'powershell.exe -NoLogo -NoProfile -NonInteractive ', ...
        '-WindowStyle Hidden -Command "Set-Clipboard -Value ', ...
        '([System.IO.File]::ReadAllText(''%s''))"'], quoted_path);
    [status, command_output] = system(command);
    success = status == 0;
    if ~success
        error_text = strtrim(command_output);
    end
end

function close_if_open(file_id)
    try
        fclose(file_id);
    catch
    end
end

function delete_if_present(file_path)
    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        if exist(file_path, 'file')
            unlink(file_path);
        end
    elseif exist(file_path, 'file')
        try
            delete(file_path);
        catch
        end
    end
end
