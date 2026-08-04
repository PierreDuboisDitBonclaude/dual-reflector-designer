function selected = PTDConvergenceSelectPattern( ...
        full_pattern, theta_values_deg, phi_values_deg)
%PTDCONVERGENCESELECTPATTERN Select a Cartesian subgrid from a PO pattern.

    if ~isfield(full_pattern, 'cut_grid')
        error('The PO base pattern requires cut_grid metadata.');
    end
    full_theta = full_pattern.cut_grid.theta_values_deg(:);
    full_phi = full_pattern.cut_grid.phi_values_deg(:);
    theta_indices = matching_indices(full_theta, theta_values_deg(:), ...
        'Theta');
    phi_indices = matching_indices(full_phi, phi_values_deg(:), 'Phi');
    full_theta_count = numel(full_theta);
    indices = zeros(numel(theta_indices) * numel(phi_indices), 1);
    write_index = 0;
    for phi_index = 1:numel(phi_indices)
        rows = write_index + (1:numel(theta_indices));
        indices(rows) = theta_indices + ...
            (phi_indices(phi_index) - 1) .* full_theta_count;
        write_index = write_index + numel(theta_indices);
    end

    selected = full_pattern;
    full_row_count = full_theta_count * numel(full_phi);
    names = fieldnames(full_pattern);
    for field_index = 1:numel(names)
        name = names{field_index};
        value = full_pattern.(name);
        if isnumeric(value) && ~isscalar(value) && ...
                size(value, 1) == full_row_count
            selected.(name) = value(indices, :);
        end
    end
    [theta_grid, phi_grid] = ndgrid( ...
        theta_values_deg(:), phi_values_deg(:));
    selected.theta_deg = theta_grid(:);
    selected.phi_deg = phi_grid(:);
    selected.cut_grid = struct( ...
        'theta_values_deg', theta_values_deg(:), ...
        'phi_values_deg', phi_values_deg(:), ...
        'theta_count', numel(theta_values_deg), ...
        'phi_count', numel(phi_values_deg), ...
        'shape', [numel(theta_values_deg), numel(phi_values_deg)]);
end

function indices = matching_indices(full_values, requested, axis_name)
    indices = zeros(numel(requested), 1);
    for index = 1:numel(requested)
        [difference, match] = min(abs(full_values - requested(index)));
        if isempty(match) || difference > 1e-10
            error('%s convergence point %.12g is absent from PO pattern.', ...
                axis_name, requested(index));
        end
        indices(index) = match;
    end
end
