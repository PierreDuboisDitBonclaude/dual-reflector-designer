function [E, H] = PTDShoreYaghjianGPUOctave( ...
        targets, prepared, phys, settings, mode, observation_radius, ...
        calculate_electric, calculate_magnetic, plan)
%PTDSHOREYAGHJIANGPUOCTAVE Evaluate PTD blocks through Octave OCL.
%
%   Coordinate vectors are kept separate because OCL only supports
%   contiguous submatrix indexing. The coefficient is identical to the
%   CPU/MATLAB-GPU Shore-Yaghjian block.

    pkg load ocl;
    target_x_gpu = gpuArray(targets(:, 1));
    target_y_gpu = gpuArray(targets(:, 2));
    target_z_gpu = gpuArray(targets(:, 3));
    source = gpu_source_vectors(prepared, phys);
    target_count = size(targets, 1);
    if calculate_electric
        E = complex(zeros(target_count, 3));
    else
        E = [];
    end
    if calculate_magnetic
        H = complex(zeros(target_count, 3));
    else
        H = [];
    end

    for block_index = 1:plan.block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        block = octave_gpu_block( ...
            target_x_gpu(rows), target_y_gpu(rows), target_z_gpu(rows), ...
            source, phys, settings, mode, observation_radius, ...
            calculate_electric, calculate_magnetic);
        if calculate_electric
            E(rows, 1) = gather(block.E_x);
            E(rows, 2) = gather(block.E_y);
            E(rows, 3) = gather(block.E_z);
        end
        if calculate_magnetic
            H(rows, 1) = gather(block.H_x);
            H(rows, 2) = gather(block.H_y);
            H(rows, 3) = gather(block.H_z);
        end
    end
end

function result = octave_gpu_block( ...
        target_x, target_y, target_z, source, phys, settings, mode, ...
        observation_radius, calculate_electric, calculate_magnetic)
    block_count = numel(target_x);
    source_count = source.count;
    point_x = repmat(source.point_x.', block_count, 1);
    point_y = repmat(source.point_y.', block_count, 1);
    point_z = repmat(source.point_z.', block_count, 1);
    x_x = repmat(source.x_x.', block_count, 1);
    x_y = repmat(source.x_y.', block_count, 1);
    x_z = repmat(source.x_z.', block_count, 1);
    y_x = repmat(source.y_x.', block_count, 1);
    y_y = repmat(source.y_y.', block_count, 1);
    y_z = repmat(source.y_z.', block_count, 1);
    z_x = repmat(source.z_x.', block_count, 1);
    z_y = repmat(source.z_y.', block_count, 1);
    z_z = repmat(source.z_z.', block_count, 1);
    spectral_x = repmat(source.spectral_x.', block_count, 1);
    spectral_y = repmat(source.spectral_y.', block_count, 1);
    spectral_z = repmat(source.spectral_z.', block_count, 1);
    cos_theta_0 = repmat(source.cos_theta_0.', block_count, 1);
    sin_theta_0 = repmat(source.sin_theta_0.', block_count, 1);
    cos_phi_0_half_abs = repmat( ...
        source.cos_phi_0_half_abs.', block_count, 1);
    cot_theta_0 = repmat(source.cot_theta_0.', block_count, 1);
    tm_strength = repmat(source.tm_strength.', block_count, 1);
    te_strength = repmat(source.te_strength.', block_count, 1);
    tm_strength_h = repmat(source.tm_strength_h.', block_count, 1);
    te_strength_h = repmat(source.te_strength_h.', block_count, 1);
    if strcmp(mode, 'near')
        direction_x = repmat(target_x, 1, source_count) - ...
            point_x;
        direction_y = repmat(target_y, 1, source_count) - ...
            point_y;
        direction_z = repmat(target_z, 1, source_count) - ...
            point_z;
        distance = sqrt(direction_x .^ 2 + direction_y .^ 2 + ...
            direction_z .^ 2);
        direction_x = direction_x ./ distance;
        direction_y = direction_y ./ distance;
        direction_z = direction_z ./ distance;
        common = exp(complex(0, -phys.k) .* distance) ./ ...
            (4 .* pi .* distance);
    else
        direction_x = repmat(target_x, 1, source_count);
        direction_y = repmat(target_y, 1, source_count);
        direction_z = repmat(target_z, 1, source_count);
        source_phase = direction_x .* point_x + ...
            direction_y .* point_y + ...
            direction_z .* point_z;
        common = exp(complex(0, -phys.k .* observation_radius)) .* ...
            exp(complex(0, settings.shore_far_source_phase_sign .* ...
            phys.k) .* source_phase) ./ ...
            (4 .* pi .* observation_radius);
    end

    local_x = direction_x .* x_x + ...
        direction_y .* x_y + direction_z .* x_z;
    local_y = direction_x .* y_x + ...
        direction_y .* y_y + direction_z .* y_z;
    cos_theta = clamp_gpu(direction_x .* z_x + ...
        direction_y .* z_y + direction_z .* z_z);
    sin_theta = sqrt(local_x .^ 2 + local_y .^ 2);
    zero_sin_theta = (sin_theta == 0);
    safe_sin_theta = sin_theta + zero_sin_theta;
    cos_phi = local_x ./ safe_sin_theta + zero_sin_theta;
    sin_phi = local_y ./ safe_sin_theta;

    theta_x = cos_theta .* cos_phi .* x_x + ...
        cos_theta .* sin_phi .* y_x - ...
        sin_theta .* z_x;
    theta_y = cos_theta .* cos_phi .* x_y + ...
        cos_theta .* sin_phi .* y_y - ...
        sin_theta .* z_y;
    theta_z = cos_theta .* cos_phi .* x_z + ...
        cos_theta .* sin_phi .* y_z - ...
        sin_theta .* z_z;
    phi_x = -sin_phi .* x_x + cos_phi .* y_x;
    phi_y = -sin_phi .* x_y + cos_phi .* y_y;
    phi_z = -sin_phi .* x_z + cos_phi .* y_z;

    cos_gamma = clamp_gpu(direction_x .* spectral_x + ...
        direction_y .* spectral_y + ...
        direction_z .* spectral_z);
    mu = (cos_gamma - cos_theta_0 .^ 2) ./ ...
        (sin_theta_0 .^ 2);
    sin_alpha_half = sqrt(complex((1 - mu) ./ 2));
    if strcmp(settings.shore_alpha_branch, 'project_convention')
        sin_alpha_half = conj(sin_alpha_half);
    end
    sin_alpha_half = regularize_gpu( ...
        sin_alpha_half, settings.eec_denominator_floor);
    shared_denominator = regularize_gpu( ...
        cos_phi_0_half_abs + sin_alpha_half, ...
        settings.eec_denominator_floor);
    tm_base = common .* (sin_theta ./ shared_denominator);
    tm_scalar = tm_base .* tm_strength;

    theta_term = cos_phi .* cos_theta + ...
        (1 + 2 .* cos_phi_0_half_abs .* sin_alpha_half) .* ...
        sin_theta .* cot_theta_0;
    te_denominator = regularize_gpu( ...
        sin_alpha_half .* shared_denominator, ...
        settings.eec_denominator_floor);
    te_base = common .* (1 ./ te_denominator);
    te_scalar = te_base .* te_strength;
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
        result.E_x = sum(pair_e_x, 2);
        result.E_y = sum(pair_e_y, 2);
        result.E_z = sum(pair_e_z, 2);
    end
    if calculate_magnetic
        tm_scalar_h = tm_base .* tm_strength_h;
        te_scalar_h = te_base .* te_strength_h;
        pair_h_source_x = ...
            tm_scalar_h .* theta_x + te_scalar_h .* te_x;
        pair_h_source_y = ...
            tm_scalar_h .* theta_y + te_scalar_h .* te_y;
        pair_h_source_z = ...
            tm_scalar_h .* theta_z + te_scalar_h .* te_z;
        result.H_x = sum(direction_y .* pair_h_source_z - ...
            direction_z .* pair_h_source_y, 2);
        result.H_y = sum(direction_z .* pair_h_source_x - ...
            direction_x .* pair_h_source_z, 2);
        result.H_z = sum(direction_x .* pair_h_source_y - ...
            direction_y .* pair_h_source_x, 2);
    end
end

function source = gpu_source_vectors(prepared, phys)
    source = struct();
    source.count = prepared.source_count;
    source.point_x = gpuArray(prepared.point(:, 1));
    source.point_y = gpuArray(prepared.point(:, 2));
    source.point_z = gpuArray(prepared.point(:, 3));
    source.x_x = gpuArray(prepared.x_hat(:, 1));
    source.x_y = gpuArray(prepared.x_hat(:, 2));
    source.x_z = gpuArray(prepared.x_hat(:, 3));
    source.y_x = gpuArray(prepared.y_hat(:, 1));
    source.y_y = gpuArray(prepared.y_hat(:, 2));
    source.y_z = gpuArray(prepared.y_hat(:, 3));
    source.z_x = gpuArray(prepared.z_hat(:, 1));
    source.z_y = gpuArray(prepared.z_hat(:, 2));
    source.z_z = gpuArray(prepared.z_hat(:, 3));
    source.spectral_x = gpuArray(prepared.spectral_axis(:, 1));
    source.spectral_y = gpuArray(prepared.spectral_axis(:, 2));
    source.spectral_z = gpuArray(prepared.spectral_axis(:, 3));
    source.cos_theta_0 = gpuArray(prepared.cos_theta_0);
    source.sin_theta_0 = gpuArray(prepared.sin_theta_0);
    source.cos_phi_0_half_abs = gpuArray(prepared.cos_phi_0_half_abs);
    source.cot_theta_0 = gpuArray(prepared.cot_theta_0);
    source.tm_strength = gpuArray(prepared.tm_strength);
    source.te_strength = gpuArray( ...
        prepared.te_strength .* phys.eta_0_imp);
    source.tm_strength_h = gpuArray( ...
        prepared.tm_strength ./ phys.eta_0_imp);
    source.te_strength_h = gpuArray(prepared.te_strength);
end

function values = clamp_gpu(values)
    values = max(-1, min(1, real(values)));
end

function values = regularize_gpu(values, floor_value)
    small = abs(values) < floor_value;
    phase = exp(complex(0, 1) .* angle(values));
    values = values .* (~small) + floor_value .* phase .* small;
end