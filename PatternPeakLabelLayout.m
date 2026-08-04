function [label_positions, horizontal_alignment, vertical_alignment, ...
        label_rectangles] = PatternPeakLabelLayout( ...
        peak_positions, x_limits, y_limits, label_texts, ...
        preferred_horizontal_directions, occupied_rectangles)
%PATTERNPEAKLABELLAYOUT Place peak labels without intersecting text boxes.
%
%   PEAK_POSITIONS is N-by-2 and contains plot coordinates. LABEL_TEXTS is
%   an optional N-element cell array. Candidate positions are tested using
%   estimated text rectangles in normalized axes coordinates. Returned
%   LABEL_RECTANGLES use [x_min y_min width height] in those coordinates.

    peak_count = size(peak_positions, 1);
    if nargin < 4 || isempty(label_texts)
        label_texts = repmat({''}, peak_count, 1);
    elseif ischar(label_texts)
        label_texts = cellstr(label_texts);
    else
        label_texts = label_texts(:);
    end
    if nargin < 5 || isempty(preferred_horizontal_directions)
        preferred_horizontal_directions = zeros(peak_count, 1);
    else
        preferred_horizontal_directions = ...
            preferred_horizontal_directions(:);
    end
    if nargin < 6 || isempty(occupied_rectangles)
        occupied_rectangles = zeros(0, 4);
    end
    if isempty(peak_positions)
        label_positions = zeros(0, 2);
        horizontal_alignment = cell(0, 1);
        vertical_alignment = cell(0, 1);
        label_rectangles = zeros(0, 4);
        return;
    end
    if size(peak_positions, 2) ~= 2
        error('peak_positions must be an N-by-2 matrix.');
    end
    if numel(label_texts) ~= peak_count
        error('label_texts must contain one label per peak.');
    end
    if numel(preferred_horizontal_directions) ~= peak_count || ...
            any(~ismember(preferred_horizontal_directions, [-1, 0, 1]))
        error(['preferred_horizontal_directions must contain -1, 0, ', ...
            'or +1 for every label.']);
    end
    if size(occupied_rectangles, 2) ~= 4 || ...
            any(~isfinite(occupied_rectangles(:)))
        error('occupied_rectangles must be a finite N-by-4 matrix.');
    end

    x_span = x_limits(2) - x_limits(1);
    y_span = y_limits(2) - y_limits(1);
    if ~all(isfinite([x_limits(:); y_limits(:)])) || ...
            x_span <= 0 || y_span <= 0
        error('Axis limits must be finite and increasing.');
    end

    normalized_peaks = [ ...
        (peak_positions(:, 1) - x_limits(1)) ./ x_span, ...
        (peak_positions(:, 2) - y_limits(1)) ./ y_span];
    candidate_offsets = peak_label_candidate_offsets();
    label_positions = zeros(size(peak_positions));
    horizontal_alignment = cell(peak_count, 1);
    vertical_alignment = cell(peak_count, 1);
    label_rectangles = zeros(peak_count, 4);
    boundary_padding = 0.008;
    collision_padding = 0.008;

    for peak_index = 1:peak_count
        label_width = min(0.43, max(0.068, ...
            0.0059 * numel(label_texts{peak_index}) + 0.016));
        label_height = 0.048;
        best_score = Inf;
        selected = false;
        selected_anchor = normalized_peaks(peak_index, :);
        selected_rectangle = [0 0 label_width label_height];
        selected_horizontal = 'left';
        selected_vertical = 'bottom';

        for candidate_index = 1:size(candidate_offsets, 1)
            offset = candidate_offsets(candidate_index, :);
            preferred_direction = ...
                preferred_horizontal_directions(peak_index);
            if preferred_direction ~= 0 && ...
                    sign(offset(1)) ~= preferred_direction
                continue;
            end
            anchor = normalized_peaks(peak_index, :) + offset;
            if offset(1) >= 0
                horizontal = 'left';
            else
                horizontal = 'right';
            end
            if offset(2) >= 0
                vertical = 'bottom';
            else
                vertical = 'top';
            end
            rectangle = peak_label_rectangle( ...
                anchor, label_width, label_height, ...
                horizontal, vertical);
            boundary_penalty = peak_label_boundary_penalty( ...
                rectangle, boundary_padding);
            collision_penalty = peak_label_collision_penalty( ...
                rectangle, occupied_rectangles, collision_padding);
            distance_penalty = 0.02 * sum(abs(offset));
            score = 1000 * boundary_penalty + ...
                100 * collision_penalty + distance_penalty;
            if score < best_score
                best_score = score;
                selected_anchor = anchor;
                selected_rectangle = rectangle;
                selected_horizontal = horizontal;
                selected_vertical = vertical;
            end
            if boundary_penalty == 0 && collision_penalty == 0
                selected = true;
                break;
            end
        end

        if ~selected
            [selected_anchor, selected_rectangle] = ...
                clamp_peak_label_to_axes( ...
                    selected_anchor, selected_rectangle, ...
                    selected_horizontal, selected_vertical, ...
                    label_width, label_height, boundary_padding);
        end

        occupied_rectangles(end + 1, :) = selected_rectangle; %#ok<AGROW>
        label_rectangles(peak_index, :) = selected_rectangle;
        label_positions(peak_index, :) = [ ...
            x_limits(1) + selected_anchor(1) * x_span, ...
            y_limits(1) + selected_anchor(2) * y_span];
        horizontal_alignment{peak_index} = selected_horizontal;
        vertical_alignment{peak_index} = selected_vertical;
    end
end

function offsets = peak_label_candidate_offsets()
    distances = [0.030 0.070 0.115 0.165 0.220 0.280 0.340];
    offsets = zeros(numel(distances) * 4, 2);
    row = 0;
    for distance = distances
        horizontal_offset = 0.014 + 0.10 * distance;
        candidates = [ ...
             horizontal_offset -distance; ...
            -horizontal_offset  distance; ...
            -horizontal_offset -distance; ...
             horizontal_offset  distance];
        offsets(row + (1:4), :) = candidates;
        row = row + 4;
    end
end

function rectangle = peak_label_rectangle( ...
        anchor, width, height, horizontal, vertical)
    if strcmp(horizontal, 'right')
        x_min = anchor(1) - width;
    else
        x_min = anchor(1);
    end
    if strcmp(vertical, 'top')
        y_min = anchor(2) - height;
    else
        y_min = anchor(2);
    end
    rectangle = [x_min y_min width height];
end

function penalty = peak_label_boundary_penalty(rectangle, padding)
    x_min = rectangle(1);
    y_min = rectangle(2);
    x_max = x_min + rectangle(3);
    y_max = y_min + rectangle(4);
    penalty = max(0, padding - x_min) + ...
        max(0, padding - y_min) + ...
        max(0, x_max - (1 - padding)) + ...
        max(0, y_max - (1 - padding));
end

function penalty = peak_label_collision_penalty( ...
        rectangle, occupied, padding)
    penalty = 0;
    for occupied_index = 1:size(occupied, 1)
        other = occupied(occupied_index, :);
        overlap_width = min( ...
            rectangle(1) + rectangle(3) + padding, ...
            other(1) + other(3) + padding) - ...
            max(rectangle(1) - padding, other(1) - padding);
        overlap_height = min( ...
            rectangle(2) + rectangle(4) + padding, ...
            other(2) + other(4) + padding) - ...
            max(rectangle(2) - padding, other(2) - padding);
        if overlap_width > 0 && overlap_height > 0
            penalty = penalty + overlap_width * overlap_height;
        end
    end
end

function [anchor, rectangle] = clamp_peak_label_to_axes( ...
        anchor, rectangle, horizontal, vertical, ...
        width, height, padding)
    x_shift = max(0, padding - rectangle(1)) - ...
        max(0, rectangle(1) + rectangle(3) - (1 - padding));
    y_shift = max(0, padding - rectangle(2)) - ...
        max(0, rectangle(2) + rectangle(4) - (1 - padding));
    anchor = anchor + [x_shift y_shift];
    rectangle = peak_label_rectangle( ...
        anchor, width, height, horizontal, vertical);
end
