function DualReflectorDesignReport(design_package, file_path)
%DUALREFLECTORDESIGNREPORT Write a complete, readable design summary.

    if nargin < 2 || isempty(file_path)
        error('A report file path is required.');
    end
    if ~isstruct(design_package) || ...
            ~isfield(design_package, 'format_id') || ...
            ~isfield(design_package, 'result')
        error('Input is not a valid Dual Reflector Designer package.');
    end

    file_id = fopen(file_path, 'w');
    if file_id < 0
        error('Could not open design report for writing: %s.', file_path);
    end
    cleanup = onCleanup(@() fclose(file_id));

    fprintf(file_id, 'DUAL REFLECTOR DESIGN REPORT\n');
    fprintf(file_id, '============================\n\n');
    write_scalar_line(file_id, 'Format', design_package.format_id);
    write_scalar_line(file_id, 'Schema version', ...
        design_package.schema_version);
    if isfield(design_package,'feed_phase_reference')
        write_scalar_line(file_id,'Gaussian field phase reference',design_package.feed_phase_reference);
    end
    write_scalar_line(file_id, 'Application revision', ...
        design_package.application_revision);
    write_scalar_line(file_id, 'Saved at', design_package.saved_at);
    write_scalar_line(file_id, 'System type', ...
        design_package.system_type);
    write_scalar_line(file_id, 'Input mode', design_package.input_mode);

    fprintf(file_id, '\nGUI SETTINGS\n');
    fprintf(file_id, '------------\n');
    controls = design_package.control_state;
    for control_index = 1:numel(controls)
        if any(strcmp(controls(control_index).style, ...
                {'edit', 'popupmenu'}))
            value = controls(control_index).selected_string;
        else
            value = controls(control_index).value;
        end
        write_scalar_line(file_id, controls(control_index).tag, value);
    end

    if isfield(design_package, 'display_summary')
        write_display_rows(file_id, 'ANTENNA PARAMETER TABLE', ...
            design_package.display_summary.antenna_parameters);
        write_display_rows(file_id, 'INNER PARAMETERS', ...
            design_package.display_summary.inner_parameters);
    end

    fprintf(file_id, '\nCALCULATED DESIGN PARAMETERS\n');
    fprintf(file_id, '----------------------------\n');
    write_struct(file_id, design_package.result, '', 0);

    clear cleanup;
end

function write_display_rows(file_id, heading, rows)
    fprintf(file_id, '\n%s\n', heading);
    fprintf(file_id, '%s\n', repmat('-', 1, numel(heading)));
    for row_index = 1:numel(rows)
        if isempty(rows(row_index).description) && ...
                isempty(rows(row_index).value)
            continue;
        end
        label = rows(row_index).description;
        if ~isempty(rows(row_index).label)
            label = sprintf('%s - %s', ...
                rows(row_index).label, rows(row_index).description);
        end
        value = strtrim(sprintf('%s %s', ...
            rows(row_index).value, rows(row_index).unit));
        write_scalar_line(file_id, label, value);
    end
end

function write_struct(file_id, value, prefix, depth)
    if depth > 8
        return;
    end
    names = fieldnames(value);
    for field_index = 1:numel(names)
        name = names{field_index};
        item = value.(name);
        if isempty(prefix)
            path = name;
        else
            path = [prefix, '.', name];
        end
        if isstruct(item) && isscalar(item)
            fprintf(file_id, '\n[%s]\n', upper(strrep(path, '_', ' ')));
            write_struct(file_id, item, path, depth + 1);
        elseif is_scalar_report_value(item) || ...
                (isnumeric(item) && numel(item) <= 12)
            write_scalar_line(file_id, path, item);
        end
    end
end

function value = is_scalar_report_value(item)
    value = ischar(item) || ...
        ((isnumeric(item) || islogical(item)) && isscalar(item));
end

function write_scalar_line(file_id, label, value)
    fprintf(file_id, '%-42s : %s\n', ...
        strrep(char(label), '_', ' '), report_value(value));
end

function text_value = report_value(value)
    if ischar(value)
        text_value = regexprep(value, '\r\n|\n|\r', ' / ');
    elseif islogical(value)
        if isscalar(value)
            if value
                text_value = 'true';
            else
                text_value = 'false';
            end
        else
            text_value = mat2str(value);
        end
    elseif isnumeric(value)
        if isempty(value)
            text_value = '[]';
        elseif isreal(value)
            text_value = mat2str(value, 12);
        else
            text_value = mat2str(value, 12);
        end
    else
        text_value = '<not represented>';
    end
end
