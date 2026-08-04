function projected = SphericalCutProject(cut, basis, phys)
%SPHERICALCUTPROJECT Project a parsed CUT onto the designer's PO basis.
%
%   Spherical far-field CUT components use a normalized linear
%   field units. The normalization already contains the free-space
%   impedance and peak-to-RMS factor. The corresponding magnitude level is
%   therefore 20*log10(abs(F)); do not apply |E|^2/(2*eta_0) again.

    basis = canonical_basis(basis);
    %#ok<NASGU> Keep phys in the public signature shared by display callers.
    phi = cut.phi_deg(:) * pi / 180;
    E_theta = cut.E_theta(:);
    E_phi = cut.E_phi(:);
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
    end

    projected = struct();
    projected.theta_deg = cut.theta_deg(:);
    projected.phi_deg = cut.cut_phi_deg;
    projected.E_co = E_co;
    projected.E_cross = E_cross;
    projected.E_co_dbi = cut_field_to_db(E_co);
    projected.E_cross_dbi = cut_field_to_db(E_cross);
    projected.magnitude_scale = 'spherical CUT linear field magnitude';
end

function basis = canonical_basis(value)
    value = lower(strtrim(char(value)));
    if any(strcmp(value, {'ludwig3_linear_x', 'linear_x'}))
        basis = 'ludwig3_linear_x';
    elseif any(strcmp(value, {'ludwig3_linear_y', 'linear_y'}))
        basis = 'ludwig3_linear_y';
    elseif any(strcmp(value, {'circular_rhcp', 'rhcp'}))
        basis = 'circular_rhcp';
    elseif any(strcmp(value, {'circular_lhcp', 'lhcp'}))
        basis = 'circular_lhcp';
    else
        error('Unsupported polarization basis: %s', value);
    end
end

function value = cut_field_to_db(field_value)
    floor_value = 1e-300;
    value = 20 * log10(max(abs(field_value), floor_value));
end
