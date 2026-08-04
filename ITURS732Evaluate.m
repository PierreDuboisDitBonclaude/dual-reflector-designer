function result = ITURS732Evaluate(pattern_theta_deg, pattern_level_db, ...
        mask_theta_deg, mask_level_db, diameter_lambda, ...
        aperture_diameter_m, allowed_percentage)
%ITURS732EVALUATE Apply the peak statistics of ITU-R S.732-1.
%
%   RESULT = ITURS732EVALUATE(PATTERN_THETA_DEG, PATTERN_LEVEL_DB,
%   MASK_THETA_DEG, MASK_LEVEL_DB, D_OVER_LAMBDA, APERTURE_DIAMETER_M,
%   ALLOWED_PERCENTAGE) evaluates one Total-Co cut against one reference
%   pattern. A side-lobe peak must fall by at least 2 dB on both sides.
%   For a signed full cut, the negative and positive angular branches are
%   evaluated independently; their peaks are combined only for the S.732
%   statistics. The reference pattern remains a function of |theta|.
%
%   For a sample window containing at least ten peaks, the non-compliant
%   percentage is the number of peaks above the reference divided by the
%   total number of peaks. With fewer than ten peaks, the angular widths of
%   the above-reference peak samples are divided by the sampled window
%   width, as specified by recommends 5 of ITU-R S.732-1.
%
%   This function performs only the S.732 statistical test. The caller is
%   responsible for deciding whether the associated reference-pattern
%   Recommendation applies to the antenna and service under consideration.

    if nargin < 7 || isempty(allowed_percentage)
        allowed_percentage = 10;
    end
    validate_positive_scalar(diameter_lambda, 'diameter_lambda');
    validate_positive_scalar(aperture_diameter_m, ...
        'aperture_diameter_m');
    validate_percentage(allowed_percentage);

    pattern_branches = prepare_pattern_branches( ...
        pattern_theta_deg, pattern_level_db);
    [mask_theta_deg, mask_level_db] = prepare_mask_samples( ...
        mask_theta_deg, mask_level_db);

    phi_min_deg = max([1, 100 / diameter_lambda, min(mask_theta_deg)]);
    windows = [ ...
        phi_min_deg, 7, 1; ...
        7, 9.2, 3; ...
        9.2, 48, 3; ...
        48, 180, 10];
    windows = windows(windows(:, 2) > windows(:, 1), :);

    [required_near_deg, required_far_deg] = required_resolution( ...
        diameter_lambda, aperture_diameter_m);
    [measured_near_deg, measured_far_deg, coverage_ok] = ...
        measured_branch_resolution(pattern_branches, phi_min_deg);
    resolution_tolerance = 1.01;
    resolution_ok = coverage_ok && ...
        measured_near_deg <= required_near_deg * resolution_tolerance && ...
        measured_far_deg <= required_far_deg * resolution_tolerance;

    peak_theta_deg = zeros(0, 1);
    peak_level_db = zeros(0, 1);
    peak_mask_db = zeros(0, 1);
    for branch_index = 1:numel(pattern_branches)
        branch = pattern_branches(branch_index);
        mask_at_pattern = interp1(mask_theta_deg, mask_level_db, ...
            branch.theta_deg, 'linear', NaN);
        valid = branch.theta_deg <= 180 & ...
            ~isnan(branch.level_db) & isfinite(mask_at_pattern);
        branch_theta = branch.theta_deg(valid);
        branch_level = branch.level_db(valid);
        branch_mask = mask_at_pattern(valid);

        % Peak qualification needs the complete branch. Filtering at
        % phi_min first can hide the inner 2 dB drop of the first eligible
        % side lobe.
        branch_peak_indices = side_lobe_peak_indices(branch_level);
        branch_peak_theta = branch_theta(branch_peak_indices);
        eligible = branch_peak_theta > phi_min_deg & ...
            branch_peak_theta <= 180;
        branch_peak_indices = branch_peak_indices(eligible);
        branch_peak_theta = branch_peak_theta(eligible);

        peak_theta_deg = [peak_theta_deg; ...
            branch.sign .* branch_peak_theta]; %#ok<AGROW>
        peak_level_db = [peak_level_db; ...
            branch_level(branch_peak_indices)]; %#ok<AGROW>
        peak_mask_db = [peak_mask_db; ...
            branch_mask(branch_peak_indices)]; %#ok<AGROW>
    end
    if ~isempty(peak_theta_deg)
        [peak_theta_deg, order] = sort(peak_theta_deg);
        peak_level_db = peak_level_db(order);
        peak_mask_db = peak_mask_db(order);
    end
    peak_excess_db = peak_level_db - peak_mask_db;
    peak_allowed_excess_db = allowed_excess_for_angle( ...
        abs(peak_theta_deg), windows);
    peak_violation_margin_db = peak_excess_db - ...
        peak_allowed_excess_db;

    window_results = repmat(empty_window_result(), size(windows, 1), 1);
    percentage_ok = true;
    local_excess_ok = true;
    for window_index = 1:size(windows, 1)
        lower_deg = windows(window_index, 1);
        upper_deg = windows(window_index, 2);
        allowed_excess_db = windows(window_index, 3);
        peak_off_axis_deg = abs(peak_theta_deg);
        in_window = peak_off_axis_deg > lower_deg & ...
            peak_off_axis_deg <= upper_deg;
        over_mask = in_window & peak_excess_db > 0;
        peak_count = sum(in_window);
        over_count = sum(over_mask);
        [width_based_percentage, over_mask_segments_deg] = ...
            angular_width_percentage_branches( ...
            pattern_branches, mask_theta_deg, mask_level_db, ...
            lower_deg, upper_deg, peak_theta_deg(over_mask));

        if peak_count >= 10
            percentage = 100 * over_count / peak_count;
            method = 'peak_count';
        else
            percentage = width_based_percentage;
            method = 'angular_width';
        end

        window_result = empty_window_result();
        window_result.lower_deg = lower_deg;
        window_result.upper_deg = upper_deg;
        window_result.allowed_excess_db = allowed_excess_db;
        window_result.peak_count = peak_count;
        window_result.over_mask_count = over_count;
        window_result.noncompliant_percentage = percentage;
        window_result.allowed_percentage = allowed_percentage;
        window_result.percentage_method = method;
        window_result.over_mask_segments_deg = over_mask_segments_deg;
        window_result.pass_percentage = percentage <= ...
            allowed_percentage + 1e-10;
        if any(in_window)
            window_result.maximum_excess_db = max( ...
                peak_excess_db(in_window));
            window_result.maximum_violation_margin_db = max( ...
                peak_violation_margin_db(in_window));
            window_result.pass_local_excess = ...
                window_result.maximum_excess_db <= ...
                allowed_excess_db + 1e-10;
        else
            window_result.maximum_excess_db = NaN;
            window_result.maximum_violation_margin_db = NaN;
            window_result.pass_local_excess = true;
        end
        window_results(window_index) = window_result;
        percentage_ok = percentage_ok && window_result.pass_percentage;
        local_excess_ok = local_excess_ok && ...
            window_result.pass_local_excess;
    end

    result = struct();
    result.recommendation = 'ITU-R S.732-1';
    result.status = 'not_evaluable';
    result.pass = false;
    result.reason = '';
    result.phi_min_deg = phi_min_deg;
    result.allowed_percentage = allowed_percentage;
    result.required_resolution_near_deg = required_near_deg;
    result.required_resolution_far_deg = required_far_deg;
    result.measured_resolution_near_deg = measured_near_deg;
    result.measured_resolution_far_deg = measured_far_deg;
    result.coverage_ok = coverage_ok;
    result.resolution_ok = resolution_ok;
    result.pattern_branch_count = numel(pattern_branches);
    result.found_peak_count = numel(peak_theta_deg);
    result.over_mask_count = sum(peak_excess_db > 0);
    if result.found_peak_count > 0
        result.over_mask_percentage = ...
            100 * result.over_mask_count / result.found_peak_count;
    else
        result.over_mask_percentage = 0;
    end
    result.peak_theta_deg = peak_theta_deg(:);
    result.peak_off_axis_deg = abs(peak_theta_deg(:));
    result.peak_level_db = peak_level_db(:);
    result.peak_mask_db = peak_mask_db(:);
    result.peak_excess_db = peak_excess_db(:);
    result.peak_allowed_excess_db = peak_allowed_excess_db(:);
    result.peak_violation_margin_db = peak_violation_margin_db(:);
    result.window_results = window_results;
    [result.maximum_window_percentage, result.critical_window_index] = ...
        maximum_window_percentage(window_results);

    if isempty(peak_violation_margin_db)
        result.critical_peak_index = NaN;
        result.critical_peak_theta_deg = NaN;
        result.maximum_excess_db = NaN;
        result.maximum_violation_margin_db = NaN;
    else
        [result.maximum_violation_margin_db, critical_index] = ...
            max(peak_violation_margin_db);
        result.critical_peak_index = critical_index;
        result.critical_peak_theta_deg = peak_theta_deg(critical_index);
        result.maximum_excess_db = peak_excess_db(critical_index);
    end

    if ~coverage_ok
        result.reason = sprintf( ...
            'The pattern does not cover %.6g to 180 deg.', phi_min_deg);
        return;
    end
    if ~resolution_ok
        result.reason = sprintf([ ...
            'Angular sampling is too coarse (measured %.6g/%.6g deg, ', ...
            'required %.6g/%.6g deg).'], ...
            measured_near_deg, measured_far_deg, ...
            required_near_deg, required_far_deg);
        return;
    end

    result.pass = percentage_ok && local_excess_ok;
    if result.pass
        result.status = 'pass';
        result.reason = 'Peak percentages and local excesses are acceptable.';
    else
        result.status = 'fail';
        if ~percentage_ok && ~local_excess_ok
            result.reason = ['Allowed peak percentage and local-excess ', ...
                'conditions are exceeded.'];
        elseif ~percentage_ok
            result.reason = 'Allowed peak percentage is exceeded.';
        else
            result.reason = 'Allowed local peak excess is exceeded.';
        end
    end
end

function validate_positive_scalar(value, name)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value <= 0
        error('ITURS732Evaluate:PositiveScalar', ...
            '%s must be a positive finite scalar.', name);
    end
end

function validate_percentage(value)
    if ~isnumeric(value) || ~isscalar(value) || ...
            ~isfinite(value) || value < 0 || value > 100
        error('ITURS732Evaluate:Percentage', ...
            'allowed_percentage must be between 0 and 100.');
    end
end

function branches = prepare_pattern_branches(theta_deg, level_db)
    theta_deg = theta_deg(:);
    level_db = level_db(:);
    if numel(theta_deg) ~= numel(level_db)
        error('ITURS732Evaluate:PatternSize', ...
            'Pattern angle and level vectors must have equal lengths.');
    end
    keep = isfinite(theta_deg) & ~isnan(level_db);
    theta_deg = theta_deg(keep);
    level_db = level_db(keep);
    tolerance = 1e-10;
    has_negative = any(theta_deg < -tolerance);
    has_positive = any(theta_deg > tolerance);
    if has_negative && has_positive
        branch_signs = [-1 1];
    elseif has_negative
        branch_signs = -1;
    else
        branch_signs = 1;
    end

    branches = repmat(empty_pattern_branch(), numel(branch_signs), 1);
    for branch_index = 1:numel(branch_signs)
        branch_sign = branch_signs(branch_index);
        if branch_sign < 0
            selected = theta_deg <= tolerance;
        else
            selected = theta_deg >= -tolerance;
        end
        branch_theta = abs(theta_deg(selected));
        branch_level = level_db(selected);
        [branch_theta, order] = sort(branch_theta);
        branch_level = branch_level(order);
        [branch_theta, branch_level] = collapse_duplicate_angles( ...
            branch_theta, branch_level);
        if numel(branch_theta) < 3
            error('ITURS732Evaluate:PatternSamples', ...
                ['Each sampled angular branch requires at least three ', ...
                'distinct pattern angles.']);
        end
        branches(branch_index).sign = branch_sign;
        branches(branch_index).theta_deg = branch_theta;
        branches(branch_index).level_db = branch_level;
    end
    if isempty(branches)
        error('ITURS732Evaluate:PatternSamples', ...
            'At least three distinct pattern angles are required.');
    end
end

function branch = empty_pattern_branch()
    branch = struct('sign', 1, 'theta_deg', [], 'level_db', []);
end

function [theta_deg, level_db] = prepare_mask_samples(theta_deg, level_db)
    theta_deg = theta_deg(:);
    level_db = level_db(:);
    if numel(theta_deg) ~= numel(level_db)
        error('ITURS732Evaluate:MaskSize', ...
            'Mask angle and level vectors must have equal lengths.');
    end
    keep = isfinite(theta_deg) & isfinite(level_db);
    theta_deg = abs(theta_deg(keep));
    level_db = level_db(keep);
    [theta_deg, order] = sort(theta_deg);
    level_db = level_db(order);
    [theta_deg, level_db] = collapse_duplicate_angles(theta_deg, level_db);
    if numel(theta_deg) < 2
        error('ITURS732Evaluate:MaskSamples', ...
            'At least two finite mask samples are required.');
    end
end

function [unique_theta, unique_level] = collapse_duplicate_angles( ...
        theta_deg, level_db)
    tolerance = 1e-10;
    if isempty(theta_deg) || all(diff(theta_deg) > tolerance)
        unique_theta = theta_deg;
        unique_level = level_db;
        return;
    end

    % Collapse exact duplicate samples within one angular branch with
    % vector operations.
    exact_group_start = [true; diff(theta_deg) ~= 0];
    exact_group_id = cumsum(exact_group_start);
    exact_theta = theta_deg(exact_group_start);
    if isscalar(exact_theta) || ...
            all(diff(exact_theta) > tolerance)
        unique_theta = exact_theta;
        unique_level = accumarray(exact_group_id, level_db, ...
            [numel(exact_theta), 1], @max);
        return;
    end

    % Preserve the original first-sample tolerance grouping for imported
    % cuts with almost-equal, rather than exactly equal, angles. Only the
    % inexpensive group assignment remains scalar; reductions are batched.
    sample_count = numel(theta_deg);
    group_id = ones(sample_count, 1);
    group_count = 1;
    group_first_theta = theta_deg(1);
    for sample_index = 2:sample_count
        if theta_deg(sample_index) - group_first_theta > tolerance
            group_count = group_count + 1;
            group_first_theta = theta_deg(sample_index);
        end
        group_id(sample_index) = group_count;
    end
    group_sizes = accumarray(group_id, 1, [group_count, 1]);
    theta_sums = accumarray(group_id, theta_deg, [group_count, 1], @sum);
    unique_theta = theta_sums ./ group_sizes;
    unique_level = accumarray(group_id, level_db, ...
        [group_count, 1], @max);
end

function [near_deg, far_deg] = required_resolution( ...
        diameter_lambda, aperture_diameter_m)
    if diameter_lambda < 25
        near_deg = 0.5;
        far_deg = 0.5;
    elseif diameter_lambda < 50
        near_deg = 0.25;
        far_deg = 0.5;
    elseif diameter_lambda < 250
        near_deg = 0.1;
        far_deg = 0.2;
    else
        if aperture_diameter_m > 12
            near_deg = 0.1;
        else
            near_deg = 0.05;
        end
        far_deg = 0.1;
    end
end

function [near_deg, far_deg, coverage_ok] = measured_resolution( ...
        theta_deg, phi_min_deg)
    near_samples = theta_deg(theta_deg >= phi_min_deg & theta_deg <= 30);
    far_samples = theta_deg(theta_deg >= 30 & theta_deg <= 180);
    near_deg = maximum_step(near_samples);
    far_deg = maximum_step(far_samples);
    coverage_ok = min(theta_deg) <= phi_min_deg + near_deg && ...
        max(theta_deg) >= 180 - far_deg;
end

function [near_deg, far_deg, coverage_ok] = ...
        measured_branch_resolution(branches, phi_min_deg)
    near_values = inf(numel(branches), 1);
    far_values = inf(numel(branches), 1);
    coverage_values = false(numel(branches), 1);
    for branch_index = 1:numel(branches)
        [near_values(branch_index), far_values(branch_index), ...
            coverage_values(branch_index)] = measured_resolution( ...
            branches(branch_index).theta_deg, phi_min_deg);
    end
    near_deg = max(near_values);
    far_deg = max(far_values);
    coverage_ok = all(coverage_values);
end

function value = maximum_step(samples)
    if numel(samples) < 2
        value = Inf;
    else
        value = max(diff(samples));
    end
end

function indices = side_lobe_peak_indices(level_db)
    indices = [];
    sample_count = numel(level_db);
    tolerance = 1e-10;
    index = 2;
    while index <= sample_count - 1
        plateau_start = index;
        plateau_end = index;
        while plateau_end < sample_count - 1 && ...
                abs(level_db(plateau_end + 1) - ...
                level_db(plateau_start)) <= tolerance
            plateau_end = plateau_end + 1;
        end
        peak_level = level_db(plateau_start);
        is_local_maximum = peak_level >= ...
            level_db(plateau_start - 1) && ...
            peak_level >= level_db(plateau_end + 1) && ...
            (peak_level > level_db(plateau_start - 1) || ...
            peak_level > level_db(plateau_end + 1));
        if is_local_maximum && ...
                has_required_drop(level_db, plateau_start, -1, ...
                peak_level) && ...
                has_required_drop(level_db, plateau_end, 1, peak_level)
            indices(end + 1, 1) = round( ...
                (plateau_start + plateau_end) / 2);
        end
        index = plateau_end + 1;
    end
end

function value = has_required_drop(level_db, start_index, direction, ...
        peak_level)
    value = false;
    index = start_index + direction;
    while index >= 1 && index <= numel(level_db)
        if level_db(index) <= peak_level - 2
            value = true;
            return;
        end
        if level_db(index) > peak_level + 1e-10
            return;
        end
        index = index + direction;
    end
end

function allowed_db = allowed_excess_for_angle(theta_deg, windows)
    allowed_db = nan(size(theta_deg));
    for window_index = 1:size(windows, 1)
        in_window = theta_deg > windows(window_index, 1) & ...
            theta_deg <= windows(window_index, 2);
        allowed_db(in_window) = windows(window_index, 3);
    end
end

function [percentage, selected_segments] = ...
        angular_width_percentage_branches( ...
        branches, mask_theta_deg, mask_level_db, lower_deg, upper_deg, ...
        over_peak_theta_deg)
    selected_segments = zeros(0, 2);
    if isempty(over_peak_theta_deg)
        percentage = 0;
        return;
    end

    window_width = upper_deg - lower_deg;
    selected_width = 0;
    for branch_index = 1:numel(branches)
        branch = branches(branch_index);
        if branch.sign < 0
            branch_peaks = abs(over_peak_theta_deg( ...
                over_peak_theta_deg < 0));
        else
            branch_peaks = over_peak_theta_deg( ...
                over_peak_theta_deg > 0);
        end
        [branch_percentage, branch_segments] = ...
            angular_width_percentage_single( ...
            branch.theta_deg, branch.level_db, ...
            mask_theta_deg, mask_level_db, lower_deg, upper_deg, ...
            branch_peaks);
        if ~isfinite(branch_percentage)
            percentage = Inf;
            selected_segments = zeros(0, 2);
            return;
        end
        selected_width = selected_width + ...
            branch_percentage * window_width / 100;
        if branch.sign < 0 && ~isempty(branch_segments)
            branch_segments = [ ...
                -branch_segments(:, 2), -branch_segments(:, 1)];
        end
        selected_segments = [selected_segments; ...
            branch_segments]; %#ok<AGROW>
    end
    percentage = 100 * selected_width / ...
        (numel(branches) * window_width);
    if ~isempty(selected_segments)
        selected_segments = sortrows(selected_segments, 1);
    end
end

function [percentage, selected_segments] = ...
        angular_width_percentage_single(theta_deg, level_db, ...
        mask_theta_deg, mask_level_db, lower_deg, upper_deg, ...
        over_peak_theta_deg)
    selected_segments = zeros(0, 2);
    if isempty(over_peak_theta_deg)
        percentage = 0;
        return;
    end

    interior = theta_deg > lower_deg & theta_deg < upper_deg;
    sample_theta = [lower_deg; theta_deg(interior); upper_deg];
    sample_theta = unique(sample_theta, 'sorted');
    sample_level = interp1(theta_deg, level_db, sample_theta, ...
        'linear', NaN);
    sample_mask = interp1(mask_theta_deg, mask_level_db, sample_theta, ...
        'linear', NaN);
    excess = sample_level - sample_mask;
    valid = isfinite(sample_theta) & ~isnan(excess);
    sample_theta = sample_theta(valid);
    excess = excess(valid);
    if numel(sample_theta) < 2
        percentage = Inf;
        return;
    end

    segments = positive_segments(sample_theta, excess);
    selected_width = 0;
    for segment_index = 1:size(segments, 1)
        contains_peak = any(over_peak_theta_deg >= ...
            segments(segment_index, 1) - 1e-10 & ...
            over_peak_theta_deg <= segments(segment_index, 2) + 1e-10);
        if contains_peak
            selected_segments(end + 1, :) = ...
                segments(segment_index, :); %#ok<AGROW>
            selected_width = selected_width + ...
                segments(segment_index, 2) - segments(segment_index, 1);
        end
    end
    percentage = 100 * selected_width / (upper_deg - lower_deg);
end

function segments = positive_segments(theta_deg, excess_db)
    segments = zeros(0, 2);
    positive = excess_db > 0;
    index = 1;
    while index <= numel(theta_deg)
        if ~positive(index)
            index = index + 1;
            continue;
        end
        run_start = index;
        run_end = index;
        while run_end < numel(theta_deg) && positive(run_end + 1)
            run_end = run_end + 1;
        end
        if run_start == 1
            left_deg = theta_deg(run_start);
        else
            left_deg = zero_crossing( ...
                theta_deg(run_start - 1), excess_db(run_start - 1), ...
                theta_deg(run_start), excess_db(run_start));
        end
        if run_end == numel(theta_deg)
            right_deg = theta_deg(run_end);
        else
            right_deg = zero_crossing( ...
                theta_deg(run_end), excess_db(run_end), ...
                theta_deg(run_end + 1), excess_db(run_end + 1));
        end
        segments(end + 1, :) = [left_deg right_deg];
        index = run_end + 1;
    end
end

function theta_zero = zero_crossing(theta_1, value_1, theta_2, value_2)
    denominator = value_2 - value_1;
    if abs(denominator) <= realmin
        theta_zero = (theta_1 + theta_2) / 2;
    else
        theta_zero = theta_1 - value_1 * ...
            (theta_2 - theta_1) / denominator;
    end
    theta_zero = min(max(theta_zero, theta_1), theta_2);
end

function item = empty_window_result()
    item = struct( ...
        'lower_deg', NaN, ...
        'upper_deg', NaN, ...
        'allowed_excess_db', NaN, ...
        'peak_count', 0, ...
        'over_mask_count', 0, ...
        'noncompliant_percentage', 0, ...
        'allowed_percentage', 10, ...
        'percentage_method', '', ...
        'over_mask_segments_deg', zeros(0, 2), ...
        'maximum_excess_db', NaN, ...
        'maximum_violation_margin_db', NaN, ...
        'pass_percentage', false, ...
        'pass_local_excess', false);
end

function [value, index] = maximum_window_percentage(window_results)
    if isempty(window_results)
        value = 0;
        index = NaN;
        return;
    end
    percentages = [window_results.noncompliant_percentage];
    [value, index] = max(percentages);
end
