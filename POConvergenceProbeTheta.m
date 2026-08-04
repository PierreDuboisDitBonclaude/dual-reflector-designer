function theta_probe_deg = POConvergenceProbeTheta( ...
        theta_values_deg, requested_count)
%POCONVERGENCEPROBETHETA Select a deterministic multiresolution probe grid.
%
%   The full angular endpoints and denser samples near both endpoints are
%   retained. A uniform backbone still covers the complete requested cut,
%   so the selector does not assume rotational symmetry or boresight at
%   theta = 0.

    theta_values_deg = theta_values_deg(:);
    if nargin < 2 || isempty(requested_count)
        requested_count = 257;
    end
    requested_count = max(3, round(requested_count));
    sample_count = numel(theta_values_deg);
    if sample_count <= requested_count
        theta_probe_deg = theta_values_deg;
        return;
    end

    edge_count = max(2, floor(requested_count / 4));
    backbone_count = max(3, requested_count - 2 * edge_count);
    edge_span = max(2, ceil(0.08 * sample_count));
    indices = [ ...
        round(linspace(1, sample_count, backbone_count)), ...
        round(linspace(1, edge_span, edge_count)), ...
        round(linspace( ...
            sample_count - edge_span + 1, sample_count, edge_count))];
    indices = unique(min(max(indices, 1), sample_count));
    theta_probe_deg = theta_values_deg(indices);
end
