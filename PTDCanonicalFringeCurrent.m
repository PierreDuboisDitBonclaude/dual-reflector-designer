function [current_xyz, diagnostics] = PTDCanonicalFringeCurrent( ...
        distance_s, basis, source_x_hat, source_t_hat, k)
%PTDCANONICALFRINGECURRENT Exact-minus-PO half-plane fringe current.
%
%   The formulas are the uniform Sommerfeld half-plane surface currents.
%   distance_s is measured from the edge along the Keller-cone direction.

    distance_s = distance_s(:);
    source_x_hat = ensure_n_by_3(source_x_hat, 'source_x_hat');
    source_t_hat = ensure_n_by_3(source_t_hat, 'source_t_hat');
    count = numel(distance_s);
    required = {'beta', 'phi', 'sin_beta', 'cos_beta', 'H_beta', 'H_phi'};
    for index = 1:numel(required)
        if ~isfield(basis, required{index})
            error('PTD basis is missing %s.', required{index});
        end
    end
    if size(source_x_hat, 1) ~= count || size(source_t_hat, 1) ~= count
        error('PTD source bases must contain one row per distance.');
    end
    if any(distance_s <= 0) || ~isscalar(k) || ~isfinite(k) || k <= 0
        error('PTD distances and wavenumber must be positive.');
    end

    expand_column(basis.beta, count, 'beta');
    phi = expand_column(basis.phi, count, 'phi');
    sin_beta = expand_column(basis.sin_beta, count, 'sin_beta');
    cos_beta = expand_column(basis.cos_beta, count, 'cos_beta');
    H_beta = expand_column(basis.H_beta, count, 'H_beta');
    H_phi = expand_column(basis.H_phi, count, 'H_phi');

    one_minus_direction_cosine = ...
        2 .* sin_beta .^ 2 .* sin(phi ./ 2) .^ 2;
    sigma = k .* distance_s .* one_minus_direction_cosine;
    sigma_floor = 64 * eps(max(1, max(sigma)));
    sigma_regular = max(sigma, sigma_floor);
    transition = PTDTransitionFunction(sigma_regular);

    amplitude = 2 .* exp(-1j * pi / 4) .* ...
        exp(-1j .* k .* distance_s) ./ sqrt(pi .* sigma_regular);
    current_x = -amplitude .* H_beta .* sin_beta .* transition;
    current_t = amplitude .* ( ...
        -H_beta .* cos_beta .* transition + ...
        (H_phi .* sin(phi) ./ 2 - ...
        H_beta .* cos_beta .* cos(phi ./ 2) .^ 2) .* ...
        (2 - 2 .* transition));

    current_xyz = ...
        bsxfun(@times, current_x, source_x_hat) + ...
        bsxfun(@times, current_t, source_t_hat);

    diagnostics = struct();
    diagnostics.sigma = sigma;
    diagnostics.sigma_regular = sigma_regular;
    diagnostics.transition = transition;
    diagnostics.amplitude = amplitude;
    diagnostics.current_x = current_x;
    diagnostics.current_t = current_t;
end

function value = expand_column(value, count, name)
    value = value(:);
    if isscalar(value)
        value = repmat(value, count, 1);
    elseif numel(value) ~= count
        error('PTD basis field %s has an incompatible size.', name);
    end
end

function value = ensure_n_by_3(value, name)
    if isvector(value) && numel(value) == 3
        value = value(:).';
    end
    if ~isnumeric(value) || size(value, 2) ~= 3
        error('%s must be an Nx3 numeric array.', name);
    end
end
