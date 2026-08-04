function options = RayTracingOptions(input_options)
%RAYTRACINGOPTIONS Normalize internal ray-tracing execution settings.

    if nargin < 1 || isempty(input_options)
        input_options = struct();
    end
    if ~isstruct(input_options)
        error('Ray-tracing options must be supplied as a struct.');
    end

    options = struct();
    options.mode = normalize_mode(field_or_default( ...
        input_options, 'mode', 'optimized_cpu_serial'));
    options.quadrature_mode = normalize_quadrature_mode(field_or_default( ...
        input_options, 'quadrature_mode', 'adaptive'));
    options.fixed_quadrature_order = normalize_positive_integer( ...
        field_or_default(input_options, 'fixed_quadrature_order', 64), ...
        'Fixed quadrature order');
    options.relative_tolerance = normalize_positive_number( ...
        field_or_default(input_options, 'relative_tolerance', 1e-8), ...
        'Relative quadrature tolerance');
    options.absolute_tolerance = normalize_positive_number( ...
        field_or_default(input_options, 'absolute_tolerance', 1e-12), ...
        'Absolute quadrature tolerance');

    options.environment = runtime_environment();
    options.parallel_available = parallel_backend_available( ...
        options.environment);
    worker_limit = detected_worker_limit(options.environment);
    worker_input = field_or_default(input_options, 'worker_count', []);
    if isempty(worker_input)
        options.worker_count = min(worker_limit, 8);
    else
        options.worker_count = min(worker_limit, ...
            normalize_positive_integer(worker_input, 'CPU Workers'));
    end
    options.worker_count = max(1, options.worker_count);

    if strcmp(options.mode, 'optimized_cpu_parallel') && ...
            ~options.parallel_available
        error(['Optimized CPU Parallel is unavailable. MATLAB requires ', ...
            'Parallel Computing Toolbox; Octave requires the parallel package.']);
    end
    options.backend_label = backend_label(options);
end

function value = field_or_default(input_struct, field_name, default_value)
    if isfield(input_struct, field_name)
        value = input_struct.(field_name);
    else
        value = default_value;
    end
end

function mode = normalize_mode(value)
    if isstring(value)
        value = char(value);
    end
    if ~ischar(value)
        error('Ray-tracing mode must be text.');
    end
    key = lower(strtrim(value));
    key = strrep(key, ' ', '_');
    if any(strcmp(key, {'legacy', 'legacy_fzero', 'fzero'}))
        mode = 'legacy_fzero';
    elseif any(strcmp(key, {'optimized_cpu_serial', 'cpu_serial', 'serial'}))
        mode = 'optimized_cpu_serial';
    elseif any(strcmp(key, {'optimized_cpu_parallel', 'cpu_parallel', 'parallel'}))
        mode = 'optimized_cpu_parallel';
    elseif any(strcmp(key, {'iteration2_general', 'general_fast_ray_tracer'}))
        mode = 'iteration2_general';
    else
        error('Unknown ray-tracing mode: %s.', value);
    end
end

function mode = normalize_quadrature_mode(value)
    if isstring(value)
        value = char(value);
    end
    if ~ischar(value)
        error('Quadrature mode must be text.');
    end
    key = lower(strtrim(value));
    if any(strcmp(key, {'adaptive', 'auto', 'gauss_kronrod'}))
        mode = 'adaptive';
    elseif any(strcmp(key, {'fixed', 'reference'}))
        mode = 'fixed';
    else
        error('Unknown ray-tube quadrature mode: %s.', value);
    end
end

function value = normalize_positive_number(value, label)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('%s must be a positive finite scalar.', label);
    end
    value = double(value);
end

function value = normalize_positive_integer(value, label)
    value = normalize_positive_number(value, label);
    if value ~= round(value)
        error('%s must be an integer.', label);
    end
end

function environment = runtime_environment()
    if exist('OCTAVE_VERSION', 'builtin') ~= 0
        environment = 'octave';
    else
        environment = 'matlab';
    end
end

function available = parallel_backend_available(environment)
    if strcmp(environment, 'octave')
        available = octave_package_installed('parallel');
    else
        available = ~isempty(ver('parallel')) && ...
            license('test', 'Distrib_Computing_Toolbox');
    end
end

function count = detected_worker_limit(environment)
    if strcmp(environment, 'octave')
        count = max(1, nproc());
        return;
    end
    count = 1;
    try
        cluster = parcluster('Processes');
        count = max(1, cluster.NumWorkers);
    catch
    end
end

function installed = octave_package_installed(package_name)
    installed = false;
    try
        packages = pkg('list');
        for package_index = 1:numel(packages)
            if strcmp(packages{package_index}.name, package_name)
                installed = true;
                return;
            end
        end
    catch
    end
end

function label = backend_label(options)
    if strcmp(options.mode, 'legacy_fzero')
        mode_label = 'Legacy fzero';
    elseif strcmp(options.mode, 'optimized_cpu_serial')
        mode_label = 'Optimized CPU Serial';
    elseif strcmp(options.mode, 'optimized_cpu_parallel')
        mode_label = sprintf('Optimized CPU Parallel (%d workers)', ...
            options.worker_count);
    else
        mode_label = 'Iteration 2 General Fast Ray Tracer';
    end
    label = sprintf('%s / %s', upper(options.environment), mode_label);
end
