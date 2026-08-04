function DRDConicTableKeyPress(source, event)
%DRDCONICTABLEKEYPRESS Copy an Octave table value with Ctrl+C.

    key = event_value(event, {'Key', 'key'});
    character = event_value(event, {'Character', 'character'});
    modifiers = event_value(event, {'Modifier', 'modifier'});
    if ischar(modifiers)
        modifiers = {modifiers};
    elseif isa(modifiers, 'string')
        modifiers = cellstr(modifiers);
    elseif isempty(modifiers)
        modifiers = {};
    end

    control_pressed = any(strcmpi(modifiers, 'control')) || ...
        any(strcmpi(modifiers, 'command'));
    control_character = ischar(character) && isscalar(character) && ...
        double(character) == 3;
    if strcmpi(key, 'c') && (control_pressed || control_character)
        DRDCopyConicTableValue([], [], source);
    end
end

function value = event_value(event, names)
    value = [];
    for name_index = 1:numel(names)
        name = names{name_index};
        if isstruct(event) && isfield(event, name)
            value = event.(name);
            return;
        end
        try
            value = event.(name);
            return;
        catch
        end
    end
end
