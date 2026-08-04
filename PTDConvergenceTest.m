function [report, final_run] = PTDConvergenceTest( ...
        po_run, theta_values_deg, phi_values_deg, ...
        polarization_basis, execution_options, user_options)
%PTDCONVERGENCETEST Converge PTD edge counts on one frozen PO solution.
%
%   po_run is the final run returned by POConvergenceTest. Its PO currents
%   and full-grid PO pattern are reused without recalculating the PO chain.

    if nargin < 4 || isempty(polarization_basis)
        polarization_basis = 'ludwig3_linear_x';
    end
    if nargin < 5
        execution_options = struct();
    end
    if nargin < 6
        user_options = struct();
    end
    options = PTDConvergenceOptions(user_options);
    feature = PTDConvergenceExperimentalConfig();
    if ~feature.enabled
        error(['The experimental PTD convergence feature is disabled in ', ...
            'PTDConvergenceExperimentalConfig.m.']);
    end
    require_po_run(po_run);

    theta_values_deg = theta_values_deg(:);
    phi_values_deg = phi_values_deg(:);
    full_base_pattern = PTDConvergenceSelectPattern( ...
        po_run.pattern, theta_values_deg, phi_values_deg);
    base_model = po_run.model;
    if ~isfield(base_model, 'po') || ~isstruct(base_model.po)
        base_model.po = struct();
    end
    if ~isfield(base_model.po, 'ptd') || ...
            ~isstruct(base_model.po.ptd)
        base_model.po.ptd = struct();
    end
    base_model.po.ptd.enabled = true;
    base_model.po.ptd.sub_outer_edge_points = ...
        options.initial_counts(1);
    base_model.po.ptd.main_outer_edge_points = ...
        options.initial_counts(2);
    base_model.po.ptd.main_inner_edge_points = ...
        options.initial_counts(3);
    settings = PTDSettings(base_model);
    main_edges = PTDShoreYaghjianEdgeGeometry( ...
        base_model, 'main', settings);
    active_dimensions = [true, true, numel(main_edges) > 1];
    if strcmp(options.initial_count_policy, 'po_nphi')
        options.initial_counts = po_nphi_initial_counts( ...
            base_model, active_dimensions, options.initial_counts);
    end
    if options.use_reduced_probe
        probe_theta_deg = POConvergenceProbeTheta( ...
            theta_values_deg, options.probe_theta_count);
        probe_base_pattern = PTDConvergenceSelectPattern( ...
            po_run.pattern, probe_theta_deg, phi_values_deg);
    else
        probe_theta_deg = theta_values_deg;
        probe_base_pattern = full_base_pattern;
    end

    state_cache = struct('counts', {}, 'state', {});
    prepared_state_count = 0;
    run_cache = struct('scope', {}, 'counts', {}, 'run', {});
    evaluations = struct( ...
        'scope', {}, 'label', {}, 'counts', {}, ...
        'state_cache_hit', {}, 'run_cache_hit', {}, ...
        'elapsed_near_s', {}, 'elapsed_far_s', {}, ...
        'elapsed_s', {}, 'far_field_point_count', {});
    full_evaluator = @(counts, label) evaluate( ...
        'full', counts, label, full_base_pattern);
    if options.use_reduced_probe
        probe_evaluator = @(counts, label) evaluate( ...
            'probe', counts, label, probe_base_pattern);
    else
        probe_evaluator = full_evaluator;
    end

    [report, final_run] = PTDConvergenceSearch( ...
        options.initial_counts, active_dimensions, ...
        probe_evaluator, full_evaluator, options);
    final_state = get_state(final_run.counts);
    final_run.model = final_state.model;
    report.evaluations = evaluations;
    report.prepared_state_count = prepared_state_count;
    report.retained_state_count = numel(state_cache);
    report.unique_run_count = numel(run_cache);
    report.unique_evaluation_count = numel(run_cache);
    report.probe_theta_values_deg = probe_theta_deg;
    report.probe_far_field_point_count = ...
        numel(probe_base_pattern.theta_deg);
    report.full_far_field_point_count = ...
        numel(full_base_pattern.theta_deg);
    report.base_po_counts = po_counts(po_run.model);
    sub_surface = POGetIntegrationSurface(po_run.model.sub, 'sub');
    main_surface = POGetIntegrationSurface(po_run.model.main, 'main');
    report.base_po_point_counts = struct( ...
        'sub', size(sub_surface.x_global, 1), ...
        'main', size(main_surface.x_global, 1));
    report.frequency_hz = po_run.model.phys.f;
    report.wavelength_m = po_run.model.phys.lambda;
    report.polarization_basis = polarization_basis;
    report.ptd_formulation = settings.formulation;
    report.po_recalculated = false;
    report.final_run_time_s = final_run.elapsed_s;
    report.convergence_to_final_time_ratio = ...
        report.total_time_s ./ max(final_run.elapsed_s, realmin);
    if isfield(po_run.model, 'design')
        report.design = po_run.model.design;
    else
        report.design = '';
    end
    final_run.ray_data = po_run.ray_data;
    final_run.green_data = struct( ...
        'po_base', po_run.green_data, ...
        'ptd_convergence_counts', final_run.counts, ...
        'ptd_convergence_report', report);

    function run = evaluate(scope, counts, label, base_pattern)
        counts = reshape(round(counts), 1, 3);
        for index = 1:numel(run_cache)
            if strcmp(run_cache(index).scope, scope) && ...
                    isequal(run_cache(index).counts, counts)
                run = run_cache(index).run;
                record(scope, label, counts, true, true, run);
                return;
            end
        end

        retained_before = retained_counts(counts);
        state = get_state(counts);
        state_hit = retained_before;
        run = PTDConvergenceEvaluateState( ...
            state, base_pattern, polarization_basis, ...
            execution_options, label);
        if state_hit
            run.elapsed_s = run.elapsed_far_s;
            run.elapsed_near_s = 0;
        end
        run_cache(end + 1) = struct( ... %#ok<AGROW>
            'scope', scope, 'counts', counts, 'run', run);
        record(scope, label, counts, state_hit, false, run);
    end

    function state = get_state(counts)
        counts = reshape(round(counts), 1, 3);
        for cache_index = 1:numel(state_cache)
            if isequal(state_cache(cache_index).counts, counts)
                state = state_cache(cache_index).state;
                item = state_cache(cache_index);
                state_cache(cache_index) = [];
                state_cache(end + 1) = item; %#ok<AGROW>
                return;
            end
        end
        state = PTDConvergencePrepareCandidate( ...
            base_model, counts, execution_options);
        prepared_state_count = prepared_state_count + 1;
        state_cache(end + 1) = struct( ... %#ok<AGROW>
            'counts', counts, 'state', state);
        while numel(state_cache) > options.state_cache_limit
            state_cache(1) = [];
        end
    end

    function hit = retained_counts(counts)
        hit = false;
        for cache_index = 1:numel(state_cache)
            if isequal(state_cache(cache_index).counts, counts)
                hit = true;
                return;
            end
        end
    end

    function record(scope, label, counts, state_hit, run_hit, run)
        evaluations(end + 1) = struct( ... %#ok<AGROW>
            'scope', scope, ...
            'label', char(label), ...
            'counts', counts, ...
            'state_cache_hit', state_hit, ...
            'run_cache_hit', run_hit, ...
            'elapsed_near_s', run.elapsed_near_s, ...
            'elapsed_far_s', run.elapsed_far_s, ...
            'elapsed_s', run.elapsed_s, ...
            'far_field_point_count', run.far_field_point_count);
    end
end

function require_po_run(run)
    if ~isstruct(run) || ~isfield(run, 'model') || ...
            ~isfield(run, 'pattern')
        error(['PTDConvergenceTest requires the final run returned by ', ...
            'POConvergenceTest.']);
    end
    if ~isfield(run.pattern, 'cut_grid')
        error('The final PO run requires a complete cut-grid pattern.');
    end
end

function counts = po_counts(model)
    counts = [ ...
        model.sub.integration_settings.radial_count, ...
        model.sub.integration_settings.phi_reference, ...
        model.main.integration_settings.radial_count, ...
        model.main.integration_settings.phi_reference];
end

function counts = po_nphi_initial_counts( ...
        model, active_dimensions, configured_counts)
    po = po_counts(model);
    counts = configured_counts;
    counts(1) = max(counts(1), po(2));
    counts(2) = max(counts(2), po(4));
    if active_dimensions(3)
        geometry = conic_construct(model, 'main');
        radius_ratio = geometry.rho_min ./ geometry.rho_max;
        counts(3) = max(counts(3), ceil(po(4) .* radius_ratio));
    end
    counts = round(reshape(counts, 1, 3));
end
