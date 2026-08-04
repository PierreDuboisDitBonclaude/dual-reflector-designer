function [I_fw, M_fw, diagnostics] = PTDHalfPlaneEquivalentCurrents( ...
        edge, incident, observation_direction, phys, settings)
%PTDHALFPLANEEQUIVALENTCURRENTS PTD-EEC currents of a PEC half-plane.
%
%   I_fw and M_fw are M-by-N matrices. M is the number of observation
%   directions and N is the number of edge points. Each scalar current
%   flows along edge.t_hat. The expressions are the half-plane result of
%   the PTD equivalent-edge-current formulation.
%
%   The angular ray s' points from the edge toward the incident source.
%   incident.direction itself is the physical propagation direction from
%   the source toward the edge.

    if nargin < 5 || isempty(settings)
        settings = PTDSettings(struct());
    end
    if iscell(observation_direction)
        if numel(observation_direction) ~= 3
            error('Pairwise PTD directions need three component matrices.');
        end
        sx = observation_direction{1};
        sy = observation_direction{2};
        sz = observation_direction{3};
    else
        observation_direction = normalize_rows( ...
            ensure_n_by_3(observation_direction, ...
                'observation_direction'));
        sx = observation_direction(:, 1);
        sy = observation_direction(:, 2);
        sz = observation_direction(:, 3);
    end
    require_incident(incident, edge.point_count);

    source_direction = normalize_rows(-incident.direction);
    cos_beta_i = clamp_real(sum(source_direction .* edge.t_hat, 2));
    sin_beta_i = sqrt(max(0, 1 - cos_beta_i .^ 2));
    sin_beta_i = max(sin_beta_i, settings.minimum_sin_beta);
    cos_phi_i = sum(source_direction .* edge.x_hat, 2) ./ sin_beta_i;
    sin_phi_i = sum(source_direction .* edge.normal, 2) ./ sin_beta_i;
    phi_i = atan2(real(sin_phi_i), real(cos_phi_i));
    phi_i(phi_i < 0) = phi_i(phi_i < 0) + 2 * pi;

    E_t = sum(incident.E_xyz .* edge.t_hat, 2).';
    H_t = sum(incident.H_xyz .* edge.t_hat, 2).';
    cos_beta_i = cos_beta_i.';
    sin_beta_i = sin_beta_i.';
    phi_i = phi_i.';
    cos_phi_i = cos(phi_i);
    sin_phi_i = sin(phi_i);

    cos_beta = ...
        bsxfun(@times, sx, edge.t_hat(:, 1).') + ...
        bsxfun(@times, sy, edge.t_hat(:, 2).') + ...
        bsxfun(@times, sz, edge.t_hat(:, 3).');
    cos_beta = clamp_real(cos_beta);
    sin_beta = sqrt(max(0, 1 - cos_beta .^ 2));
    sin_beta_safe = max(sin_beta, settings.minimum_sin_beta);
    x_component = ...
        bsxfun(@times, sx, edge.x_hat(:, 1).') + ...
        bsxfun(@times, sy, edge.x_hat(:, 2).') + ...
        bsxfun(@times, sz, edge.x_hat(:, 3).');
    n_component = ...
        bsxfun(@times, sx, edge.normal(:, 1).') + ...
        bsxfun(@times, sy, edge.normal(:, 2).') + ...
        bsxfun(@times, sz, edge.normal(:, 3).');
    cos_phi = x_component ./ sin_beta_safe;
    sin_phi = n_component ./ sin_beta_safe;

    relative_azimuth_cosine = ...
        bsxfun(@times, cos_phi, cos_phi_i) + ...
        bsxfun(@times, sin_phi, sin_phi_i);
    cos_gamma = ...
        bsxfun(@times, sin_beta_safe, sin_beta_i) .* ...
        relative_azimuth_cosine + ...
        bsxfun(@times, cos_beta, cos_beta_i);
    mu = bsxfun(@rdivide, ...
        bsxfun(@minus, cos_gamma, cos_beta_i .^ 2), ...
        sin_beta_i .^ 2);

    root_one_minus_mu = sqrt(complex(1 - mu));
    root_one_minus_mu = regularize_complex( ...
        root_one_minus_mu, settings.eec_denominator_floor);
    common_denominator = bsxfun(@plus, mu, cos_phi_i);
    common_denominator = regularize_complex( ...
        common_denominator, settings.eec_denominator_floor);

    root_two = sqrt(2);
    half_sin_i = sin(phi_i ./ 2);
    half_cos_i = cos(phi_i ./ 2);
    cot_beta_i = cos_beta_i ./ sin_beta_i;
    cot_beta = cos_beta ./ sin_beta_safe;
    eta = phys.eta_0_imp;
    admittance = 1 / eta;
    k = phys.k;

    electric_term = bsxfun(@times, ...
        2j * admittance ./ (k .* sin_beta_i .^ 2), E_t);
    electric_term = bsxfun(@times, electric_term, ...
        root_two .* half_sin_i);
    electric_term = bsxfun(@rdivide, electric_term, ...
        common_denominator);
    electric_term = electric_term .* ...
        bsxfun(@minus, root_one_minus_mu, ...
            root_two .* half_cos_i);

    magnetic_bracket = bsxfun(@plus, ...
        cot_beta_i .* cos_phi_i, cot_beta .* cos_phi);
    magnetic_bracket = magnetic_bracket + ...
        bsxfun(@times, root_two .* half_cos_i, ...
            bsxfun(@minus, bsxfun(@times, mu, cot_beta_i), ...
                cot_beta .* cos_phi) ./ root_one_minus_mu);
    magnetic_term = bsxfun(@times, ...
        2j ./ (k .* sin_beta_i), H_t);
    magnetic_term = bsxfun(@rdivide, magnetic_term, ...
        common_denominator) .* magnetic_bracket;
    I_fw = electric_term + magnetic_term;

    M_fw = bsxfun(@times, ...
        2j * eta ./ (k .* sin_beta_i), H_t);
    M_fw = M_fw .* sin_phi ./ sin_beta_safe;
    M_fw = bsxfun(@rdivide, M_fw, common_denominator);
    M_fw = M_fw .* (1 - bsxfun(@rdivide, ...
        root_two .* half_cos_i, root_one_minus_mu));

    invalid = ~isfinite(real(I_fw)) | ~isfinite(imag(I_fw)) | ...
        ~isfinite(real(M_fw)) | ~isfinite(imag(M_fw));
    I_fw(invalid) = 0;
    M_fw(invalid) = 0;

    diagnostics = struct( ...
        'beta_incident', acos(cos_beta_i).', ...
        'phi_incident', phi_i.', ...
        'mu', mu, ...
        'regularized_entry_count', nnz(invalid));
end

function require_incident(incident, count)
    fields = {'E_xyz', 'H_xyz', 'direction'};
    for index = 1:numel(fields)
        name = fields{index};
        if ~isfield(incident, name)
            error('PTD incident data is missing %s.', name);
        end
        incident.(name) = ensure_n_by_3(incident.(name), name);
        if size(incident.(name), 1) ~= count
            error('PTD incident field %s needs one row per edge point.', name);
        end
    end
end

function value = regularize_complex(value, floor_value)
    small = abs(value) < floor_value;
    phase = exp(1j .* angle(value(small)));
    phase(~isfinite(phase)) = 1;
    value(small) = floor_value .* phase;
end

function value = clamp_real(value)
    value = max(-1, min(1, real(value)));
end

function value = ensure_n_by_3(value, name)
    if isvector(value) && numel(value) == 3
        value = value(:).';
    end
    if ~isnumeric(value) || size(value, 2) ~= 3
        error('%s must be an Nx3 numeric array.', name);
    end
end

function rows = normalize_rows(rows)
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD propagation direction has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
end
