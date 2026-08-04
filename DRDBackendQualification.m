function tests = DRDBackendQualification(capabilities, requested_names)
%DRDBACKENDQUALIFICATION Compare optional backends with a serial CPU reference.
%
%   The test problem is deliberately small. It validates initialization,
%   Double-Precision calculation, data transfer and numerical agreement.

    if nargin < 1 || isempty(capabilities)
        capabilities = DRDSystemCapabilities();
    end
    if nargin < 2 || isempty(requested_names)
        requested_names = { ...
            'cpu_serial', ...
            'cpu_parallel', ...
            'gpu_generic', ...
            'finufft_cpu', ...
            'cuda_direct', ...
            'cufinufft_gpu'};
    end
    if ischar(requested_names)
        requested_names = {requested_names};
    end
    if ~iscell(requested_names)
        error('Requested backend names must be a cell array of text.');
    end

    data = deterministic_test_data();
    reference_options = struct( ...
        'mode', 'cpu_serial', ...
        'block_memory_mb', 8, ...
        'worker_count', 1, ...
        'nufft_backend', 'off', ...
        'use_cuda_green_acceleration', false, ...
        'allow_fallback', false);
    [reference_green, reference_far] = execute_test_case( ...
        data, reference_options);

    tests = repmat(empty_test(), 0, 1);
    for requested_index = 1:numel(requested_names)
        name = char(requested_names{requested_index});
        if ~isfield(capabilities.backends, name)
            tests(end + 1, 1) = skipped_test( ... %#ok<AGROW>
                name, 'Unknown backend name.');
            continue;
        end
        backend = capabilities.backends.(name);
        if ~backend.available && ~strcmp(name, 'cpu_serial')
            tests(end + 1, 1) = skipped_test( ... %#ok<AGROW>
                name, backend.reason);
            continue;
        end
        tests(end + 1, 1) = execute_backend_test( ... %#ok<AGROW>
            name, data, reference_green, reference_far, capabilities);
    end
end

function test = execute_backend_test( ...
        name, data, reference_green, reference_far, capabilities)
    test = empty_test();
    test.name = name;
    timer = tic;
    try
        options = options_for_backend(name, capabilities);
        [candidate_green, candidate_far] = execute_test_case(data, options);
        green_error = relative_error(candidate_green, reference_green);
        far_error = relative_error(candidate_far, reference_far);
        maximum_error = max(green_error, far_error);

        if any(strcmp(name, {'finufft_cpu', 'cufinufft_gpu'}))
            tolerance = 5e-7;
        else
            tolerance = 5e-10;
        end
        if ~isfinite(maximum_error) || maximum_error > tolerance
            error(['Backend result differs from the serial reference: ', ...
                'relative error %.3e, tolerance %.3e.'], ...
                maximum_error, tolerance);
        end

        test.passed = true;
        test.available = true;
        test.message = sprintf( ...
            'Self-test passed (maximum relative error %.3e).', ...
            maximum_error);
        test.max_relative_error = maximum_error;
    catch err
        test.passed = false;
        test.available = false;
        test.message = sprintf('Self-test failed: %s', err.message);
        test.error = err.message;
    end
    test.elapsed_seconds = toc(timer);
    test.tested_at = datestr(now, 'yyyy-mm-ddTHH:MM:SS');
end

function options = options_for_backend(name, capabilities)
    options = struct( ...
        'mode', 'cpu_serial', ...
        'block_memory_mb', 8, ...
        'worker_count', 1, ...
        'nufft_backend', 'off', ...
        'use_cuda_green_acceleration', false, ...
        'allow_fallback', false);

    if strcmp(name, 'cpu_parallel')
        options.mode = 'cpu_parallel';
        options.worker_count = min(2, ...
            capabilities.cpu.worker_limit);
    elseif strcmp(name, 'gpu_generic')
        options.mode = 'gpu';
    elseif strcmp(name, 'finufft_cpu')
        options.mode = 'native_cpu_serial_nufft';
        options.nufft_backend = 'cpu';
    elseif strcmp(name, 'cuda_direct')
        options.mode = 'cuda_direct_double';
        options.use_cuda_green_acceleration = true;
    elseif strcmp(name, 'cufinufft_gpu')
        options.mode = 'cuda_nufft_fast';
        options.use_cuda_green_acceleration = true;
        options.nufft_backend = 'gpu';
    end
end

function [green_field, far_field] = execute_test_case(data, options)
    [~, green_field, green_execution] = POGreenPropagation( ...
        data.observation_points, data.source_points, ...
        data.source_current, data.source_weight, data.phys, ...
        false, options);
    if strcmp(options.mode, 'cpu_parallel') && ...
            ~strcmp(green_execution.options.mode, 'cpu_parallel')
        error('Parallel self-test was silently redirected.');
    end
    if strcmp(options.mode, 'gpu') && ...
            strcmp(options.nufft_backend, 'off') && ...
            ~options.use_cuda_green_acceleration && ...
            ~strcmp(green_execution.options.mode, 'gpu')
        error('Generic GPU self-test was silently redirected.');
    end
    if options.use_cuda_green_acceleration && ...
            (~isfield(green_execution.plan, 'method') || ...
            ~strcmp(green_execution.plan.method, 'cuda_green_direct'))
        error('Native CUDA Green self-test did not use the CUDA kernel.');
    end

    [far_field, far_execution] = POFarFieldPropagation( ...
        data.surface, data.theta_deg, data.phi_deg, ...
        data.phys, 1, options);
    if strcmp(options.nufft_backend, 'cpu')
        assert_nufft_backend(far_execution, 'cpu');
    elseif strcmp(options.nufft_backend, 'gpu')
        assert_nufft_backend(far_execution, 'gpu');
    end
end

function assert_nufft_backend(execution, expected_backend)
    if ~isfield(execution.plan, 'method') || ...
            ~strcmp(execution.plan.method, 'nufft') || ...
            ~strcmp(execution.plan.backend, expected_backend)
        error('NUFFT self-test did not use the requested %s backend.', ...
            expected_backend);
    end
end

function data = deterministic_test_data()
    data = struct();
    data.source_points = [ ...
        -0.031,  0.013, 0.090; ...
         0.017, -0.022, 0.115; ...
         0.041,  0.026, 0.142; ...
        -0.009, -0.035, 0.166; ...
         0.028, -0.004, 0.194];
    data.observation_points = [ ...
        0.62,  0.04, 0.91; ...
        0.66, -0.03, 0.96; ...
        0.71,  0.02, 1.01; ...
        0.77, -0.01, 1.06];
    data.source_current = [ ...
        1.00 + 0.10i,  0.20 - 0.30i, -0.10 + 0.05i; ...
        0.80 - 0.20i, -0.30 + 0.10i,  0.15 + 0.12i; ...
        1.10 + 0.05i,  0.12 + 0.18i, -0.05 - 0.08i; ...
        0.65 + 0.22i, -0.14 - 0.07i,  0.09 + 0.04i; ...
        0.92 - 0.11i,  0.08 + 0.13i, -0.12 + 0.06i];
    data.source_weight = [0.010; 0.012; 0.009; 0.011; 0.013];
    data.theta_deg = [0; 7; 14; 21; 28; 35];
    data.phi_deg = zeros(size(data.theta_deg));

    speed_of_light = 299792458;
    frequency = 2.1e9;
    data.phys = struct();
    data.phys.f = frequency;
    data.phys.mu_0 = 4 * pi * 1e-7;
    data.phys.k = 2 * pi * frequency / speed_of_light;

    data.surface = struct();
    data.surface.x_global = data.source_points;
    data.surface.integration_weight = data.source_weight;
    data.surface.current = struct('j_xyz', data.source_current);
end

function value = relative_error(candidate, reference)
    if ~isequal(size(candidate), size(reference)) || ...
            any(~isfinite(candidate(:)))
        value = Inf;
        return;
    end
    value = norm(candidate(:) - reference(:)) / ...
        max(norm(reference(:)), eps);
end

function test = empty_test()
    test = struct( ...
        'name', '', ...
        'available', false, ...
        'passed', false, ...
        'skipped', false, ...
        'message', '', ...
        'error', '', ...
        'max_relative_error', NaN, ...
        'elapsed_seconds', NaN, ...
        'tested_at', '');
end

function test = skipped_test(name, reason)
    test = empty_test();
    test.name = name;
    test.skipped = true;
    test.message = reason;
end
