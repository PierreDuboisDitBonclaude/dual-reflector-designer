function use_fallback = PatternPeakFallbackDecision( ...
        is_octave, mode, label_count, label_limit, manual_override)
%PATTERNPEAKFALLBACKDECISION Limit expensive Octave peak annotations.

    use_fallback = logical(is_octave) && strcmp(mode, 'all') && ...
        label_count > label_limit && ~logical(manual_override);
end
