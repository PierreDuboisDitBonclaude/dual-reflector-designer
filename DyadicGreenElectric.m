function [E_total, H_total, green] = DyadicGreenElectric( ...
        x_obs, x_src, j_src, integration_weight, phys, calculate_electric)
%DYADICGREENELECTRIC Fully vectorized electric-current Green propagation.
%
%   [E_total, H_total] = DyadicGreenElectric( ...
%       x_obs, x_src, j_src, integration_weight, phys)
%   [E_total, H_total] = DyadicGreenElectric(..., calculate_electric)
%
%   x_obs    Mx3 observation points in global coordinates.
%   x_src    Nx3 source points in global coordinates.
%   j_src    Nx3 electric surface current density at the source points.
%   integration_weight
%             Nx1 patch areas or direct quadrature area weights.
%   phys     Struct from gen_phys.
%   calculate_electric
%            Optional logical switch. The default is true. If false, only
%            the magnetic field is evaluated and E_total is returned as [].
%
%   The result arrays E_total and H_total are Mx3. All M*N source-observer
%   pairs are evaluated in matrix form without a source or observer loop.
%
%       H = sum_i grad(G_i) x J_i dS_i
%
%       E = -j omega mu0 sum_i (G_i I + Hess(G_i)/k^2) J_i dS_i
%
%   The optional third output is intended for a single observation point
%   and retains the detailed Revision-5 diagnostic arrays.

    if nargin < 6 || isempty(calculate_electric)
        calculate_electric = true;
    end
    if ~isscalar(calculate_electric) || ...
            ~(islogical(calculate_electric) || isnumeric(calculate_electric))
        error('calculate_electric must be a logical scalar.');
    end
    calculate_electric = logical(calculate_electric);

    x_obs = ensure_n_by_3(x_obs, 'x_obs');
    x_src = ensure_n_by_3(x_src, 'x_src');
    j_src = ensure_n_by_3(j_src, 'j_src');
    integration_weight = integration_weight(:);

    source_count = size(x_src, 1);
    observation_count = size(x_obs, 1);
    if source_count ~= size(j_src, 1) || ...
            source_count ~= numel(integration_weight)
        error(['x_src, j_src and integration_weight must describe the ', ...
            'same number of source points.']);
    end
    if nargout > 2 && observation_count ~= 1
        error('Detailed Green diagnostics are available for one observation point only.');
    end

    % Pair matrices: every row belongs to one observation point and every
    % column belongs to one source integration point.
    delta_x = bsxfun(@minus, x_obs(:, 1), x_src(:, 1).');
    delta_y = bsxfun(@minus, x_obs(:, 2), x_src(:, 2).');
    delta_z = bsxfun(@minus, x_obs(:, 3), x_src(:, 3).');
    distance = sqrt(delta_x .^ 2 + delta_y .^ 2 + delta_z .^ 2);

    if any(distance(:) <= 0)
        error('Source and observation points must not coincide.');
    end

    direction_x = delta_x ./ distance;
    direction_y = delta_y ./ distance;
    direction_z = delta_z ./ distance;
    clear delta_x delta_y delta_z

    k = phys.k;
    phase_kernel = exp(-1j * k .* distance) ./ (4 * pi);
    G1 = -phase_kernel .* (1 + 1j * k .* distance) ./ distance .^ 2;

    gradient_x = G1 .* direction_x;
    gradient_y = G1 .* direction_y;
    gradient_z = G1 .* direction_z;

    weighted_current = bsxfun(@times, j_src, integration_weight);
    H_total = zeros(observation_count, 3);
    H_total(:, 1) = gradient_y * weighted_current(:, 3) - ...
        gradient_z * weighted_current(:, 2);
    H_total(:, 2) = gradient_z * weighted_current(:, 1) - ...
        gradient_x * weighted_current(:, 3);
    H_total(:, 3) = gradient_x * weighted_current(:, 2) - ...
        gradient_y * weighted_current(:, 1);

    if nargout > 2
        H_contribution = bsxfun(@times, [ ...
            gradient_y .* j_src(:, 3).' - gradient_z .* j_src(:, 2).'; ...
            gradient_z .* j_src(:, 1).' - gradient_x .* j_src(:, 3).'; ...
            gradient_x .* j_src(:, 2).' - gradient_y .* j_src(:, 1).'].' , ...
            integration_weight);
    else
        H_contribution = [];
    end
    clear gradient_x gradient_y gradient_z weighted_current

    if calculate_electric
        G = phase_kernel ./ distance;
        G2 = phase_kernel .* ...
            (2 + 2j * k .* distance - k ^ 2 .* distance .^ 2) ./ ...
            distance .^ 3;
        radial_derivative = G1 ./ distance;

        radial_current = ...
            bsxfun(@times, direction_x, j_src(:, 1).') + ...
            bsxfun(@times, direction_y, j_src(:, 2).') + ...
            bsxfun(@times, direction_z, j_src(:, 3).');

        omega_mu_factor = -1j * (2 * pi * phys.f) * phys.mu_0;
        [E_x, contribution_x] = electric_component( ...
            direction_x, j_src(:, 1), radial_current, G, G2, ...
            radial_derivative, k, integration_weight, omega_mu_factor, ...
            nargout > 2);
        [E_y, contribution_y] = electric_component( ...
            direction_y, j_src(:, 2), radial_current, G, G2, ...
            radial_derivative, k, integration_weight, omega_mu_factor, ...
            nargout > 2);
        [E_z, contribution_z] = electric_component( ...
            direction_z, j_src(:, 3), radial_current, G, G2, ...
            radial_derivative, k, integration_weight, omega_mu_factor, ...
            nargout > 2);
        E_total = [E_x, E_y, E_z];

        if nargout > 2
            E_contribution = [ ...
                contribution_x, contribution_y, contribution_z];
        else
            E_contribution = [];
        end
    else
        G = [];
        G2 = [];
        E_contribution = [];
        E_total = [];
    end

    if nargout > 2
        green = struct();
        green.r = distance(:);
        green.r_hat = [ ...
            direction_x(:), direction_y(:), direction_z(:)];
        green.phase_kernel = phase_kernel(:);
        green.G = G(:);
        green.G1 = G1(:);
        green.G2 = G2(:);
        green.E_contribution = E_contribution;
        green.H_contribution = H_contribution;
    end
end

function [E_component, source_contribution] = electric_component( ...
        direction_component, current_component, radial_current, G, G2, ...
        radial_derivative, k, integration_weight, omega_mu_factor, diagnostics)
    radial_part = direction_component .* radial_current;
    transverse_part = bsxfun(@minus, current_component.', radial_part);
    hessian_current = G2 .* radial_part + ...
        radial_derivative .* transverse_part;
    dyadic_current = bsxfun(@times, G, current_component.') + ...
        hessian_current ./ k ^ 2;

    E_component = omega_mu_factor .* ...
        (dyadic_current * integration_weight);
    if diagnostics
        source_contribution = omega_mu_factor .* ...
            (dyadic_current.' .* integration_weight);
    else
        source_contribution = [];
    end
end

function value = ensure_n_by_3(value, name)
    if isvector(value) && numel(value) == 3
        value = value(:).';
    end
    if size(value, 2) ~= 3
        error('%s must be an Nx3 array.', name);
    end
end
