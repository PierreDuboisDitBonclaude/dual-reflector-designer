function [report, final_run] = POConvergenceTest(base_model, ...
        theta_values_deg, phi_values_deg, polarization_basis, ...
        execution_options, user_options)
%POCONVERGENCETEST Run the selected PO convergence controller.

    if nargin < 4 || isempty(polarization_basis)
        polarization_basis = 'ludwig3_linear_x';
    end
    if nargin < 5
        execution_options = struct();
    end
    if nargin < 6
        user_options = struct();
    end
    feature = POConvergenceExperimentalConfig();
    if ~feature.enabled
        error(['The experimental PO convergence feature is disabled in ', ...
            'POConvergenceExperimentalConfig.m.']);
    end
    options = POConvergenceOptions(user_options);
    require_model(base_model);

    model_input_counts = [ ...
        base_model.sub.integration_settings.radial_count, ...
        base_model.sub.integration_settings.phi_reference, ...
        base_model.main.integration_settings.radial_count, ...
        base_model.main.integration_settings.phi_reference];
    requested_initial_counts = options.initial_counts;
    initial_counts = effective_initial_counts( ...
        requested_initial_counts, base_model);

    if strcmp(options.algorithm, 'experimental_phase_4d')
        [phase_counts, lower_bound] = POConvergencePhaseLowerBound( ...
            base_model, theta_values_deg, phi_values_deg, ...
            initial_counts, options);
        theta_probe_deg = POConvergenceProbeTheta( ...
            theta_values_deg, options.probe_theta_count);
        probe_execution_options = execution_options;
        probe_execution_options.force_direct_far_field = true;
        probe_evaluator = @(counts, label) POConvergenceEvaluate( ...
            base_model, counts, theta_probe_deg, phi_values_deg, ...
            polarization_basis, probe_execution_options, label);
        full_evaluator = @(counts, label) POConvergenceEvaluate( ...
            base_model, counts, theta_values_deg, phi_values_deg, ...
            polarization_basis, execution_options, label);
        [report, final_run] = POConvergenceExperimentalSearch( ...
            phase_counts, probe_evaluator, full_evaluator, ...
            lower_bound, options);
        report.probe_theta_values_deg = theta_probe_deg(:);
        report.probe_theta_count = numel(theta_probe_deg);
        report.full_theta_count = numel(theta_values_deg);
    elseif strcmp(options.algorithm, 'adaptive_4d_rev20')
        evaluator = @(counts, label) POConvergenceEvaluate( ...
            base_model, counts, theta_values_deg, phi_values_deg, ...
            polarization_basis, execution_options, label);
        [report, final_run] = POConvergenceAdaptiveSearch( ...
            initial_counts, evaluator, options);
        report.algorithm = 'adaptive_four_parameter_group_factorial_rev20';
    else
        [report, final_run] = POConvergenceStagedTest( ...
            base_model, initial_counts, theta_values_deg, ...
            phi_values_deg, polarization_basis, ...
            execution_options, options);
    end
    report.requested_initial_counts = requested_initial_counts;
    report.model_input_counts = model_input_counts;
    report.model_input_counts_ignored = true;
    report.initial_counts_adjusted = ...
        ~isequal(requested_initial_counts, initial_counts);
    report.design = base_model.design;
    report.frequency_hz = base_model.phys.f;
    report.wavelength_m = base_model.phys.lambda;
    report.surface_integration = base_model.po.surface_integration;
    report.phi_rule = base_model.po.phi_rule;
    report.polarization_basis = polarization_basis;
    report.theta_values_deg = theta_values_deg(:);
    report.phi_values_deg = phi_values_deg(:);
    report.ptd_included = false;
end

function counts = effective_initial_counts(counts, model)
    counts = round(reshape(counts, 1, 4));
    if strcmp(model.sub.integration_settings.phi_rule, ...
            'sqrt_azimuth_rule')
        counts(2) = max(counts(2), 10);
    end
    if strcmp(model.main.integration_settings.phi_rule, ...
            'sqrt_azimuth_rule')
        counts(4) = max(counts(4), 10);
    end
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'phys') || ...
            ~isfield(model, 'po') || ~isfield(model, 'sub') || ...
            ~isfield(model, 'main') || ...
            ~isfield(model.sub, 'integration_settings') || ...
            ~isfield(model.main, 'integration_settings')
        error('POConvergenceTest requires a complete design model.');
    end
end
