function run = POConvergenceEvaluate(base_model, counts, ...
        theta_values_deg, phi_values_deg, polarization_basis, ...
        execution_options, label)
%POCONVERGENCEEVALUATE Run one complete PO grid evaluation.
%
%   counts = [Sub radial, Sub phi rim, Main radial, Main phi rim].
%   PTD is deliberately disabled because edge-current convergence is a
%   separate numerical problem with three additional point counts.

    if nargin < 7
        label = '';
    end
    counts = validate_counts(counts);
    model = POConvergenceApplyCounts(base_model, counts);
    if isfield(model, 'po') && isfield(model.po, 'ptd')
        model.po.ptd.enabled = false;
    end

    start_time = tic;
    if strcmp(model.po.surface_integration, 'gauss_trapezoid')
        model = gauss_trapezoid_model(model);
    elseif strcmp(model.po.surface_integration, 'simple_patch')
        model = simple_patch_model(model);
    else
        error('Unknown PO surface integration: %s.', ...
            model.po.surface_integration);
    end
    [model, ray_data] = RayData(model);
    [model, green_data] = GreenSubToMain( ...
        model, false, execution_options);
    pattern = FarFieldPatternGrid(model, theta_values_deg, ...
        phi_values_deg, polarization_basis, execution_options);
    elapsed_s = toc(start_time);

    sub_surface = POGetIntegrationSurface(model.sub, 'sub');
    main_surface = POGetIntegrationSurface(model.main, 'main');

    run = struct();
    run.label = char(label);
    run.counts = counts;
    run.effective_counts = [ ...
        model.sub.integration_settings.radial_count, ...
        model.sub.integration_settings.phi_reference, ...
        model.main.integration_settings.radial_count, ...
        model.main.integration_settings.phi_reference];
    run.sub_point_count = size(sub_surface.x_global, 1);
    run.main_point_count = size(main_surface.x_global, 1);
    run.source_target_pairs = ...
        double(run.sub_point_count) * double(run.main_point_count);
    run.far_field_point_count = numel(pattern.theta_deg);
    run.elapsed_s = elapsed_s;
    run.model = model;
    run.ray_data = ray_data;
    run.green_data = green_data;
    run.pattern = pattern;
end

function counts = validate_counts(counts)
    if ~isnumeric(counts) || numel(counts) ~= 4 || ...
            any(~isfinite(counts(:))) || any(counts(:) < 1) || ...
            any(counts(:) ~= round(counts(:)))
        error(['counts must contain four positive integers: Sub radial, ', ...
            'Sub phi, Main radial, Main phi.']);
    end
    counts = reshape(counts, 1, 4);
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'po') || ...
            ~isfield(model, 'sub') || ~isfield(model, 'main') || ...
            ~isfield(model.sub, 'integration_settings') || ...
            ~isfield(model.main, 'integration_settings')
        error('A complete PO model with Sub/Main settings is required.');
    end
end
