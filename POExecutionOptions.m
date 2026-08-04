function options = POExecutionOptions(input_options)
%POEXECUTIONOPTIONS Normalize Physical Optics execution settings.
%
%   options = POExecutionOptions()
%   options = POExecutionOptions(input_options)
%
%   The physical calculation is independent of this struct. It selects
%   how identical observation blocks are executed and which accelerated
%   PO Green/far-field implementation is used. PTD precision is kept
%   separate and remains Double for every CUDA mode.

    if nargin < 1 || isempty(input_options)
        input_options = struct();
    end
    if ~isstruct(input_options)
        error('PO execution options must be supplied as a struct.');
    end

    options = struct();
    options.environment = runtime_environment();
    requested_mode = normalize_mode(field_or_default( ...
        input_options, 'mode', 'cpu_serial'));
    legacy_cuda_flag = normalize_logical(field_or_default( ...
        input_options, 'use_cuda_nufft_acceleration', false), ...
        'Use legacy CUDA Green and NUFFT acceleration');
    if legacy_cuda_flag && strcmp(requested_mode, 'gpu')
        requested_mode = 'cuda_nufft_fast';
    end
    options.mode = requested_mode;
    options.block_memory_mb = normalize_auto_number(field_or_default( ...
        input_options, 'block_memory_mb', []), 'Block Memory');
    options.worker_count = normalize_auto_integer(field_or_default( ...
        input_options, 'worker_count', []), 'CPU Workers');
    options.blocks_per_worker = normalize_auto_integer(field_or_default( ...
        input_options, 'blocks_per_worker', 3), 'Blocks per Worker');
    if any(strcmp(requested_mode, { ...
            'native_cpu_serial_nufft', 'native_cpu_parallel_nufft'}))
        default_nufft_tolerance = 1e-14;
    else
        default_nufft_tolerance = 1e-9;
    end
    options.nufft_tolerance = normalize_tolerance(field_or_default( ...
        input_options, 'nufft_tolerance', default_nufft_tolerance), ...
        'NUFFT tolerance');
    options.validation_direction_count = normalize_positive_integer( ...
        field_or_default(input_options, ...
        'validation_direction_count', 64), ...
        'Validation direction count');
    options.validation_relative_tolerance = normalize_tolerance( ...
        field_or_default(input_options, ...
        'validation_relative_tolerance', 5e-8), ...
        'NUFFT validation relative tolerance');
    options.mixed_validation_relative_tolerance = normalize_tolerance( ...
        field_or_default(input_options, ...
        'mixed_validation_relative_tolerance', 2e-5), ...
        'Mixed-precision validation relative tolerance');
    options.force_direct_far_field = normalize_logical( ...
        field_or_default(input_options, ...
        'force_direct_far_field', false), ...
        'Force direct CUDA far field');
    options = add_backend_traits(options);

    options.parallel_available = parallel_backend_available( ...
        options.environment);
    [options.native_cpu_available, ~, native_cpu_message] = ...
        DRDNativeCPUAvailable();
    [options.cpu_nufft_available, ~, cpu_nufft_message] = ...
        DRDCPUFINUFFTAvailable();
    options.gpu_available = gpu_backend_available(options.environment);
    options.cuda_available = cuda_backend_available( ...
        options.environment, options.far_field_method);
    if options.cuda_enabled
        options.gpu_available = options.cuda_available;
    end
    if options.native_cpu_enabled
        options.worker_limit = detected_native_worker_limit( ...
            options.environment);
    else
        options.worker_limit = detected_worker_limit(options.environment);
    end

    if isempty(options.worker_count)
        if options.native_cpu_parallel
            options.worker_count = options.worker_limit;
        else
            options.worker_count = min(options.worker_limit, 8);
        end
    else
        options.worker_count = min(options.worker_count, options.worker_limit);
    end
    options.worker_count = max(1, options.worker_count);
    if isempty(options.blocks_per_worker)
        options.blocks_per_worker = 3;
    end

    if isempty(options.block_memory_mb)
        if strcmp(options.mode, 'cpu_parallel')
            options.block_memory_mb = 256;
        elseif strcmp(options.mode, 'gpu') || options.cuda_enabled
            options.block_memory_mb = automatic_gpu_block_memory( ...
                options.environment);
        else
            options.block_memory_mb = 512;
        end
    end

    if strcmp(options.mode, 'cpu_parallel') && ~options.parallel_available
        error(['CPU Parallel is unavailable. MATLAB requires Parallel ', ...
            'Computing Toolbox; Octave requires the parallel package.']);
    end
    if options.native_cpu_enabled && ~options.native_cpu_available
        error('%s', native_cpu_message);
    end
    if options.cpu_nufft_enabled && ~options.cpu_nufft_available
        error('%s', cpu_nufft_message);
    end
    if strcmp(options.mode, 'gpu') && ~options.gpu_available
        if strcmp(options.environment, 'octave')
            error('Octave GPU mode requires the ocl package.');
        end
        error('No MATLAB-compatible GPU is available.');
    end
    if options.cuda_enabled && ~options.cuda_available
        if strcmp(options.environment, 'octave')
            error(['The selected Octave CUDA mode requires the native ', ...
                'bridge in octave_native/build.']);
        end
        error(['The selected MATLAB CUDA mode requires a supported GPU ', ...
            'and the compiled PTX kernels in cuda/build.']);
    end

    options.backend_label = backend_label(options);
end

function available = octave_native_cuda_available(require_nufft)
    if nargin < 1
        require_nufft = true;
    end
    DRDConfigureNativeRuntime();
    [module_dir, ~, native_runtime_dir] = DRDOctaveNativeDir();
    available = ...
        exist(fullfile(module_dir, 'po_cuda_bridge_oct.oct'), 'file') ~= 0 && ...
        exist(fullfile(native_runtime_dir, ...
        'po_octave_cuda_bridge.dll'), 'file') ~= 0;
    if require_nufft
        available = available && ...
            exist(fullfile(native_runtime_dir, 'cufinufft.dll'), 'file') ~= 0;
    end
    if available
        [probe_status, probe_output] = system('nvidia-smi -L');
        available = probe_status == 0 && ...
            ~isempty(strtrim(probe_output));
    end
end

function value = field_or_default(input_struct, field_name, default_value)
    if isfield(input_struct, field_name)
        value = input_struct.(field_name);
    else
        value = default_value;
    end
end

function mode = normalize_mode(mode)
    if isstring(mode)
        mode = char(mode);
    end
    if ~ischar(mode)
        error('Computation Mode must be text.');
    end
    key = lower(strtrim(mode));
    key = strrep(key, ' ', '_');
    if any(strcmp(key, {'cpu_serial', 'serial', 'blocking'}))
        mode = 'cpu_serial';
    elseif any(strcmp(key, {'cpu_parallel', 'parallel', ...
            'parallel_blocking'}))
        mode = 'cpu_parallel';
    elseif any(strcmp(key, {'native_cpu_serial', ...
            'native_serial', 'c++_cpu_serial', 'cpp_cpu_serial'}))
        mode = 'native_cpu_serial';
    elseif any(strcmp(key, {'native_cpu_parallel', ...
            'native_parallel', 'c++_cpu_parallel', ...
            'cpp_cpu_parallel'}))
        mode = 'native_cpu_parallel';
    elseif any(strcmp(key, {'native_cpu_serial_nufft', ...
            'native_serial_nufft', 'cpp_cpu_serial_nufft'}))
        mode = 'native_cpu_serial_nufft';
    elseif any(strcmp(key, {'native_cpu_parallel_nufft', ...
            'native_parallel_nufft', 'cpp_cpu_parallel_nufft'}))
        mode = 'native_cpu_parallel_nufft';
    elseif any(strcmp(key, {'gpu', 'gpu_blocking'}))
        mode = 'gpu';
    elseif any(strcmp(key, {'cuda_nufft_fast', ...
            'cuda_green_+_double_nufft_(fast)', ...
            'cuda_green_double_nufft_fast'}))
        mode = 'cuda_nufft_fast';
    elseif any(strcmp(key, {'cuda_nufft_validated', ...
            'cuda_green_+_double_nufft_+_direct_check_(validated)', ...
            'cuda_green_double_nufft_direct_check_validated'}))
        mode = 'cuda_nufft_validated';
    elseif any(strcmp(key, {'cuda_direct_double', ...
            'cuda_green_+_direct_double_far_field_(exact)', ...
            'cuda_green_direct_double_far_field_exact', ...
            'cuda_green_+_direct_double_far_field_(more_exact)', ...
            'cuda_green_direct_double_far_field_more_exact'}))
        mode = 'cuda_direct_double';
    elseif any(strcmp(key, {'cuda_mixed_ultrafast', ...
            'cuda_mixed_precision_+_double_nufft_(ultra_fast)', ...
            'cuda_mixed_precision_double_nufft_ultra_fast', ...
            'cuda_mixed_precision_+_double_nufft_(faster)', ...
            'cuda_mixed_precision_double_nufft_faster'}))
        mode = 'cuda_mixed_ultrafast';
    else
        error('Unknown PO computation mode: %s.', mode);
    end
end

function options = add_backend_traits(options)
    options.native_cpu_enabled = starts_with( ...
        options.mode, 'native_cpu_');
    options.native_cpu_parallel = strcmp( ...
        options.mode, 'native_cpu_parallel') || strcmp( ...
        options.mode, 'native_cpu_parallel_nufft');
    options.cpu_nufft_enabled = any(strcmp(options.mode, { ...
        'native_cpu_serial_nufft', 'native_cpu_parallel_nufft'}));
    options.cuda_enabled = starts_with(options.mode, 'cuda_');
    options.use_cuda_green = options.cuda_enabled;
    options.use_mixed_precision = strcmp( ...
        options.mode, 'cuda_mixed_ultrafast');
    options.validate_nufft = strcmp( ...
        options.mode, 'cuda_nufft_validated');
    options.use_direct_cuda_far_field = strcmp( ...
        options.mode, 'cuda_direct_double');
    options.use_nufft = any(strcmp(options.mode, { ...
        'native_cpu_serial_nufft', 'native_cpu_parallel_nufft', ...
        'cuda_nufft_fast', 'cuda_nufft_validated', ...
        'cuda_mixed_ultrafast'}));
    if options.cpu_nufft_enabled
        options.far_field_method = 'cpu_double_nufft';
    elseif options.native_cpu_enabled
        options.far_field_method = 'native_direct_double';
    elseif options.use_direct_cuda_far_field
        options.far_field_method = 'cuda_direct_double';
    elseif options.use_nufft
        options.far_field_method = 'cuda_double_nufft';
    else
        options.far_field_method = 'blocked_direct';
    end
    if options.native_cpu_enabled
        options.green_method = 'native_direct_double';
    elseif options.use_mixed_precision
        options.green_method = 'cuda_mixed';
    elseif options.cuda_enabled
        options.green_method = 'cuda_direct_double';
    else
        options.green_method = 'blocked_direct';
    end
    if options.cuda_enabled && options.force_direct_far_field
        options.use_nufft = false;
        options.validate_nufft = false;
        options.use_direct_cuda_far_field = true;
        options.far_field_method = 'cuda_direct_double';
    end

    % Compatibility only: older PTD helpers use this name to select their
    % direct Double CUDA backend. New PO code uses the explicit traits.
    options.use_cuda_nufft_acceleration = options.cuda_enabled;
end

function value = normalize_tolerance(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || ...
            value <= 0 || value >= 1
        error('%s must be a finite scalar between zero and one.', name);
    end
    value = double(value);
end

function value = normalize_positive_integer(value, name)
    value = normalize_auto_integer(value, name);
    if isempty(value)
        error('%s must be a positive integer.', name);
    end
end

function value = starts_with(value, prefix)
    value = char(value);
    prefix = char(prefix);
    value = numel(value) >= numel(prefix) && ...
        strcmp(value(1:numel(prefix)), prefix);
end

function value = normalize_auto_number(value, name)
    if isstring(value)
        value = char(value);
    end
    if ischar(value)
        if strcmpi(strtrim(value), 'auto')
            value = [];
            return;
        end
        value = str2double(value);
    end
    if isempty(value)
        return;
    end
    if ~isscalar(value) || ~isfinite(value) || value <= 0
        error('%s must be Auto or a positive number.', name);
    end
end

function value = normalize_auto_integer(value, name)
    value = normalize_auto_number(value, name);
    if ~isempty(value) && value ~= round(value)
        error('%s must be Auto or a positive integer.', name);
    end
end

function value = normalize_logical(value, name)
    if islogical(value) && isscalar(value)
        return;
    end
    if isnumeric(value) && isscalar(value) && ...
            isfinite(value) && (value == 0 || value == 1)
        value = logical(value);
        return;
    end
    error('%s must be a logical scalar.', name);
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

function available = gpu_backend_available(environment)
    if strcmp(environment, 'octave')
        available = octave_package_installed('ocl');
    else
        available = ~isempty(ver('parallel')) && ...
            license('test', 'Distrib_Computing_Toolbox') && ...
            exist('gpuDeviceCount', 'file') ~= 0 && gpuDeviceCount > 0;
    end
end

function available = cuda_backend_available(environment, far_field_method)
    if strcmp(environment, 'octave')
        require_nufft = strcmp(far_field_method, 'cuda_double_nufft');
        available = octave_native_cuda_available(require_nufft);
        return;
    end
    project_dir = fileparts(mfilename('fullpath'));
    build_dir = fullfile(project_dir, 'cuda', 'build');
    available = ~isempty(ver('parallel')) && ...
        license('test', 'Distrib_Computing_Toolbox') && ...
        exist('gpuDeviceCount', 'file') ~= 0 && gpuDeviceCount > 0 && ...
        exist(fullfile(build_dir, 'po_green_kernels.ptx'), 'file') ~= 0;
    if strcmp(far_field_method, 'cuda_direct_double')
        available = available && exist(fullfile( ...
            build_dir, 'po_farfield_kernels.ptx'), 'file') ~= 0;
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

function count = detected_native_worker_limit(environment)
    if strcmp(environment, 'octave')
        count = max(1, nproc());
        return;
    end
    count = 1;
    if ispc
        logical_count = str2double(getenv('NUMBER_OF_PROCESSORS'));
        if isfinite(logical_count) && logical_count >= 1
            count = floor(logical_count);
            return;
        end
    end
    try
        count = max(1, feature('numcores'));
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

function memory_mb = automatic_gpu_block_memory(environment)
    if strcmp(environment, 'octave')
        memory_mb = 1024;
        return;
    end
    memory_mb = 1024;
end

function label = backend_label(options)
    if strcmp(options.mode, 'cpu_serial')
        mode_label = 'CPU Serial';
    elseif strcmp(options.mode, 'cpu_parallel')
        mode_label = sprintf('CPU Parallel (%d workers)', ...
            options.worker_count);
    elseif strcmp(options.mode, 'native_cpu_serial')
        mode_label = 'Native CPU Serial (C++ Double)';
    elseif strcmp(options.mode, 'native_cpu_parallel')
        mode_label = sprintf('Native CPU Parallel (C++ Double, %d threads)', ...
            options.worker_count);
    elseif strcmp(options.mode, 'native_cpu_serial_nufft')
        mode_label = 'Native CPU Serial + Double FINUFFT';
    elseif strcmp(options.mode, 'native_cpu_parallel_nufft')
        mode_label = sprintf( ...
            'Native CPU Parallel + Double FINUFFT (%d threads)', ...
            options.worker_count);
    elseif strcmp(options.mode, 'gpu')
        mode_label = 'GPU';
    elseif strcmp(options.mode, 'cuda_nufft_fast')
        mode_label = 'CUDA Double NUFFT (Fast)';
    elseif strcmp(options.mode, 'cuda_nufft_validated')
        mode_label = 'CUDA Double NUFFT (Validated)';
    elseif strcmp(options.mode, 'cuda_direct_double')
        mode_label = 'CUDA Direct Double (More Exact)';
    else
        mode_label = 'CUDA Mixed + Double NUFFT (Faster)';
    end
    label = sprintf('%s / %s / %.0f MB', ...
        upper(options.environment), mode_label, options.block_memory_mb);
    if options.use_nufft
        label = sprintf('%s / tol %.0e', ...
            label, options.nufft_tolerance);
    end
    if options.validate_nufft
        label = sprintf('%s / %d-point direct check', ...
            label, options.validation_direction_count);
    end
end
