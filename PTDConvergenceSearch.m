function [report, final_run] = PTDConvergenceSearch( ...
        initial_counts, active_dimensions, probe_evaluator, ...
        full_evaluator, user_options)
%PTDCONVERGENCESEARCH Bracket, verify and backtrack three PTD edge counts.

    options = PTDConvergenceOptions(user_options);
    counts = validate_counts(initial_counts);
    active_dimensions = logical(reshape(active_dimensions, 1, 3));
    if ~any(active_dimensions)
        error('At least one PTD edge dimension must be active.');
    end
    metric_options = struct( ...
        'db_below_peak', options.db_below_peak, ...
        'delta_db', options.delta_db, ...
        'compare_components', {options.compare_components});
    lower_counts = counts;
    iterations = empty_iterations();
    total_start = tic;
    converged = false;
    status = 'probe_maximum_levels_reached';
    final_run = struct();
    final_metric = struct();
    reference_run = struct();
    fast_start_attempted = false;
    fast_start_passed = false;

    notify('ptd_start', counts, NaN, ...
        'PTD edge convergence started');
    if options.full_grid_fast_start
        fast_start_attempted = true;
        current_run = full_evaluator( ...
            counts, 'ptd_full_grid_fast_start');
        guard_counts = refine_counts( ...
            counts, active_dimensions, options.verification_factor);
        guard_run = full_evaluator( ...
            guard_counts, 'ptd_full_grid_fast_guard');
        metric = POConvergenceComparePatterns( ...
            current_run.pattern, guard_run.pattern, metric_options);
        item = iteration_record( ...
            'full_grid_fast_start', 1, counts, guard_counts, metric);
        item.refinement_factor = options.verification_factor;
        if metric.pass
            item.action = ...
                'full-grid PO-Nphi start and guard passed';
            item.selected_counts = counts;
            iterations(end + 1) = item; %#ok<AGROW>
            final_run = current_run;
            reference_run = guard_run;
            final_metric = metric;
            converged = true;
            fast_start_passed = true;
            status = 'converged_ptd_edges_fast_full_grid';
            report = finalize_report();
            return;
        end
        item.action = ...
            'full-grid fast guard failed; continuing with fallback';
        item.selected_counts = guard_counts;
        iterations(end + 1) = item; %#ok<AGROW>
        counts = guard_counts;
        notify('ptd_fast_start_fallback', counts, ...
            metric.maximum_error_db, item.action);
    end

    probe_pass = false;
    for level = 1:options.max_levels
        current_run = probe_evaluator( ...
            counts, sprintf('ptd_probe_%d_current', level));
        factor = adaptive_factor( ...
            latest_error(iterations), options);
        guard_counts = refine_counts( ...
            counts, active_dimensions, factor);
        guard_run = probe_evaluator( ...
            guard_counts, sprintf('ptd_probe_%d_guard', level));
        metric = POConvergenceComparePatterns( ...
            current_run.pattern, guard_run.pattern, metric_options);
        item = iteration_record( ...
            'probe', level, counts, guard_counts, metric);
        item.refinement_factor = factor;
        if metric.pass
            item.action = 'probe guard passed';
            item.selected_counts = counts;
            iterations(end + 1) = item; %#ok<AGROW>
            probe_pass = true;
            break;
        end

        [selected_counts, direction] = directional_step( ...
            probe_evaluator, counts, guard_counts, ...
            current_run, guard_run, metric, level, 'probe');
        item.direction_metrics = direction.metrics;
        item.direction_scores = direction.scores;
        item.active_dimensions = direction.active_dimensions;
        item.action = direction.action;
        item.selected_counts = selected_counts;
        iterations(end + 1) = item; %#ok<AGROW>
        counts = selected_counts;
        notify('ptd_probe_refinement', counts, ...
            metric.maximum_error_db, direction.action);
    end

    if ~probe_pass
        status = 'probe_limit_reached_continuing_with_full_anchor';
        notify('ptd_probe_fallback', counts, ...
            latest_error(iterations), ...
            ['Probe limit reached; continuing with the robust ', ...
             'full-grid anchor search']);
    end

    status = 'stable_anchor_not_found';
    anchor_counts = refine_counts( ...
        counts, active_dimensions, options.anchor_factor);
    anchor_pass = false;
    for level = 1:options.max_full_levels
        anchor_run = full_evaluator( ...
            anchor_counts, sprintf('ptd_anchor_%d', level));
        coarse_run = anchor_run;
        guard_counts = anchor_counts;
        guard_run = anchor_run;
        verification_pass = true;
        metric = struct();
        for confirmation = 1:options.required_joint_passes
            guard_counts = refine_counts( ...
                guard_counts, active_dimensions, ...
                options.verification_factor);
            guard_run = full_evaluator(guard_counts, sprintf( ...
                'ptd_anchor_%d_guard_%d', level, confirmation));
            metric = POConvergenceComparePatterns( ...
                coarse_run.pattern, guard_run.pattern, ...
                metric_options);
            if ~metric.pass
                verification_pass = false;
                break;
            end
            coarse_run = guard_run;
        end
        item = iteration_record( ...
            'anchor', level, anchor_counts, guard_counts, metric);
        item.refinement_factor = options.verification_factor;
        if verification_pass
            anchor_pass = true;
            reference_run = guard_run;
            item.action = 'stable full-grid PTD anchor confirmed';
            item.selected_counts = anchor_counts;
            iterations(end + 1) = item; %#ok<AGROW>
            break;
        end
        item.action = 'anchor guard failed; promote refined anchor';
        item.selected_counts = guard_counts;
        iterations(end + 1) = item; %#ok<AGROW>
        anchor_counts = guard_counts;
        notify('ptd_anchor_refinement', anchor_counts, ...
            metric.maximum_error_db, item.action);
    end

    if anchor_pass
        [~, final_run, final_metric, backtrack_items] = ...
            anisotropic_anchor_backtrack( ...
                lower_counts, counts, ...
                reference_run, numel(iterations) + 1);
        iterations = [iterations, backtrack_items]; %#ok<AGROW>
        converged = final_metric.pass;
        if converged
            status = 'converged_ptd_edges';
        else
            status = 'ptd_backtracking_invalidated_anchor';
        end
    else
        counts = anchor_counts;
        final_run = full_evaluator(counts, 'ptd_anchor_last');
        final_metric = metric;
    end
    report = finalize_report();

    function [selected_counts, direction] = directional_step( ...
            evaluator, coarse_counts, fine_counts, ...
            coarse_run, fine_run, joint_metric, level, scope)
        template = struct( ...
            'dimension', 0, ...
            'candidate_counts', ones(1, 3), ...
            'effect', struct(), ...
            'residual_to_guard', struct(), ...
            'elapsed_s', NaN);
        metrics = repmat(template, 1, 3);
        scores = -inf(1, 3);
        improvements = zeros(1, 3);
        effects = zeros(1, 3);
        for dimension = find(active_dimensions)
            candidate = coarse_counts;
            candidate(dimension) = fine_counts(dimension);
            candidate_run = evaluator(candidate, sprintf( ...
                'ptd_%s_%d_direction_%d', ...
                scope, level, dimension));
            effect = POConvergenceComparePatterns( ...
                coarse_run.pattern, candidate_run.pattern, ...
                metric_options);
            residual = POConvergenceComparePatterns( ...
                candidate_run.pattern, fine_run.pattern, ...
                metric_options);
            metrics(dimension) = struct( ...
                'dimension', dimension, ...
                'candidate_counts', candidate, ...
                'effect', effect, ...
                'residual_to_guard', residual, ...
                'elapsed_s', candidate_run.elapsed_s);
            effects(dimension) = effect.maximum_error_db;
            improvements(dimension) = max(0, ...
                joint_metric.maximum_error_db - ...
                residual.maximum_error_db);
            scores(dimension) = improvements(dimension) ./ ...
                max(candidate_run.elapsed_s, 1e-6);
        end

        active_indices = find(active_dimensions);
        maximum_improvement = max(improvements(active_indices));
        explained_effect = sum(effects(active_indices));
        interaction_dominates = maximum_improvement <= 0 || ...
            explained_effect < 0.35 * ...
                joint_metric.maximum_error_db;
        selected_active = false(1, 3);
        if interaction_dominates
            selected_active = active_dimensions;
            action = [scope, ...
                ' interaction guard: refine all active edges'];
        else
            useful = improvements >= 0.40 * maximum_improvement & ...
                improvements > 0 & active_dimensions;
            useful_indices = find(useful);
            if numel(useful_indices) > 2
                [~, order] = sort(scores(useful_indices), 'descend');
                useful_indices = useful_indices(order(1:2));
            end
            if isempty(useful_indices)
                [~, local_best] = max(scores(active_indices));
                useful_indices = active_indices(local_best);
            end
            selected_active(useful_indices) = true;
            action = sprintf('%s sensitivity refinement in edges %s', ...
                scope, dimension_text(useful_indices));
        end
        selected_counts = coarse_counts;
        selected_counts(selected_active) = ...
            fine_counts(selected_active);
        direction = struct( ...
            'metrics', metrics, ...
            'scores', scores, ...
            'improvements', improvements, ...
            'effects', effects, ...
            'active_dimensions', selected_active, ...
            'action', action);
    end

    function [accepted_counts, accepted_run, metric, items] = ...
            anisotropic_anchor_backtrack( ...
                minimum_counts, probe_counts, ...
                fine_reference, parent_level)
        reference_edge_counts = fine_reference.counts;
        selected_counts = reference_edge_counts;
        selected_levels = cell(1, 3);
        selected_indices = ones(1, 3);
        items = empty_iterations();

        for dimension = find(active_dimensions)
            % The sensitivity probe is deliberately conservative.  Begin
            % the independent edge scan one additional sqrt(2) step below
            % it, then demand consecutive passing levels.  This recovers
            % cheaper anisotropic solutions without assuming monotonic
            % PTD error behavior.
            scan_minimum = max(minimum_counts(dimension), ...
                floor(probe_counts(dimension) ./ ...
                    (options.search_factor .^ 2)));
            levels = increasing_levels( ...
                scan_minimum, ...
                reference_edge_counts(dimension), ...
                options.backtrack_scale_factor);
            selected_levels{dimension} = levels;
            consecutive_passes = 0;
            first_passing_index = numel(levels);
            for level_index = 1:numel(levels)
                trial_counts = reference_edge_counts;
                trial_counts(dimension) = levels(level_index);
                trial_run = full_evaluator(trial_counts, sprintf( ...
                    'ptd_axis_%d_level_%d', dimension, level_index));
                trial_metric = POConvergenceComparePatterns( ...
                    trial_run.pattern, fine_reference.pattern, ...
                    metric_options);
                item = iteration_record( ...
                    'axis_backtrack', parent_level, ...
                    reference_edge_counts, trial_counts, ...
                    trial_metric);
                if trial_metric.pass
                    consecutive_passes = consecutive_passes + 1;
                    if consecutive_passes == 1
                        first_passing_index = level_index;
                    end
                    item.action = sprintf( ...
                        'edge %d passed (%d consecutive)', ...
                        dimension, consecutive_passes);
                    if consecutive_passes >= ...
                            options.required_scaled_passes
                        selected_indices(dimension) = ...
                            first_passing_index;
                        selected_counts(dimension) = ...
                            levels(first_passing_index);
                        item.selected_counts = selected_counts;
                        items(end + 1) = item; %#ok<AGROW>
                        break;
                    end
                else
                    consecutive_passes = 0;
                    first_passing_index = numel(levels);
                    item.action = sprintf( ...
                        'edge %d failed; consecutive count reset', ...
                        dimension);
                end
                item.selected_counts = selected_counts;
                items(end + 1) = item; %#ok<AGROW>
            end
        end

        accepted_counts = selected_counts;
        accepted_run = full_evaluator( ...
            accepted_counts, 'ptd_axis_combined');
        metric = POConvergenceComparePatterns( ...
            accepted_run.pattern, fine_reference.pattern, ...
            metric_options);
        combined_item = iteration_record( ...
            'axis_combined', parent_level, ...
            reference_edge_counts, accepted_counts, metric);
        combined_item.selected_counts = accepted_counts;
        if metric.pass
            combined_item.action = ...
                'anisotropic edge combination passed';
            items(end + 1) = combined_item; %#ok<AGROW>
            return;
        end
        combined_item.action = ...
            'anisotropic combination failed; coupled recovery';
        items(end + 1) = combined_item; %#ok<AGROW>

        % Independent edge minima can interact after they are combined.
        % Follow a diagonal through the three saved axis grids before any
        % greedy coordinate recovery.  Temporary error increases are
        % allowed because PTD sampling error is demonstrably nonmonotonic.
        diagonal_indices = selected_indices;
        diagonal_passes = 0;
        first_diagonal_counts = accepted_counts;
        first_diagonal_run = accepted_run;
        first_diagonal_metric = metric;
        maximum_diagonal_steps = 0;
        for dimension = find(active_dimensions)
            maximum_diagonal_steps = max(maximum_diagonal_steps, ...
                numel(selected_levels{dimension}) - ...
                    diagonal_indices(dimension));
        end
        for diagonal_step = 1:maximum_diagonal_steps
            trial_counts = accepted_counts;
            advanced = false;
            for dimension = find(active_dimensions)
                levels = selected_levels{dimension};
                if diagonal_indices(dimension) < numel(levels)
                    diagonal_indices(dimension) = ...
                        diagonal_indices(dimension) + 1;
                    trial_counts(dimension) = ...
                        levels(diagonal_indices(dimension));
                    advanced = true;
                end
            end
            if ~advanced
                break;
            end
            trial_run = full_evaluator(trial_counts, sprintf( ...
                'ptd_coupled_recovery_%d', diagonal_step));
            trial_metric = POConvergenceComparePatterns( ...
                trial_run.pattern, fine_reference.pattern, ...
                metric_options);
            item = iteration_record( ...
                'axis_coupled_recovery', ...
                parent_level + diagonal_step, ...
                reference_edge_counts, trial_counts, trial_metric);
            if trial_metric.pass
                diagonal_passes = diagonal_passes + 1;
                if diagonal_passes == 1
                    first_diagonal_counts = trial_counts;
                    first_diagonal_run = trial_run;
                    first_diagonal_metric = trial_metric;
                end
                item.action = sprintf( ...
                    'coupled grid passed (%d consecutive)', ...
                    diagonal_passes);
                if diagonal_passes >= options.required_scaled_passes
                    accepted_counts = first_diagonal_counts;
                    accepted_run = first_diagonal_run;
                    metric = first_diagonal_metric;
                    item.selected_counts = accepted_counts;
                    items(end + 1) = item; %#ok<AGROW>
                    return;
                end
            else
                diagonal_passes = 0;
                item.action = ...
                    'coupled grid failed; consecutive count reset';
            end
            item.selected_counts = trial_counts;
            items(end + 1) = item; %#ok<AGROW>
        end

        maximum_recovery_steps = round( ...
            options.max_coordinate_sweeps * ...
                double(sum(active_dimensions)));
        for recovery = 1:maximum_recovery_steps
            best_error = inf;
            best_counts = accepted_counts;
            best_run = accepted_run;
            best_metric = metric;
            best_dimension = 0;
            for dimension = find(active_dimensions)
                levels = selected_levels{dimension};
                current_index = selected_indices(dimension);
                if current_index >= numel(levels)
                    continue;
                end
                trial_counts = accepted_counts;
                trial_counts(dimension) = levels(current_index + 1);
                trial_run = full_evaluator(trial_counts, sprintf( ...
                    'ptd_recovery_%d_edge_%d', ...
                    recovery, dimension));
                trial_metric = POConvergenceComparePatterns( ...
                    trial_run.pattern, fine_reference.pattern, ...
                    metric_options);
                if trial_metric.maximum_error_db < best_error
                    best_error = trial_metric.maximum_error_db;
                    best_counts = trial_counts;
                    best_run = trial_run;
                    best_metric = trial_metric;
                    best_dimension = dimension;
                end
            end
            if best_dimension == 0
                break;
            end
            selected_indices(best_dimension) = ...
                selected_indices(best_dimension) + 1;
            accepted_counts = best_counts;
            accepted_run = best_run;
            metric = best_metric;
            item = iteration_record( ...
                'axis_recovery', parent_level + recovery, ...
                reference_edge_counts, accepted_counts, metric);
            item.action = sprintf('promoted edge %d', best_dimension);
            item.selected_counts = accepted_counts;
            items(end + 1) = item; %#ok<AGROW>
            if metric.pass
                return;
            end
        end

        % A failed cost reduction must never invalidate an already
        % confirmed convergence anchor.  The fine reference is the last
        % member of the consecutive full-grid guard chain and therefore
        % remains the conservative, demonstrated fallback.
        accepted_counts = reference_edge_counts;
        accepted_run = fine_reference;
        metric = POConvergenceComparePatterns( ...
            accepted_run.pattern, fine_reference.pattern, ...
            metric_options);
        fallback_item = iteration_record( ...
            'axis_reference_fallback', parent_level, ...
            reference_edge_counts, accepted_counts, metric);
        fallback_item.action = ...
            'cost reduction failed; retained confirmed fine PTD anchor';
        fallback_item.selected_counts = accepted_counts;
        items(end + 1) = fallback_item; %#ok<AGROW>
    end

    function value = finalize_report()
        value = struct();
        if fast_start_passed
            value.algorithm = ...
                'po_nphi_full_grid_guard_ptd';
        else
            value.algorithm = ...
                'cached_stable_anchor_three_edge_ptd';
        end
        value.experimental = true;
        value.status = status;
        value.converged = converged;
        value.initial_counts = initial_counts;
        value.active_dimensions = active_dimensions;
        value.parameter_order = { ...
            'sub_outer_edge', 'main_outer_edge', ...
            'main_inner_edge'};
        value.final_counts = final_run.counts;
        value.reference_counts = reference_counts(reference_run);
        value.final_joint_metric = final_metric;
        value.fast_start_attempted = fast_start_attempted;
        value.fast_start_passed = fast_start_passed;
        value.iterations = iterations;
        value.options = options_without_callback(options);
        value.total_time_s = toc(total_start);
        notify('ptd_complete', value.final_counts, ...
            metric_error(final_metric), value.status);
    end

    function notify(stage, event_counts, error_db, message)
        if isempty(options.progress_callback)
            return;
        end
        options.progress_callback(struct( ...
            'stage', stage, ...
            'counts', event_counts, ...
            'maximum_error_db', error_db, ...
            'message', message));
    end
end

function values = increasing_levels(first_value, last_value, factor)
    first_value = round(first_value);
    last_value = round(last_value);
    values = first_value;
    while values(end) < last_value
        next_value = max(values(end) + 1, ...
            ceil(factor .* values(end)));
        values(end + 1) = min(next_value, last_value); %#ok<AGROW>
    end
end

function factor = adaptive_factor(previous_error, options)
    if ~isfinite(previous_error)
        factor = options.search_factor;
        return;
    end
    ratio = previous_error ./ options.delta_db;
    if ratio >= 20
        factor = options.max_search_factor;
    elseif ratio >= 5
        factor = min(1.6, options.max_search_factor);
    else
        factor = options.search_factor;
    end
end

function counts = refine_counts(counts, active, factor)
    counts = validate_counts(counts);
    for index = find(active)
        counts(index) = max(counts(index) + 1, ...
            ceil(factor .* counts(index)));
    end
end

function counts = validate_counts(counts)
    if ~isnumeric(counts) || numel(counts) ~= 3 || ...
            any(~isfinite(counts(:))) || any(counts(:) < 1) || ...
            any(counts(:) ~= round(counts(:)))
        error('PTD convergence counts must be three positive integers.');
    end
    counts = reshape(counts, 1, 3);
end

function value = iteration_record( ...
        stage, level, coarse_counts, fine_counts, metric)
    value = struct( ...
        'stage', stage, ...
        'level', level, ...
        'coarse_counts', coarse_counts, ...
        'fine_counts', fine_counts, ...
        'joint_metric', metric, ...
        'direction_metrics', struct([]), ...
        'direction_scores', [], ...
        'active_dimensions', false(1, 3), ...
        'refinement_factor', NaN, ...
        'action', '', ...
        'selected_counts', coarse_counts);
end

function value = empty_iterations()
    template = iteration_record( ...
        '', 0, ones(1, 3), ones(1, 3), struct());
    value = template([]);
end

function value = latest_error(iterations)
    value = NaN;
    if isempty(iterations)
        return;
    end
    value = metric_error(iterations(end).joint_metric);
end

function value = metric_error(metric)
    value = NaN;
    if isstruct(metric) && isfield(metric, 'maximum_error_db')
        value = metric.maximum_error_db;
    end
end

function value = reference_counts(run)
    if isstruct(run) && isfield(run, 'counts')
        value = run.counts;
    else
        value = [];
    end
end

function value = options_without_callback(options)
    options.progress_callback = [];
    value = options;
end

function value = dimension_text(indices)
    value = sprintf('%d,', indices);
    value = value(1:end - 1);
end
