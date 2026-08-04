function result = PTDShoreYaghjianBlock( ...
        targets, prepared, phys, settings, mode, observation_radius, ...
        calculate_electric, calculate_magnetic)
%PTDSHOREYAGHJIANBLOCK Vectorized target block of the public PTD formula.
%
%   The matrix rows are target points and the columns are edge points.
%   No PO current or PO propagation routine is called from this function.

    target_count = size(targets, 1);
    source_count = prepared.source_count;
    if target_count == 0
        result = empty_result(0, calculate_electric, calculate_magnetic);
        return;
    end

    point_x = prepared.point(:, 1).';
    point_y = prepared.point(:, 2).';
    point_z = prepared.point(:, 3).';
    if strcmp(mode, 'near')
        direction_x = bsxfun(@minus, targets(:, 1), point_x);
        direction_y = bsxfun(@minus, targets(:, 2), point_y);
        direction_z = bsxfun(@minus, targets(:, 3), point_z);
        distance = sqrt(direction_x .^ 2 + direction_y .^ 2 + ...
            direction_z .^ 2);
        direction_x = direction_x ./ distance;
        direction_y = direction_y ./ distance;
        direction_z = direction_z ./ distance;
        phase = exp(-1j .* phys.k .* distance);
        common = phase ./ (4 .* pi .* distance);
    else
        direction_x = repmat(targets(:, 1), 1, source_count);
        direction_y = repmat(targets(:, 2), 1, source_count);
        direction_z = repmat(targets(:, 3), 1, source_count);
        source_phase = direction_x .* point_x + ...
            direction_y .* point_y + direction_z .* point_z;
        phase = exp(-1j .* phys.k .* observation_radius) .* ...
            exp(1j .* settings.shore_far_source_phase_sign .* ...
            phys.k .* source_phase);
        common = phase ./ (4 .* pi .* observation_radius);
    end

    x_x = prepared.x_hat(:, 1).';
    x_y = prepared.x_hat(:, 2).';
    x_z = prepared.x_hat(:, 3).';
    y_x = prepared.y_hat(:, 1).';
    y_y = prepared.y_hat(:, 2).';
    y_z = prepared.y_hat(:, 3).';
    z_x = prepared.z_hat(:, 1).';
    z_y = prepared.z_hat(:, 2).';
    z_z = prepared.z_hat(:, 3).';

    local_x = direction_x .* x_x + direction_y .* x_y + ...
        direction_z .* x_z;
    local_y = direction_x .* y_x + direction_y .* y_y + ...
        direction_z .* y_z;
    cos_theta = clamp(direction_x .* z_x + direction_y .* z_y + ...
        direction_z .* z_z);
    sin_theta = hypot(local_x, local_y);
    zero_sin_theta = (sin_theta == 0);
    safe_sin_theta = sin_theta + zero_sin_theta;
    cos_phi = local_x ./ safe_sin_theta + zero_sin_theta;
    sin_phi = local_y ./ safe_sin_theta;

    theta_x = cos_theta .* cos_phi .* x_x + ...
        cos_theta .* sin_phi .* y_x - sin_theta .* z_x;
    theta_y = cos_theta .* cos_phi .* x_y + ...
        cos_theta .* sin_phi .* y_y - sin_theta .* z_y;
    theta_z = cos_theta .* cos_phi .* x_z + ...
        cos_theta .* sin_phi .* y_z - sin_theta .* z_z;
    phi_x = -sin_phi .* x_x + cos_phi .* y_x;
    phi_y = -sin_phi .* x_y + cos_phi .* y_y;
    phi_z = -sin_phi .* x_z + cos_phi .* y_z;

    spectral_x = prepared.spectral_axis(:, 1).';
    spectral_y = prepared.spectral_axis(:, 2).';
    spectral_z = prepared.spectral_axis(:, 3).';
    cos_gamma = clamp(direction_x .* spectral_x + ...
        direction_y .* spectral_y + direction_z .* spectral_z);
    cos_theta_0 = prepared.cos_theta_0.';
    sin_theta_0 = prepared.sin_theta_0.';
    mu = (cos_gamma - cos_theta_0 .^ 2) ./ (sin_theta_0 .^ 2);
    sin_alpha_half = sqrt(complex((1 - mu) ./ 2, 0));
    if strcmp(settings.shore_alpha_branch, 'project_convention')
        sin_alpha_half = conj(sin_alpha_half);
    end
    sin_alpha_half = regularize_complex( ...
        sin_alpha_half, settings.eec_denominator_floor);

    cos_phi_0_half_abs = prepared.cos_phi_0_half_abs.';
    shared_denominator = regularize_complex( ...
        cos_phi_0_half_abs + sin_alpha_half, ...
        settings.eec_denominator_floor);
    tm_scalar = common .* bsxfun(@times, ...
        sin_theta ./ shared_denominator, prepared.tm_strength.');

    theta_term = cos_phi .* cos_theta + ...
        (1 + 2 .* cos_phi_0_half_abs .* sin_alpha_half) .* ...
        sin_theta .* prepared.cot_theta_0.';
    te_denominator = regularize_complex( ...
        sin_alpha_half .* shared_denominator, ...
        settings.eec_denominator_floor);
    te_scalar = common .* bsxfun(@times, ...
        1 ./ te_denominator, ...
        phys.eta_0_imp .* prepared.te_strength.');
    te_x = settings.shore_te_phi_sign .* sin_phi .* phi_x - ...
        settings.shore_te_theta_sign .* theta_term .* theta_x;
    te_y = settings.shore_te_phi_sign .* sin_phi .* phi_y - ...
        settings.shore_te_theta_sign .* theta_term .* theta_y;
    te_z = settings.shore_te_phi_sign .* sin_phi .* phi_z - ...
        settings.shore_te_theta_sign .* theta_term .* theta_z;

    pair_e_x = tm_scalar .* theta_x + te_scalar .* te_x;
    pair_e_y = tm_scalar .* theta_y + te_scalar .* te_y;
    pair_e_z = tm_scalar .* theta_z + te_scalar .* te_z;

    result = struct();
    if calculate_electric
        result.E = [sum(pair_e_x, 2), ...
            sum(pair_e_y, 2), sum(pair_e_z, 2)];
    else
        result.E = [];
    end
    if calculate_magnetic
        pair_h_x = (direction_y .* pair_e_z - ...
            direction_z .* pair_e_y) ./ phys.eta_0_imp;
        pair_h_y = (direction_z .* pair_e_x - ...
            direction_x .* pair_e_z) ./ phys.eta_0_imp;
        pair_h_z = (direction_x .* pair_e_y - ...
            direction_y .* pair_e_x) ./ phys.eta_0_imp;
        result.H = [sum(pair_h_x, 2), ...
            sum(pair_h_y, 2), sum(pair_h_z, 2)];
    else
        result.H = [];
    end
end

function result = empty_result(count, calculate_electric, calculate_magnetic)
    result = struct();
    if calculate_electric
        result.E = complex(zeros(count, 3));
    else
        result.E = [];
    end
    if calculate_magnetic
        result.H = complex(zeros(count, 3));
    else
        result.H = [];
    end
end

function values = clamp(values)
    values = max(-1, min(1, real(values)));
end

function values = regularize_complex(values, floor_value)
    small = abs(values) < floor_value;
    phase = exp(1j .* angle(values));
    values = values .* (~small) + floor_value .* phase .* small;
end