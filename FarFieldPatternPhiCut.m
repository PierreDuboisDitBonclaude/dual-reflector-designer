function cut = FarFieldPatternPhiCut(pattern, phi_value_deg, tolerance_deg)
%FARFIELDPATTERNPHICUT Extract one complete phi cut from a pattern grid.

    if nargin < 3 || isempty(tolerance_deg)
        tolerance_deg = 1e-7;
    end
    if ~isstruct(pattern) || ~isfield(pattern, 'cut_grid')
        error('pattern.cut_grid is required.');
    end
    phi_values = pattern.cut_grid.phi_values_deg(:);
    [difference, phi_index] = min(abs(phi_values - phi_value_deg));
    if isempty(difference) || difference > tolerance_deg
        error('Pattern does not contain phi = %.12g deg.', phi_value_deg);
    end

    theta_count = pattern.cut_grid.theta_count;
    sample_count = theta_count * pattern.cut_grid.phi_count;
    rows = (phi_index - 1) * theta_count + (1:theta_count);
    cut = pattern;
    names = fieldnames(pattern);
    for field_index = 1:numel(names)
        name = names{field_index};
        value = pattern.(name);
        if isnumeric(value) && ~isscalar(value) && ...
                size(value, 1) == sample_count
            cut.(name) = value(rows, :);
        end
    end
    cut.theta_deg = pattern.cut_grid.theta_values_deg(:);
    cut.phi_deg = repmat(phi_values(phi_index), theta_count, 1);
    cut.cut_phi_deg = phi_values(phi_index);
    cut.cut_grid = struct( ...
        'theta_values_deg', cut.theta_deg, ...
        'phi_values_deg', phi_values(phi_index), ...
        'theta_count', theta_count, ...
        'phi_count', 1, ...
        'shape', [theta_count, 1]);
end
