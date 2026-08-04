function dataset = SphericalCutParseText(text_value)
%SPHERICALCUTPARSETEXT Parse spherical far-field CUT text.
%
%   This is an independent parser for the observable text interface. The
%   first implementation accepts standard spherical polar cuts with:
%       ICUT  = 1  (theta varies, phi is constant)
%       NCOMP = 2
%       ICOMP = 1  (E_theta, E_phi)
%             = 2  (RHCP, LHCP)
%             = 3  (Ludwig-III co, cross)
%
%   Multiple cuts contained in one text/file are returned together.

    if isstring(text_value)
        if ~isscalar(text_value)
            error('CUT text must be a scalar string or character vector.');
        end
        text_value = char(text_value);
    end
    if ~ischar(text_value) || isempty(strtrim(text_value))
        error('CUT text is empty or invalid.');
    end

    lines = regexp(text_value, '\r\n|\n|\r', 'split');
    line_index = 1;
    cuts = struct([]);
    while true
        [line_index, line] = next_content_line(lines, line_index);
        if isempty(line)
            break;
        end
        if strcmpi(strtrim(line), '---end of data file---')
            break;
        end

        identification = strip_bom(strtrim(line));
        [line_index, header_line] = next_content_line(lines, line_index);
        if isempty(header_line)
            error('CUT header is missing after "%s".', identification);
        end
        header = numeric_line(header_line);
        if numel(header) ~= 7
            error('CUT header after "%s" must contain seven values.', ...
                identification);
        end

        v_ini = header(1);
        v_inc = header(2);
        v_num = integer_value(header(3), 'V_NUM');
        constant = header(4);
        icomp = integer_value(header(5), 'ICOMP');
        icut = integer_value(header(6), 'ICUT');
        ncomp = integer_value(header(7), 'NCOMP');
        validate_supported_cut(icut, icomp, ncomp);

        required_values = 2 * ncomp * v_num;
        data_values = zeros(required_values, 1);
        write_index = 1;
        while write_index <= required_values
            [line_index, data_line] = next_content_line(lines, line_index);
            if isempty(data_line)
                error('CUT data ended before all %d samples were read.', v_num);
            end
            values = numeric_line(data_line);
            if isempty(values)
                error('Non-numeric CUT data encountered at sample %d.', ...
                    floor((write_index - 1) / (2 * ncomp)) + 1);
            end
            remaining = required_values - write_index + 1;
            if numel(values) > remaining
                error('CUT data record contains more values than expected.');
            end
            data_values(write_index:(write_index + numel(values) - 1)) = ...
                values(:);
            write_index = write_index + numel(values);
        end

        rows = reshape(data_values, 2 * ncomp, v_num).';
        f1 = complex(rows(:, 1), rows(:, 2));
        f2 = complex(rows(:, 3), rows(:, 4));
        theta_deg = v_ini + (0:(v_num - 1)).' .* v_inc;
        phi_deg = repmat(constant, v_num, 1);
        [E_theta, E_phi, labels] = canonical_components( ...
            f1, f2, icomp, phi_deg);

        cut = struct();
        cut.identification = identification;
        cut.v_ini = v_ini;
        cut.v_inc = v_inc;
        cut.v_num = v_num;
        cut.constant = constant;
        cut.icomp = icomp;
        cut.icut = icut;
        cut.ncomp = ncomp;
        cut.theta_deg = theta_deg;
        cut.phi_deg = phi_deg;
        cut.cut_phi_deg = constant;
        cut.f1 = f1;
        cut.f2 = f2;
        cut.component_labels = labels;
        cut.E_theta = E_theta;
        cut.E_phi = E_phi;
        cuts = append_struct(cuts, cut);
    end

    if isempty(cuts)
        error('No supported spherical far-field cut was found.');
    end
    [cuts, phi_values] = sort_and_validate_phi(cuts);
    dataset = struct();
    dataset.format = 'spherical_cut';
    dataset.source = 'spherical CUT';
    dataset.cuts = cuts;
    dataset.phi_values_deg = phi_values;
    dataset.phi_match_tolerance_deg = 1e-7;
    dataset.time_convention = 'exp(+j*omega*t)';
    dataset.circular_view_direction = 'looking_in_propagation_direction';
    dataset.file_path = '';
end

function [line_index, line] = next_content_line(lines, line_index)
    line = '';
    while line_index <= numel(lines)
        candidate = strtrim(lines{line_index});
        line_index = line_index + 1;
        if ~isempty(candidate)
            line = candidate;
            return;
        end
    end
end

function value = strip_bom(value)
    if ~isempty(value) && double(value(1)) == 65279
        value = value(2:end);
    end
end

function values = numeric_line(line)
    line = strrep(line, 'D', 'E');
    line = strrep(line, 'd', 'E');
    values = sscanf(line, '%f');
end

function value = integer_value(value, name)
    if ~isfinite(value) || value ~= round(value)
        error('%s must be an integer.', name);
    end
    value = round(value);
end

function validate_supported_cut(icut, icomp, ncomp)
    if icut ~= 1
        error(['Only spherical standard polar cuts (ICUT=1) are ', ...
            'supported in this revision.']);
    end
    if ncomp ~= 2
        error('Only two-component far-field CUT data (NCOMP=2) are supported.');
    end
    if ~any(icomp == [1 2 3])
        error('Unsupported CUT component basis ICOMP=%d.', icomp);
    end
end

function [E_theta, E_phi, labels] = canonical_components( ...
        f1, f2, icomp, phi_deg)
    phi = phi_deg * pi / 180;
    if icomp == 1
        E_theta = f1;
        E_phi = f2;
        labels = {'E_theta', 'E_phi'};
        return;
    end

    if icomp == 2
        E_ludwig_x = (f1 + f2) ./ sqrt(2);
        E_ludwig_y = -1j .* (f1 - f2) ./ sqrt(2);
        labels = {'E_RHCP', 'E_LHCP'};
    else
        E_ludwig_x = f1;
        E_ludwig_y = f2;
        labels = {'E_co_Ludwig_III', 'E_cross_Ludwig_III'};
    end
    E_theta = E_ludwig_x .* cos(phi) + E_ludwig_y .* sin(phi);
    E_phi = -E_ludwig_x .* sin(phi) + E_ludwig_y .* cos(phi);
end

function result = append_struct(result, value)
    if isempty(result)
        result = value;
    else
        result(end + 1) = value;
    end
end

function [cuts, phi_values] = sort_and_validate_phi(cuts)
    phi_values = [cuts.cut_phi_deg].';
    [phi_values, order] = sort(phi_values);
    cuts = cuts(order);
    if numel(phi_values) > 1 && any(diff(phi_values) <= 1e-7)
        error('CUT file contains duplicate phi cuts within 1e-7 degrees.');
    end
end
