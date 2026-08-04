function raytrace = raytracing(model, ray_count, input_options)
%RAYTRACING Dispatch the selected general fzero-based ray tracer.
%
%   raytrace = raytracing(model, ray_count)
%   raytrace = raytracing(model, ray_count, input_options)
%
%   The GUI exposes execution backends, while quadrature accuracy remains
%   an internal numerical concern. The original implementation is retained
%   unchanged as the legacy reference. Optimized modes use continuation
%   Newton steps with a per-ray fzero fallback and batched ray-tube
%   integration.

    if nargin < 2 || isempty(ray_count)
        ray_count = 100;
    end
    if nargin < 3
        input_options = struct();
    end

    options = RayTracingOptions(input_options);
    if strcmp(options.mode, 'iteration2_general')
        error(['Iteration 2, the general accelerated ray tracer, is ', ...
            'reserved in the GUI but has not been implemented yet.']);
    end

    if strcmp(options.mode, 'legacy_fzero')
        raytrace = RayTracingLegacyFzero(model, ray_count);
        return;
    end

    raytrace = RayTracingOptimized(model, ray_count, options);
end
