function text_value = SphericalCutClipboardReadText()
%SPHERICALCUTCLIPBOARDREADTEXT Read text from the operating-system clipboard.
%
% MATLAB provides clipboard('paste') directly. GNU Octave does not provide
% that function in every installation, so fixed operating-system commands
% are used as fallbacks. Clipboard contents are never inserted into a shell
% command.

    native_error = '';
    if exist('clipboard', 'file') || exist('clipboard', 'builtin')
        try
            text_value = clipboard('paste');
            text_value = normalize_clipboard_text(text_value);
            return;
        catch err
            native_error = err.message;
        end
    end

    [success, text_value, system_error] = read_system_clipboard();
    if success
        text_value = normalize_clipboard_text(text_value);
        return;
    end

    details = system_error;
    if ~isempty(native_error)
        details = [native_error, ' ', details];
    end
    if isempty(strtrim(details))
        details = 'No supported clipboard interface was found.';
    end
    error('SphericalCutClipboardReadText:Unavailable', ...
        'Clipboard access is unavailable. %s', strtrim(details));
end

function [success, text_value, error_text] = read_system_clipboard()
    success = false;
    text_value = '';
    error_text = '';

    if ispc
        commands = { ...
            ['powershell.exe -NoLogo -NoProfile -NonInteractive ', ...
            '-Command "Get-Clipboard -Raw"'], ...
            ['pwsh.exe -NoLogo -NoProfile -NonInteractive ', ...
            '-Command "Get-Clipboard -Raw"']};
    elseif ismac
        commands = {'pbpaste'};
    else
        commands = { ...
            'wl-paste --no-newline', ...
            'xclip -selection clipboard -o', ...
            'xsel --clipboard --output'};
    end

    for command_index = 1:numel(commands)
        [status, command_output] = system(commands{command_index});
        if status == 0
            success = true;
            text_value = command_output;
            return;
        end
        if ~isempty(strtrim(command_output))
            error_text = command_output;
        end
    end
end

function text_value = normalize_clipboard_text(text_value)
    if isa(text_value, 'string')
        if ~isscalar(text_value)
            error('SphericalCutClipboardReadText:TextShape', ...
                'The clipboard must contain one text value.');
        end
        text_value = char(text_value);
    end
    if ~ischar(text_value)
        error('SphericalCutClipboardReadText:NotText', ...
            'The clipboard does not contain plain text.');
    end

    if numel(text_value) >= 1 && double(text_value(1)) == 65279
        text_value = text_value(2:end);
    elseif numel(text_value) >= 3 && ...
            isequal(double(text_value(1:3)), [239 187 191])
        text_value = text_value(4:end);
    end
end
