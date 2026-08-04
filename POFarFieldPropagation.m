function [E, execution] = POFarFieldPropagation( ...
        surface, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options)
%POFARFIELDPROPAGATION Blocked far field for CPU and GPU backends.

    if nargin < 5 || isempty(observation_radius)
        observation_radius = 1;
    end
    if nargin < 6
        execution_options = struct();
    end
    options = POExecutionOptions(execution_options);

    theta = theta_deg(:) * pi / 180;
    phi = phi_deg(:) * pi / 180;
    if isscalar(phi)
        phi = repmat(phi, size(theta));
    end
    if numel(theta) ~= numel(phi)
        error('theta_deg and phi_deg must have the same number of entries.');
    end
    directions = [ ...
        sin(theta) .* cos(phi), ...
        sin(theta) .* sin(phi), ...
        cos(theta)];
    weighted_currents = bsxfun(@times, ...
        surface.current.j_xyz, surface.integration_weight);
    common_factor = -1j * (2 * pi * phys.f) * phys.mu_0 * ...
        exp(-1j * phys.k * observation_radius) / ...
        (4 * pi * observation_radius);

    if options.native_cpu_enabled && ~options.cpu_nufft_enabled
        if options.native_cpu_parallel
            thread_count = options.worker_count;
        else
            thread_count = 1;
        end
        native_timer = tic;
        E = DRDNativeCPU('farfield', double(directions), ...
            double(surface.x_global), double(weighted_currents), ...
            double(phys.k), double(common_factor), double(thread_count));
        native_seconds = toc(native_timer);
        plan = struct( ...
            'method', 'native_cpu_far_field_direct_double', ...
            'block_count', 1, ...
            'observation_count', size(directions, 1), ...
            'source_count', size(surface.x_global, 1), ...
            'backend', 'native_cpu', ...
            'precision', 'double', ...
            'thread_count', thread_count);
        execution = struct( ...
            'options', options, ...
            'plan', plan, ...
            'native_timing', struct('total_seconds', native_seconds));
        return;
    end

    if options.use_direct_cuda_far_field
        [E, execution] = direct_cuda_far_field( ...
            directions, surface.x_global, weighted_currents, ...
            phys.k, common_factor, options);
        return;
    end
    if options.use_nufft
        [E, execution] = nufft_far_field( ...
            directions, phi_deg, surface.x_global, weighted_currents, ...
            phys.k, common_factor, options);
        if options.validate_nufft
            [E, execution] = validate_nufft_far_field( ...
                E, execution, directions, phi_deg, ...
                surface.x_global, weighted_currents, ...
                phys.k, common_factor, options);
        end
        return;
    end

    plan = POBuildBlockPlan(size(directions, 1), ...
        size(surface.x_global, 1), 'far_field', options);
    if strcmp(options.mode, 'gpu')
        if strcmp(options.environment, 'octave')
            E = POFarFieldGPUOctave(directions, surface.x_global, ...
                weighted_currents, phys.k, common_factor, plan);
        else
            E = POFarFieldGPUMATLAB(directions, surface.x_global, ...
                weighted_currents, phys.k, common_factor, plan);
        end
    else
        block_function = @(range) far_field_cpu_block(range, ...
            directions, surface.x_global, weighted_currents, ...
            phys.k, common_factor);
        if strcmp(options.mode, 'cpu_parallel')
            if strcmp(options.environment, 'octave')
                blocks = POFarFieldParallelOctave( ...
                    directions, surface.x_global, weighted_currents, ...
                    phys.k, common_factor, plan, options.worker_count);
            else
                blocks = POExecuteBlocksMATLAB( ...
                    block_function, plan, options.worker_count);
            end
        else
            blocks = POExecuteBlocksSerial(block_function, plan);
        end
        E = vertcat(blocks{:});
    end

    execution = struct('options', options, 'plan', plan);
end

function [E, execution] = direct_cuda_far_field( ...
        directions, source_points, weighted_currents, ...
        k, common_factor, options)
    cuda_dir = fullfile(fileparts(mfilename('fullpath')), 'cuda');
    addpath(cuda_dir);
    if strcmp(options.environment, 'octave')
        [E, timing] = POFarFieldCUDAOctave( ...
            double(directions), double(source_points), ...
            double(weighted_currents), double(k), ...
            double(common_factor));
        runtime = 'octave_native';
    else
        [E, timing] = POFarFieldCUDAMATLAB( ...
            double(directions), double(source_points), ...
            double(weighted_currents), double(k), ...
            double(common_factor), 'direct', 64);
        runtime = 'matlab_cuda';
    end
    plan = struct();
    plan.method = 'cuda_far_field_direct_double';
    plan.block_count = ceil(size(directions, 1) / 64);
    plan.backend = 'gpu';
    plan.runtime = runtime;
    plan.precision = 'double';
    execution = struct( ...
        'options', options, ...
        'plan', plan, ...
        'cuda_timing', timing);
end

function [E, execution] = validate_nufft_far_field( ...
        E, execution, directions, phi_deg, source_points, ...
        weighted_currents, k, common_factor, options)
    indices = validation_indices( ...
        phi_deg, options.validation_direction_count);
    [direct_samples, direct_execution] = direct_cuda_far_field( ...
        directions(indices, :), source_points, weighted_currents, ...
        k, common_factor, options);
    nufft_samples = E(indices, :);
    difference = nufft_samples - direct_samples;
    relative_l2 = norm(difference(:)) / ...
        max(norm(direct_samples(:)), realmin);
    maximum_absolute = max(abs(difference(:)));
    sample_norm = sqrt(sum(abs(direct_samples).^2, 2));
    difference_norm = sqrt(sum(abs(difference).^2, 2));
    relative_floor = max(max(sample_norm) * 1e-12, realmin);
    maximum_relative = max( ...
        difference_norm ./ max(sample_norm, relative_floor));
    passed = relative_l2 <= options.validation_relative_tolerance;

    validation = struct();
    validation.method = 'direct_cuda_double_samples';
    validation.sample_count = numel(indices);
    validation.indices = indices;
    validation.relative_l2 = relative_l2;
    validation.maximum_relative = maximum_relative;
    validation.maximum_absolute = maximum_absolute;
    validation.tolerance = options.validation_relative_tolerance;
    validation.pass = passed;
    validation.fallback_used = false;
    validation.direct_execution = direct_execution;

    if ~passed
        [E, fallback_execution] = direct_cuda_far_field( ...
            directions, source_points, weighted_currents, ...
            k, common_factor, options);
        validation.fallback_used = true;
        validation.fallback_execution = fallback_execution;
        execution.plan.method = ...
            'cuda_far_field_direct_double_validation_fallback';
        execution.plan.block_count = ...
            fallback_execution.plan.block_count;
    end
    execution.validation = validation;
end

function indices = validation_indices(phi_deg, requested_count)
    group_ids = phi_cut_group_ids(phi_deg);
    groups = unique(group_ids(:), 'stable');
    per_group = max(2, ceil(requested_count / numel(groups)));
    indices = zeros(0, 1);
    for group_index = 1:numel(groups)
        rows = find(group_ids == groups(group_index));
        local_count = min(per_group, numel(rows));
        local = unique(round(linspace( ...
            1, numel(rows), local_count))).';
        indices = [indices; rows(local)]; %#ok<AGROW>
    end
    indices = unique(indices, 'stable');
    if numel(indices) > requested_count
        keep = unique(round(linspace( ...
            1, numel(indices), requested_count)));
        indices = indices(keep);
    end
end

function [E, execution] = nufft_far_field( ...
        directions, phi_deg, source_points, weighted_currents, ...
        k, common_factor, options)
    nufft_dir = fullfile(fileparts(mfilename('fullpath')), 'nufft');
    addpath(nufft_dir);

    cut_group_ids = phi_cut_group_ids(phi_deg);
    if options.native_cpu_parallel
        cpu_nufft_threads = options.worker_count;
    else
        cpu_nufft_threads = 1;
    end
    if options.cpu_nufft_enabled
        upsampling_factor = 2.0;
    else
        upsampling_factor = 1.25;
    end
    if strcmp(options.environment, 'octave')
        if options.cpu_nufft_enabled
            [E, timing, diagnostics] = POFarFieldNUFFTCPUOctave( ...
                double(directions), double(source_points), ...
                double(weighted_currents), double(k), ...
                double(common_factor), double(options.nufft_tolerance), ...
                double(upsampling_factor), cut_group_ids, ...
                double(cpu_nufft_threads));
            nufft_backend = 'cpu';
        else
            if ~exist(fullfile(nufft_dir, ...
                    'POFarFieldNUFFTOctave.m'), 'file')
                error(['The experimental Octave NUFFT far-field ', ...
                    'implementation is missing.']);
            end
            [E, timing, diagnostics] = POFarFieldNUFFTOctave( ...
                double(directions), double(source_points), ...
                double(weighted_currents), double(k), ...
                double(common_factor), double(options.nufft_tolerance), ...
                double(upsampling_factor), cut_group_ids);
            nufft_backend = 'gpu';
        end
    else
        if ~exist(fullfile(nufft_dir, ...
                'POFarFieldNUFFTMATLAB.m'), 'file')
            error(['The experimental MATLAB NUFFT far-field ', ...
                'implementation is missing.']);
        end
        if options.cpu_nufft_enabled
            nufft_backend = 'cpu';
        else
            nufft_backend = 'gpu';
        end
        if options.cpu_nufft_enabled
            matlab_thread_count = cpu_nufft_threads;
        else
            matlab_thread_count = [];
        end
        [E, timing, diagnostics] = POFarFieldNUFFTMATLAB( ...
            double(directions), double(source_points), ...
            double(weighted_currents), double(k), ...
            double(common_factor), nufft_backend, ...
            double(options.nufft_tolerance), double(upsampling_factor), ...
            cut_group_ids, matlab_thread_count);
    end

    plan = struct();
    plan.method = 'nufft';
    plan.block_count = diagnostics.cut_group_count;
    plan.tolerance = options.nufft_tolerance;
    plan.upsampling_factor = upsampling_factor;
    plan.backend = nufft_backend;
    if options.cpu_nufft_enabled
        plan.thread_count = cpu_nufft_threads;
    end
    execution = struct( ...
        'options', options, ...
        'plan', plan, ...
        'nufft_timing', timing, ...
        'nufft_diagnostics', diagnostics);
end

function group_ids = phi_cut_group_ids(phi_deg)
    phi_deg = double(phi_deg(:));
    group_ids = zeros(size(phi_deg));
    group_values = zeros(0, 1);
    tolerance_deg = 1e-10;
    for row = 1:numel(phi_deg)
        match = find(abs(group_values - phi_deg(row)) <= ...
            tolerance_deg, 1);
        if isempty(match)
            group_values(end + 1, 1) = phi_deg(row); %#ok<AGROW>
            match = numel(group_values);
        end
        group_ids(row) = match;
    end
end

function E_block = far_field_cpu_block(range, directions, patch_points, ...
        weighted_currents, k, common_factor)
    rows = range(1):range(2);
    direction_block = directions(rows, :);
    E_block = POFarFieldBlockCPU(direction_block, patch_points, ...
        weighted_currents, k, common_factor);
end
