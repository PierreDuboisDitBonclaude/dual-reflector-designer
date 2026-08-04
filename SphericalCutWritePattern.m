function file_path = SphericalCutWritePattern( ...
        pattern, file_path, field_role, identification)
%SPHERICALCUTWRITEPATTERN Write one calculated field as spherical CUT data.
%
%   The file uses ICOMP=1, ICUT=1 and NCOMP=2. The designer's electric
%   field is converted to the linear CUT field convention so that
%   20*log10(abs(F)) reproduces the original dBi values on re-import.

    if nargin < 4 || isempty(identification)
        identification = 'Dual Reflector Designer';
    end
    if nargin < 3 || isempty(field_role)
        field_role = 'total';
    end
    field_role = canonical_role(field_role);
    validate_pattern(pattern, field_role);

    [folder_name, base_name, extension] = fileparts(file_path);
    if isempty(extension)
        extension = '.cut';
    end
    if isempty(folder_name)
        folder_name = pwd;
    end
    file_path = fullfile(folder_name, [base_name, extension]);

    file_id = fopen(file_path, 'w');
    if file_id < 0
        error('Could not open CUT file for writing: %s.', file_path);
    end
    cleanup = onCleanup(@() fclose(file_id));

    eta_0 = pattern.phys.eta_0_imp;
    scale = sqrt(2 * eta_0);
    phi_values = pattern_phi_values(pattern);
    theta_field = ['E_', field_role, '_theta'];
    phi_field = ['E_', field_role, '_phi'];

    for phi_index = 1:numel(phi_values)
        cut = extract_phi_cut(pattern, phi_values(phi_index));
        theta = cut.theta_deg(:);
        theta_increment = uniform_increment(theta);
        F_theta = cut.(theta_field)(:) ./ scale;
        F_phi = cut.(phi_field)(:) ./ scale;

        fprintf(file_id, '%s | field=%s | phi=%.10g deg\n', ...
            char(identification), field_role_label(field_role), ...
            phi_values(phi_index));
        fprintf(file_id, ...
            '%.10E %.10E %d %.10E 1 1 2\n', ...
            theta(1), theta_increment, numel(theta), ...
            phi_values(phi_index));
        for sample_index = 1:numel(theta)
            fprintf(file_id, ...
                ' %.12E %.12E %.12E %.12E\n', ...
                real(F_theta(sample_index)), imag(F_theta(sample_index)), ...
                real(F_phi(sample_index)), imag(F_phi(sample_index)));
        end
    end
    fprintf(file_id, '---end of data file---\n');
    clear cleanup;
end

function role = canonical_role(value)
    value = lower(strtrim(char(value)));
    if any(strcmp(value, {'total', 'complete'}))
        role = 'total';
    elseif any(strcmp(value, {'main', 'main_reflector'}))
        role = 'main';
    elseif any(strcmp(value, {'sub', 'subreflector'}))
        role = 'sub';
    elseif any(strcmp(value, {'feed', 'direct', 'direct_feed'}))
        role = 'feed';
    else
        error('Unsupported CUT field role: %s.', value);
    end
end

function validate_pattern(pattern, role)
    required = {'theta_deg', 'phi_deg', 'phys', ...
        ['E_', role, '_theta'], ['E_', role, '_phi']};
    for field_index = 1:numel(required)
        if ~isstruct(pattern) || ~isfield(pattern, required{field_index})
            error('Pattern is missing "%s".', required{field_index});
        end
    end
    if ~isfield(pattern.phys, 'eta_0_imp') || ...
            ~isfinite(pattern.phys.eta_0_imp) || ...
            pattern.phys.eta_0_imp <= 0
        error('Pattern has no valid free-space impedance.');
    end
end

function values = pattern_phi_values(pattern)
    if isfield(pattern, 'cut_grid')
        values = pattern.cut_grid.phi_values_deg(:);
    else
        values = unique(pattern.phi_deg(:), 'stable');
    end
end

function cut = extract_phi_cut(pattern, phi_value)
    if isfield(pattern, 'cut_grid')
        cut = FarFieldPatternPhiCut(pattern, phi_value);
        return;
    end
    rows = abs(pattern.phi_deg(:) - phi_value) <= 1e-7;
    cut = pattern;
    names = fieldnames(pattern);
    sample_count = numel(pattern.theta_deg);
    for field_index = 1:numel(names)
        name = names{field_index};
        value = pattern.(name);
        if isnumeric(value) && ~isscalar(value) && ...
                size(value, 1) == sample_count
            cut.(name) = value(rows, :);
        end
    end
    cut.theta_deg = pattern.theta_deg(rows);
    cut.phi_deg = pattern.phi_deg(rows);
end

function increment = uniform_increment(theta)
    if numel(theta) < 2
        error('A CUT requires at least two theta samples.');
    end
    differences = diff(theta);
    increment = differences(1);
    tolerance = 1e-9 * max(1, max(abs(theta)));
    if ~isfinite(increment) || abs(increment) <= eps || ...
            any(abs(differences - increment) > tolerance)
        error('CUT theta samples must be uniformly spaced.');
    end
end

function label = field_role_label(role)
    switch role
        case 'total'
            label = 'Total';
        case 'main'
            label = 'Main';
        case 'sub'
            label = 'Subreflector';
        otherwise
            label = 'Direct Feed';
    end
end
