function basis = PTDEdgePolarizationBasis( ...
        edge, incident_h, incident_direction)
%PTDEDGEPOLARIZATIONBASIS Resolve incident fields in the edge-fixed basis.
%
%   s' = cos(beta') t
%        + sin(beta') cos(phi') x
%        + sin(beta') sin(phi') n
%
%   beta_hat' = -sin(beta') t
%        + cos(beta') cos(phi') x
%        + cos(beta') sin(phi') n
%
%   phi_hat' = -sin(phi') x + cos(phi') n

    incident_h = ensure_n_by_3(incident_h, 'incident_h');
    incident_direction = ensure_n_by_3( ...
        incident_direction, 'incident_direction');
    count = edge.point_count;
    if size(incident_h, 1) ~= count || ...
            size(incident_direction, 1) ~= count
        error('Incident PTD data must contain one row per edge point.');
    end
    incident_direction = normalize_rows(incident_direction);

    cos_beta = sum(incident_direction .* edge.t_hat, 2);
    cos_beta = max(-1, min(1, real(cos_beta)));
    beta = acos(cos_beta);
    sin_beta = sqrt(max(0, 1 - cos_beta .^ 2));
    x_component = sum(incident_direction .* edge.x_hat, 2);
    n_component = sum(incident_direction .* edge.normal, 2);
    phi = atan2(real(n_component), real(x_component));

    beta_hat = ...
        bsxfun(@times, -sin_beta, edge.t_hat) + ...
        bsxfun(@times, cos_beta .* cos(phi), edge.x_hat) + ...
        bsxfun(@times, cos_beta .* sin(phi), edge.normal);
    phi_hat = ...
        bsxfun(@times, -sin(phi), edge.x_hat) + ...
        bsxfun(@times, cos(phi), edge.normal);
    beta_hat = normalize_rows(beta_hat);
    phi_hat = normalize_rows(phi_hat);

    basis = struct();
    basis.beta = beta;
    basis.phi = phi;
    basis.sin_beta = sin_beta;
    basis.cos_beta = cos_beta;
    basis.beta_hat = beta_hat;
    basis.phi_hat = phi_hat;
    basis.H_beta = sum(beta_hat .* incident_h, 2);
    basis.H_phi = sum(phi_hat .* incident_h, 2);
    basis.incident_direction = incident_direction;
end

function value = ensure_n_by_3(value, name)
    if isvector(value) && numel(value) == 3
        value = value(:).';
    end
    if ~isnumeric(value) || size(value, 2) ~= 3
        error('%s must be an Nx3 numeric array.', name);
    end
end

function rows = normalize_rows(rows)
    lengths = sqrt(sum(abs(rows) .^ 2, 2));
    if any(lengths <= 0)
        error('A PTD direction or basis vector has zero length.');
    end
    rows = bsxfun(@rdivide, rows, lengths);
end
