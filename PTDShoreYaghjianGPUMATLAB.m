function [E, H] = PTDShoreYaghjianGPUMATLAB( ...
        targets, prepared, phys, settings, mode, observation_radius, ...
        calculate_electric, calculate_magnetic, plan)
%PTDSHOREYAGHJIANGPUMATLAB Evaluate independent PTD blocks on one GPU.

    targets_gpu = gpuArray(double(targets));
    prepared_gpu = move_prepared_to_gpu(prepared);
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
        block = PTDShoreYaghjianBlock( ...
            targets_gpu(rows, :), prepared_gpu, phys, settings, mode, ...
            observation_radius, calculate_electric, calculate_magnetic);
        if calculate_electric
            E(rows, :) = gather(block.E);
        end
        if calculate_magnetic
            H(rows, :) = gather(block.H);
        end
    end
end

function output = move_prepared_to_gpu(input)
    output = input;
    names = { ...
        'point', 'x_hat', 'y_hat', 'z_hat', 'spectral_axis', ...
        'cos_theta_0', 'sin_theta_0', 'cos_phi_0_half_abs', ...
        'cot_theta_0', 'tm_strength', 'te_strength'};
    for index = 1:numel(names)
        output.(names{index}) = gpuArray(input.(names{index}));
    end
end