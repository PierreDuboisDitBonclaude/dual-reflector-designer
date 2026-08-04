function run = POConvergenceEvaluateSub(base_model, counts, ...
        theta_values_deg, phi_values_deg, polarization_basis, ...
        execution_options, label)
%POCONVERGENCEEVALUATESUB Evaluate Sub quadrature without a Main solve.

    if nargin < 7
        label = '';
    end
    counts = reshape(round(counts), 1, 4);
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
    [sub_surface, sub_storage] = ...
        POGetIntegrationSurface(model.sub, 'sub');
    sub_surface.current = struct();
    sub_surface.current.j_xyz = 2 .* cross( ...
        sub_surface.normal_global, ...
        sub_surface.field.H_xyz, 2);
    model.sub.(sub_storage) = sub_surface;
    [theta_grid, phi_grid] = ndgrid( ...
        theta_values_deg(:), phi_values_deg(:));
    [E_sub, execution] = FarFieldFromSub( ...
        model.sub, theta_grid(:), phi_grid(:), ...
        model.phys, 1, execution_options);
    pattern = POConvergencePatternFromCartesian( ...
        E_sub, theta_grid(:), phi_grid(:), model.phys, ...
        polarization_basis);
    elapsed_s = toc(start_time);

    sub_surface = POGetIntegrationSurface(model.sub, 'sub');
    run = struct();
    run.label = char(label);
    run.counts = counts;
    run.effective_counts = counts;
    run.sub_point_count = size(sub_surface.x_global, 1);
    run.main_point_count = 0;
    run.source_target_pairs = 0;
    run.far_field_point_count = numel(pattern.theta_deg);
    run.elapsed_s = elapsed_s;
    run.model = model;
    run.ray_data = ray_data;
    run.green_data = struct();
    run.pattern = pattern;
    run.execution = execution;
end
