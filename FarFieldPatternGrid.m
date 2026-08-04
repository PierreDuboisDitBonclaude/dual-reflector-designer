function pattern = FarFieldPatternGrid(model, theta_values_deg, ...
        phi_values_deg, polarization_basis, execution_options)
%FARFIELDPATTERNGRID Evaluate one or more complete spherical phi cuts.
%
%   theta_values_deg contains the theta samples of every cut.
%   phi_values_deg contains the constant phi values of the cuts.
%   The physical PO currents are supplied in model and are therefore
%   calculated only once before this function is called.

    if nargin < 4 || isempty(polarization_basis)
        polarization_basis = 'ludwig3_linear_x';
    end
    if nargin < 5
        execution_options = struct();
    end

    theta_values_deg = validate_axis(theta_values_deg, 'theta_values_deg');
    phi_values_deg = validate_axis(phi_values_deg, 'phi_values_deg');
    [theta_grid, phi_grid] = ndgrid(theta_values_deg, phi_values_deg);

    pattern = FarFieldPatternCut(model, theta_grid(:), phi_grid(:), '', ...
        polarization_basis, execution_options);
    pattern.cut_grid = struct( ...
        'theta_values_deg', theta_values_deg, ...
        'phi_values_deg', phi_values_deg, ...
        'theta_count', numel(theta_values_deg), ...
        'phi_count', numel(phi_values_deg), ...
        'shape', [numel(theta_values_deg), numel(phi_values_deg)]);
end

function value = validate_axis(value, name)
    if ~isnumeric(value) || isempty(value) || any(~isfinite(value(:)))
        error('%s must contain finite numeric values.', name);
    end
    value = value(:);
end
