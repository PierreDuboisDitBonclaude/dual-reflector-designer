function text_value = DRDSystemReportText(capabilities)
%DRDSYSTEMREPORTTEXT Format a human-readable capability report.

    if nargin < 1 || isempty(capabilities)
        capabilities = DRDSystemCapabilities();
    end
    if ~isstruct(capabilities)
        error('Capabilities must be supplied as a struct.');
    end

    lines = {};
    lines{end + 1} = 'Dual Reflector Designer - System Diagnostics'; %#ok<AGROW>
    application_version = '';
    if isfield(capabilities, 'application_version')
        application_version = capabilities.application_version;
    elseif isfield(capabilities, 'application_revision')
        application_version = capabilities.application_revision;
    else
        application_version = DRDVersion().version;
    end
    lines{end + 1} = sprintf('Application version: %s', ...
        application_version); %#ok<AGROW>
    lines{end + 1} = sprintf('Generated: %s', ...
        capabilities.generated_at); %#ok<AGROW>
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[Runtime]'; %#ok<AGROW>
    lines{end + 1} = sprintf('Engine: %s', ...
        capabilities.runtime.name); %#ok<AGROW>
    lines{end + 1} = sprintf('Version: %s', ...
        capabilities.runtime.version); %#ok<AGROW>
    lines{end + 1} = sprintf('Release: %s', ...
        capabilities.runtime.release); %#ok<AGROW>
    lines{end + 1} = sprintf('Executable: %s', ...
        capabilities.runtime.executable); %#ok<AGROW>
    lines{end + 1} = sprintf('Architecture: %s', ...
        capabilities.runtime.architecture); %#ok<AGROW>
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[Operating system]'; %#ok<AGROW>
    lines{end + 1} = sprintf('Name: %s', ...
        capabilities.os.name); %#ok<AGROW>
    lines{end + 1} = sprintf('Version: %s', ...
        capabilities.os.version); %#ok<AGROW>
    lines{end + 1} = sprintf('Architecture: %s', ...
        capabilities.os.architecture); %#ok<AGROW>
    if ~isempty(capabilities.os.computer_model)
        lines{end + 1} = sprintf('Computer: %s', ...
            capabilities.os.computer_model); %#ok<AGROW>
    end
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[CPU and memory]'; %#ok<AGROW>
    lines{end + 1} = sprintf('CPU: %s', ...
        capabilities.cpu.name); %#ok<AGROW>
    lines{end + 1} = sprintf('Physical cores: %s', ...
        number_or_unknown(capabilities.cpu.physical_cores, '%.0f')); %#ok<AGROW>
    lines{end + 1} = sprintf('Logical processors: %.0f', ...
        capabilities.cpu.logical_processors); %#ok<AGROW>
    lines{end + 1} = sprintf('Parallel worker limit: %.0f', ...
        capabilities.cpu.worker_limit); %#ok<AGROW>
    lines{end + 1} = sprintf('Recommended workers: %.0f', ...
        capabilities.cpu.recommended_workers); %#ok<AGROW>
    lines{end + 1} = sprintf('RAM total: %s', ...
        byte_text(capabilities.memory.total_bytes)); %#ok<AGROW>
    lines{end + 1} = sprintf('RAM available: %s', ...
        byte_text(capabilities.memory.available_bytes)); %#ok<AGROW>
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[Runtime packages]'; %#ok<AGROW>
    if capabilities.runtime.is_octave
        lines{end + 1} = package_line( ...
            'parallel', capabilities.packages.parallel, ...
            capabilities.packages.parallel_version); %#ok<AGROW>
        lines{end + 1} = package_line( ...
            'struct', capabilities.packages.struct, ...
            capabilities.packages.struct_version); %#ok<AGROW>
        lines{end + 1} = package_line( ...
            'ocl', capabilities.packages.ocl, ...
            capabilities.packages.ocl_version); %#ok<AGROW>
    else
        lines{end + 1} = package_line( ...
            'Parallel Computing Toolbox', ...
            capabilities.packages.matlab_parallel_toolbox, ''); %#ok<AGROW>
    end
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[NVIDIA GPUs]'; %#ok<AGROW>
    if isempty(capabilities.gpus)
        lines{end + 1} = 'No NVIDIA GPU detected.'; %#ok<AGROW>
    else
        for gpu_index = 1:numel(capabilities.gpus)
            gpu = capabilities.gpus(gpu_index);
            lines{end + 1} = sprintf( ...
                ['GPU %d: %s | CC %s | VRAM %.0f MB total / ', ...
                '%.0f MB free | driver %s'], ...
                gpu.index, gpu.name, gpu.compute_capability, ...
                gpu.memory_total_mb, gpu.memory_free_mb, ...
                gpu.driver_version); %#ok<AGROW>
        end
    end
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[Calculation backends]'; %#ok<AGROW>
    backend_names = fieldnames(capabilities.backends);
    for backend_index = 1:numel(backend_names)
        name = backend_names{backend_index};
        backend = capabilities.backends.(name);
        lines{end + 1} = sprintf('%-16s %-23s %s', ...
            name, backend.status, backend.reason); %#ok<AGROW>
        if ~isempty(backend.last_error)
            lines{end + 1} = sprintf('  Last error: %s', ...
                backend.last_error); %#ok<AGROW>
        end
        if isfinite(backend.max_relative_error)
            lines{end + 1} = sprintf('  Maximum relative error: %.3e', ...
                backend.max_relative_error); %#ok<AGROW>
        end
    end
    lines{end + 1} = ''; %#ok<AGROW>

    lines{end + 1} = '[Recommended automatic settings]'; %#ok<AGROW>
    lines{end + 1} = sprintf('PO mode: %s', ...
        capabilities.recommendations.po_mode); %#ok<AGROW>
    lines{end + 1} = sprintf('NUFFT backend: %s', ...
        capabilities.recommendations.nufft_backend); %#ok<AGROW>
    lines{end + 1} = sprintf('Workers: %.0f', ...
        capabilities.recommendations.worker_count); %#ok<AGROW>
    lines{end + 1} = sprintf('CPU serial block memory: %.0f MB', ...
        capabilities.recommendations. ...
        block_memory_cpu_serial_mb); %#ok<AGROW>
    lines{end + 1} = sprintf('CPU parallel block memory: %.0f MB', ...
        capabilities.recommendations. ...
        block_memory_cpu_parallel_mb); %#ok<AGROW>
    lines{end + 1} = sprintf('GPU block memory: %.0f MB', ...
        capabilities.recommendations.block_memory_gpu_mb); %#ok<AGROW>
    lines{end + 1} = sprintf('Reason: %s', ...
        capabilities.recommendations.reason); %#ok<AGROW>

    text_value = join_lines(lines);
end

function line = package_line(name, installed, version_text)
    if installed
        state = 'installed';
        if ~isempty(version_text)
            state = sprintf('installed (%s)', version_text);
        end
    else
        state = 'not installed';
    end
    line = sprintf('%s: %s', name, state);
end

function value = byte_text(bytes)
    if ~isnumeric(bytes) || ~isscalar(bytes) || ~isfinite(bytes)
        value = 'unknown';
        return;
    end
    value = sprintf('%.2f GiB', double(bytes) / 2^30);
end

function value = number_or_unknown(number, format_text)
    if ~isnumeric(number) || ~isscalar(number) || ~isfinite(number)
        value = 'unknown';
    else
        value = sprintf(format_text, number);
    end
end

function text_value = join_lines(lines)
    if isempty(lines)
        text_value = '';
        return;
    end
    text_value = lines{1};
    for line_index = 2:numel(lines)
        text_value = sprintf('%s\n%s', text_value, lines{line_index});
    end
end
