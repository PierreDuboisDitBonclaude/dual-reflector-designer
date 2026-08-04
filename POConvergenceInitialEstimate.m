function [counts, details] = POConvergenceInitialEstimate( ...
        model, requested_counts)
%POCONVERGENCEINITIALESTIMATE Estimate a useful electrical-size start grid.
%
%   The estimate is only a preconditioner. The convergence test still
%   decides whether the resulting radial/Phi counts are sufficient.

    requested_counts = validate_counts(requested_counts);
    details = struct( ...
        'used', false, ...
        'requested_counts', requested_counts, ...
        'estimated_counts', requested_counts, ...
        'radial_length_m', [NaN, NaN], ...
        'rim_perimeter_m', [NaN, NaN], ...
        'wavelength_m', NaN);
    counts = requested_counts;

    if ~isstruct(model) || ~isfield(model, 'phys') || ...
            ~isfield(model.phys, 'lambda') || ...
            ~isfinite(model.phys.lambda) || model.phys.lambda <= 0
        return;
    end

    [sub_length, sub_radius] = surface_dimensions(model, 'sub');
    [main_length, main_radius] = surface_dimensions(model, 'main');
    if any(~isfinite([sub_length, sub_radius, ...
            main_length, main_radius]))
        return;
    end

    wavelength = model.phys.lambda;
    radial_length = [sub_length, main_length];
    perimeter = 2 * pi .* [sub_radius, main_radius];

    radial_estimate = ceil(2.5 .* radial_length ./ wavelength + 5);
    phi_estimate = ceil(1.015 .* perimeter ./ wavelength + 9);
    estimated_counts = [ ...
        radial_estimate(1), phi_estimate(1), ...
        radial_estimate(2), phi_estimate(2)];
    estimated_counts([2, 4]) = max(10, estimated_counts([2, 4]));

    counts = max(requested_counts, estimated_counts);
    details.used = true;
    details.estimated_counts = estimated_counts;
    details.radial_length_m = radial_length;
    details.rim_perimeter_m = perimeter;
    details.wavelength_m = wavelength;
end

function [radial_length, outer_radius] = surface_dimensions(model, name)
    radial_length = NaN;
    outer_radius = NaN;
    if ~isfield(model, name)
        return;
    end
    surface = model.(name);
    if isfield(surface, 'conic') && ...
            isfield(surface.conic, 'rho_min') && ...
            isfield(surface.conic, 'rho_max')
        rho_min = surface.conic.rho_min;
        rho_max = surface.conic.rho_max;
        if all(isfinite([rho_min, rho_max]))
            radial_length = abs(rho_max - rho_min);
            outer_radius = max(abs([rho_min, rho_max]));
            return;
        end
    end
    if isfield(surface, 'r') && isfinite(surface.r)
        radial_length = abs(surface.r);
        outer_radius = abs(surface.r);
    end
end

function value = validate_counts(value)
    if ~isnumeric(value) || numel(value) ~= 4 || ...
            any(~isfinite(value(:))) || any(value(:) < 1) || ...
            any(value(:) ~= round(value(:)))
        error('PO convergence counts must be four positive integers.');
    end
    value = reshape(value, 1, 4);
end
