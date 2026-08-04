function [surface, storage_field] = POGetIntegrationSurface(reflector, name)
%POGETINTEGRATIONSURFACE Return the active PO integration data.
%
%   The physical integration models remain deliberately separate:
%
%       reflector.patch       real finite patches
%       reflector.quadrature  Gauss-trapezoid integration points
%
%   Downstream Green and far-field kernels consume the common fields
%   x_global, normal_global, integration_weight, field and current.

    if nargin < 2 || isempty(name)
        name = 'reflector';
    end
    if ~isstruct(reflector) || ~isfield(reflector, 'po_surface_kind')
        error('%s.po_surface_kind is required.', name);
    end

    kind = lower(strtrim(reflector.po_surface_kind));
    if strcmp(kind, 'simple_patch')
        storage_field = 'patch';
    elseif strcmp(kind, 'gauss_trapezoid')
        storage_field = 'quadrature';
    else
        error('Unknown %s PO surface kind: %s.', name, kind);
    end

    if ~isfield(reflector, storage_field) || ...
            ~isstruct(reflector.(storage_field))
        error('%s.%s is required for PO integration.', name, storage_field);
    end
    surface = reflector.(storage_field);
end
