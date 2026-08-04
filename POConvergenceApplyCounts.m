function model = POConvergenceApplyCounts(model, counts)
%POCONVERGENCEAPPLYCOUNTS Apply the four PO quadrature count parameters.
%
%   counts = [Sub radial, Sub phi rim, Main radial, Main phi rim].

    counts = validate_counts(counts);
    require_model(model);
    model.sub.integration_settings.radial_count = counts(1);
    model.sub.integration_settings.phi_reference = counts(2);
    model.main.integration_settings.radial_count = counts(3);
    model.main.integration_settings.phi_reference = counts(4);

    if strcmp(model.sub.integration_settings.phi_rule, ...
            'legacy_equal_area')
        model.sub.integration_settings.center_segments = ...
            legacy_center_segments(counts(1), counts(2));
    end
    if strcmp(model.main.integration_settings.phi_rule, ...
            'legacy_equal_area')
        model.main.integration_settings.center_segments = ...
            legacy_center_segments(counts(3), counts(4));
    end
end

function value = legacy_center_segments(radial_count, phi_reference)
    value = max(1, round(phi_reference / (2 * radial_count - 1)));
end

function counts = validate_counts(counts)
    if ~isnumeric(counts) || numel(counts) ~= 4 || ...
            any(~isfinite(counts(:))) || any(counts(:) < 1) || ...
            any(counts(:) ~= round(counts(:)))
        error(['counts must contain four positive integers: Sub radial, ', ...
            'Sub phi, Main radial, Main phi.']);
    end
end

function require_model(model)
    if ~isstruct(model) || ~isfield(model, 'sub') || ...
            ~isfield(model, 'main') || ...
            ~isfield(model.sub, 'integration_settings') || ...
            ~isfield(model.main, 'integration_settings')
        error('A complete PO model with Sub/Main settings is required.');
    end
end
