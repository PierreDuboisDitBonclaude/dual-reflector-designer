function summary = DRDInstallerProbe(output_path)
%DRDINSTALLERPROBE Validate the installed runtime and write a compact report.

    if nargin < 1 || isempty(output_path)
        output_path = fullfile(tempdir, 'drd-runtime-probe.json');
    end
    if isstring(output_path)
        output_path = char(output_path);
    end

    DRDConfigureNativeRuntime();
    package_report = DRDConfigureOctavePackages();
    capabilities = DRDSystemCapabilities(struct( ...
        'refresh', true, ...
        'run_self_tests', true));

    summary = struct();
    summary.schema_version = 1;
    summary.application_version = DRDVersion().version;
    summary.generated_at = capabilities.generated_at;
    summary.runtime_kind = runtime_kind(capabilities.runtime);
    summary.runtime_name = capabilities.runtime.name;
    summary.runtime_release = capabilities.runtime.release;
    summary.probe_ok = logical(capabilities.probe_ok);
    summary.summary = capabilities.summary;
    summary.matlab_parallel_toolbox = logical( ...
        capabilities.packages.matlab_parallel_toolbox);
    summary.octave_parallel = logical(capabilities.packages.parallel);
    summary.octave_struct = logical(capabilities.packages.struct);
    summary.octave_ocl = logical(capabilities.packages.ocl);
    summary.local_octave_packages = package_report;
    summary.recommended_po_mode = ...
        capabilities.recommendations.po_mode;
    summary.recommended_nufft_backend = ...
        capabilities.recommendations.nufft_backend;
    summary.recommendation_reason = ...
        capabilities.recommendations.reason;
    summary.backends = compact_backends(capabilities.backends);

    folder = fileparts(output_path);
    if ~isempty(folder) && exist(folder, 'dir') == 0
        mkdir(folder);
    end
    file_id = fopen(output_path, 'wt');
    if file_id < 0
        error('Unable to create installer probe report: %s', output_path);
    end
    cleanup = onCleanup(@() fclose(file_id));
    fprintf(file_id, '%s\n', jsonencode(summary));
end

function kind = runtime_kind(runtime)
    if runtime.is_octave
        kind = 'octave';
    else
        kind = 'matlab';
    end
end

function compact = compact_backends(backends)
    compact = struct();
    names = fieldnames(backends);
    for index = 1:numel(names)
        name = names{index};
        backend = backends.(name);
        compact.(name) = struct( ...
            'available', logical(backend.available), ...
            'passed', logical(backend.passed), ...
            'status', backend.status, ...
            'reason', backend.reason, ...
            'max_relative_error', backend.max_relative_error, ...
            'elapsed_seconds', backend.elapsed_seconds);
    end
end
