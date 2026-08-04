function [I_edge, M_edge, diagnostics] = ...
        PTDShoreYaghjianEquivalentCurrents( ...
            edge, incident, observation_direction, phys, settings)
%PTDSHOREYAGHJIYAN EQUIVALENTCURRENTS Public PTD as line currents.
%
%   The public Shore-Yaghjian TM/TE far-field coefficients are converted
%   algebraically into direction-dependent electric and magnetic line
%   currents along the sampled edge. For this project's exp(-j*k*r)
%   radiation operator,
%
%       E_theta =  j*k*eta_0*I_edge*sin(theta),
%       E_phi   = -j*k*M_edge*sin(theta).
%
%   Applying the inverse relations makes the far field of these currents
%   algebraically identical to PTDShoreYaghjianContribution. The same
%   currents can then be propagated to finite-distance targets by the
%   project's complete Green operator.

    if nargin < 5 || isempty(settings)
        settings = PTDSettings(struct());
    end
    [sx, sy, sz] = direction_components( ...
        observation_direction, edge.point_count);
    validate_incident(edge, incident);

    x_sign = settings.shore_frame_x_sign;
    y_sign = settings.shore_frame_y_sign;
    z_sign = x_sign .* y_sign;
    x_hat = x_sign .* edge.x_hat;
    y_hat = y_sign .* edge.normal;
    z_hat = z_sign .* edge.t_hat;

    direction_to_source = normalize_rows(incident.direction_to_source);
    if strcmp(settings.shore_incident_vector, 'propagation')
        direction_to_source = -direction_to_source;
    end
    cos_theta_0 = clamp_real(sum(direction_to_source .* z_hat, 2)).';
    theta_0 = acos(cos_theta_0);
    sin_theta_0 = max(sin(theta_0), settings.minimum_sin_beta);
    local_source_x = sum(direction_to_source .* x_hat, 2).';
    local_source_y = sum(direction_to_source .* y_hat, 2).';
    phi_0 = mod(atan2(local_source_y, local_source_x), 2 * pi);

    E_iz = sum(incident.E_xyz .* z_hat, 2).';
    H_iz = sum(incident.H_xyz .* z_hat, 2).';
    if strcmp(settings.shore_phasor_mapping, 'public_edge')
        E_iz = -conj(E_iz);
        H_iz = -conj(H_iz);
    end
    local_x = project_pairwise(sx, sy, sz, x_hat);
    local_y = project_pairwise(sx, sy, sz, y_hat);
    cos_theta = clamp_real(project_pairwise(sx, sy, sz, z_hat));
    sin_theta = hypot(local_x, local_y);
    sin_theta_safe = max(sin_theta, settings.minimum_sin_beta);
    cos_phi = local_x ./ sin_theta_safe;
    sin_phi = local_y ./ sin_theta_safe;

    sin_alpha_half = auxiliary_sin_alpha_half( ...
        sx, sy, sz, x_hat, z_hat, sin_theta, cos_phi, ...
        sin_theta_0, cos_theta_0, settings);
    sin_alpha_half = regularize_complex( ...
        sin_alpha_half, settings.eec_denominator_floor);
    cos_phi_0_half_abs = abs(cos(phi_0 ./ 2));
    shared_denominator = regularize_complex( ...
        bsxfun(@plus, cos_phi_0_half_abs, sin_alpha_half), ...
        settings.eec_denominator_floor);

    tm_factor = bsxfun(@times, ...
        E_iz ./ (sin_theta_0 .^ 2), sin_theta);
    tm_factor = tm_factor .* bsxfun(@rdivide, ...
        2 .* sin(phi_0 ./ 2), shared_denominator);

    side_sign = sign(pi - phi_0);
    side_sign(side_sign == 0) = 1;
    te_denominator = regularize_complex( ...
        bsxfun(@times, sin_alpha_half, shared_denominator), ...
        settings.eec_denominator_floor);
    theta_term = bsxfun(@times, cos_phi, cos_theta) + ...
        bsxfun(@times, ...
            1 + bsxfun(@times, ...
                2 .* cos_phi_0_half_abs, sin_alpha_half), ...
            bsxfun(@times, sin_theta, ...
                cos_theta_0 ./ sin_theta_0));
    te_factor = bsxfun(@rdivide, ...
        -side_sign .* phys.eta_0_imp .* H_iz ./ sin_theta_0, ...
        te_denominator);

    theta_coefficient = ...
        settings.shore_tm_sign .* tm_factor - ...
        settings.shore_te_sign .* settings.shore_te_theta_sign .* ...
        te_factor .* theta_term;
    phi_coefficient = ...
        settings.shore_te_sign .* settings.shore_te_phi_sign .* ...
        te_factor .* sin_phi;

    I_edge = theta_coefficient ./ ...
        (1j .* phys.k .* phys.eta_0_imp .* sin_theta_safe);
    M_edge = -phi_coefficient ./ ...
        (1j .* phys.k .* sin_theta_safe);

    contribution_scale = settings.shore_contribution_scale;
    if strncmpi(edge.name, 'Sub', 3)
        contribution_scale = contribution_scale .* ...
            settings.shore_sub_contribution_scale;
    elseif strncmpi(edge.name, 'Main', 4)
        contribution_scale = contribution_scale .* ...
            settings.shore_main_contribution_scale;
    end
    I_edge = contribution_scale .* I_edge;
    M_edge = contribution_scale .* M_edge;

    invalid = ~isfinite(real(I_edge)) | ~isfinite(imag(I_edge)) | ...
        ~isfinite(real(M_edge)) | ~isfinite(imag(M_edge));
    I_edge(invalid) = 0;
    M_edge(invalid) = 0;
    diagnostics = struct( ...
        'method', 'public_tm_te_inverse_radiation_map', ...
        'theta_incident', theta_0.', ...
        'phi_incident', phi_0.', ...
        'invalid_entry_count', nnz(invalid));
end

function sin_alpha_half = auxiliary_sin_alpha_half( ...
        sx, sy, sz, x_hat, z_hat, sin_theta, cos_phi, ...
        sin_theta_0, cos_theta_0, settings)
    if strcmp(settings.shore_alpha_model, 'edge_spectral')
        spectral_axis = ...
            sin_theta_0(:) .* x_hat - cos_theta_0(:) .* z_hat;
        cos_gamma = clamp_real(project_pairwise( ...
            sx, sy, sz, spectral_axis));
        mu = bsxfun(@rdivide, ...
            bsxfun(@minus, cos_gamma, cos_theta_0 .^ 2), ...
            sin_theta_0 .^ 2);
        sin_alpha_half = sqrt(complex((1 - mu) ./ 2, 0));
    else
        alpha_argument = bsxfun(@rdivide, ...
            sin_theta, sin_theta_0) .* cos_phi;
        alpha = acos(complex(alpha_argument, 0));
        sin_alpha_half = sin(alpha ./ 2);
    end
    if strcmp(settings.shore_alpha_branch, 'project_convention')
        sin_alpha_half = conj(sin_alpha_half);
    end
end

function [sx, sy, sz] = direction_components(direction, source_count)
    if iscell(direction)
        if numel(direction) ~= 3
            error('Pairwise directions need three component matrices.');
        end
        sx = direction{1};
        sy = direction{2};
        sz = direction{3};
        return;
    end
    direction = normalize_rows(direction);
    sx = repmat(direction(:, 1), 1, source_count);
    sy = repmat(direction(:, 2), 1, source_count);
    sz = repmat(direction(:, 3), 1, source_count);
end

function value = project_pairwise(sx, sy, sz, basis)
    value = ...
        bsxfun(@times, sx, basis(:, 1).') + ...
        bsxfun(@times, sy, basis(:, 2).') + ...
        bsxfun(@times, sz, basis(:, 3).');
end

function validate_incident(edge, incident)
    fields = {'E_xyz', 'H_xyz', 'direction_to_source'};
    for index = 1:numel(fields)
        name = fields{index};
        if ~isfield(incident, name) || ...
                size(incident.(name), 1) ~= edge.point_count || ...
                size(incident.(name), 2) ~= 3
            error('Incident field %s needs one row per edge point.', name);
        end
    end
end

function value = regularize_complex(value, floor_value)
    small = abs(value) < floor_value;
    if any(small(:))
        phase = exp(1j .* angle(value(small)));
        phase(~isfinite(phase)) = 1;
        value(small) = floor_value .* phase;
    end
end

function value = clamp_real(value)
    value = max(-1, min(1, real(value)));
end

function rows = normalize_rows(rows)
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD direction has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
end
