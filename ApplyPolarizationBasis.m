function pattern = ApplyPolarizationBasis(pattern, basis, phys)
%APPLYPOLARIZATIONBASIS Project stored far fields onto a selected basis.
%
%   The operation uses the already computed complex E_theta/E_phi fields.
%   It therefore changes only the representation, not the PO solution.

    if nargin < 2 || isempty(basis)
        basis = 'ludwig3_linear_x';
    end
    if nargin < 3 || isempty(phys)
        if isfield(pattern, 'phys')
            phys = pattern.phys;
        else
            error('phys is required when pattern.phys is unavailable.');
        end
    end

    basis = canonical_basis(basis);
    components = {'feed', 'sub', 'main', 'total'};
    optional_components = { ...
        'sub_po', 'sub_ptd', 'main_po', 'main_ptd', 'ptd_total'};
    for optional_index = 1:numel(optional_components)
        candidate = optional_components{optional_index};
        if isfield(pattern, ['E_', candidate, '_theta']) && ...
                isfield(pattern, ['E_', candidate, '_phi'])
            components{end + 1} = candidate; %#ok<AGROW>
        end
    end
    phi = pattern.phi_deg(:) * pi / 180;

    for component_index = 1:numel(components)
        component = components{component_index};
        theta_field = ['E_', component, '_theta'];
        phi_field = ['E_', component, '_phi'];
        if ~isfield(pattern, theta_field) || ~isfield(pattern, phi_field)
            error('Pattern is missing %s or %s.', theta_field, phi_field);
        end

        E_theta = pattern.(theta_field)(:);
        E_phi = pattern.(phi_field)(:);
        E_ludwig_x = E_theta .* cos(phi) - E_phi .* sin(phi);
        E_ludwig_y = E_theta .* sin(phi) + E_phi .* cos(phi);

        switch basis
            case 'ludwig3_linear_x'
                E_co = E_ludwig_x;
                E_cross = E_ludwig_y;
            case 'ludwig3_linear_y'
                E_co = E_ludwig_y;
                E_cross = -E_ludwig_x;
            case 'circular_rhcp'
                E_co = (E_ludwig_x + 1j .* E_ludwig_y) ./ sqrt(2);
                E_cross = (E_ludwig_x - 1j .* E_ludwig_y) ./ sqrt(2);
            case 'circular_lhcp'
                E_co = (E_ludwig_x - 1j .* E_ludwig_y) ./ sqrt(2);
                E_cross = (E_ludwig_x + 1j .* E_ludwig_y) ./ sqrt(2);
            otherwise
                error('Unsupported polarization basis: %s', basis);
        end

        pattern.(['E_', component, '_ludwig_x']) = E_ludwig_x;
        pattern.(['E_', component, '_ludwig_y']) = E_ludwig_y;
        pattern.(['E_', component, '_co']) = E_co;
        pattern.(['E_', component, '_cross']) = E_cross;
        pattern.(['E_', component, '_co_abs']) = abs(E_co);
        pattern.(['E_', component, '_cross_abs']) = abs(E_cross);
    end

    co_reference = max(abs(pattern.E_total_co));
    if isempty(co_reference) || co_reference <= 0
        co_reference = 1;
    end

    for component_index = 1:numel(components)
        component = components{component_index};
        E_co = pattern.(['E_', component, '_co']);
        E_cross = pattern.(['E_', component, '_cross']);
        pattern.(['E_', component, '_co_db']) = db20(abs(E_co), co_reference);
        pattern.(['E_', component, '_cross_db']) = db20(abs(E_cross), co_reference);
        pattern.(['E_', component, '_co_dbi']) = field_to_dbi(E_co, phys);
        pattern.(['E_', component, '_cross_dbi']) = field_to_dbi(E_cross, phys);
    end

    pattern.co_reference = co_reference;
    pattern.polarization_basis = basis;
    pattern.polarization_basis_label = basis_label(basis);
end

function value = db20(amplitude, reference)
    floor_value = 1e-300;
    value = 20 * log10(max(amplitude, floor_value) ./ reference);
end

function value = field_to_dbi(field_value, phys)
    floor_value = 1e-300;
    radiation_intensity = max(abs(field_value), floor_value) .^ 2 ./ ...
        (2 * phys.eta_0_imp);
    value = 10 * log10(radiation_intensity);
end

function basis = canonical_basis(value)
    value = lower(strtrim(char(value)));
    if any(strcmp(value, {'ludwig3_linear_x', 'linear_x', ...
            'ludwig iii linear x'}))
        basis = 'ludwig3_linear_x';
    elseif any(strcmp(value, {'ludwig3_linear_y', 'linear_y', ...
            'ludwig iii linear y'}))
        basis = 'ludwig3_linear_y';
    elseif any(strcmp(value, {'circular_rhcp', 'rhcp', 'circular rhcp'}))
        basis = 'circular_rhcp';
    elseif any(strcmp(value, {'circular_lhcp', 'lhcp', 'circular lhcp'}))
        basis = 'circular_lhcp';
    else
        error('Unknown polarization basis: %s', value);
    end
end

function label = basis_label(basis)
    switch basis
        case 'ludwig3_linear_x'
            label = 'Ludwig III Linear X';
        case 'ludwig3_linear_y'
            label = 'Ludwig III Linear Y';
        case 'circular_rhcp'
            label = 'Circular RHCP';
        case 'circular_lhcp'
            label = 'Circular LHCP';
    end
end
