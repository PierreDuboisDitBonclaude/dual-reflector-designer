function [point_count, rule_data] = POAzimuthPointCounts( ...
        radial_coordinate, reflector_radius, settings, legacy_index)
%POAZIMUTHPOINTCOUNTS Select azimuth counts for PO surface integration.
%
%   radial_coordinate is the physical radial coordinate in metres:
%       - patch model: outer radius of each finite ring
%       - quadrature:  radial Gauss-Legendre point
%
%   Supported rules:
%       legacy_equal_area
%           N_phi(q) = center_segments * (2*q - 1)
%
%       sqrt_azimuth_rule
%           N_phi(rho_n) = nint((max(N_phi_ref,10)-10)*sqrt(rho_n)) + 10
%           rho_n = radial_coordinate / reflector_radius

    radial_coordinate = radial_coordinate(:);
    legacy_index = legacy_index(:);
    validate_inputs(radial_coordinate, reflector_radius, settings, ...
        legacy_index);

    rule_name = lower(strtrim(char(settings.phi_rule)));
    normalized_radius = radial_coordinate ./ reflector_radius;
    normalized_radius = max(0, min(1, normalized_radius));

    if strcmp(rule_name, 'legacy_equal_area')
        point_count = settings.center_segments .* (2 .* legacy_index - 1);
        formula = 'center_segments*(2*q-1)';
    elseif strcmp(rule_name, 'sqrt_azimuth_rule')
        reference_count = settings.phi_reference;
        scaled_count = (max(reference_count, 10) - 10) .* ...
            sqrt(normalized_radius);

        % All arguments are positive. floor(x+0.5) is the explicit nearest
        % integer operation nint(x) used by the published rule.
        point_count = floor(scaled_count + 0.5) + 10;
        formula = 'nint((max(N_phi_ref,10)-10)*sqrt(rho_n))+10';
    else
        error('Unknown azimuth point-count rule: %s.', settings.phi_rule);
    end

    point_count = point_count(:);
    if any(point_count < 1) || any(point_count ~= round(point_count))
        error('Azimuth point counts must be positive integers.');
    end

    rule_data = struct();
    rule_data.name = rule_name;
    rule_data.formula = formula;
    rule_data.radial_coordinate = radial_coordinate;
    rule_data.normalized_radius = normalized_radius;
    rule_data.legacy_index = legacy_index;
    rule_data.center_segments = settings.center_segments;
    rule_data.phi_reference = settings.phi_reference;
    rule_data.point_count = point_count;
end

function validate_inputs(radial_coordinate, reflector_radius, settings, ...
        legacy_index)
    if ~isnumeric(radial_coordinate) || isempty(radial_coordinate) || ...
            any(~isfinite(radial_coordinate)) || any(radial_coordinate < 0)
        error('radial_coordinate must contain finite nonnegative values.');
    end
    if ~isnumeric(reflector_radius) || ~isscalar(reflector_radius) || ...
            ~isfinite(reflector_radius) || reflector_radius <= 0
        error('reflector_radius must be a positive finite scalar.');
    end
    tolerance = 10 * eps(max(1, reflector_radius));
    if any(radial_coordinate > reflector_radius + tolerance)
        error('radial_coordinate must not exceed reflector_radius.');
    end
    if ~isstruct(settings) || ~isfield(settings, 'phi_rule') || ...
            ~isfield(settings, 'center_segments') || ...
            ~isfield(settings, 'phi_reference')
        error(['settings requires phi_rule, center_segments and ', ...
            'phi_reference.']);
    end
    validate_positive_integer('center_segments', settings.center_segments);
    validate_positive_integer('phi_reference', settings.phi_reference);
    if numel(legacy_index) ~= numel(radial_coordinate) || ...
            any(~isfinite(legacy_index)) || any(legacy_index < 1) || ...
            any(legacy_index ~= round(legacy_index))
        error('legacy_index must contain one positive integer per radius.');
    end
end

function validate_positive_integer(name, value)
    if ~isnumeric(value) || ~isscalar(value) || ~isfinite(value) || ...
            value < 1 || value ~= round(value)
        error('%s must be a positive integer.', name);
    end
end
