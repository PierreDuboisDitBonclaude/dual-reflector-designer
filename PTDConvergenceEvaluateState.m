function run = PTDConvergenceEvaluateState( ...
        state, base_pattern, polarization_basis, execution_options, label)
%PTDCONVERGENCEEVALUATESTATE Evaluate only PTD-dependent far-field terms.

    if nargin < 4
        execution_options = struct();
    end
    if nargin < 5
        label = '';
    end

    theta_deg = base_pattern.theta_deg(:);
    phi_deg = base_pattern.phi_deg(:);
    start_time = tic;
    [E_delta_main, delta_execution] = POFarFieldPropagation( ...
        state.delta_main_surface, theta_deg, phi_deg, ...
        state.model.phys, 1, execution_options);
    [E_sub_ptd, sub_execution] = PTDFarFieldContribution( ...
        state.model.sub, theta_deg, phi_deg, state.model.phys, ...
        1, execution_options);
    [E_main_ptd, main_execution] = PTDFarFieldContribution( ...
        state.model.main, theta_deg, phi_deg, state.model.phys, ...
        1, execution_options);
    pattern = PTDConvergencePattern( ...
        base_pattern, E_delta_main, E_sub_ptd, E_main_ptd, ...
        polarization_basis);
    elapsed_far_s = toc(start_time);

    run = struct();
    run.label = char(label);
    run.counts = state.counts;
    run.pattern = pattern;
    run.elapsed_near_s = state.elapsed_near_s;
    run.elapsed_far_s = elapsed_far_s;
    run.elapsed_s = state.elapsed_near_s + elapsed_far_s;
    run.far_field_point_count = numel(theta_deg);
    run.sub_edge_point_count = state.sub_edge_point_count;
    run.main_edge_point_count = state.main_edge_point_count;
    run.main_surface_point_count = state.main_surface_point_count;
    run.execution = struct( ...
        'delta_main_po', delta_execution, ...
        'sub_edge', sub_execution, ...
        'main_edge', main_execution);
end
