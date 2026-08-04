function result = DRDHardwareBenchmark(profile_name, input_options)
%DRDHARDWAREBENCHMARK Benchmark usable backends and save the fastest setup.
%
%   Profiles are quick (~1 minute), standard (~10 minutes), extended
%   (~1 hour) and overnight. The deadline limits new test starts; an
%   already-running calculation is allowed to finish safely.

    if nargin < 1 || isempty(profile_name)
        profile_name = 'quick';
    end
    if nargin < 2 || isempty(input_options)
        input_options = struct();
    end
    profile = benchmark_profile(profile_name);
    if isfield(input_options, 'time_budget_seconds')
        profile.time_budget_seconds = double( ...
            input_options.time_budget_seconds);
    end
    if isfield(input_options, 'problem_scale')
        profile.problem_scale = double(input_options.problem_scale);
    end
    if isfield(input_options, 'output_path')
        output_path = char(input_options.output_path);
    else
        output_path = DRDUserDataPath('hardware_profile.json');
    end

    capabilities = DRDSystemCapabilities( ...
        struct('refresh', true, 'run_self_tests', true));
    candidates = benchmark_candidates(capabilities, profile);
    data = benchmark_data(profile.problem_scale);
    measurements = repmat(empty_measurement(), 0, 1);
    reference_green = [];
    reference_far = [];
    total_timer = tic;

    for candidate_index = 1:numel(candidates)
        if toc(total_timer) >= profile.time_budget_seconds && ...
                ~isempty(measurements)
            break;
        end
        candidate = candidates(candidate_index);
        measurement = empty_measurement();
        measurement.label = candidate.label;
        measurement.options = candidate.options;
        timer = tic;
        try
            [~, green_field, green_execution] = POGreenPropagation( ...
                data.observation_points, data.source_points, ...
                data.source_current, data.source_weight, data.phys, ...
                false, candidate.options);
            [far_field, far_execution] = POFarFieldPropagation( ...
                data.surface, data.theta_deg, data.phi_deg, ...
                data.phys, 1, candidate.options);
            if any(~isfinite(green_field(:))) || ...
                    any(~isfinite(far_field(:)))
                error('The backend returned non-finite values.');
            end
            if isempty(reference_green)
                reference_green = green_field;
                reference_far = far_field;
                measurement.green_relative_error = 0;
                measurement.far_relative_error = 0;
            else
                measurement.green_relative_error = relative_error( ...
                    green_field, reference_green);
                measurement.far_relative_error = relative_error( ...
                    far_field, reference_far);
            end
            measurement.acceptance_tolerance = ...
                backend_tolerance(green_execution.options);
            if measurement.green_relative_error > ...
                    measurement.acceptance_tolerance || ...
                    measurement.far_relative_error > ...
                    measurement.acceptance_tolerance
                error(['Backend accuracy check failed: Green %.3e, ', ...
                    'far field %.3e, tolerance %.3e.'], ...
                    measurement.green_relative_error, ...
                    measurement.far_relative_error, ...
                    measurement.acceptance_tolerance);
            end
            measurement.passed = true;
            measurement.resolved_options = green_execution.options;
            measurement.green_backend = ...
                green_execution.options.backend_label;
            if isfield(far_execution.plan, 'method')
                measurement.far_backend = far_execution.plan.method;
            else
                measurement.far_backend = 'direct';
            end
        catch err
            measurement.error = err.message;
        end
        measurement.elapsed_seconds = toc(timer);
        measurements(end + 1, 1) = measurement; %#ok<AGROW>
    end

    passed = find([measurements.passed]);
    if isempty(passed)
        error('No benchmark candidate completed successfully.');
    end
    [~, relative_best] = min([measurements(passed).elapsed_seconds]);
    best_index = passed(relative_best);
    best = measurements(best_index);

    result = struct();
    result.schema_version = 2;
    version_info = DRDVersion();
    result.application_version = version_info.version;
    result.profile = profile;
    result.problem = struct( ...
        'source_count', size(data.source_points, 1), ...
        'observation_count', size(data.observation_points, 1), ...
        'far_field_count', numel(data.theta_deg));
    result.capability_summary = capabilities.summary;
    result.generated_at = datestr(now, 'yyyy-mm-ddTHH:MM:SS');
    result.total_seconds = toc(total_timer);
    result.measurements = measurements;
    result.recommendation = struct( ...
        'label', best.label, ...
        'options', best.resolved_options, ...
        'elapsed_seconds', best.elapsed_seconds);
    result.output_path = output_path;
    write_json(output_path, result);
end

function profile = benchmark_profile(name)
    name = lower(strtrim(char(name)));
    profile = struct('name', name, 'time_budget_seconds', 60, ...
        'problem_scale', 1);
    if strcmp(name, 'quick')
        return;
    elseif strcmp(name, 'standard')
        profile.time_budget_seconds = 600;
        profile.problem_scale = 2;
    elseif strcmp(name, 'extended')
        profile.time_budget_seconds = 3600;
        profile.problem_scale = 4;
    elseif strcmp(name, 'overnight')
        profile.time_budget_seconds = 8 * 3600;
        profile.problem_scale = 8;
    else
        error('Unknown benchmark profile: %s.', name);
    end
end

function candidates = benchmark_candidates(capabilities, profile)
    candidates = repmat(struct('label', '', 'options', struct()), 0, 1);
    candidates(end + 1) = candidate('CPU Serial', struct( ...
        'mode', 'cpu_serial', 'nufft_backend', 'off', ...
        'block_memory_mb', 'Auto', 'allow_fallback', false));

    if capabilities.backends.cpu_parallel.available
        worker_values = unique(max(1, round([ ...
            capabilities.cpu.physical_cores, ...
            capabilities.cpu.recommended_workers, ...
            capabilities.cpu.worker_limit])));
        if strcmp(profile.name, 'quick')
            worker_values = worker_values(end);
        elseif strcmp(profile.name, 'standard') && numel(worker_values) > 2
            worker_values = worker_values([1, end]);
        end
        for worker_index = 1:numel(worker_values)
            workers = worker_values(worker_index);
            candidates(end + 1) = candidate(sprintf( ... %#ok<AGROW>
                'CPU Parallel (%d)', workers), struct( ...
                'mode', 'cpu_parallel', 'worker_count', workers, ...
                'nufft_backend', 'off', 'block_memory_mb', 'Auto', ...
                'allow_fallback', false));
        end
    end
    if capabilities.backends.finufft_cpu.available
        candidates(end + 1) = candidate('FINUFFT CPU', struct( ...
            'mode', 'native_cpu_serial_nufft', 'nufft_backend', 'cpu', ...
            'block_memory_mb', 'Auto', 'allow_fallback', false));
    end
    if capabilities.backends.gpu_generic.available
        candidates(end + 1) = candidate('Generic GPU', struct( ...
            'mode', 'gpu', 'nufft_backend', 'off', ...
            'block_memory_mb', 'Auto', 'allow_fallback', false));
    end
    if capabilities.backends.cuda_direct.available
        candidates(end + 1) = candidate('Native CUDA direct', struct( ...
            'mode', 'cuda_direct_double', 'nufft_backend', 'off', ...
            'use_cuda_green_acceleration', true, ...
            'block_memory_mb', 'Auto', 'allow_fallback', false));
    end
    if capabilities.backends.cuda_nufft.available
        candidates(end + 1) = candidate( ...
            'Native CUDA + cuFINUFFT', struct( ...
            'mode', 'cuda_nufft_fast', 'nufft_backend', 'gpu', ...
            'block_memory_mb', 'Auto', 'allow_fallback', false));
    end
end

function value = candidate(label, options)
    value = struct('label', label, 'options', options);
end

function data = benchmark_data(scale)
    % Keep even the quick profile large enough to measure sustained solver
    % throughput instead of runtime and GPU initialization overhead.
    source_count = max(400, round(2400 * scale));
    target_count = max(200, round(800 * scale));
    angle_count = max(1800, round(10000 * scale));
    source_index = (1:source_count).';
    target_index = (1:target_count).';
    data.source_points = [ ...
        0.08 * sin(0.73 * source_index), ...
        0.08 * cos(0.51 * source_index), ...
        0.12 + 0.05 * sin(0.19 * source_index)];
    data.observation_points = [ ...
        0.6 + 0.1 * sin(0.17 * target_index), ...
        0.1 * cos(0.23 * target_index), ...
        0.9 + 0.15 * sin(0.11 * target_index)];
    data.source_current = [ ...
        exp(1i * 0.11 * source_index), ...
        0.3 * exp(-1i * 0.07 * source_index), ...
        0.1 * exp(1i * 0.05 * source_index)];
    data.source_weight = 1e-4 * ...
        (1 + 0.1 * sin(0.31 * source_index));
    data.theta_deg = linspace(0, 40, angle_count).';
    data.phi_deg = zeros(angle_count, 1);
    data.phys = struct( ...
        'f', 2.1e9, ...
        'mu_0', 4 * pi * 1e-7, ...
        'k', 2 * pi * 2.1e9 / 299792458);
    data.surface = struct( ...
        'x_global', data.source_points, ...
        'integration_weight', data.source_weight, ...
        'current', struct('j_xyz', data.source_current));
end

function measurement = empty_measurement()
    measurement = struct( ...
        'label', '', ...
        'options', struct(), ...
        'resolved_options', struct(), ...
        'passed', false, ...
        'elapsed_seconds', NaN, ...
        'green_relative_error', NaN, ...
        'far_relative_error', NaN, ...
        'acceptance_tolerance', NaN, ...
        'green_backend', '', ...
        'far_backend', '', ...
        'error', '');
end

function value = relative_error(actual, reference)
    value = norm(actual(:) - reference(:)) / ...
        max(norm(reference(:)), eps);
end

function tolerance = backend_tolerance(options)
    tolerance = 1e-11;
    if isfield(options, 'use_mixed_precision') && ...
            logical(options.use_mixed_precision)
        tolerance = 2e-5;
    elseif isfield(options, 'use_nufft') && logical(options.use_nufft)
        tolerance = 5e-8;
    elseif isfield(options, 'mode') && strcmp(options.mode, 'gpu')
        tolerance = 5e-8;
    end
end

function write_json(path_value, value)
    folder = fileparts(path_value);
    if exist(folder, 'dir') == 0
        mkdir(folder);
    end
    file_id = fopen(path_value, 'wt');
    if file_id < 0
        error('Unable to create benchmark profile: %s', path_value);
    end
    cleanup = onCleanup(@() fclose(file_id)); %#ok<NASGU>
    fprintf(file_id, '%s\n', jsonencode(value));
end
