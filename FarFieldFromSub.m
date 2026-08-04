function [E_sub, execution, components] = FarFieldFromSub( ...
        sub, theta_deg, phi_deg, phys, observation_radius, execution_options)
%FARFIELDFROMSUB Blocked far field of all Sub-reflector currents.

    if nargin < 5 || isempty(observation_radius)
        observation_radius = 1;
    end
    if nargin < 6
        execution_options = struct();
    end

    surface = POGetIntegrationSurface(sub, 'sub');
    require_surface_data(surface, 'sub');
    [E_po, po_execution] = POFarFieldPropagation( ...
        surface, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options);
    [E_ptd, ptd_execution] = PTDFarFieldContribution( ...
        sub, theta_deg, phi_deg, phys, observation_radius, ...
        execution_options);
    E_sub = E_po + E_ptd;
    components = struct('po', E_po, 'ptd', E_ptd);
    execution = po_execution;
    execution.po = po_execution;
    execution.ptd = ptd_execution;
end

function require_surface_data(surface, name)
    required = {'x_global', 'integration_weight', 'current'};
    for i = 1:numel(required)
        if ~isfield(surface, required{i})
            error('%s integration data requires %s.', name, required{i});
        end
    end
    if ~isfield(surface.current, 'j_xyz')
        error('%s integration data requires current.j_xyz.', name);
    end
end
