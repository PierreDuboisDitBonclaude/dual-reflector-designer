function [E, H, execution] = PTDShoreYaghjianContribution( ...
        edges, incident, targets, phys, settings, mode, ...
        observation_radius, execution_options, ...
        calculate_electric, calculate_magnetic)
%PTDSHOREYAGHJIANCONTRIBUTION Public half-plane PTD entry point.
%
%   The independently derived Shore-Yaghjian mathematics is implemented
%   by PTDShoreYaghjianPrepareSources and PTDShoreYaghjianBlock. This file
%   is deliberately a thin compatibility entry point. The physical PTD
%   calculation remains independent of the PO surface-current calculation.
%
%   Public source:
%     R. A. Shore and A. D. Yaghjian,
%     "Incremental Diffraction Coefficients for Planar Surfaces,
%     Part II", RADC-TR-87-213, 1987, equations 8, 9, and 11.

    if nargin < 7 || isempty(observation_radius)
        observation_radius = 1;
    end
    if nargin < 8
        execution_options = struct();
    end
    if nargin < 9 || isempty(calculate_electric)
        calculate_electric = true;
    end
    if nargin < 10 || isempty(calculate_magnetic)
        calculate_magnetic = true;
    end
    [E, H, execution] = PTDShoreYaghjianPropagation( ...
        edges, incident, targets, phys, settings, mode, ...
        observation_radius, execution_options, ...
        calculate_electric, calculate_magnetic);
end