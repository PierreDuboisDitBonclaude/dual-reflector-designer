function [E_total, H_total] = POGreenGPUMATLAB( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, calculate_electric, plan)
%POGREENGPUMATLAB Evaluate Green blocks on one MATLAB GPU.

    observation_gpu = gpuArray(observation_points);
    source_gpu = gpuArray(source_points);
    current_gpu = gpuArray(source_current);
    weight_gpu = gpuArray(source_weight(:));

    observation_count = size(observation_points, 1);
    H_gpu = complex(zeros(observation_count, 3, 'gpuArray'));
    if calculate_electric
        E_gpu = complex(zeros(observation_count, 3, 'gpuArray'));
    else
        E_gpu = [];
    end

    for block_index = 1:plan.block_count
        rows = plan.ranges(block_index, 1):plan.ranges(block_index, 2);
        [E_block, H_block] = green_gpu_block_matlab( ...
            observation_gpu(rows, :), source_gpu, current_gpu, weight_gpu, ...
            phys, calculate_electric);
        H_gpu(rows, :) = H_block;
        if calculate_electric
            E_gpu(rows, :) = E_block;
        end
    end

    H_total = gather(H_gpu);
    if calculate_electric
        E_total = gather(E_gpu);
    else
        E_total = [];
    end
end

function [E_block, H_block] = green_gpu_block_matlab( ...
        observation_points, source_points, source_current, source_weight, ...
        phys, calculate_electric)
    delta_x = bsxfun(@minus, observation_points(:, 1), source_points(:, 1).');
    delta_y = bsxfun(@minus, observation_points(:, 2), source_points(:, 2).');
    delta_z = bsxfun(@minus, observation_points(:, 3), source_points(:, 3).');
    distance = sqrt(delta_x .^ 2 + delta_y .^ 2 + delta_z .^ 2);
    if gather(any(distance(:) <= 0))
        error('Source and observation points must not coincide.');
    end

    direction_x = delta_x ./ distance;
    direction_y = delta_y ./ distance;
    direction_z = delta_z ./ distance;
    clear delta_x delta_y delta_z

    phase_kernel = exp(-1j * phys.k .* distance) ./ (4 * pi);
    G1 = -phase_kernel .* (1 + 1j * phys.k .* distance) ./ distance .^ 2;
    gradient_x = G1 .* direction_x;
    gradient_y = G1 .* direction_y;
    gradient_z = G1 .* direction_z;
    weighted_current = bsxfun(@times, source_current, source_weight);

    H_block = [ ...
        gradient_y * weighted_current(:, 3) - ...
            gradient_z * weighted_current(:, 2), ...
        gradient_z * weighted_current(:, 1) - ...
            gradient_x * weighted_current(:, 3), ...
        gradient_x * weighted_current(:, 2) - ...
            gradient_y * weighted_current(:, 1)];

    if ~calculate_electric
        E_block = [];
        return;
    end

    G = phase_kernel ./ distance;
    G2 = phase_kernel .* ...
        (2 + 2j * phys.k .* distance - phys.k ^ 2 .* distance .^ 2) ./ ...
        distance .^ 3;
    radial_derivative = G1 ./ distance;
    radial_current = ...
        bsxfun(@times, direction_x, source_current(:, 1).') + ...
        bsxfun(@times, direction_y, source_current(:, 2).') + ...
        bsxfun(@times, direction_z, source_current(:, 3).');
    factor = -1j * (2 * pi * phys.f) * phys.mu_0;
    E_block = [ ...
        electric_component(direction_x, source_current(:, 1), ...
            radial_current, G, G2, radial_derivative, phys.k, ...
            source_weight, factor), ...
        electric_component(direction_y, source_current(:, 2), ...
            radial_current, G, G2, radial_derivative, phys.k, ...
            source_weight, factor), ...
        electric_component(direction_z, source_current(:, 3), ...
            radial_current, G, G2, radial_derivative, phys.k, ...
            source_weight, factor)];
end

function component = electric_component(direction_component, ...
        current_component, radial_current, G, G2, radial_derivative, ...
        k, source_weight, factor)
    radial_part = direction_component .* radial_current;
    transverse_part = bsxfun(@minus, current_component.', radial_part);
    hessian_current = G2 .* radial_part + ...
        radial_derivative .* transverse_part;
    dyadic_current = bsxfun(@times, G, current_component.') + ...
        hessian_current ./ k ^ 2;
    component = factor .* (dyadic_current * source_weight);
end
