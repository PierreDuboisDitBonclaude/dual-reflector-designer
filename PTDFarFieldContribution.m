function [E_ptd, execution] = PTDFarFieldContribution( ...
        reflector, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options)
%PTDFARFIELDCONTRIBUTION Far field radiated by one reflector's PTD current.
%
%   Electric and magnetic half-plane equivalent edge currents are formed
%   for every observation direction and integrated along the edge.

    if nargin < 5 || isempty(observation_radius)
        observation_radius = 1;
    end
    if nargin < 6
        execution_options = struct();
    end

    theta_deg = theta_deg(:);
    ptd_data = [];
    if isfield(reflector, 'ptd') && isstruct(reflector.ptd)
        ptd_data = reflector.ptd;
    else
        try
            active_surface = POGetIntegrationSurface(reflector, 'reflector');
            if isfield(active_surface, 'ptd') && ...
                    isstruct(active_surface.ptd)
                ptd_data = active_surface.ptd;
            end
        catch
            ptd_data = [];
        end
    end
    if isempty(ptd_data) || ~isfield(ptd_data, 'edges') || ...
            isempty(ptd_data.edges) || ...
            ~isfield(ptd_data, 'edge_incident') || ...
            isempty(ptd_data.edge_incident)
        E_ptd = zeros(numel(theta_deg), 3);
        execution = struct( ...
            'enabled', false, ...
            'requested_execution_options', execution_options);
        return;
    end

    phi_deg = phi_deg(:);
    if isscalar(phi_deg)
        phi_deg = repmat(phi_deg, size(theta_deg));
    end
    theta = theta_deg .* pi / 180;
    phi = phi_deg .* pi / 180;
    directions = [sin(theta) .* cos(phi), ...
        sin(theta) .* sin(phi), cos(theta)];
    settings = ptd_data.settings;
    if strcmp(settings.formulation, 'shore_yaghjian_1987')
        [E_ptd, ~, propagation] = PTDShoreYaghjianContribution( ...
            ptd_data.edges, ptd_data.edge_incident, directions, phys, ...
            settings, 'far', observation_radius, execution_options, ...
            true, false);
    else
        [E_ptd, ~, propagation] = PTDEdgeFieldPropagation( ...
            ptd_data.edges, ptd_data.edge_incident, directions, phys, ...
            settings, 'far', observation_radius, execution_options, ...
            true, false);
    end
    execution = struct( ...
        'enabled', true, ...
        'source_point_count', sum([ptd_data.edges.point_count]), ...
        'requested_execution_options', execution_options, ...
        'propagation', propagation);
end
