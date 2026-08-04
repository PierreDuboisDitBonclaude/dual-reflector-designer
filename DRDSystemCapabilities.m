function capabilities = DRDSystemCapabilities(input_options)
%DRDSYSTEMCAPABILITIES Detect runtime, hardware and usable calculation paths.
%
%   capabilities = DRDSystemCapabilities()
%   capabilities = DRDSystemCapabilities(options)
%
%   The quick probe never makes a calculation backend mandatory. Optional
%   deep self-tests are requested with options.run_self_tests = true.
%   Results are cached for the current MATLAB/Octave process. Set
%   options.refresh = true after a package, driver or device change.

    persistent cached_quick_capabilities
    persistent cached_tested_capabilities

    if nargin < 1 || isempty(input_options)
        input_options = struct();
    end
    if ~isstruct(input_options)
        error('System capability options must be supplied as a struct.');
    end

    refresh = logical_value(input_options, 'refresh', false);
    run_self_tests = logical_value( ...
        input_options, 'run_self_tests', false);

    if ~refresh
        if run_self_tests && ~isempty(cached_tested_capabilities)
            capabilities = cached_tested_capabilities;
            return;
        end
        if ~run_self_tests && ~isempty(cached_quick_capabilities)
            capabilities = cached_quick_capabilities;
            return;
        end
    end

    project_dir = fileparts(mfilename('fullpath'));
    DRDConfigureNativeRuntime(project_dir);
    capabilities = empty_capabilities(project_dir);
    capabilities.runtime = detect_runtime();
    capabilities.os = detect_operating_system(project_dir);
    capabilities.cpu = detect_cpu(capabilities.runtime, capabilities.os);
    capabilities.memory = detect_memory(capabilities.os);
    capabilities.packages = detect_packages(capabilities.runtime);
    capabilities.gpus = detect_nvidia_gpus();
    capabilities.manifest = read_accelerator_manifest(project_dir);
    capabilities.backends = detect_backends(capabilities, project_dir);
    capabilities.recommendations = make_recommendations(capabilities);
    capabilities.generated_at = timestamp_text();
    capabilities.probe_ok = true;
    capabilities.summary = capability_summary(capabilities);

    % Store quick results before running tests. Backend tests call ordinary
    % project functions, which in turn request this same quick report.
    cached_quick_capabilities = capabilities;

    if run_self_tests
    tests = DRDBackendQualification(capabilities);
        capabilities.self_tests = tests;
        capabilities.backends = apply_self_test_results( ...
            capabilities.backends, tests);
        capabilities.recommendations = make_recommendations(capabilities);
        capabilities.summary = capability_summary(capabilities);
        capabilities.tested_at = timestamp_text();
        cached_tested_capabilities = capabilities;
    end
end

function capabilities = empty_capabilities(project_dir)
    version_info = DRDVersion();
    capabilities = struct();
    capabilities.schema_version = 1;
    capabilities.application_name = version_info.name;
    capabilities.application_version = version_info.version;
    capabilities.project_dir = project_dir;
    capabilities.generated_at = '';
    capabilities.tested_at = '';
    capabilities.probe_ok = false;
    capabilities.probe_error = '';
    capabilities.self_tests = struct([]);
end

function runtime = detect_runtime()
    runtime = struct();
    runtime.is_octave = exist('OCTAVE_VERSION', 'builtin') ~= 0;
    if runtime.is_octave
        runtime.kind = 'octave';
        runtime.name = 'GNU Octave';
        runtime.version = char(OCTAVE_VERSION);
        runtime.release = runtime.version;
        runtime.root = '';
        runtime.executable = '';
        try
            % MATLAB's parser rejects identifiers beginning with "__".
            % Evaluate the Octave-only call from text so this file remains
            % syntactically valid in both environments.
            config = eval('__octave_config_info__()');
            runtime.root = fileparts(config.bindir);
        catch
        end
        try
            runtime.executable = char(program_invocation_name());
        catch
        end
    else
        runtime.kind = 'matlab';
        runtime.name = 'MATLAB';
        runtime.version = version;
        runtime.release = '';
        try
            runtime.release = version('-release');
        catch
        end
        runtime.root = matlabroot;
        if ispc
            runtime.executable = fullfile( ...
                matlabroot, 'bin', 'matlab.exe');
        else
            runtime.executable = fullfile(matlabroot, 'bin', 'matlab');
        end
    end
    runtime.architecture = computer;
    try
        runtime.architecture = computer('arch');
    catch
    end
    runtime.is_64bit = ~isempty(strfind(lower(runtime.architecture), '64')); %#ok<STREMP>
end

function os = detect_operating_system(project_dir)
    os = struct();
    os.platform = computer;
    os.name = '';
    os.version = '';
    os.architecture = '';
    os.computer_model = '';
    os.probe_error = '';
    os.is_windows = ispc;
    os.is_macos = ismac;
    os.is_linux = isunix && ~ismac;
    os.probe = struct();

    if ispc
        os.name = 'Microsoft Windows';
        os.architecture = getenv('PROCESSOR_ARCHITECTURE');
        os.probe = windows_hardware_probe(project_dir);
        os.name = field_or_default(os.probe, 'os_caption', os.name);
        os.version = field_or_default(os.probe, 'os_version', '');
        os.architecture = field_or_default( ...
            os.probe, 'os_architecture', os.architecture);
        os.computer_model = field_or_default( ...
            os.probe, 'computer_model', '');
        os.probe_error = field_or_default(os.probe, 'probe_error', '');
    elseif ismac
        os.name = 'macOS';
        [status, output] = system('sw_vers -productVersion');
        if status == 0
            os.version = strtrim(output);
        end
    else
        os.name = 'GNU/Linux';
        [status, output] = system('uname -sr');
        if status == 0
            os.version = strtrim(output);
        end
    end
end

function probe = windows_hardware_probe(project_dir)
    probe = struct();
    script_path = fullfile( ...
        project_dir, 'tools', 'DRD-HardwareProbe.ps1');
    if exist(script_path, 'file') == 0
        probe.probe_error = 'The Windows hardware probe script is missing.';
        return;
    end
    output_path = [tempname(), '.txt'];
    command = sprintf([ ...
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -File ', ...
        '"%s" -OutputPath "%s"'], script_path, output_path);
    [status, command_output] = system(command);
    output = '';
    if exist(output_path, 'file') ~= 0
        try
            output = fileread(output_path);
        catch err
            probe.probe_error = err.message;
        end
        remove_temporary_file(output_path);
    end
    lines = regexp(output, '\r?\n', 'split');
    for line_index = 1:numel(lines)
        line = strtrim(lines{line_index});
        separator = find(line == '=', 1);
        if isempty(separator)
            continue;
        end
        key = valid_field_name(strtrim(line(1:separator - 1)));
        value = strtrim(line(separator + 1:end));
        if isempty(key)
            continue;
        end
        numeric_value = str2double(value);
        if ~isempty(value) && isfinite(numeric_value)
            probe.(key) = numeric_value;
        else
            probe.(key) = value;
        end
    end
    if status ~= 0 && ~isfield(probe, 'probe_error')
        probe.probe_error = strtrim(command_output);
        if isempty(probe.probe_error)
            probe.probe_error = sprintf( ...
                'Windows hardware probe exited with status %d.', status);
        end
    end
end

function cpu = detect_cpu(runtime, os)
    cpu = struct();
    cpu.name = field_or_default(os.probe, 'cpu_name', '');
    cpu.physical_cores = numeric_field_or_default( ...
        os.probe, 'physical_cores', NaN);
    cpu.logical_processors = numeric_field_or_default( ...
        os.probe, 'logical_processors', NaN);

    if ~isfinite(cpu.logical_processors)
        value = str2double(getenv('NUMBER_OF_PROCESSORS'));
        if isfinite(value) && value >= 1
            cpu.logical_processors = value;
        end
    end
    if ~isfinite(cpu.logical_processors)
        if runtime.is_octave
            try
                cpu.logical_processors = nproc();
            catch
                cpu.logical_processors = 1;
            end
        else
            try
                cpu.logical_processors = feature('numcores');
            catch
                cpu.logical_processors = 1;
            end
        end
    end
    cpu.logical_processors = max(1, floor(cpu.logical_processors));

    cpu.worker_limit = detected_worker_limit(runtime, ...
        cpu.logical_processors);
    if isfinite(cpu.physical_cores) && cpu.physical_cores >= 2
        recommended = cpu.physical_cores - 1;
    else
        recommended = max(1, floor(0.75 * cpu.logical_processors));
    end
    cpu.recommended_workers = max(1, min( ...
        cpu.worker_limit, recommended));
    cpu.reserved_logical_processors = max( ...
        0, cpu.logical_processors - cpu.recommended_workers);
end

function memory_info = detect_memory(os)
    memory_info = struct();
    memory_info.total_bytes = numeric_field_or_default( ...
        os.probe, 'memory_total_bytes', NaN);
    memory_info.available_bytes = numeric_field_or_default( ...
        os.probe, 'memory_available_bytes', NaN);
    memory_info.process_bytes = NaN;

    try
        values = memory();
        if isfield(values, 'MemUsedMATLAB')
            memory_info.process_bytes = double(values.MemUsedMATLAB);
        elseif isfield(values, 'mem_used_octave')
            memory_info.process_bytes = double(values.mem_used_octave);
        end
        if ~isfinite(memory_info.available_bytes)
            if isfield(values, 'ram_available_all_arrays')
                memory_info.available_bytes = double( ...
                    values.ram_available_all_arrays);
            elseif isfield(values, 'MemAvailableAllArrays')
                memory_info.available_bytes = double( ...
                    values.MemAvailableAllArrays);
            end
        end
    catch
    end
end

function packages = detect_packages(runtime)
    packages = struct();
    packages.parallel = false;
    packages.struct = false;
    packages.ocl = false;
    packages.parallel_version = '';
    packages.struct_version = '';
    packages.ocl_version = '';
    packages.matlab_parallel_toolbox = false;

    if runtime.is_octave
        package_list = octave_package_list();
        [packages.parallel, packages.parallel_version] = ...
            package_status(package_list, 'parallel');
        [packages.struct, packages.struct_version] = ...
            package_status(package_list, 'struct');
        [packages.ocl, packages.ocl_version] = ...
            package_status(package_list, 'ocl');
        if ~packages.parallel && exist('parcellfun', 'file') ~= 0
            packages.parallel = true;
            packages.parallel_version = ...
                local_package_version('parallel');
        end
        if ~packages.struct && exist('getfields', 'file') ~= 0
            packages.struct = true;
            packages.struct_version = local_package_version('struct');
        end
        if ~packages.ocl && exist('oclArray', 'file') ~= 0
            packages.ocl = true;
            packages.ocl_version = local_package_version('ocl');
        end
    else
        try
            packages.matlab_parallel_toolbox = ...
                ~isempty(ver('parallel')) && ...
                license('test', 'Distrib_Computing_Toolbox');
        catch
            packages.matlab_parallel_toolbox = false;
        end
        packages.parallel = packages.matlab_parallel_toolbox;
    end
end

function package_version = local_package_version(package_name)
    package_version = 'application-local';
    marker = which(package_name_marker(package_name));
    if isempty(marker)
        return;
    end
    package_dir = fileparts(marker);
    while ~isempty(package_dir)
        description = fullfile(package_dir, 'packinfo', 'DESCRIPTION');
        if exist(description, 'file') ~= 0
            text_value = fileread(description);
            token = regexp(text_value, ...
                '(?m)^Version:\s*([^\r\n]+)', 'tokens', 'once');
            if ~isempty(token)
                package_version = strtrim(token{1});
            end
            return;
        end
        parent_dir = fileparts(package_dir);
        if strcmp(parent_dir, package_dir)
            return;
        end
        package_dir = parent_dir;
    end
end

function marker = package_name_marker(package_name)
    if strcmp(package_name, 'parallel')
        marker = 'parcellfun';
    elseif strcmp(package_name, 'struct')
        marker = 'getfields';
    else
        marker = 'oclArray';
    end
end

function package_list = octave_package_list()
    package_list = {};
    try
        package_list = pkg('list');
    catch
    end
end

function [installed, package_version] = package_status( ...
        package_list, package_name)
    installed = false;
    package_version = '';
    for package_index = 1:numel(package_list)
        package = package_list{package_index};
        if strcmp(package.name, package_name)
            installed = true;
            if isfield(package, 'version')
                package_version = char(package.version);
            end
            return;
        end
    end
end

function gpus = detect_nvidia_gpus()
    template = struct( ...
        'index', 0, ...
        'name', '', ...
        'compute_capability', '', ...
        'compute_capability_value', NaN, ...
        'memory_total_mb', NaN, ...
        'memory_free_mb', NaN, ...
        'driver_version', '', ...
        'double_precision_expected', true);
    gpus = repmat(template, 0, 1);

    command = ['nvidia-smi --query-gpu=index,name,compute_cap,', ...
        'memory.total,memory.free,driver_version ', ...
        '--format=csv,noheader,nounits'];
    [status, output] = system(command);
    if status ~= 0
        return;
    end
    lines = regexp(strtrim(output), '\r?\n', 'split');
    for line_index = 1:numel(lines)
        fields = regexp(lines{line_index}, '\s*,\s*', 'split');
        if numel(fields) < 6
            continue;
        end
        gpu = template;
        gpu.index = str2double(fields{1});
        gpu.name = strtrim(fields{2});
        gpu.compute_capability = strtrim(fields{3});
        gpu.compute_capability_value = str2double(fields{3});
        gpu.memory_total_mb = str2double(fields{4});
        gpu.memory_free_mb = str2double(fields{5});
        gpu.driver_version = strtrim(fields{6});
        gpus(end + 1, 1) = gpu; %#ok<AGROW>
    end
end

function manifest = read_accelerator_manifest(project_dir)
    manifest = struct();
    manifest.available = false;
    manifest.path = fullfile( ...
        project_dir, 'config', 'accelerator_manifest.json');
    manifest.data = struct();
    manifest.error = '';
    if exist(manifest.path, 'file') == 0
        manifest.error = 'Accelerator manifest is missing.';
        return;
    end
    try
        manifest.data = jsondecode(fileread(manifest.path));
        manifest.available = true;
    catch err
        manifest.error = err.message;
    end
end

function backends = detect_backends(capabilities, project_dir)
    backends = struct();
    backends.cpu_serial = make_backend( ...
        true, 'validated_by_design', ...
        'Built-in serial Double-Precision reference path.');

    if capabilities.runtime.is_octave
        parallel_available = capabilities.packages.parallel && ...
            capabilities.packages.struct;
        if parallel_available
            parallel_reason = sprintf( ...
                'Octave parallel %s and struct %s are installed.', ...
                capabilities.packages.parallel_version, ...
                capabilities.packages.struct_version);
        else
            parallel_reason = ...
                'Octave packages parallel and struct are required.';
        end
    else
        parallel_available = ...
            capabilities.packages.matlab_parallel_toolbox;
        if parallel_available
            parallel_reason = ...
                'MATLAB Parallel Computing Toolbox is licensed.';
        else
            parallel_reason = ...
                'MATLAB Parallel Computing Toolbox is unavailable.';
        end
    end
    backends.cpu_parallel = make_backend( ...
        parallel_available, availability_status(parallel_available), ...
        parallel_reason);

    gpu_present = ~isempty(capabilities.gpus);
    if capabilities.runtime.is_octave
        generic_gpu_available = capabilities.packages.ocl && gpu_present;
        if ~capabilities.packages.ocl
            generic_gpu_reason = 'Octave package ocl is not installed.';
        elseif ~gpu_present
            generic_gpu_reason = 'No NVIDIA GPU was detected.';
        else
            generic_gpu_reason = ...
                'Octave ocl and an NVIDIA OpenCL device were detected.';
        end
    else
        generic_gpu_available = false;
        if capabilities.packages.matlab_parallel_toolbox
            try
                generic_gpu_available = ...
                    exist('gpuDeviceCount', 'file') ~= 0 && ...
                    gpuDeviceCount > 0;
            catch
            end
        end
        if generic_gpu_available
            generic_gpu_reason = ...
                'MATLAB reports at least one available GPU.';
        elseif ~capabilities.packages.matlab_parallel_toolbox
            generic_gpu_reason = ...
                'MATLAB Parallel Computing Toolbox is unavailable.';
        else
            generic_gpu_reason = ...
                'MATLAB does not report a compatible GPU.';
        end
    end
    backends.gpu_generic = make_backend( ...
        generic_gpu_available, ...
        availability_status(generic_gpu_available), ...
        generic_gpu_reason);

    [cpu_finufft_available, cpu_finufft_reason] = ...
        cpu_finufft_status(capabilities, project_dir);
    backends.finufft_cpu = make_backend( ...
        cpu_finufft_available, ...
        availability_status(cpu_finufft_available), ...
        cpu_finufft_reason);

    [cuda_direct_available, cuda_direct_reason] = ...
        cuda_direct_status(capabilities, project_dir);
    backends.cuda_direct = make_backend( ...
        cuda_direct_available, ...
        availability_status(cuda_direct_available), ...
        cuda_direct_reason);

    [cufinufft_available, cufinufft_reason] = ...
        cufinufft_status(capabilities, project_dir);
    backends.cufinufft_gpu = make_backend( ...
        cufinufft_available, ...
        availability_status(cufinufft_available), ...
        cufinufft_reason);

    combined_available = ...
        cuda_direct_available && cufinufft_available;
    if combined_available
        combined_reason = ...
            'Native CUDA Green/PTD and cuFINUFFT are compatible.';
    else
        combined_reason = strtrim(sprintf('%s %s', ...
            cuda_direct_reason, cufinufft_reason));
    end
    backends.cuda_nufft = make_backend( ...
        combined_available, availability_status(combined_available), ...
        combined_reason);
end

function [available, reason] = cpu_finufft_status(capabilities, project_dir)
    if capabilities.runtime.is_octave
        [available, ~, availability_message] = ...
            DRDCPUFINUFFTAvailable();
        if available
            reason = sprintf( ...
                ['The native Octave %s CPU backend and bundled ', ...
                'FINUFFT runtime are present.'], ...
                capabilities.runtime.version);
        else
            reason = availability_message;
        end
    else
        runtime_dir = fullfile(project_dir, 'third_party', ...
            'finufft_runtime', 'matlab');
        files_present = ...
            exist(fullfile(project_dir, 'runtime', 'native', ...
            'windows-x64', 'finufft.dll'), 'file') ~= 0 && ...
            exist(fullfile(runtime_dir, 'finufft.mexw64'), 'file') ~= 0;
        release_supported = any(strcmp( ...
            capabilities.runtime.release, {'R2025b', '2025b'}));
        available = ispc && files_present && release_supported;
        if ~ispc
            reason = ...
                'The supplied FINUFFT MEX package is Windows x64 only.';
        elseif ~release_supported
            reason = sprintf( ...
                'The supplied FINUFFT MEX package is validated for R2025b, not %s.', ...
                capabilities.runtime.release);
        elseif available
            reason = 'The MATLAB CPU FINUFFT runtime is present.';
        else
            reason = 'The MATLAB CPU FINUFFT runtime is incomplete.';
        end
    end
end

function [available, reason] = cuda_direct_status(capabilities, project_dir)
    if isempty(capabilities.gpus)
        available = false;
        reason = 'No NVIDIA GPU was detected for native CUDA.';
        return;
    end
    compute_capability = ...
        capabilities.gpus(1).compute_capability_value;
    if capabilities.runtime.is_octave
        [module_dir, build_dir, native_runtime_dir] = DRDOctaveNativeDir();
        files_present = ...
            exist(fullfile(module_dir, 'po_cuda_bridge_oct.oct'), ...
            'file') ~= 0 && ...
            exist(fullfile(native_runtime_dir, ...
            'po_octave_cuda_bridge.dll'), ...
            'file') ~= 0;
        version_supported = ~strcmp(module_dir, build_dir) || ...
            strcmp(capabilities.runtime.version, '10.3.0');
        architecture_supported = compute_capability >= 5.2;
        available = files_present && version_supported && ...
            architecture_supported;
        if ~version_supported
            reason = sprintf( ...
                'The native CUDA OCT bridge is built for Octave 10.3, not %s.', ...
                capabilities.runtime.version);
        elseif ~architecture_supported
            reason = 'The GPU compute capability is below 5.2.';
        elseif files_present
            reason = sprintf([ ...
                'The native Octave %s CUDA bridge includes ', ...
                'multi-architecture code and forward-compatible PTX.'], ...
                capabilities.runtime.version);
        else
            reason = 'The native Octave CUDA bridge is incomplete.';
        end
    else
        ptx = fullfile(project_dir, 'cuda', 'build', ...
            'po_green_kernels.ptx');
        toolbox_available = ...
            capabilities.packages.matlab_parallel_toolbox;
        architecture_supported = compute_capability >= 5.0;
        available = toolbox_available && architecture_supported && ...
            exist(ptx, 'file') ~= 0;
        if ~toolbox_available
            reason = ...
                'MATLAB Parallel Computing Toolbox is required for CUDAKernel.';
        elseif ~architecture_supported
            reason = 'The GPU compute capability is below 5.0.';
        elseif exist(ptx, 'file') ~= 0
            reason = ...
                'The MATLAB CUDA kernels include forward-compatible PTX.';
        else
            reason = 'The MATLAB CUDA PTX files are missing.';
        end
    end
end

function [available, reason] = cufinufft_status(capabilities, project_dir)
    if isempty(capabilities.gpus)
        available = false;
        reason = 'No NVIDIA GPU was detected for cuFINUFFT.';
        return;
    end
    compute_capability = ...
        capabilities.gpus(1).compute_capability_value;
    architecture_list = [7.5, 8.0, 8.6, 8.9, 9.0];
    ptx_architecture_list = [];
    try
        if capabilities.runtime.is_octave
            package_manifest = capabilities.manifest.data.packages. ...
                octave_windows_x64.cufinufft_gpu;
        else
            package_manifest = capabilities.manifest.data.packages. ...
                matlab_windows_x64.cufinufft_gpu;
        end
        architecture_list = double( ...
            package_manifest.native_compute_capabilities(:)).';
        ptx_architecture_list = double( ...
            package_manifest.ptx_compute_capabilities(:)).';
    catch
    end
    native_architecture_supported = any( ...
        abs(architecture_list - compute_capability) < 1e-9);
    ptx_architecture_supported = any( ...
        compute_capability >= ptx_architecture_list - 1e-9);
    architecture_supported = native_architecture_supported || ...
        ptx_architecture_supported;

    if capabilities.runtime.is_octave
        library = fullfile(project_dir, ...
            'runtime', 'native', 'windows-x64', 'cufinufft.dll');
        [module_dir, shared_dir] = DRDOctaveNativeDir();
        runtime_supported = ...
            exist(fullfile(module_dir, 'po_cuda_bridge_oct.oct'), ...
            'file') ~= 0 && ...
            (~strcmp(module_dir, shared_dir) || strcmp( ...
            capabilities.runtime.version, '10.3.0'));
        files_present = exist(library, 'file') ~= 0;
    else
        runtime_dir = fullfile(project_dir, ...
            'third_party', 'finufft_runtime', 'matlab');
        files_present = ...
            exist(fullfile(project_dir, 'runtime', 'native', ...
            'windows-x64', 'cufinufft.dll'), 'file') ~= 0 && ...
            exist(fullfile(runtime_dir, ...
            'cufinufft.mexw64'), 'file') ~= 0;
        runtime_supported = any(strcmp( ...
            capabilities.runtime.release, {'R2025b', '2025b'}));
    end

    available = ispc && files_present && runtime_supported && ...
        architecture_supported;
    runtime_dlls_present = true;
    missing_runtime_dlls = {};
    if ispc && files_present
        required_runtime_dlls = {'cudart64_12.dll', 'cufft64_11.dll'};
        for dll_index = 1:numel(required_runtime_dlls)
            if ~windows_runtime_dll_available( ...
                    required_runtime_dlls{dll_index}, ...
                    capabilities, project_dir)
                runtime_dlls_present = false;
                missing_runtime_dlls{end + 1} = ... %#ok<AGROW>
                    required_runtime_dlls{dll_index};
            end
        end
    end
    available = available && runtime_dlls_present;
    if ~ispc
        reason = 'The supplied cuFINUFFT package is Windows x64 only.';
    elseif ~runtime_supported
        reason = sprintf( ...
            'No cuFINUFFT binary is registered for runtime %s.', ...
            capabilities.runtime.release);
        if capabilities.runtime.is_octave
            reason = sprintf( ...
                'No cuFINUFFT OCT package is registered for Octave %s.', ...
                capabilities.runtime.version);
        end
    elseif ~architecture_supported
        reason = sprintf([ ...
            'The supplied cuFINUFFT DLL contains native code for %s and ', ...
            'forward-compatible PTX for %s; ', ...
            'the detected GPU is compute capability %.1f. ', ...
            'Another GPU/direct backend remains available.'], ...
            architecture_text(architecture_list), ...
            architecture_text(ptx_architecture_list), ...
            compute_capability);
    elseif ~runtime_dlls_present
        reason = sprintf([ ...
            'cuFINUFFT needs CUDA 12 runtime files that are not visible ', ...
            'to this runtime: %s. Use "Install/repair NVIDIA ', ...
            'acceleration" in System and Diagnostics or continue with ', ...
            'another backend.'], ...
            join_text(missing_runtime_dlls, ', '));
    elseif native_architecture_supported && files_present
        reason = sprintf( ...
            'The multi-architecture cuFINUFFT binary contains native sm_%.0f code.', ...
            10 * compute_capability);
    elseif ptx_architecture_supported && files_present
        reason = sprintf([ ...
            'The cuFINUFFT binary contains forward-compatible compute_%.0f ', ...
            'PTX for this sm_%.0f GPU; the NVIDIA driver compiles it locally ', ...
            'during first use.'], ...
            10 * max(ptx_architecture_list), 10 * compute_capability);
    else
        reason = 'The cuFINUFFT runtime files are incomplete.';
    end
end

function available = windows_runtime_dll_available( ...
        file_name, capabilities, project_dir)
    available = false;
    candidate_dirs = { ...
        project_dir, ...
        fullfile(project_dir, 'runtime', 'nvidia', 'windows-x64'), ...
        fullfile(project_dir, 'runtime', 'native', 'windows-x64'), ...
        fullfile(project_dir, 'octave_native', 'build'), ...
        fullfile(project_dir, 'third_party', ...
        'finufft_runtime', 'matlab')};
    if isfield(capabilities.runtime, 'root') && ...
            ~isempty(capabilities.runtime.root)
        candidate_dirs{end + 1} = capabilities.runtime.root; %#ok<AGROW>
        candidate_dirs{end + 1} = fullfile( ... %#ok<AGROW>
            capabilities.runtime.root, 'bin');
        candidate_dirs{end + 1} = fullfile( ... %#ok<AGROW>
            capabilities.runtime.root, 'bin', 'win64');
    end
    cuda_root = getenv('CUDA_PATH');
    if ~isempty(cuda_root)
        candidate_dirs{end + 1} = fullfile(cuda_root, 'bin'); %#ok<AGROW>
    end
    path_parts = regexp(getenv('PATH'), pathsep, 'split');
    candidate_dirs = [candidate_dirs, path_parts]; %#ok<AGROW>
    for directory_index = 1:numel(candidate_dirs)
        directory = candidate_dirs{directory_index};
        if ~isempty(directory) && ...
                exist(fullfile(directory, file_name), 'file') ~= 0
            available = true;
            return;
        end
    end
end

function value = join_text(parts, separator)
    if isempty(parts)
        value = '';
        return;
    end
    value = parts{1};
    for part_index = 2:numel(parts)
        value = [value, separator, parts{part_index}]; %#ok<AGROW>
    end
end

function value = architecture_text(values)
    values = double(values(:)).';
    if isempty(values)
        value = 'no registered architectures';
        return;
    end
    parts = cell(size(values));
    for value_index = 1:numel(values)
        parts{value_index} = sprintf('sm_%.0f', 10 * values(value_index));
    end
    value = parts{1};
    for value_index = 2:numel(parts)
        value = sprintf('%s, %s', value, parts{value_index});
    end
end

function backend = make_backend(available, status, reason)
    backend = struct();
    backend.available = logical(available);
    backend.validated = strcmp(status, 'validated_by_design');
    backend.passed = backend.validated;
    backend.status = status;
    backend.reason = reason;
    backend.last_error = '';
    backend.max_relative_error = NaN;
    backend.elapsed_seconds = NaN;
end

function status = availability_status(available)
    if available
        status = 'available_unvalidated';
    else
        status = 'unavailable';
    end
end

function recommendations = make_recommendations(capabilities)
    recommendations = struct();
    recommendations.worker_count = ...
        capabilities.cpu.recommended_workers;

    available_ram_mb = capabilities.memory.available_bytes / 2^20;
    if ~isfinite(available_ram_mb)
        available_ram_mb = 2048;
    end
    recommendations.block_memory_cpu_serial_mb = ...
        max(128, floor(0.30 * available_ram_mb));
    recommendations.block_memory_cpu_parallel_mb = ...
        max(64, floor(0.50 * available_ram_mb / ...
        max(1, capabilities.cpu.recommended_workers)));

    if isempty(capabilities.gpus) || ...
            ~isfinite(capabilities.gpus(1).memory_free_mb)
        gpu_memory_mb = 512;
    else
        gpu_memory_mb = max(128, floor( ...
            0.45 * capabilities.gpus(1).memory_free_mb));
    end
    recommendations.block_memory_gpu_mb = gpu_memory_mb;
    recommendations.gpu_index = 1;

    if usable_backend(capabilities.backends.cuda_nufft)
        recommendations.po_mode = 'cuda_nufft_fast';
        recommendations.nufft_backend = 'gpu';
        recommendations.reason = ...
            'Validated/available native CUDA plus cuFINUFFT backend.';
    elseif usable_backend(capabilities.backends.cuda_direct)
        recommendations.po_mode = 'cuda_direct_double';
        recommendations.nufft_backend = 'off';
        recommendations.reason = ...
            'Validated/available native CUDA direct backend.';
    elseif usable_backend(capabilities.backends.gpu_generic)
        recommendations.po_mode = 'gpu';
        recommendations.nufft_backend = 'off';
        recommendations.reason = 'Generic GPU backend is available.';
    elseif usable_backend(capabilities.backends.finufft_cpu)
        recommendations.po_mode = 'cpu_serial';
        recommendations.nufft_backend = 'cpu';
        recommendations.reason = 'CPU FINUFFT backend is available.';
    elseif usable_backend(capabilities.backends.cpu_parallel)
        recommendations.po_mode = 'cpu_parallel';
        recommendations.nufft_backend = 'off';
        recommendations.reason = 'Parallel CPU backend is available.';
    else
        recommendations.po_mode = 'cpu_serial';
        recommendations.nufft_backend = 'off';
        recommendations.reason = 'Safe serial CPU reference backend.';
    end
end

function remove_temporary_file(path_value)
    if exist(path_value, 'file') == 0
        return;
    end
    try
        if exist('OCTAVE_VERSION', 'builtin') ~= 0
            unlink(path_value);
        else
            delete(path_value);
        end
    catch
    end
end

function value = usable_backend(backend)
    value = backend.available && ...
        (~strcmp(backend.status, 'failed') && ...
        ~strcmp(backend.status, 'unavailable'));
end

function backends = apply_self_test_results(backends, tests)
    for test_index = 1:numel(tests)
        name = tests(test_index).name;
        if ~isfield(backends, name)
            continue;
        end
        backend = backends.(name);
        backend.validated = tests(test_index).passed;
        backend.passed = tests(test_index).passed;
        backend.elapsed_seconds = tests(test_index).elapsed_seconds;
        backend.max_relative_error = tests(test_index).max_relative_error;
        backend.last_error = tests(test_index).error;
        if tests(test_index).passed
            backend.status = 'validated';
            backend.reason = tests(test_index).message;
        elseif tests(test_index).skipped
            backend.status = 'unavailable';
        else
            backend.status = 'failed';
            backend.available = false;
            backend.reason = tests(test_index).message;
        end
        backends.(name) = backend;
    end
    if isfield(backends, 'cuda_direct') && ...
            isfield(backends, 'cufinufft_gpu')
        combined = backends.cuda_nufft;
        combined.available = backends.cuda_direct.available && ...
            backends.cufinufft_gpu.available;
        combined.validated = backends.cuda_direct.validated && ...
            backends.cufinufft_gpu.validated;
        combined.passed = combined.validated;
        if combined.validated
            combined.status = 'validated';
            combined.reason = ...
                'Native CUDA Green and cuFINUFFT self-tests passed.';
        elseif ~combined.available
            combined.status = 'unavailable';
        end
        backends.cuda_nufft = combined;
    end
end

function text_value = capability_summary(capabilities)
    gpu_text = 'no NVIDIA GPU';
    if ~isempty(capabilities.gpus)
        gpu_text = sprintf('%s (CC %s, %.0f MB)', ...
            capabilities.gpus(1).name, ...
            capabilities.gpus(1).compute_capability, ...
            capabilities.gpus(1).memory_total_mb);
    end
    text_value = sprintf( ...
        '%s %s / %s / %d logical CPUs / %s / recommended %s', ...
        capabilities.runtime.name, capabilities.runtime.release, ...
        capabilities.os.name, capabilities.cpu.logical_processors, ...
        gpu_text, capabilities.recommendations.po_mode);
end

function count = detected_worker_limit(runtime, logical_processors)
    count = max(1, logical_processors);
    if runtime.is_octave
        try
            count = max(1, min(count, nproc()));
        catch
        end
        return;
    end
    try
        cluster = parcluster('Processes');
        count = max(1, min(count, cluster.NumWorkers));
    catch
        count = 1;
    end
end

function value = logical_value(input_struct, field_name, default_value)
    value = field_or_default(input_struct, field_name, default_value);
    if islogical(value) && isscalar(value)
        return;
    end
    if isnumeric(value) && isscalar(value) && ...
            isfinite(value) && (value == 0 || value == 1)
        value = logical(value);
        return;
    end
    error('%s must be a logical scalar.', field_name);
end

function value = field_or_default(input_struct, field_name, default_value)
    if isstruct(input_struct) && isfield(input_struct, field_name)
        value = input_struct.(field_name);
    else
        value = default_value;
    end
end

function value = numeric_field_or_default( ...
        input_struct, field_name, default_value)
    value = field_or_default(input_struct, field_name, default_value);
    if ischar(value)
        value = str2double(value);
    end
    if ~isnumeric(value) || ~isscalar(value)
        value = default_value;
    end
    value = double(value);
end

function name = valid_field_name(name)
    name = lower(regexprep(name, '[^a-zA-Z0-9_]', '_'));
    if isempty(name)
        return;
    end
    if ~isletter(name(1))
        name = ['x_', name];
    end
end

function text_value = timestamp_text()
    text_value = datestr(now, 'yyyy-mm-ddTHH:MM:SS');
end
