function pattern = PTDConvergencePattern( ...
        base_pattern, E_delta_main, E_sub_ptd, E_main_ptd, ...
        polarization_basis)
%PTDCONVERGENCEPATTERN Add PTD corrections to one frozen PO pattern.

    require_base_pattern(base_pattern);
    row_count = numel(base_pattern.theta_deg);
    require_field_rows(E_delta_main, row_count, 'E_delta_main');
    require_field_rows(E_sub_ptd, row_count, 'E_sub_ptd');
    require_field_rows(E_main_ptd, row_count, 'E_main_ptd');

    pattern = base_pattern;
    pattern.E_sub_po = base_pattern.E_sub;
    pattern.E_sub_ptd = E_sub_ptd;
    pattern.E_main_po = base_pattern.E_main + E_delta_main;
    pattern.E_main_ptd = E_main_ptd;
    pattern.E_ptd_total = E_sub_ptd + E_main_ptd;
    pattern.E_ptd_induced_main_po = E_delta_main;
    pattern.E_sub = pattern.E_sub_po + E_sub_ptd;
    pattern.E_main = pattern.E_main_po + E_main_ptd;
    pattern.E_total = base_pattern.E_total + ...
        E_delta_main + E_sub_ptd + E_main_ptd;

    names = {'feed', 'sub', 'main', 'total', ...
        'sub_po', 'sub_ptd', 'main_po', 'main_ptd', 'ptd_total'};
    for index = 1:numel(names)
        name = names{index};
        xyz_name = ['E_', name];
        if isfield(pattern, xyz_name)
            [pattern.([xyz_name, '_theta']), ...
                pattern.([xyz_name, '_phi'])] = ...
                xyz_to_spherical_components( ...
                    pattern.(xyz_name), pattern.theta_deg, ...
                    pattern.phi_deg);
        end
    end

    pattern.E_feed_abs = vector_magnitude(pattern.E_feed);
    pattern.E_sub_abs = vector_magnitude(pattern.E_sub);
    pattern.E_main_abs = vector_magnitude(pattern.E_main);
    pattern.E_total_abs = vector_magnitude(pattern.E_total);
    pattern = ApplyPolarizationBasis( ...
        pattern, polarization_basis, pattern.phys);
end

function require_base_pattern(pattern)
    required = {'theta_deg', 'phi_deg', 'phys', ...
        'E_feed', 'E_sub', 'E_main', 'E_total'};
    for index = 1:numel(required)
        if ~isstruct(pattern) || ~isfield(pattern, required{index})
            error('Base PO pattern requires %s.', required{index});
        end
    end
end

function require_field_rows(value, row_count, name)
    if ~isnumeric(value) || size(value, 1) ~= row_count || ...
            size(value, 2) ~= 3
        error('%s must be an N-by-3 field matrix.', name);
    end
end

function [E_theta, E_phi] = xyz_to_spherical_components( ...
        E_xyz, theta_deg, phi_deg)
    theta = theta_deg(:) .* pi ./ 180;
    phi = phi_deg(:) .* pi ./ 180;
    e_theta = [ ...
        cos(theta) .* cos(phi), ...
        cos(theta) .* sin(phi), ...
        -sin(theta)];
    e_phi = [-sin(phi), cos(phi), zeros(size(phi))];
    E_theta = sum(E_xyz .* e_theta, 2);
    E_phi = sum(E_xyz .* e_phi, 2);
end

function value = vector_magnitude(value)
    value = sqrt(sum(abs(value) .^ 2, 2));
end
